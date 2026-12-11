// =============================================================================
// Route planning: drive times between lessons, feasibility, assignment optimizer
// and "open slot" finder. Pure functions (no Vue / Supabase) so they can be tested.
//
// Drive times come from, in order:
//   0. real Google Maps legs when loaded (cfg.legs)
//   1. exact coordinates on both addresses (straight-line miles x road factor)
//   2. the drive-time table on the zones (drive_time_minutes_to), either direction
//   3. the straight-line distance between the zones' centre points
// Customers' addresses usually have no coordinates, so zone-to-zone times do most of the work.
// All times in this file are epoch milliseconds; "date" strings are Eastern-time YYYY-MM-DD.
// =============================================================================

export interface RoutingConfig {
  /** Minutes between two different addresses in the SAME zone */
  intraZoneMinutes: number
  /** Average driving speed used to turn minutes into miles (and miles into minutes) */
  avgMph: number
  /** Road distance is longer than straight-line distance */
  roadFactor: number
  /** Extra minutes needed to park, walk in and set up between lessons */
  changeoverMinutes: number
  /** Real driving legs (e.g. from Google Maps), keyed `${fromAddressId}>${toAddressId}`; used before any estimate */
  legs?: Map<string, Leg>
}

export const DEFAULT_ROUTING: RoutingConfig = { intraZoneMinutes: 8, avgMph: 30, roadFactor: 1.3, changeoverMinutes: 5 }

export interface ZoneGeo {
  id: string
  lat: number | null
  lng: number | null
  drive: Record<string, number>
}

export interface Job {
  id: string
  start: number
  end: number
  date: string
  zoneId: string
  addressId?: string | null
  lat?: number | null
  lng?: number | null
  revenueCents: number
  label?: string
  /** The package (credit) this lesson belongs to, and the instructor that package is already with */
  creditId?: string | null
  stickyWorkerId?: string | null
}

/** One block of an instructor's weekly hours. day: 0 = Sunday ... 6 = Saturday; times are minutes after midnight, Eastern. */
export interface HoursBlock { day: number; start: number; end: number }

export interface Worker {
  id: string
  name: string
  /** Weekly hours. Every instructor serves every zone; this is what limits when they can teach. undefined = no limit (tests). */
  hours?: HoursBlock[]
  /** Months (YYYY-MM) whose schedule the owner approved from the instructor's own dates */
  approvedMonths?: Set<string>
  /** Dates the instructor sent: YYYY-MM-DD -> blocks (minutes after midnight). Used for approved months. */
  dated?: Map<string, { start: number; end: number }[]>
  rateCents: number        // hourly
  mileCents: number        // per mile
  bufferMinutes: number
  maxDaily: number
}

export interface Leg { minutes: number; miles: number }

const etFmt = new Intl.DateTimeFormat('en-US', { timeZone: 'America/New_York', hourCycle: 'h23', weekday: 'short', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' })
const DOW: Record<string, number> = { Sun: 0, Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6 }
/** Weekday (0 = Sunday) and minutes after midnight, Eastern time, for an instant. */
export function etDayMinutes(ms: number): { day: number; minutes: number; date: string } {
  const o: Record<string, string> = {}
  etFmt.formatToParts(new Date(ms)).forEach((p) => { o[p.type] = p.value })
  return { day: DOW[o.weekday] ?? 0, minutes: Number(o.hour) * 60 + Number(o.minute), date: `${o.year}-${o.month}-${o.day}` }
}

/** The blocks an instructor works on a date: their approved dates for that month, otherwise their weekly hours. */
export function blocksOn(w: Pick<Worker, 'hours' | 'approvedMonths' | 'dated'>, date: string, dow: number): { start: number; end: number }[] {
  if (w.approvedMonths?.has(date.slice(0, 7))) return w.dated?.get(date) ?? []
  return (w.hours ?? []).filter((h) => h.day === dow).map((h) => ({ start: h.start, end: h.end }))
}

/** Is the lesson fully inside one of the instructor's weekly blocks? (Blocks never touch, so one block must hold it.) */
export function withinHours(w: Pick<Worker, 'hours' | 'approvedMonths' | 'dated'>, startMs: number, endMs: number): boolean {
  if (!w.hours && !w.approvedMonths) return true
  const a = etDayMinutes(startMs)
  const b = etDayMinutes(endMs)
  if (a.date !== b.date || b.minutes < a.minutes) return false
  return blocksOn(w, a.date, a.day).some((h) => h.start <= a.minutes && h.end >= b.minutes)
}

const toRad = (d: number) => (d * Math.PI) / 180
export function haversineMiles(aLat: number, aLng: number, bLat: number, bLng: number): number {
  const R = 3958.8
  const dLat = toRad(bLat - aLat)
  const dLng = toRad(bLng - aLng)
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(toRad(aLat)) * Math.cos(toRad(bLat)) * Math.sin(dLng / 2) ** 2
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(h)))
}

const num = (v: unknown): number | null => (v === null || v === undefined || v === '' || !Number.isFinite(Number(v)) ? null : Number(v))

/** Drive time (minutes) between two ZONES, from the table or from the zone centre points. */
export function zoneMinutes(a: string, b: string, zones: Map<string, ZoneGeo>, cfg: RoutingConfig): number {
  if (a === b) return cfg.intraZoneMinutes
  const za = zones.get(a)
  const zb = zones.get(b)
  const t = num(za?.drive?.[b]) ?? num(zb?.drive?.[a])
  if (t !== null) return t
  if (za && zb && num(za.lat) !== null && num(za.lng) !== null && num(zb.lat) !== null && num(zb.lng) !== null) {
    const miles = haversineMiles(num(za.lat)!, num(za.lng)!, num(zb.lat)!, num(zb.lng)!) * cfg.roadFactor
    return Math.round((miles / cfg.avgMph) * 60) + 3
  }
  return 25 // unknown pair: assume a middling drive rather than pretending it is free
}

export function leg(a: Job, b: Job, zones: Map<string, ZoneGeo>, cfg: RoutingConfig): Leg {
  if (a.addressId && a.addressId === b.addressId) return { minutes: 0, miles: 0 }
  if (cfg.legs && a.addressId && b.addressId) {
    const real = cfg.legs.get(`${a.addressId}>${b.addressId}`)
    if (real) return real
  }
  const aLat = num(a.lat), aLng = num(a.lng), bLat = num(b.lat), bLng = num(b.lng)
  if (aLat !== null && aLng !== null && bLat !== null && bLng !== null) {
    const miles = haversineMiles(aLat, aLng, bLat, bLng) * cfg.roadFactor
    return { miles, minutes: Math.max(2, Math.round((miles / cfg.avgMph) * 60)) }
  }
  const minutes = zoneMinutes(a.zoneId, b.zoneId, zones, cfg)
  return { minutes, miles: (minutes * cfg.avgMph) / 60 }
}

/** Gap (minutes) the instructor needs between two lessons: the drive plus changeover, and never less than their buffer. */
export function requiredGap(l: Leg, bufferMinutes: number, cfg: RoutingConfig): number {
  return Math.max(bufferMinutes, l.minutes === 0 ? 0 : l.minutes + cfg.changeoverMinutes)
}

export interface DayStats {
  lessons: number
  teachMinutes: number
  driveMinutes: number
  miles: number
  idleMinutes: number
  spanMinutes: number
  wageCents: number
  mileageCents: number
  revenueCents: number
  utilization: number // teaching minutes / time from first start to last end
  problems: { fromId: string; toId: string; gap: number; needed: number }[]
}

export interface PlannedLeg extends Leg { fromId: string; toId: string; gapMinutes: number; neededMinutes: number; ok: boolean }

/** Evaluate one instructor's day (jobs must all be on the same date). */
export function evaluateDay(jobs: Job[], w: Pick<Worker, 'rateCents' | 'mileCents' | 'bufferMinutes'>, zones: Map<string, ZoneGeo>, cfg: RoutingConfig): { stats: DayStats; legs: PlannedLeg[]; ordered: Job[] } {
  const ordered = [...jobs].sort((a, b) => a.start - b.start || a.end - b.end)
  const legs: PlannedLeg[] = []
  let drive = 0, miles = 0, idle = 0, teach = 0, revenue = 0
  const problems: DayStats['problems'] = []
  ordered.forEach((j, i) => {
    teach += (j.end - j.start) / 60000
    revenue += j.revenueCents
    if (i === 0) return
    const prev = ordered[i - 1]
    const l = leg(prev, j, zones, cfg)
    const gap = (j.start - prev.end) / 60000
    const needed = requiredGap(l, w.bufferMinutes, cfg)
    const ok = gap >= needed
    legs.push({ ...l, fromId: prev.id, toId: j.id, gapMinutes: gap, neededMinutes: needed, ok })
    if (!ok) problems.push({ fromId: prev.id, toId: j.id, gap, needed })
    drive += l.minutes
    miles += l.miles
    idle += Math.max(0, gap - l.minutes)
  })
  const span = ordered.length ? (ordered[ordered.length - 1].end - ordered[0].start) / 60000 : 0
  const wage = Math.round((w.rateCents * teach) / 60)
  return {
    ordered, legs,
    stats: {
      lessons: ordered.length, teachMinutes: teach, driveMinutes: drive, miles, idleMinutes: idle, spanMinutes: span,
      wageCents: wage, mileageCents: Math.round(miles * w.mileCents), revenueCents: revenue,
      utilization: span > 0 ? teach / span : 0, problems,
    },
  }
}

/** Can this job be added to the instructor's existing jobs for that day? */
export function canAdd(existing: Job[], job: Job, w: Worker, zones: Map<string, ZoneGeo>, cfg: RoutingConfig): { ok: boolean; reason?: string } {
  if (!withinHours(w, job.start, job.end)) return { ok: false, reason: 'is not scheduled to work then' }
  if (existing.length + 1 > w.maxDaily) return { ok: false, reason: 'at max lessons for the day' }
  const ordered = [...existing, job].sort((a, b) => a.start - b.start || a.end - b.end)
  const i = ordered.indexOf(job)
  const check = (from: Job, to: Job) => {
    if (to.start < from.end) return 'overlaps another lesson'
    const need = requiredGap(leg(from, to, zones, cfg), w.bufferMinutes, cfg)
    return (to.start - from.end) / 60000 >= need ? null : 'not enough time to drive there'
  }
  if (i > 0) { const r = check(ordered[i - 1], job); if (r) return { ok: false, reason: r } }
  if (i < ordered.length - 1) { const r = check(job, ordered[i + 1]); if (r) return { ok: false, reason: r } }
  return { ok: true }
}

/**
 * Cost of one instructor-day, in cents.
 *   priority 1   -> only money you pay out matters (wages + mileage)
 *   priority 0   -> only the instructor's unpaid driving matters
 * Driving time is valued at the instructor's hourly rate (they are not paid for it).
 */
export function dayCost(jobs: Job[], w: Worker, zones: Map<string, ZoneGeo>, cfg: RoutingConfig, priority: number): number {
  if (!jobs.length) return 0
  const { stats } = evaluateDay(jobs, w, zones, cfg)
  const driveValue = (stats.driveMinutes * Math.max(w.rateCents, 2000)) / 60
  return priority * (stats.wageCents + stats.mileageCents) + (1 - priority) * (stats.mileageCents + driveValue)
}

export interface OptimizeInput {
  jobs: Job[]                       // lessons to place (movable)
  fixed: Record<string, Job[]>      // workerId -> lessons that stay where they are (all dates)
  workers: Worker[]
  zones: Map<string, ZoneGeo>
  cfg?: RoutingConfig
  /** 0..1: 0 = least instructor driving, 1 = lowest cost to you */
  priority?: number
  /** Keep each package with one instructor: off, prefer (costs `continuityPenaltyCents` to switch), or strict (never switch) */
  continuity?: 'off' | 'prefer' | 'strict'
  continuityPenaltyCents?: number
}

export interface OptimizeResult {
  assignments: Record<string, string>              // jobId -> workerId
  unassigned: { job: Job; reasons: string[] }[]
  /** Lessons placed with someone other than their package's instructor */
  switched: string[]
}

const keyOf = (wid: string, date: string) => `${wid}|${date}`

export function optimizeAssignments(input: OptimizeInput): OptimizeResult {
  const cfg = input.cfg ?? DEFAULT_ROUTING
  const priority = Math.min(1, Math.max(0, input.priority ?? 0.5))
  const mode = input.continuity ?? 'prefer'
  const penalty = input.continuityPenaltyCents ?? 5000
  const { workers, zones } = input
  const byId = new Map(workers.map((w) => [w.id, w]))

  // Day buckets: workerId|date -> jobs (fixed ones first)
  const day = new Map<string, Job[]>()
  for (const [wid, list] of Object.entries(input.fixed)) for (const j of list) (day.get(keyOf(wid, j.date)) ?? day.set(keyOf(wid, j.date), []).get(keyOf(wid, j.date))!).push(j)
  const get = (wid: string, date: string) => day.get(keyOf(wid, date)) ?? []
  const assign = new Map<string, string>()

  // Package continuity: who each package is with (from the database, from lessons that stay put, or from the first lesson placed here)
  const creditWorker = new Map<string, string>()
  for (const [wid, list] of Object.entries(input.fixed)) for (const j of list) if (j.creditId && !creditWorker.has(j.creditId)) creditWorker.set(j.creditId, wid)
  const stickyOf = (job: Job): string | null => {
    if (mode === 'off') return null
    const s = job.stickyWorkerId ?? (job.creditId ? creditWorker.get(job.creditId) ?? null : null)
    return s && byId.has(s) ? s : null
  }

  const able = (job: Job) => workers.filter((w) => canAdd(get(w.id, job.date), job, w, zones, cfg).ok)
  const candidates = (job: Job) => {
    const list = able(job)
    const s = stickyOf(job)
    return mode === 'strict' && s ? list.filter((w) => w.id === s) : list
  }
  const switchCost = (job: Job, wid: string) => { const s = stickyOf(job); return s && s !== wid ? penalty : 0 }
  const marginal = (job: Job, w: Worker) => {
    const cur = get(w.id, job.date)
    return dayCost([...cur, job], w, zones, cfg, priority) - dayCost(cur, w, zones, cfg, priority) + switchCost(job, w.id)
  }
  const put = (job: Job, wid: string) => {
    const k = keyOf(wid, job.date)
    day.set(k, [...get(wid, job.date), job]); assign.set(job.id, wid)
    if (job.creditId && !creditWorker.has(job.creditId)) creditWorker.set(job.creditId, wid)
  }
  const take = (job: Job) => {
    const wid = assign.get(job.id)!
    day.set(keyOf(wid, job.date), get(wid, job.date).filter((j) => j.id !== job.id)); assign.delete(job.id)
  }

  // 1. Most constrained lessons first (fewest instructors can take them), then by time
  const order = [...input.jobs].sort((a, b) => candidates(a).length - candidates(b).length || a.start - b.start)
  const unassigned: OptimizeResult['unassigned'] = []
  for (const job of order) {
    const options = candidates(job)
    if (!options.length) continue
    let best = options[0], bestCost = marginal(job, best)
    for (const w of options.slice(1)) {
      const c = marginal(job, w)
      if (c < bestCost - 1e-9) { best = w; bestCost = c }
    }
    put(job, best.id)
  }

  // 2. Improvement passes: try moving each placed lesson to a cheaper instructor / better position
  for (let pass = 0; pass < 4; pass++) {
    let improved = false
    for (const job of order) {
      const cur = assign.get(job.id)
      if (!cur) continue
      const w0 = byId.get(cur)!
      const without = get(cur, job.date).filter((j) => j.id !== job.id)
      const currentCost = dayCost(get(cur, job.date), w0, zones, cfg, priority)
      const savedIfRemoved = currentCost - dayCost(without, w0, zones, cfg, priority) + switchCost(job, cur)
      let bestW = w0, bestDelta = 0
      for (const w of workers) {
        if (w.id === cur) continue
        if (mode === 'strict' && stickyOf(job) && w.id !== stickyOf(job)) continue
        if (!canAdd(get(w.id, job.date), job, w, zones, cfg).ok) continue
        const delta = marginal(job, w) - savedIfRemoved
        if (delta < bestDelta - 1) { bestDelta = delta; bestW = w }   // must save at least 1 cent
      }
      if (bestW.id !== cur) { take(job); put(job, bestW.id); improved = true }
    }
    if (!improved) break
  }

  // 3. Explain anything left over
  for (const job of input.jobs) {
    if (assign.has(job.id)) continue
    const reasons = new Set<string>()
    if (!workers.length) reasons.add('no active instructors')
    const st = stickyOf(job)
    if (mode === 'strict' && st) reasons.add(`this package is kept with ${byId.get(st)?.name ?? 'its instructor'}, who can’t take it`)
    for (const w of workers) {
      const r = canAdd(get(w.id, job.date), job, w, zones, cfg)
      if (!r.ok && r.reason) reasons.add(`${w.name} ${r.reason}`)
    }
    unassigned.push({ job, reasons: [...reasons] })
  }
  const switched = [...assign].filter(([id, wid]) => { const j = input.jobs.find((x) => x.id === id); const s = j ? stickyOf(j) : null; return !!s && s !== wid }).map(([id]) => id)
  return { assignments: Object.fromEntries(assign), unassigned, switched }
}

// -----------------------------------------------------------------------------
// Open-slot finder: where could another lesson fit with very little extra driving?
// -----------------------------------------------------------------------------
export interface OpenSlot {
  workerId: string
  workerName: string
  date: string
  windowStart: number
  windowEnd: number
  freeMinutes: number          // how much longer than a lesson the window is
  zoneId: string
  extraDriveMinutes: number
  after?: string               // job id before the window
  before?: string              // job id after the window
}

export interface SlotOptions {
  lessonMinutes: number
  /** Working day bounds, minutes after local midnight, used for the open time before the first and after the last lesson */
  dayStartMin: number
  dayEndMin: number
  /** Convert a date + minutes-after-midnight (Eastern) to epoch ms */
  toEpoch: (date: string, minutes: number) => number
  /** Only suggest zones whose extra driving is at most this */
  maxExtraDrive: number
}

export function findOpenSlots(
  dayJobs: Map<string, Job[]>,        // workerId|date -> that instructor's jobs
  workers: Worker[], zoneIds: string[], zones: Map<string, ZoneGeo>, cfg: RoutingConfig, opt: SlotOptions,
): OpenSlot[] {
  const out: OpenSlot[] = []
  const L = opt.lessonMinutes * 60000
  for (const [key, jobs] of dayJobs) {
    if (!jobs.length) continue
    const [wid, date] = key.split('|')
    const w = workers.find((x) => x.id === wid)
    if (!w) continue
    const ordered = [...jobs].sort((a, b) => a.start - b.start)
    if (ordered.length >= w.maxDaily) continue
    // Windows to search: the instructor's hours that day (or the default working day when no hours are loaded)
    const dow = etDayMinutes(opt.toEpoch(date, 12 * 60)).day
    const windows = (w.hours || w.approvedMonths)
      ? blocksOn(w, date, dow).map((h) => ({ open: opt.toEpoch(date, h.start), close: opt.toEpoch(date, h.end) }))
      : [{ open: opt.toEpoch(date, opt.dayStartMin), close: opt.toEpoch(date, opt.dayEndMin) }]
    for (const win of windows) {
      const inWin = ordered.filter((j) => j.start >= win.open && j.end <= win.close)
      for (let i = 0; i <= inWin.length; i++) {
        const prev = inWin[i - 1]
        const next = inWin[i]
        for (const z of zoneIds) {
          const probe: Job = { id: 'probe', start: 0, end: 0, date, zoneId: z, revenueCents: 0 }
          const t1 = prev ? leg(prev, probe, zones, cfg) : { minutes: 0, miles: 0 }
          const t2 = next ? leg(probe, next, zones, cfg) : { minutes: 0, miles: 0 }
          const direct = prev && next ? leg(prev, next, zones, cfg).minutes : 0
          const extra = Math.max(0, t1.minutes + t2.minutes - direct)
          if (extra > opt.maxExtraDrive) continue
          const from = prev ? prev.end + requiredGap(t1, w.bufferMinutes, cfg) * 60000 : win.open
          const to = next ? next.start - requiredGap(t2, w.bufferMinutes, cfg) * 60000 : win.close
          const free = (to - from - L) / 60000
          if (free < 0) continue
          out.push({ workerId: wid, workerName: w.name, date, windowStart: from, windowEnd: to, freeMinutes: Math.round(free), zoneId: z, extraDriveMinutes: Math.round(extra), after: prev?.id, before: next?.id })
        }
      }
    }
  }
  // Best first: least extra driving, then most breathing room
  return out.sort((a, b) => a.date.localeCompare(b.date) || a.extraDriveMinutes - b.extraDriveMinutes || b.freeMinutes - a.freeMinutes)
}

/** Google Maps directions link for an ordered list of address strings (first = start, last = destination). */
export function mapsRouteUrl(addresses: string[]): string | null {
  const list = addresses.map((a) => a.trim()).filter(Boolean)
  if (list.length === 0) return null
  const enc = (s: string) => encodeURIComponent(s)
  if (list.length === 1) return `https://www.google.com/maps/search/?api=1&query=${enc(list[0])}`
  const mid = list.slice(1, -1).slice(0, 8)
  return `https://www.google.com/maps/dir/?api=1&origin=${enc(list[0])}&destination=${enc(list[list.length - 1])}${mid.length ? `&waypoints=${mid.map(enc).join('%7C')}` : ''}&travelmode=driving`
}

/**
 * The fewest instructors that could teach these lessons (all on one day), packed first-fit by start time.
 * Honors drive time between homes, the buffer between lessons and the daily maximum, but ignores weekly hours
 * (it answers "how many people do the lessons need?", not "who is scheduled?"). Returns one lesson list per instructor.
 */
export function minInstructorsForDay(jobs: Job[], zones: Map<string, ZoneGeo>, cfg: RoutingConfig, bufferMinutes: number, maxDaily: number): Job[][] {
  const lanes: Job[][] = []
  const probe: Worker = { id: 'virtual', name: 'virtual', rateCents: 0, mileCents: 0, bufferMinutes, maxDaily }
  for (const job of [...jobs].sort((a, b) => a.start - b.start || a.end - b.end)) {
    const lane = lanes.find((l) => canAdd(l, job, probe, zones, cfg).ok)
    if (lane) lane.push(job)
    else lanes.push([job])
  }
  return lanes
}

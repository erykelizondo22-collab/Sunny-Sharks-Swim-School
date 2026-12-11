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
}

export interface Worker {
  id: string
  name: string
  zones: string[]
  rateCents: number        // hourly
  mileCents: number        // per mile
  bufferMinutes: number
  maxDaily: number
}

export interface Leg { minutes: number; miles: number }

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
  if (!w.zones.includes(job.zoneId)) return { ok: false, reason: 'does not serve this zone' }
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
}

export interface OptimizeResult {
  assignments: Record<string, string>              // jobId -> workerId
  unassigned: { job: Job; reasons: string[] }[]
}

const keyOf = (wid: string, date: string) => `${wid}|${date}`

export function optimizeAssignments(input: OptimizeInput): OptimizeResult {
  const cfg = input.cfg ?? DEFAULT_ROUTING
  const priority = Math.min(1, Math.max(0, input.priority ?? 0.5))
  const { workers, zones } = input
  const byId = new Map(workers.map((w) => [w.id, w]))

  // Day buckets: workerId|date -> jobs (fixed ones first)
  const day = new Map<string, Job[]>()
  for (const [wid, list] of Object.entries(input.fixed)) for (const j of list) (day.get(keyOf(wid, j.date)) ?? day.set(keyOf(wid, j.date), []).get(keyOf(wid, j.date))!).push(j)
  const get = (wid: string, date: string) => day.get(keyOf(wid, date)) ?? []
  const assign = new Map<string, string>()

  const candidates = (job: Job) => workers.filter((w) => canAdd(get(w.id, job.date), job, w, zones, cfg).ok)
  const marginal = (job: Job, w: Worker) => {
    const cur = get(w.id, job.date)
    return dayCost([...cur, job], w, zones, cfg, priority) - dayCost(cur, w, zones, cfg, priority)
  }
  const put = (job: Job, wid: string) => {
    const k = keyOf(wid, job.date)
    day.set(k, [...get(wid, job.date), job]); assign.set(job.id, wid)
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
      const savedIfRemoved = currentCost - dayCost(without, w0, zones, cfg, priority)
      let bestW = w0, bestDelta = 0
      for (const w of workers) {
        if (w.id === cur) continue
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
    for (const w of workers) {
      const r = canAdd(get(w.id, job.date), job, w, zones, cfg)
      if (!r.ok && r.reason) reasons.add(`${w.name} ${r.reason}`)
    }
    unassigned.push({ job, reasons: [...reasons] })
  }
  return { assignments: Object.fromEntries(assign), unassigned }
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
    const open = opt.toEpoch(date, opt.dayStartMin)
    const close = opt.toEpoch(date, opt.dayEndMin)
    for (let i = 0; i <= ordered.length; i++) {
      const prev = ordered[i - 1]
      const next = ordered[i]
      for (const z of w.zones.filter((id) => zoneIds.includes(id))) {
        const probe: Job = { id: 'probe', start: 0, end: 0, date, zoneId: z, revenueCents: 0 }
        const t1 = prev ? leg(prev, probe, zones, cfg) : { minutes: 0, miles: 0 }
        const t2 = next ? leg(probe, next, zones, cfg) : { minutes: 0, miles: 0 }
        const direct = prev && next ? leg(prev, next, zones, cfg).minutes : 0
        const extra = Math.max(0, t1.minutes + t2.minutes - direct)
        if (extra > opt.maxExtraDrive) continue
        const from = prev ? prev.end + requiredGap(t1, w.bufferMinutes, cfg) * 60000 : open
        const to = next ? next.start - requiredGap(t2, w.bufferMinutes, cfg) * 60000 : close
        const free = (to - from - L) / 60000
        if (free < 0) continue
        out.push({ workerId: wid, workerName: w.name, date, windowStart: from, windowEnd: to, freeMinutes: Math.round(free), zoneId: z, extraDriveMinutes: Math.round(extra), after: prev?.id, before: next?.id })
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

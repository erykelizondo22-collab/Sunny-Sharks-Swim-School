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
  /** A gap between lessons this long (or longer) is an unpaid break; shorter gaps are paid working time. 0 = every gap is paid. Default 30. */
  unpaidBreakMinutes?: number
  /** Lessons placed by the planner start on multiples of this many minutes (5 or 10) */
  startGridMinutes?: number
  /** Real driving legs (e.g. from Google Maps), keyed `${fromAddressId}>${toAddressId}`; used before any estimate */
  legs?: Map<string, Leg>
}

export const DEFAULT_ROUTING: RoutingConfig = { intraZoneMinutes: 8, avgMph: 30, roadFactor: 1.3, changeoverMinutes: 5, startGridMinutes: 5 }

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
  /** The client gave a window instead of a time: the lesson (start..end is its length) may start anywhere in it */
  windowStart?: number
  windowEnd?: number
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
  /** Legal limits / break rule (see utils/rules.ts) */
  rules?: WorkRules
  rateCents: number        // hourly
  travelRateCents?: number // hourly rate for paid driving/waiting between lessons (default: same as rateCents)
  mileCents: number        // per mile
  maxDaily: number
}

import type { WorkRules } from '@/utils/rules'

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

/**
 * Gap (minutes) the instructor needs between two lessons: the drive plus a short buffer (`changeoverMinutes`, 5 by default).
 * Same address (for example two siblings) needs no gap at all: the lessons can run back to back.
 */
export function requiredGap(l: Leg, cfg: RoutingConfig): number {
  return l.minutes === 0 ? 0 : l.minutes + cfg.changeoverMinutes
}

export interface DayStats {
  lessons: number
  teachMinutes: number
  driveMinutes: number
  miles: number
  idleMinutes: number
  /** Driving and waiting between lessons that is paid at the hourly rate (gaps shorter than the unpaid-break length) */
  paidGapMinutes: number
  spanMinutes: number
  wageCents: number
  mileageCents: number
  revenueCents: number
  utilization: number // teaching minutes / time from first start to last end
  problems: { fromId: string; toId: string; gap: number; needed: number }[]
}

export interface PlannedLeg extends Leg { fromId: string; toId: string; gapMinutes: number; neededMinutes: number; ok: boolean }

/** Evaluate one instructor's day (jobs must all be on the same date). */
export function evaluateDay(jobs: Job[], w: Pick<Worker, 'rateCents' | 'mileCents' | 'travelRateCents'>, zones: Map<string, ZoneGeo>, cfg: RoutingConfig): { stats: DayStats; legs: PlannedLeg[]; ordered: Job[] } {
  const ordered = [...jobs].sort((a, b) => a.start - b.start || a.end - b.end)
  const legs: PlannedLeg[] = []
  let drive = 0, miles = 0, idle = 0, teach = 0, revenue = 0, paidGap = 0
  const brk = cfg.unpaidBreakMinutes ?? 30
  const problems: DayStats['problems'] = []
  ordered.forEach((j, i) => {
    teach += (j.end - j.start) / 60000
    revenue += j.revenueCents
    if (i === 0) return
    const prev = ordered[i - 1]
    const l = leg(prev, j, zones, cfg)
    const gap = (j.start - prev.end) / 60000
    const needed = requiredGap(l, cfg)
    const ok = gap >= needed
    legs.push({ ...l, fromId: prev.id, toId: j.id, gapMinutes: gap, neededMinutes: needed, ok })
    if (!ok) problems.push({ fromId: prev.id, toId: j.id, gap, needed })
    drive += l.minutes
    miles += l.miles
    idle += Math.max(0, gap - l.minutes)
    if (gap > 0 && !(brk > 0 && gap >= brk)) paidGap += gap
  })
  const span = ordered.length ? (ordered[ordered.length - 1].end - ordered[0].start) / 60000 : 0
  const wage = Math.round((w.rateCents * teach + (w.travelRateCents ?? w.rateCents) * paidGap) / 60)
  return {
    ordered, legs,
    stats: {
      lessons: ordered.length, teachMinutes: teach, driveMinutes: drive, miles, idleMinutes: idle, paidGapMinutes: paidGap, spanMinutes: span,
      wageCents: wage, mileageCents: Math.round(miles * w.mileCents), revenueCents: revenue,
      utilization: span > 0 ? teach / span : 0, problems,
    },
  }
}

/** Does a day's lessons break a legal limit or the break rule? Returns the reason, or null. `ordered` is sorted by start. */
export function breakProblem(ordered: Job[], r: WorkRules): string | null {
  if (r.maxDailyTeachMinutes !== undefined) {
    const teach = ordered.reduce((a, j) => a + (j.end - j.start) / MIN, 0)
    if (teach > r.maxDailyTeachMinutes) return `would be over ${r.maxDailyTeachMinutes / 60} teaching hours that day (their age limit)`
  }
  if (r.latestEndMin !== undefined && ordered.some((j) => etDayMinutes(j.end).minutes > r.latestEndMin!)) return 'can’t work that late (their age limit)'
  if (r.breakAfterMinutes !== undefined && r.breakMinutes !== undefined) {
    let runStart = ordered[0]?.start ?? 0
    for (let k = 0; k < ordered.length; k++) {
      if (k > 0 && ordered[k].start - ordered[k - 1].end >= r.breakMinutes * MIN) runStart = ordered[k].start   // a long enough gap is a break
      if (ordered[k].end - runStart > r.breakAfterMinutes * MIN) return `would work over ${r.breakAfterMinutes / 60} hours without a ${r.breakMinutes}-minute break`
    }
  }
  return null
}

/** Can this job be added to the instructor's existing jobs for that day? */
export function canAdd(existing: Job[], job: Job, w: Worker, zones: Map<string, ZoneGeo>, cfg: RoutingConfig): { ok: boolean; reason?: string } {
  if (!withinHours(w, job.start, job.end)) return { ok: false, reason: 'is not scheduled to work then' }
  if (existing.length + 1 > w.maxDaily) return { ok: false, reason: 'at max lessons for the day' }
  const ordered = [...existing, job].sort((a, b) => a.start - b.start || a.end - b.end)
  const i = ordered.indexOf(job)
  const check = (from: Job, to: Job) => {
    if (to.start < from.end) return 'overlaps another lesson'
    const need = requiredGap(leg(from, to, zones, cfg), cfg)
    return (to.start - from.end) / 60000 >= need ? null : 'not enough time to drive there'
  }
  if (i > 0) { const r = check(ordered[i - 1], job); if (r) return { ok: false, reason: r } }
  if (i < ordered.length - 1) { const r = check(job, ordered[i + 1]); if (r) return { ok: false, reason: r } }
  const rule = w.rules && breakProblem(ordered, w.rules)
  if (rule) return { ok: false, reason: rule }
  return { ok: true }
}

const MIN = 60000
export const snapUp = (ms: number, grid: number) => Math.ceil(ms / (grid * MIN)) * grid * MIN
export const snapDown = (ms: number, grid: number) => Math.floor(ms / (grid * MIN)) * grid * MIN
export const isFlexible = (j: Job) => j.windowStart != null && j.windowEnd != null

/**
 * Every start time the lesson could take for this instructor. A lesson with a fixed time has one option (itself).
 * A lesson with a client window can start on any grid mark (5 or 10 minutes) inside the window; the interesting ones are the
 * window edges and the first mark after / last mark before each neighbouring lesson, rounded to the grid
 * (no rounding is needed back to back at the same address, where there is no gap).
 */
export function feasiblePlacements(existing: Job[], job: Job, w: Worker, zones: Map<string, ZoneGeo>, cfg: RoutingConfig): Job[] {
  if (!isFlexible(job)) return canAdd(existing, job, w, zones, cfg).ok ? [job] : []
  const dur = job.end - job.start
  const g = Math.max(1, cfg.startGridMinutes ?? 5)
  const lo = snapUp(job.windowStart!, g), hi = snapDown(job.windowEnd! - dur, g)
  if (hi < lo) return []
  const starts = new Set<number>([lo, hi])
  for (const e of existing) {
    const after = requiredGap(leg(e, job, zones, cfg), cfg)
    starts.add(after === 0 ? e.end : snapUp(e.end + after * MIN, g))
    const before = requiredGap(leg(job, e, zones, cfg), cfg)
    starts.add(before === 0 ? e.start - dur : snapDown(e.start - dur - before * MIN, g))
  }
  const out: Job[] = []
  for (const st of [...starts].sort((a, b) => a - b)) {
    if (st < lo || st > hi) continue
    const placed = { ...job, start: st, end: st + dur }
    if (canAdd(existing, placed, w, zones, cfg).ok) out.push(placed)
  }
  return out
}

/** The best of those: the one that sits tightest against a neighbouring lesson (least dead time), then the earliest. */
export function bestPlacement(existing: Job[], job: Job, w: Worker, zones: Map<string, ZoneGeo>, cfg: RoutingConfig): Job | null {
  const opts = feasiblePlacements(existing, job, w, zones, cfg)
  if (!opts.length) return null
  if (opts.length === 1 || !existing.length) return opts[0]
  const slack = (p: Job) => Math.min(...existing.map((e) => (p.start >= e.end ? p.start - e.end : e.start >= p.end ? e.start - p.end : 0)))
  return [...opts].sort((a, b) => slack(a) - slack(b) || a.start - b.start)[0]
}

/** Why this instructor can't teach the lesson at all (used when explaining what couldn't be placed). */
export function whyNoPlacement(existing: Job[], job: Job, w: Worker, zones: Map<string, ZoneGeo>, cfg: RoutingConfig): string | null {
  if (feasiblePlacements(existing, job, w, zones, cfg).length) return null
  if (!isFlexible(job)) return canAdd(existing, job, w, zones, cfg).reason ?? 'is not available'
  const g = Math.max(1, cfg.startGridMinutes ?? 5)
  const probe = { ...job, start: snapUp(job.windowStart!, g), end: snapUp(job.windowStart!, g) + (job.end - job.start) }
  return canAdd(existing, probe, w, zones, cfg).reason ?? 'has no room inside the client’s window'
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
  /** Cost of sending an instructor into a zone that is new to them (that day, or across the range); 0 turns it off */
  areaPenaltyCents?: number
}

export interface OptimizeResult {
  assignments: Record<string, string>              // jobId -> workerId
  unassigned: { job: Job; reasons: string[] }[]
  /** Lessons placed with someone other than their package's instructor */
  switched: string[]
  /** Exact times chosen for lessons the client gave a window for */
  times: Record<string, { start: number; end: number }>
}

const keyOf = (wid: string, date: string) => `${wid}|${date}`

export function optimizeAssignments(input: OptimizeInput): OptimizeResult {
  const cfg = input.cfg ?? DEFAULT_ROUTING
  const priority = Math.min(1, Math.max(0, input.priority ?? 0.5))
  const mode = input.continuity ?? 'prefer'
  const penalty = input.continuityPenaltyCents ?? 5000
  const areaPenalty = input.areaPenaltyCents ?? 1500
  const { workers, zones } = input
  const byId = new Map(workers.map((w) => [w.id, w]))

  // Day buckets: workerId|date -> jobs (fixed ones first). Lessons placed by the planner are stored with their chosen time.
  const day = new Map<string, Job[]>()
  for (const [wid, list] of Object.entries(input.fixed)) for (const j of list) (day.get(keyOf(wid, j.date)) ?? day.set(keyOf(wid, j.date), []).get(keyOf(wid, j.date))!).push(j)
  const get = (wid: string, date: string) => day.get(keyOf(wid, date)) ?? []
  const assign = new Map<string, string>()
  const times = new Map<string, { start: number; end: number }>()

  // Package continuity: who each package is with (from the database, from lessons that stay put, or from the first lesson placed here)
  const creditWorker = new Map<string, string>()
  for (const [wid, list] of Object.entries(input.fixed)) for (const j of list) if (j.creditId && !creditWorker.has(j.creditId)) creditWorker.set(j.creditId, wid)
  const stickyOf = (job: Job): string | null => {
    if (mode === 'off') return null
    const s = job.stickyWorkerId ?? (job.creditId ? creditWorker.get(job.creditId) ?? null : null)
    return s && byId.has(s) ? s : null
  }

  // Where (and when) this instructor would teach the lesson; null = they can't
  const place = (job: Job, w: Worker): Job | null => bestPlacement(get(w.id, job.date).filter((j) => j.id !== job.id), job, w, zones, cfg)
  const candidates = (job: Job): { w: Worker; placed: Job }[] => {
    const s = stickyOf(job)
    const out: { w: Worker; placed: Job }[] = []
    for (const w of workers) {
      if (mode === 'strict' && s && w.id !== s) continue
      const placed = place(job, w)
      if (placed) out.push({ w, placed })
    }
    return out
  }
  const switchCost = (job: Job, wid: string) => { const s = stickyOf(job); return s && s !== wid ? penalty : 0 }

  // Keep each instructor in one area: a zone that is new to them that day (or across the range) costs extra,
  // less so when it is close to a zone they already work in.
  const NEAR = 20
  const areaCost = (zoneId: string, wid: string, date: string, excludeId: string): number => {
    if (!areaPenalty) return 0
    const near = (zs: Set<string>) => Math.min(...[...zs].map((z) => zoneMinutes(zoneId, z, zones, cfg)))
    const scale = (m: number) => Math.min(1, Math.max(0.25, m / NEAR))
    let cost = 0
    const today = new Set(get(wid, date).filter((j) => j.id !== excludeId).map((j) => j.zoneId))
    if (today.size && !today.has(zoneId)) cost += areaPenalty * scale(near(today))
    const all = new Set<string>()
    for (const [k, list] of day) if (k.startsWith(`${wid}|`)) for (const j of list) if (j.id !== excludeId) all.add(j.zoneId)
    if (all.size && !all.has(zoneId)) cost += (areaPenalty / 2) * scale(near(all))
    return cost
  }
  const marginal = (job: Job, w: Worker, placed: Job) => {
    const cur = get(w.id, job.date).filter((j) => j.id !== job.id)
    return dayCost([...cur, placed], w, zones, cfg, priority) - dayCost(cur, w, zones, cfg, priority) + switchCost(job, w.id) + areaCost(job.zoneId, w.id, job.date, job.id)
  }
  const put = (job: Job, placed: Job, wid: string) => {
    const k = keyOf(wid, job.date)
    day.set(k, [...get(wid, job.date), placed]); assign.set(job.id, wid)
    if (isFlexible(job)) times.set(job.id, { start: placed.start, end: placed.end })
    if (job.creditId && !creditWorker.has(job.creditId)) creditWorker.set(job.creditId, wid)
  }
  const take = (job: Job) => {
    const wid = assign.get(job.id)!
    day.set(keyOf(wid, job.date), get(wid, job.date).filter((j) => j.id !== job.id)); assign.delete(job.id); times.delete(job.id)
  }

  // 1. Most constrained lessons first (fewest instructors can take them), then by time. Lessons with a fixed time come
  //    before flexible ones of the same difficulty, because flexible ones can bend around them.
  const order = [...input.jobs].sort((a, b) => candidates(a).length - candidates(b).length || Number(isFlexible(a)) - Number(isFlexible(b)) || a.start - b.start)
  const unassigned: OptimizeResult['unassigned'] = []
  for (const job of order) {
    const options = candidates(job)
    if (!options.length) continue
    let best = options[0], bestCost = marginal(job, best.w, best.placed)
    for (const o of options.slice(1)) {
      const c = marginal(job, o.w, o.placed)
      if (c < bestCost - 1e-9) { best = o; bestCost = c }
    }
    put(job, best.placed, best.w.id)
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
      const savedIfRemoved = currentCost - dayCost(without, w0, zones, cfg, priority) + switchCost(job, cur) + areaCost(job.zoneId, cur, job.date, job.id)
      let bestW: Worker | null = null, bestP: Job | null = null, bestDelta = 0
      for (const w of workers) {
        if (w.id === cur) continue
        if (mode === 'strict' && stickyOf(job) && w.id !== stickyOf(job)) continue
        const placed = place(job, w)
        if (!placed) continue
        const delta = marginal(job, w, placed) - savedIfRemoved
        if (delta < bestDelta - 1) { bestDelta = delta; bestW = w; bestP = placed }   // must save at least 1 cent
      }
      if (bestW && bestP) { take(job); put(job, bestP, bestW.id); improved = true }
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
      const r = whyNoPlacement(get(w.id, job.date), job, w, zones, cfg)
      if (r) reasons.add(`${w.name} ${r}`)
    }
    unassigned.push({ job, reasons: [...reasons] })
  }
  const switched = [...assign].filter(([id, wid]) => { const j = input.jobs.find((x) => x.id === id); const s = j ? stickyOf(j) : null; return !!s && s !== wid }).map(([id]) => id)
  return { assignments: Object.fromEntries(assign), unassigned, switched, times: Object.fromEntries(times) }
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
          const from = prev ? prev.end + requiredGap(t1, cfg) * 60000 : win.open
          const to = next ? next.start - requiredGap(t2, cfg) * 60000 : win.close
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
 * Honors drive time plus the short buffer between homes (none at the same address) and the daily maximum, but ignores weekly hours
 * (it answers "how many people do the lessons need?", not "who is scheduled?"). Returns one lesson list per instructor.
 */
export function minInstructorsForDay(jobs: Job[], zones: Map<string, ZoneGeo>, cfg: RoutingConfig, maxDaily: number, rules?: WorkRules): Job[][] {
  const lanes: Job[][] = []
  const probe: Worker = { id: 'virtual', name: 'virtual', rateCents: 0, mileCents: 0, maxDaily, rules }
  // Lessons with a set time first; lessons that have a client window then bend around them
  const sorted = [...jobs].sort((a, b) => Number(isFlexible(a)) - Number(isFlexible(b)) || a.start - b.start || a.end - b.end)
  for (const job of sorted) {
    let done = false
    for (const lane of lanes) {
      const placed = bestPlacement(lane, job, probe, zones, cfg)
      if (placed) { lane.push(placed); done = true; break }
    }
    if (!done) {
      const placed = bestPlacement([], job, probe, zones, cfg)
      lanes.push([placed ?? job])
    }
  }
  return lanes
}

/** Minimum-cost assignment (Hungarian algorithm) on a square matrix; returns, for each row, its column. O(n^3). */
function hungarian(cost: number[][]): number[] {
  const n = cost.length
  const u = new Array(n + 1).fill(0), v = new Array(n + 1).fill(0), p = new Array(n + 1).fill(0), way = new Array(n + 1).fill(0)
  for (let i = 1; i <= n; i++) {
    p[0] = i
    let j0 = 0
    const minv = new Array(n + 1).fill(Infinity), used = new Array(n + 1).fill(false)
    do {
      used[j0] = true
      const i0 = p[j0]
      let delta = Infinity, j1 = 0
      for (let j = 1; j <= n; j++) if (!used[j]) {
        const cur = cost[i0 - 1][j - 1] - u[i0] - v[j]
        if (cur < minv[j]) { minv[j] = cur; way[j] = j0 }
        if (minv[j] < delta) { delta = minv[j]; j1 = j }
      }
      for (let j = 0; j <= n; j++) if (used[j]) { u[p[j]] += delta; v[j] -= delta } else minv[j] -= delta
      j0 = j1
    } while (p[j0] !== 0)
    do { const j1 = way[j0]; p[j0] = p[j1]; j0 = j1 } while (j0)
  }
  const out = new Array(n).fill(0)
  for (let j = 1; j <= n; j++) if (p[j]) out[p[j] - 1] = j - 1
  return out
}

/**
 * Draft routes: stack lessons that have no instructor yet into numbered routes ("Route 1", "Route 2" ...) for each day at the lowest cost.
 * Waiting between two lessons shorter than `unpaidBreakMinutes` is paid at the driving/waiting rate, so the day's lessons are chained to
 * minimise paid waiting plus a cost per extra route (`routeCostCents`, the cost of needing one more instructor that day) -- solved exactly
 * with a minimum-cost matching, not greedily. A lesson only follows another if the wait is at most `maxGapMinutes` (drive time and
 * buffer always included). With `shiftMinutes` > 0 a lesson may start that much earlier or later than requested to tighten a chain;
 * the new times come back in `times` and are only applied when the owner saves. Stand-in workers have no weekly hours, so only drive time,
 * buffer, the daily maximum and the legal limits (`rules`) apply.
 */
export function draftRoutes(
  jobs: Job[], zones: Map<string, ZoneGeo>, cfg: RoutingConfig,
  opts: { maxGapMinutes?: number; shiftMinutes?: number; maxDaily?: number; rules?: WorkRules; travelRateCents?: number; routeCostCents?: number; sameArea?: boolean } = {},
): { routeOf: Record<string, number>; times: Record<string, { start: number; end: number }>; leftOver: { job: Job; reasons: string[] }[]; longestGapMinutes: number } {
  const maxGap = opts.maxGapMinutes ?? 20
  const shift = (opts.shiftMinutes ?? 0) * MIN
  const grid = cfg.startGridMinutes ?? 5
  const brk = cfg.unpaidBreakMinutes ?? 30
  const rate = (opts.travelRateCents ?? 1500) / 60          // cents per minute of paid waiting
  const routeCost = opts.routeCostCents ?? 1500
  const probe: Worker = { id: 'draft', name: 'draft', rateCents: 0, mileCents: 0, maxDaily: opts.maxDaily ?? 12, rules: opts.rules }
  const routeOf: Record<string, number> = {}
  const times: Record<string, { start: number; end: number }> = {}
  const leftOver: { job: Job; reasons: string[] }[] = []
  let longest = 0
  const byDate = new Map<string, Job[]>()
  for (const j of jobs) (byDate.get(j.date) ?? byDate.set(j.date, []).get(j.date)!).push(j)

  for (const list of byDate.values()) {
    const ok: Job[] = []
    for (const j of [...list].sort((a, b) => a.start - b.start || a.zoneId.localeCompare(b.zoneId) || a.id.localeCompare(b.id))) {
      const first = canAdd([], j, probe, zones, cfg)
      if (first.ok) ok.push(j); else leftOver.push({ job: j, reasons: [first.reason ?? 'does not fit'] })
    }
    const n = ok.length
    if (!n) continue
    // Edge i -> j (i earlier): best case wait after i, honouring drive + buffer, and the money it costs
    const edgeGap = (a: Job, b: Job): number | null => {
      const need = requiredGap(leg(a, b, zones, cfg), cfg)
      const earliest = snapUp(Math.max(a.end + need * MIN, b.start - shift), grid)
      if (earliest > b.start + shift) return null
      const gap = (earliest - a.end) / MIN
      return gap > maxGap + 1e-9 ? null : gap
    }
    const cost: number[][] = Array.from({ length: n }, () => new Array(n).fill(0))
    for (let a = 0; a < n; a++) for (let b = a + 1; b < n; b++) {
      if (opts.sameArea !== false && ok[a].zoneId !== ok[b].zoneId) continue
      const g = edgeGap(ok[a], ok[b])
      if (g == null) continue
      const paid = g > 0 && !(brk > 0 && g >= brk) ? g * rate : 0
      const zonePenalty = ok[a].zoneId === ok[b].zoneId ? 0 : 1          // tie-break: keep a route in one area
      const w = routeCost - paid - zonePenalty
      if (w > 0) cost[a][b] = -w
    }
    const pick = hungarian(cost)
    const succ = new Array<number>(n).fill(-1), hasPred = new Array<boolean>(n).fill(false)
    for (let a = 0; a < n; a++) if (cost[a][pick[a]] < 0) { succ[a] = pick[a]; hasPred[pick[a]] = true }

    // Walk each chain; set times (tightening within the shift allowance) and split where a rule or the limits would break
    const routes: Job[][] = []
    for (let s = 0; s < n; s++) {
      if (hasPred[s]) continue
      let cur: Job[] = [ok[s]]
      for (let k = succ[s]; k !== -1; k = succ[k]) {
        const prev = cur[cur.length - 1], j = ok[k]
        const need = requiredGap(leg(prev, j, zones, cfg), cfg) * MIN
        const st = snapUp(Math.max(prev.end + need, j.start - shift), grid)
        const cand: Job = { ...j, start: st, end: st + (j.end - j.start) }
        const fine = st <= j.start + shift && (st - prev.end) / MIN <= maxGap + 1e-9 && canAdd(cur, cand, probe, zones, cfg).ok
        if (fine) cur.push(cand); else { routes.push(cur); cur = [j] }
      }
      routes.push(cur)
    }
    routes.sort((a, b) => a[0].start - b[0].start || a[0].zoneId.localeCompare(b[0].zoneId))
    routes.forEach((r, i) => r.forEach((j, k) => {
      routeOf[j.id] = Math.min(99, i + 1)
      const orig = ok.find((x) => x.id === j.id)!
      if (j.start !== orig.start) times[j.id] = { start: j.start, end: j.end }
      if (k > 0) longest = Math.max(longest, (j.start - r[k - 1].end) / MIN)
    }))
  }
  return { routeOf, times, leftOver, longestGapMinutes: Math.round(longest) }
}

/** The instant (ms) that is `minutes` after midnight Eastern on `date` (YYYY-MM-DD). */
function minutesToMsOnDate(date: string, minutes: number): number {
  const [y, m, d] = date.split('-').map(Number)
  const noon = Date.UTC(y, m - 1, d, 17)
  return noon - etDayMinutes(noon).minutes * MIN + minutes * MIN
}

/**
 * Full back-to-back schedules: rebuild each day's lessons into the fewest routes that run A-B-C-D-E-F from opening time, each stop a short
 * drive from the last, ordered through the areas so there is almost no waiting. Lesson times are re-set (shown as moved until saved),
 * always inside the day's open hours (`windowOf(date)`, minutes after midnight, Eastern), with the daily maximum and legal limits (`rules`) respected.
 */
export function stackDays(
  jobs: Job[], zones: Map<string, ZoneGeo>, cfg: RoutingConfig,
  opts: { windowOf: (date: string) => { open: number; close: number } | null; maxDaily?: number; rules?: WorkRules; maxGapMinutes?: number; sameArea?: boolean },
): { routeOf: Record<string, number>; times: Record<string, { start: number; end: number }>; leftOver: { job: Job; reasons: string[] }[]; longestGapMinutes: number } {
  const grid = cfg.startGridMinutes ?? 5
  const probe: Worker = { id: 'draft', name: 'draft', rateCents: 0, mileCents: 0, maxDaily: opts.maxDaily ?? 12, rules: opts.rules }
  const routeOf: Record<string, number> = {}
  const times: Record<string, { start: number; end: number }> = {}
  const leftOver: { job: Job; reasons: string[] }[] = []
  let longest = 0
  const byDate = new Map<string, Job[]>()
  for (const j of jobs) (byDate.get(j.date) ?? byDate.set(j.date, []).get(j.date)!).push(j)

  for (const [date, list] of byDate) {
    const win = opts.windowOf(date)
    if (!win) { for (const j of list) leftOver.push({ job: j, reasons: ['the school is closed that day'] }); continue }
    const dayStart = minutesToMsOnDate(date, win.open), dayEnd = minutesToMsOnDate(date, win.close)
    // Walk the areas nearest-neighbour from the first area on the map, so neighbouring areas end up in the same route
    const zoneIds = [...new Set(list.map((j) => j.zoneId))]
    const zd = (a: string, b: string) => zoneMinutes(a, b, zones, cfg)
    const order: string[] = []
    let cur = [...zoneIds].sort((a, b) => ((zones.get(a)?.lat ?? 0) + (zones.get(a)?.lng ?? 0)) - ((zones.get(b)?.lat ?? 0) + (zones.get(b)?.lng ?? 0)))[0]
    const left = new Set(zoneIds)
    while (cur !== undefined) {
      order.push(cur); left.delete(cur)
      cur = [...left].sort((a, b) => zd(order[order.length - 1], a) - zd(order[order.length - 1], b) || a.localeCompare(b))[0]
    }
    const seq = [...list].sort((a, b) => order.indexOf(a.zoneId) - order.indexOf(b.zoneId) || a.start - b.start || a.id.localeCompare(b.id))

    // Areas too far apart for a short hop start a new route; each cluster is then split into routes that fit the open hours
    const maxGap = opts.maxGapMinutes ?? 20
    const clusters: Job[][] = []
    seq.forEach((j, i) => {
      if (i === 0 || (opts.sameArea !== false && seq[i - 1].zoneId !== j.zoneId) || requiredGap(leg(seq[i - 1], j, zones, cfg), cfg) > maxGap) clusters.push([j]); else clusters[clusters.length - 1].push(j)
    })
    const attempt = (cap: number): { routes: Job[][]; fail: Job[] } => {
      const routes: Job[][] = []
      const fail: Job[] = []
      for (const cl of clusters) {
        const parts = Math.ceil(cl.length / cap), size = Math.ceil(cl.length / parts)
        for (let p = 0; p < parts; p++) {
          const r: Job[] = []
          for (const j of cl.slice(p * size, (p + 1) * size)) {
            const dur = j.end - j.start
            const prev = r[r.length - 1]
            let st = prev ? snapUp(prev.end + requiredGap(leg(prev, j, zones, cfg), cfg) * MIN, grid) : snapUp(dayStart, grid)
            let cand: Job = { ...j, start: st, end: st + dur }
            let ok = canAdd(r, cand, probe, zones, cfg).ok
            if (!ok && prev && opts.rules?.breakMinutes) {   // a required break: leave that gap, then carry on
              st = snapUp(prev.end + opts.rules.breakMinutes * MIN, grid); cand = { ...j, start: st, end: st + dur }; ok = canAdd(r, cand, probe, zones, cfg).ok
            }
            if (ok && cand.end <= dayEnd) r.push(cand); else fail.push(j)
          }
          if (r.length) routes.push(r)
        }
      }
      return { routes, fail }
    }
    let cap = Math.max(1, Math.min(opts.maxDaily ?? 12, 12))
    let result = attempt(cap)
    while (result.fail.length && cap > 1) result = attempt(--cap)
    for (const j of result.fail) leftOver.push({ job: j, reasons: ['does not fit in the open hours'] })
    const routes = result.routes.sort((a, b) => order.indexOf(a[0].zoneId) - order.indexOf(b[0].zoneId) || a[0].start - b[0].start)
    routes.forEach((r, i) => r.forEach((j, idx) => {
      routeOf[j.id] = Math.min(99, i + 1)
      const orig = list.find((x) => x.id === j.id)!
      if (j.start !== orig.start) times[j.id] = { start: j.start, end: j.end }
      if (idx > 0) longest = Math.max(longest, (j.start - r[idx - 1].end) / MIN)
    }))
  }
  return { routeOf, times, leftOver, longestGapMinutes: Math.round(longest) }
}

/**
 * Turn each day's separate routes into month-long instructor schedules: "Schedule 1" is the same person every day they work.
 * `dayRouteOf` is the per-day route number from `stackDays` / `draftRoutes`; `jobs` carry the start times to plan with.
 * Each day's routes are matched to the schedules so far (exact minimum-cost matching): a route goes to the schedule that already
 * covers its area and starts around the same time, and a new schedule is only opened when a day has more routes than schedules.
 * Schedules are numbered busiest first (1 = most lessons), capped at 99.
 */
export function linkSchedules(jobs: Job[], dayRouteOf: Record<string, number>): { scheduleOf: Record<string, number>; schedules: { no: number; days: number; lessons: number; zoneIds: string[]; avgStart: number }[] } {
  type Sch = { zones: Map<string, number>; starts: number[]; lessons: string[]; days: Set<string> }
  const schs: Sch[] = []
  const byDay = new Map<string, Map<number, Job[]>>()
  for (const j of jobs) {
    const r = dayRouteOf[j.id]
    if (!r) continue
    const m = byDay.get(j.date) ?? byDay.set(j.date, new Map()).get(j.date)!
    ;(m.get(r) ?? m.set(r, []).get(r)!).push(j)
  }
  const minuteOfDay = (j: Job) => etDayMinutes(j.start).minutes
  for (const date of [...byDay.keys()].sort()) {
    const routes = [...byDay.get(date)!.values()].sort((a, b) => b.length - a.length || a[0].start - b[0].start)
    const k = routes.length, m = schs.length, n = k + m
    const BIG = 1e6, NEW = 20000
    const cost: number[][] = Array.from({ length: n }, () => new Array(n).fill(0))
    routes.forEach((r, i) => {
      const zc = new Map<string, number>()
      for (const j of r) zc.set(j.zoneId, (zc.get(j.zoneId) ?? 0) + 1)
      const mainZone = [...zc.entries()].sort((a, b) => b[1] - a[1])[0][0]
      const start = Math.min(...r.map(minuteOfDay))
      for (let c = 0; c < n; c++) {
        if (c < m) {
          const s = schs[c]
          if (s.days.has(date)) { cost[i][c] = BIG; continue }
          const total = [...s.zones.values()].reduce((a, b) => a + b, 0) || 1
          const share = (s.zones.get(mainZone) ?? 0) / total             // how much of that schedule already runs in this area
          const avg = s.starts.reduce((a, b) => a + b, 0) / (s.starts.length || 1)
          cost[i][c] = Math.round((1 - share) * 3000 + Math.abs(start - avg) * 2 + c * 3)
        } else cost[i][c] = NEW + (c - m) * 10                          // open a new schedule
      }
    })
    const pick = hungarian(cost)
    routes.forEach((r, i) => {
      let c = pick[i]
      if (c >= m) { schs.push({ zones: new Map(), starts: [], lessons: [], days: new Set() }); c = schs.length - 1 }
      const s = schs[c]
      s.days.add(date); s.starts.push(Math.min(...r.map(minuteOfDay)))
      for (const j of r) { s.zones.set(j.zoneId, (s.zones.get(j.zoneId) ?? 0) + 1); s.lessons.push(j.id) }
    })
  }
  const ranked = schs.map((s, i) => ({ s, i })).sort((a, b) => b.s.lessons.length - a.s.lessons.length || a.i - b.i)
  const scheduleOf: Record<string, number> = {}
  const schedules = ranked.map(({ s }, idx) => {
    const no = Math.min(99, idx + 1)
    for (const id of s.lessons) scheduleOf[id] = no
    return { no, days: s.days.size, lessons: s.lessons.length, zoneIds: [...s.zones.entries()].sort((a, b) => b[1] - a[1]).map((e) => e[0]), avgStart: Math.round(s.starts.reduce((a, b) => a + b, 0) / (s.starts.length || 1)) }
  })
  return { scheduleOf, schedules }
}

/**
 * Minimum workday: an instructor's day (first lesson start to last lesson end) must be at least `minMinutes` long, so nobody is booked
 * for a trip that is not worth it. A route that is too short is first added to the end of another route the same day (when the extra drive is at
 * most `maxMergeDriveMinutes` and everything still fits the open hours, daily maximum and legal limits); if it can't be, its lessons come back in
 * `leftOver` with the reason and are not scheduled. Nothing here changes `jobs`; it returns the updated route numbers and times.
 */
export function enforceMinimumDay(
  jobs: Job[], routeOf: Record<string, number>, times: Record<string, { start: number; end: number }>,
  zones: Map<string, ZoneGeo>, cfg: RoutingConfig,
  opts: { minMinutes: number; windowOf: (date: string) => { open: number; close: number } | null; maxDaily?: number; rules?: WorkRules; maxMergeDriveMinutes?: number; sameArea?: boolean },
): { routeOf: Record<string, number>; times: Record<string, { start: number; end: number }>; leftOver: { job: Job; reasons: string[] }[] } {
  const outRoute = { ...routeOf }, outTimes = { ...times }
  const leftOver: { job: Job; reasons: string[] }[] = []
  if (opts.minMinutes <= 0) return { routeOf: outRoute, times: outTimes, leftOver }
  const grid = cfg.startGridMinutes ?? 5
  const probe: Worker = { id: 'draft', name: 'draft', rateCents: 0, mileCents: 0, maxDaily: opts.maxDaily ?? 12, rules: opts.rules }
  const orig = new Map(jobs.map((j) => [j.id, j]))
  const byDate = new Map<string, Map<number, Job[]>>()
  for (const j of jobs) {
    const r = routeOf[j.id]
    if (!r) continue
    const t = times[j.id]
    const cur = t ? { ...j, ...t } : j
    const m = byDate.get(j.date) ?? byDate.set(j.date, new Map()).get(j.date)!
    ;(m.get(r) ?? m.set(r, []).get(r)!).push(cur)
  }
  const span = (r: Job[]) => (Math.max(...r.map((j) => j.end)) - Math.min(...r.map((j) => j.start))) / MIN
  for (const [date, m] of byDate) {
    const routes = new Map<number, Job[]>([...m.entries()].map(([k, v]) => [k, [...v].sort((a, b) => a.start - b.start)]))
    const win = opts.windowOf(date)
    const dayEnd = win ? minutesToMsOnDate(date, win.close) : Infinity
    for (;;) {
      const short = [...routes.entries()].filter(([, r]) => span(r) < opts.minMinutes - 1e-9).sort((a, b) => span(a[1]) - span(b[1]))[0]
      if (!short) break
      const [sk, sr] = short
      let best: { key: number; moved: Job[]; hop: number } | null = null
      for (const [tk, tr] of routes) {
        if (tk === sk) continue
        if (opts.sameArea !== false && tr.some((x) => x.zoneId !== sr[0].zoneId)) continue
        const merged = [...tr]
        const moved: Job[] = []
        let ok = true, hop = 0
        for (const j of sr) {
          const prev = merged[merged.length - 1]
          const gap = requiredGap(leg(prev, j, zones, cfg), cfg)
          if (moved.length === 0) { hop = gap; if (gap > (opts.maxMergeDriveMinutes ?? 40)) { ok = false; break } }
          const st = snapUp(Math.max(prev.end + gap * MIN, j.start > prev.end ? j.start : 0), grid)
          const cand: Job = { ...j, start: st, end: st + (j.end - j.start) }
          if (cand.end > dayEnd || !canAdd(merged, cand, probe, zones, cfg).ok) { ok = false; break }
          merged.push(cand); moved.push(cand)
        }
        if (ok && (!best || hop < best.hop)) best = { key: tk, moved, hop }
      }
      if (best) { routes.get(best.key)!.push(...best.moved); routes.delete(sk) }
      else { routes.delete(sk); for (const j of sr) leftOver.push({ job: orig.get(j.id)!, reasons: [`that route is only ${Math.round(span(sr))} minutes long, under the ${Math.round(opts.minMinutes / 6) / 10} hour minimum, and no other route that day can take it`] }) }
    }
    const keep = new Set<string>()
    for (const [k, r] of routes) for (const j of r) {
      keep.add(j.id); outRoute[j.id] = k
      const o = orig.get(j.id)!
      if (j.start !== o.start) outTimes[j.id] = { start: j.start, end: j.end }; else delete outTimes[j.id]
    }
    for (const r of m.values()) for (const j of r) if (!keep.has(j.id)) { delete outRoute[j.id]; delete outTimes[j.id] }
  }
  return { routeOf: outRoute, times: outTimes, leftOver }
}

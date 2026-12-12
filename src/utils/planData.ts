// Loads lessons, instructors and zones for route planning and turns them into the shapes routing.ts needs.
import { supabase } from '@/utils/supabase'
import { addDays, dateET, etToIso, titleCase } from '@/utils/format'
import { workRules, DEFAULT_BREAK_RULE, type AgeGroup, type BreakRule } from '@/utils/rules'
import { DEFAULT_ROUTING, evaluateDay, type DayStats, type HoursBlock, type Job, type PlannedLeg, type RoutingConfig, type Worker, type ZoneGeo } from '@/utils/routing'

export interface PlanJob extends Job {
  status: string
  instructorId: string | null
  /** Draft route number (Route 1, 2 ...) saved before an instructor is chosen */
  routeNo: number | null
  swimmer: string
  client: string
  addressText: string
  mapsAddress: string
}

export interface PlanData {
  zones: Map<string, ZoneGeo>
  zoneNames: Record<string, string>
  zoneActive: Record<string, boolean>
  workers: Worker[]
  jobs: PlanJob[]
  /** Buffer added to each drive between lessons (owner setting) */
  bufferMinutes: number
  /** Lessons placed by the planner start on multiples of this many minutes (5 or 10) */
  startGridMinutes: number
  /** Owner's optional break rule (legal minimums by age apply regardless) */
  breakRule: BreakRule
}

/** '09:30:00' -> 570 */
export const hhmmToMin = (t: string) => { const [h, m] = String(t).split(':').map(Number); return h * 60 + (m || 0) }

export const zoneLabel = (d: PlanData, id: string) => d.zoneNames[id] ?? titleCase(id)

/** Pending/confirmed lessons from `from` to `to` (inclusive, Eastern dates) plus everything needed to plan them. */
export async function loadPlanData(from: string, to: string, statuses: string[] = ['pending', 'confirmed']): Promise<PlanData> {
  const [b, i, z, p, av, am, ad, st] = await Promise.all([

    supabase.from('bookings')
      .select('id, status, zone_id, instructor_id, address_id, package_id, credit_id, credit:client_credits(instructor_id), scheduled_start, scheduled_end, window_start, window_end, time_pending, route_no, swimmer:swimmers(nickname), client:profiles!bookings_client_id_fkey(full_name), address:client_addresses(address_line1, city, zip_code, lat, lng)')
      .in('status', statuses)
      .gte('scheduled_start', etToIso(from, '00:00'))
      .lt('scheduled_start', etToIso(addDays(to, 1), '00:00'))
      .order('scheduled_start'),
    supabase.from('instructor_profiles').select('id, hourly_rate_cents, travel_rate_cents, mileage_rate_cents_per_mile, max_daily_lessons, age_group, profiles(full_name)').eq('is_active', true),
    supabase.from('zones').select('id, display_name, lat, lng, is_active, drive_time_minutes_to'),
    supabase.from('packages').select('id, price_cents, lesson_count'),
    supabase.from('instructor_availability').select('instructor_id, weekday, start_time, end_time'),
    supabase.from('instructor_availability_months').select('instructor_id, month').eq('status', 'approved'),
    supabase.from('instructor_availability_dates').select('instructor_id, work_date, start_time, end_time').gte('work_date', from).lte('work_date', to),
    supabase.from('app_settings').select('key, value').in('key', ['buffer_minutes', 'start_grid_minutes', 'break_rule']),
  ])
  const err = b.error ?? i.error ?? z.error ?? p.error ?? av.error ?? am.error ?? ad.error
  if (err) throw err

  const perLesson: Record<string, number> = {}
  for (const x of p.data ?? []) perLesson[(x as any).id] = (x as any).lesson_count > 0 ? Math.round(((x as any).price_cents - ((x as any).price_cents * 0.029 + 30)) / (x as any).lesson_count) : 0

  const zones = new Map<string, ZoneGeo>()
  const zoneNames: Record<string, string> = {}
  const zoneActive: Record<string, boolean> = {}
  for (const x of (z.data ?? []) as any[]) {
    zones.set(x.id, { id: x.id, lat: x.lat, lng: x.lng, drive: x.drive_time_minutes_to ?? {} })
    zoneNames[x.id] = x.display_name
    zoneActive[x.id] = x.is_active
  }
  const hoursBy = new Map<string, HoursBlock[]>()
  for (const x of (av.data ?? []) as any[]) (hoursBy.get(x.instructor_id) ?? hoursBy.set(x.instructor_id, []).get(x.instructor_id)!).push({ day: x.weekday, start: hhmmToMin(x.start_time), end: hhmmToMin(x.end_time) })
  const monthsBy = new Map<string, Set<string>>()
  for (const x of (am.data ?? []) as any[]) (monthsBy.get(x.instructor_id) ?? monthsBy.set(x.instructor_id, new Set()).get(x.instructor_id)!).add(String(x.month).slice(0, 7))
  const datedBy = new Map<string, Map<string, { start: number; end: number }[]>>()
  for (const x of (ad.data ?? []) as any[]) {
    const m = datedBy.get(x.instructor_id) ?? datedBy.set(x.instructor_id, new Map()).get(x.instructor_id)!
    ;(m.get(x.work_date) ?? m.set(x.work_date, []).get(x.work_date)!).push({ start: hhmmToMin(x.start_time), end: hhmmToMin(x.end_time) })
  }
  const brRaw = ((st.data ?? []) as any[]).find((r) => r.key === 'break_rule')?.value
  const breakRule: BreakRule = brRaw && typeof brRaw === 'object' ? { enabled: !!brRaw.enabled, after_minutes: Number(brRaw.after_minutes) || 240, minutes: Number(brRaw.minutes) || 30 } : DEFAULT_BREAK_RULE
  const workers: Worker[] = ((i.data ?? []) as any[]).map((x) => ({
    rules: workRules((x.age_group ?? 'adult') as AgeGroup, breakRule),
    id: x.id, name: x.profiles?.full_name ?? 'Unnamed', hours: hoursBy.get(x.id) ?? [], approvedMonths: monthsBy.get(x.id) ?? new Set<string>(), dated: datedBy.get(x.id) ?? new Map(), rateCents: x.hourly_rate_cents, travelRateCents: x.travel_rate_cents ?? x.hourly_rate_cents,
    mileCents: x.mileage_rate_cents_per_mile ?? 0, maxDaily: x.max_daily_lessons ?? 6,
  }))
  const jobs: PlanJob[] = ((b.data ?? []) as any[]).map((x) => {
    const a = x.address ?? {}
    return {
      id: x.id, start: new Date(x.scheduled_start).getTime(), end: new Date(x.scheduled_end).getTime(), date: dateET(x.scheduled_start),
      zoneId: x.zone_id, addressId: x.address_id, lat: a.lat, lng: a.lng, revenueCents: perLesson[x.package_id] ?? 0,
      windowStart: x.time_pending && x.window_start ? new Date(x.window_start).getTime() : undefined,
      windowEnd: x.time_pending && x.window_end ? new Date(x.window_end).getTime() : undefined,
      creditId: x.credit_id ?? null, stickyWorkerId: x.credit?.instructor_id ?? null,
      status: x.status, instructorId: x.instructor_id, routeNo: x.route_no ?? null, swimmer: x.swimmer?.nickname ?? 'Swimmer', client: x.client?.full_name ?? 'Client',
      addressText: `${a.address_line1 ?? ''}, ${a.city ?? ''}`.replace(/^, /, ''),
      mapsAddress: [a.address_line1, a.city, 'FL', a.zip_code].filter(Boolean).join(', '),
    }
  })
  // A package that has no remembered instructor yet follows whoever already has one of its lessons
  const firstByCredit = new Map<string, string>()
  for (const j of [...jobs].sort((a, b) => a.start - b.start)) if (j.creditId && j.instructorId && !firstByCredit.has(j.creditId)) firstByCredit.set(j.creditId, j.instructorId)
  for (const j of jobs) if (!j.stickyWorkerId && j.creditId) j.stickyWorkerId = firstByCredit.get(j.creditId) ?? null
  const setting = (key: string) => Number(((st.data ?? []) as any[]).find((r) => r.key === key)?.value)
  const bufferRaw = setting('buffer_minutes'), gridRaw = setting('start_grid_minutes')
  const bufferMinutes = Number.isFinite(bufferRaw) ? bufferRaw : DEFAULT_ROUTING.changeoverMinutes
  const startGridMinutes = gridRaw === 10 ? 10 : 5
  return { zones, zoneNames, zoneActive, workers, jobs, bufferMinutes, startGridMinutes, breakRule }
}

export interface PlanSummary {
  lessons: number
  revenueCents: number
  wageCents: number
  mileageCents: number
  marginCents: number
  driveMinutes: number
  idleMinutes: number
  miles: number
  teachMinutes: number
  spanMinutes: number
  utilization: number
  conflicts: number
  unassigned: number
}

/** Summarise a whole plan. `assignOf(job)` says who teaches each lesson (null = nobody yet). */
export function summarizePlan(jobs: PlanJob[], workers: Worker[], zones: Map<string, ZoneGeo>, assignOf: (j: PlanJob) => string | null, cfg: RoutingConfig = DEFAULT_ROUTING): PlanSummary {
  const sum: PlanSummary = { lessons: jobs.length, revenueCents: 0, wageCents: 0, mileageCents: 0, marginCents: 0, driveMinutes: 0, idleMinutes: 0, miles: 0, teachMinutes: 0, spanMinutes: 0, utilization: 0, conflicts: 0, unassigned: 0 }
  const groups = new Map<string, PlanJob[]>()
  for (const j of jobs) {
    const w = assignOf(j)
    if (!w) { sum.unassigned++; continue }
    const k = `${w}|${j.date}`
    ;(groups.get(k) ?? groups.set(k, []).get(k)!).push(j)
  }
  for (const [k, list] of groups) {
    const worker = workers.find((x) => x.id === k.split('|')[0])
    if (!worker) continue
    const { stats } = evaluateDay(list, worker, zones, cfg)
    sum.revenueCents += stats.revenueCents; sum.wageCents += stats.wageCents; sum.mileageCents += stats.mileageCents
    sum.driveMinutes += stats.driveMinutes; sum.idleMinutes += stats.idleMinutes; sum.miles += stats.miles
    sum.teachMinutes += stats.teachMinutes; sum.spanMinutes += stats.spanMinutes; sum.conflicts += stats.problems.length
  }
  sum.marginCents = sum.revenueCents - sum.wageCents - sum.mileageCents
  sum.utilization = sum.spanMinutes > 0 ? sum.teachMinutes / sum.spanMinutes : 0
  return sum
}

export interface DayPlan { workerId: string; workerName: string; date: string; stats: DayStats; legs: PlannedLeg[]; jobs: PlanJob[] }

export function buildDayPlans(jobs: PlanJob[], workers: Worker[], zones: Map<string, ZoneGeo>, assignOf: (j: PlanJob) => string | null, cfg: RoutingConfig = DEFAULT_ROUTING): DayPlan[] {
  const groups = new Map<string, PlanJob[]>()
  for (const j of jobs) {
    const w = assignOf(j)
    if (!w) continue
    const k = `${w}|${j.date}`
    ;(groups.get(k) ?? groups.set(k, []).get(k)!).push(j)
  }
  const out: DayPlan[] = []
  for (const [k, list] of groups) {
    const [wid, date] = k.split('|')
    const worker = workers.find((x) => x.id === wid)
    if (!worker) continue
    const r = evaluateDay(list, worker, zones, cfg)
    out.push({ workerId: wid, workerName: worker.name, date, stats: r.stats, legs: r.legs, jobs: r.ordered as PlanJob[] })
  }
  return out.sort((a, b) => a.date.localeCompare(b.date) || a.workerName.localeCompare(b.workerName))
}

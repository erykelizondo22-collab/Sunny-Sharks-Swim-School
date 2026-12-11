// Loads lessons, instructors and zones for route planning and turns them into the shapes routing.ts needs.
import { supabase } from '@/utils/supabase'
import { addDays, dateET, etToIso, titleCase } from '@/utils/format'
import { DEFAULT_ROUTING, evaluateDay, type DayStats, type Job, type PlannedLeg, type RoutingConfig, type Worker, type ZoneGeo } from '@/utils/routing'

export interface PlanJob extends Job {
  status: string
  instructorId: string | null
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
}

export const zoneLabel = (d: PlanData, id: string) => d.zoneNames[id] ?? titleCase(id)

/** Pending/confirmed lessons from `from` to `to` (inclusive, Eastern dates) plus everything needed to plan them. */
export async function loadPlanData(from: string, to: string, statuses: string[] = ['pending', 'confirmed']): Promise<PlanData> {
  const [b, i, z, p] = await Promise.all([
    supabase.from('bookings')
      .select('id, status, zone_id, instructor_id, address_id, package_id, scheduled_start, scheduled_end, swimmer:swimmers(nickname), client:profiles!bookings_client_id_fkey(full_name), address:client_addresses(address_line1, city, zip_code, lat, lng)')
      .in('status', statuses)
      .gte('scheduled_start', etToIso(from, '00:00'))
      .lt('scheduled_start', etToIso(addDays(to, 1), '00:00'))
      .order('scheduled_start'),
    supabase.from('instructor_profiles').select('id, service_zones, hourly_rate_cents, mileage_rate_cents_per_mile, buffer_minutes, max_daily_lessons, profiles(full_name)').eq('is_active', true),
    supabase.from('zones').select('id, display_name, lat, lng, is_active, drive_time_minutes_to'),
    supabase.from('packages').select('id, price_cents, lesson_count'),
  ])
  const err = b.error ?? i.error ?? z.error ?? p.error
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
  const workers: Worker[] = ((i.data ?? []) as any[]).map((x) => ({
    id: x.id, name: x.profiles?.full_name ?? 'Unnamed', zones: x.service_zones ?? [], rateCents: x.hourly_rate_cents,
    mileCents: x.mileage_rate_cents_per_mile ?? 0, bufferMinutes: x.buffer_minutes ?? 15, maxDaily: x.max_daily_lessons ?? 6,
  }))
  const jobs: PlanJob[] = ((b.data ?? []) as any[]).map((x) => {
    const a = x.address ?? {}
    return {
      id: x.id, start: new Date(x.scheduled_start).getTime(), end: new Date(x.scheduled_end).getTime(), date: dateET(x.scheduled_start),
      zoneId: x.zone_id, addressId: x.address_id, lat: a.lat, lng: a.lng, revenueCents: perLesson[x.package_id] ?? 0,
      status: x.status, instructorId: x.instructor_id, swimmer: x.swimmer?.nickname ?? 'Swimmer', client: x.client?.full_name ?? 'Client',
      addressText: `${a.address_line1 ?? ''}, ${a.city ?? ''}`.replace(/^, /, ''),
      mapsAddress: [a.address_line1, a.city, 'FL', a.zip_code].filter(Boolean).join(', '),
    }
  })
  return { zones, zoneNames, zoneActive, workers, jobs }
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

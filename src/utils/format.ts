// Shared formatting + time-zone helpers. The school operates in Eastern time.
export const TZ = 'America/New_York'

export const money = (cents: number | null | undefined) =>
  ((cents ?? 0) / 100).toLocaleString('en-US', { style: 'currency', currency: 'USD' })

/** Payout summaries come back in cents or dollars depending on the field; this takes cents. */
export const fmtDate = (iso: string | null | undefined) =>
  iso ? new Date(iso).toLocaleDateString('en-US', { timeZone: TZ, month: 'short', day: 'numeric', year: 'numeric' }) : '—'

export const fmtDateTime = (iso: string) =>
  new Date(iso).toLocaleString('en-US', { timeZone: TZ, weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })

export const fmtTime = (iso: string) =>
  new Date(iso).toLocaleTimeString('en-US', { timeZone: TZ, hour: 'numeric', minute: '2-digit' })

/** YYYY-MM-DD of an instant, in Eastern time. */
export const dateET = (iso: string | Date) =>
  new Date(iso).toLocaleDateString('en-CA', { timeZone: TZ })

/** HH:MM (24h) of an instant, in Eastern time. */
export const hhmmET = (iso: string | Date) =>
  new Date(iso).toLocaleTimeString('en-GB', { timeZone: TZ, hour: '2-digit', minute: '2-digit', hour12: false })

export const todayET = () => dateET(new Date())

/** Add whole days to a YYYY-MM-DD string (no time-zone drift). */
export function addDays(date: string, days: number): string {
  const [y, m, d] = date.split('-').map(Number)
  return new Date(Date.UTC(y, m - 1, d + days)).toISOString().slice(0, 10)
}

/** Monday of the week containing the given YYYY-MM-DD. */
export function startOfWeek(date: string): string {
  const [y, m, d] = date.split('-').map(Number)
  const dow = new Date(Date.UTC(y, m - 1, d)).getUTCDay() // 0 = Sun
  return addDays(date, -((dow + 6) % 7))
}

function tzOffsetMs(date: Date): number {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: TZ, hourCycle: 'h23', year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', second: '2-digit',
  }).formatToParts(date)
  const o: Record<string, string> = {}
  parts.forEach((p) => { o[p.type] = p.value })
  return Date.UTC(+o.year, +o.month - 1, +o.day, +o.hour, +o.minute, +o.second) - date.getTime()
}

/** Convert an Eastern wall-clock date + time (YYYY-MM-DD, HH:MM) to a UTC ISO string (DST-safe). */
export function etToIso(date: string, time: string): string {
  const [y, m, d] = date.split('-').map(Number)
  const [hh, mm] = time.split(':').map(Number)
  const wall = Date.UTC(y, m - 1, d, hh, mm)
  let guess = wall
  for (let i = 0; i < 2; i++) guess = wall - tzOffsetMs(new Date(guess))
  return new Date(guess).toISOString()
}

export const titleCase = (s: string) => s.replace(/_/g, ' ').replace(/\b\w/g, (c) => c.toUpperCase())
export const label = (s: string | null | undefined) => (s ?? '').replace(/_/g, ' ')

export function statusBadge(status: string): string {
  switch (status) {
    case 'completed': return 'badge-success'
    case 'confirmed': return 'badge-primary'
    case 'pending':
    case 'weather_hold': return 'badge-warning'
    default: return 'badge-danger'
  }
}

export const SKILL_LEVELS = ['water_acclimation', 'beginner', 'intermediate', 'advanced', 'stroke_refinement'] as const
export const CREDENTIAL_TYPES = ['cpr', 'first_aid', 'aed', 'wsi', 'lifeguard'] as const

/** Days until a YYYY-MM-DD date (negative = past). */
export function daysUntil(date: string): number {
  return Math.round((new Date(`${date}T12:00:00Z`).getTime() - new Date(`${todayET()}T12:00:00Z`).getTime()) / 86400000)
}

/** Whole dollars when there are no cents ($75), otherwise the usual two decimals. */
export const dollars = (cents: number): string =>
  cents % 100 === 0 ? `$${(cents / 100).toLocaleString('en-US')}` : money(cents)

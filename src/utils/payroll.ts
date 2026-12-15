// Shared payroll types and helpers. The tax math itself lives in ONE place: the database function
// payroll_estimate(), so the owner's payment record and the instructor's preview always agree.

export interface PayEstimateLine { key: string; label: string; cents: number }

export interface PayEstimate {
  workerType: 'contractor' | 'employee'
  grossCents: number
  taxableCents: number
  nontaxableCents: number
  withheldCents: number
  setAsideCents: number
  employerCostCents: number
  netPaidCents: number
  takeHomeCents: number
  lines: PayEstimateLine[]
}

export const PAY_METHODS = ['zelle', 'cash', 'check', 'ach', 'other'] as const
export type PayMethod = (typeof PAY_METHODS)[number]
export const methodLabel = (m: string) => ({ zelle: 'Zelle', cash: 'Cash', check: 'Check', ach: 'Bank transfer (ACH)', other: 'Other' }[m] ?? m)

/** Spreadsheet-safe CSV: every cell quoted, formulas neutralised. */
export function toCsv(rows: (string | number)[][]): string {
  return rows.map((r) => r.map((c) => {
    const t = String(c)
    return `"${(/^[=+\-@\t\r]/.test(t) ? `'${t}` : t).replace(/"/g, '""')}"`
  }).join(',')).join('\n')
}

export function downloadCsv(filename: string, rows: (string | number)[][]) {
  const a = document.createElement('a')
  a.href = URL.createObjectURL(new Blob([toCsv(rows)], { type: 'text/csv' }))
  a.download = filename
  a.click()
  URL.revokeObjectURL(a.href)
}

import { addDays } from '@/utils/format'

/** How often you pay. `anchor_date` is the first day of any one real pay period (e.g. a Monday). */
export interface PaySchedule { frequency: 'weekly' | 'biweekly' | 'semimonthly' | 'monthly'; anchor_date: string; payday_lag_days?: number }

/** Last day of the most recent pay period that finished BEFORE `today` (so it is safe to pay in full). */
export function lastPeriodEnd(s: PaySchedule, today: string): string {
  const [y, m, d] = today.split('-').map(Number)
  const endOfPrevMonth = new Date(Date.UTC(y, m - 1, 0)).toISOString().slice(0, 10)
  if (s.frequency === 'monthly') return endOfPrevMonth
  if (s.frequency === 'semimonthly') return d >= 16 ? `${y}-${String(m).padStart(2, '0')}-15` : endOfPrevMonth
  const span = s.frequency === 'biweekly' ? 14 : 7
  const [ay, am, ad] = s.anchor_date.split('-').map(Number)
  const daysSince = Math.floor((Date.UTC(y, m - 1, d) - Date.UTC(ay, am - 1, ad)) / 86400000)
  const periodsStarted = Math.floor(daysSince / span)          // index of the period containing today (may be negative before the anchor)
  return addDays(s.anchor_date, periodsStarted * span - 1)
}

/** Next payday on or after `today` for weekly/biweekly schedules: pay date = period end + payday_lag_days. */
export function nextPayday(s: PaySchedule, today: string): { payDate: string; periodEnd: string } | null {
  if (s.frequency !== 'weekly' && s.frequency !== 'biweekly') return null
  const span = s.frequency === 'biweekly' ? 14 : 7
  const lag = s.payday_lag_days ?? 0
  let end = lastPeriodEnd(s, today)
  let pay = addDays(end, lag)
  while (pay < today) { end = addDays(end, span); pay = addDays(end, lag) }
  return { payDate: pay, periodEnd: end }
}

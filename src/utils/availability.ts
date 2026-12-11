// Helpers for the monthly availability requests (instructors send next month's dates and hours a month ahead).
import { addDays, todayET } from '@/utils/format'

/** Instructors are asked to send a month's availability at least this many days before the month starts. */
export const DUE_DAYS_BEFORE = 30

/** First-of-month dates (YYYY-MM-01) for the next `count` months after the current one. */
export function nextMonths(count = 3): string[] {
  const [y, m] = todayET().split('-').map(Number)
  return Array.from({ length: count }, (_, i) => {
    const d = new Date(Date.UTC(y, m - 1 + i + 1, 1))
    return d.toISOString().slice(0, 10)
  })
}

export const monthLabel = (first: string) =>
  new Date(`${first}T12:00:00Z`).toLocaleDateString('en-US', { month: 'long', year: 'numeric', timeZone: 'UTC' })

export const dueDate = (first: string) => addDays(first, -DUE_DAYS_BEFORE)

export function datesInMonth(first: string): string[] {
  const out: string[] = []
  for (let d = first; d.slice(0, 7) === first.slice(0, 7); d = addDays(d, 1)) out.push(d)
  return out
}

export const dowOfDate = (date: string) => new Date(`${date}T12:00:00Z`).getUTCDay()
export const DOW_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
export const hhmm = (t: string) => String(t).slice(0, 5)
export const toMin = (t: string) => { const [h, m] = t.split(':').map(Number); return h * 60 + (m || 0) }
export const dayText = (date: string) => new Date(`${date}T12:00:00Z`).toLocaleDateString('en-US', { month: 'short', day: 'numeric', timeZone: 'UTC' })
export const t12 = (t: string) => { const [h, m] = t.split(':').map(Number); return `${((h + 11) % 12) + 1}${m ? ':' + String(m).padStart(2, '0') : ''} ${h < 12 ? 'AM' : 'PM'}` }

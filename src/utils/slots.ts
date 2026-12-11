// Pools: auto-generated lesson times for an area, built from the seasonal operating hours.
// Pure functions (no Vue / Supabase).
import { addDays } from '@/utils/format'

export interface HoursRow { start_date: string; end_date: string; weekday: number; open_time: string; close_time: string; label?: string }
export interface Slot { date: string; startMin: number; endMin: number }

const hm = (t: string) => { const [h, m] = String(t).split(':').map(Number); return h * 60 + (m || 0) }
const dow = (date: string) => new Date(`${date}T12:00:00Z`).getUTCDay()
export const roundUp = (n: number, grid: number) => Math.ceil(n / grid) * grid

/**
 * Minutes from the start of one lesson to the start of the next one in the same pool:
 * the lesson, then a drive between two homes in the area plus the buffer, rounded up to the start-time grid.
 */
export function cycleMinutes(lessonMinutes: number, driveMinutes: number, bufferMinutes: number, grid: number): number {
  return lessonMinutes + roundUp(driveMinutes + bufferMinutes, grid)
}

/** The open windows (minutes after midnight) that apply on a date: every season row whose dates and weekday match. */
export function windowsOn(rows: HoursRow[], date: string): { open: number; close: number }[] {
  const d = dow(date)
  const out = rows.filter((r) => r.weekday === d && r.start_date <= date && date <= r.end_date).map((r) => ({ open: hm(r.open_time), close: hm(r.close_time) }))
  // Overlapping rows from two seasons collapse into one window
  out.sort((a, b) => a.open - b.open)
  const merged: { open: number; close: number }[] = []
  for (const w of out) {
    const last = merged[merged.length - 1]
    if (last && w.open <= last.close) last.close = Math.max(last.close, w.close)
    else merged.push({ ...w })
  }
  return merged
}

/**
 * Lesson start times for one date, packed back to back (a lesson must finish by closing time).
 * With a break rule, a gap of the break length is left once the run of work would pass the limit, so every instructor's day has it built in.
 */
export function slotsOn(rows: HoursRow[], date: string, lessonMinutes: number, cycle: number, brk?: { after: number; minutes: number }): Slot[] {
  const out: Slot[] = []
  for (const w of windowsOn(rows, date)) {
    let s = w.open, runStart = w.open, lastEnd = w.open
    while (s + lessonMinutes <= w.close) {
      if (brk && s + lessonMinutes - runStart > brk.after) { s = Math.max(s, lastEnd + brk.minutes); runStart = s; continue }
      out.push({ date, startMin: s, endMin: s + lessonMinutes })
      lastEnd = s + lessonMinutes
      s += cycle
    }
  }
  return out
}

export interface PoolDay {
  date: string
  slots: { slot: Slot; count: number }[]
  /** Lessons requested that day */
  lessons: number
  /** Instructors needed at the busiest time (each can teach one lesson per time) */
  lanes: number
  /** Instructor-slots that would sit empty if `lanes` instructors came (this is paid downtime) */
  emptySlots: number
  /** Share of the instructors' time that is teaching, 0..1 */
  fill: number
}

/** Demand for one pool on one date. `counts` maps startMin -> lessons requested at that time. */
export function poolDay(rows: HoursRow[], date: string, lessonMinutes: number, cycle: number, counts: Map<number, number>, brk?: { after: number; minutes: number }): PoolDay {
  const slots = slotsOn(rows, date, lessonMinutes, cycle, brk).map((slot) => ({ slot, count: counts.get(slot.startMin) ?? 0 }))
  const lessons = slots.reduce((a, s) => a + s.count, 0)
  const lanes = slots.reduce((a, s) => Math.max(a, s.count), 0)
  const total = lanes * slots.length
  return { date, slots, lessons, lanes, emptySlots: Math.max(0, total - lessons), fill: total > 0 ? lessons / total : 0 }
}

/** Dates from `from` to `to` inclusive. */
export function dateRange(from: string, to: string): string[] {
  const out: string[] = []
  for (let d = from; d <= to; d = addDays(d, 1)) out.push(d)
  return out
}

// Legal limits and break rules the planner applies to an instructor.
// Based on Florida's child labor law (Fla. Stat. 450.081) and federal break rules. This is a planning aid, not legal advice:
// confirm with your state labor office or a payroll adviser.

export type AgeGroup = 'adult' | '16_17' | 'under_16'
export const AGE_LABEL: Record<AgeGroup, string> = { adult: '18 or older', '16_17': '16 or 17', under_16: 'Under 16' }

export interface WorkRules {
  /** Most teaching minutes in one day */
  maxDailyTeachMinutes?: number
  /** Lessons must end by this time (minutes after midnight, Eastern) */
  latestEndMin?: number
  /** After this many minutes of work with no break, a break is required */
  breakAfterMinutes?: number
  /** How long a break must be (a gap at least this long between lessons) */
  breakMinutes?: number
}

export interface BreakRule { enabled: boolean; after_minutes: number; minutes: number }
export const DEFAULT_BREAK_RULE: BreakRule = { enabled: false, after_minutes: 240, minutes: 30 }

/**
 * - 18 and over: no state-required break; your own break rule (if switched on) applies.
 * - 16 and 17: at most 8 hours in a day when school is next day. (The 30-minute break after 4 hours applies only on days of 8+ hours.)
 * - Under 16: at most 3 hours on a school day (applied every day to stay safe), not after 7 PM, and a 30-minute break after 4 hours.
 */
export function workRules(age: AgeGroup, own: BreakRule = DEFAULT_BREAK_RULE): WorkRules {
  const r: WorkRules = {}
  if (age === '16_17') r.maxDailyTeachMinutes = 8 * 60
  if (age === 'under_16') { r.maxDailyTeachMinutes = 3 * 60; r.latestEndMin = 19 * 60; r.breakAfterMinutes = 240; r.breakMinutes = 30 }
  if (own.enabled) {
    r.breakAfterMinutes = r.breakAfterMinutes === undefined ? own.after_minutes : Math.min(r.breakAfterMinutes, own.after_minutes)
    r.breakMinutes = Math.max(r.breakMinutes ?? 0, own.minutes)
  }
  return r
}

/** A break shorter than 30 minutes is paid time under federal rules; 30+ minutes with no duty can be unpaid. */
export const breakIsPaid = (minutes: number) => minutes < 30

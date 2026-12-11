// Fetches real driving times between lesson addresses from Google Maps (through the owner-route-matrix function).
// Only same-day pairs matter, so one request is made per day with up to 25 distinct addresses.
import { ownerRouteMatrix } from '@/utils/supabase'
import type { Leg } from '@/utils/routing'
import type { PlanJob } from '@/utils/planData'

const MAX_POINTS = 25
const cache = new Map<string, Leg>() // `${fromText}>${toText}` -> leg (driving time between two street addresses doesn't change day to day)

export interface LegResult { legs: Map<string, Leg>; used: number; skippedDays: number; error: string }

export async function loadGoogleLegs(jobs: PlanJob[]): Promise<LegResult> {
  const out: LegResult = { legs: new Map(), used: 0, skippedDays: 0, error: '' }
  const days = new Map<string, Map<string, { id: string; text: string }>>()
  for (const j of jobs) {
    if (!j.addressId || !j.mapsAddress) continue
    const m = days.get(j.date) ?? days.set(j.date, new Map()).get(j.date)!
    m.set(j.addressId, { id: j.addressId, text: j.mapsAddress })
  }
  for (const m of days.values()) {
    const pts = [...m.values()]
    if (pts.length < 2) continue
    if (pts.length > MAX_POINTS) { out.skippedDays++; continue }
    const need = pts.some((a) => pts.some((b) => a.id !== b.id && !cache.has(`${a.text}>${b.text}`)))
    if (need) {
      try {
        const r = await ownerRouteMatrix(pts.map((p) => ({ id: p.id, address: p.text })))
        const byId = new Map(pts.map((p) => [p.id, p.text]))
        for (const l of r.legs) cache.set(`${byId.get(l.from)}>${byId.get(l.to)}`, { minutes: l.minutes, miles: l.miles })
      } catch (e) {
        out.error = e instanceof Error ? e.message : 'Google Maps lookup failed'
        return out
      }
    }
    for (const a of pts) for (const b of pts) {
      if (a.id === b.id) continue
      const l = cache.get(`${a.text}>${b.text}`)
      if (l) { out.legs.set(`${a.id}>${b.id}`, l); out.used++ }
    }
  }
  return out
}

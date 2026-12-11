<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Hiring &amp; capacity</h1>
        <p class="text-gray-600 max-w-2xl">Compares the lessons you have booked with the hours your instructors are scheduled. It shows when you’re short, which instructors have room for more, and where lessons are piling up. Set hours on the Instructors page.</p>
      </div>
      <div class="flex flex-wrap items-end gap-3">
        <div><label class="label" for="c-from">From</label><input id="c-from" v-model="from" type="date" class="input" @change="load()" /></div>
        <div><label class="label" for="c-to">To</label><input id="c-to" v-model="to" type="date" class="input" @change="load()" /></div>
      </div>
    </div>

    <BufferSetting @saved="load()" />

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else-if="data">
      <!-- The answer -->
      <section class="card p-6 mb-6 border-l-4" :class="headline.hire > 0 ? 'border-l-red-500' : headline.gaps ? 'border-l-yellow-500' : 'border-l-green-500'" aria-live="polite">
        <template v-if="!data.jobs.length">
          <p class="text-lg font-semibold">No lessons booked between {{ dayText(from) }} and {{ dayText(to) }}.</p>
          <p class="text-gray-600 mt-1">Change the dates above to look at a busier stretch.</p>
        </template>
        <template v-else>
          <p class="text-sm text-gray-500">For the {{ data.jobs.length }} lesson{{ data.jobs.length === 1 ? '' : 's' }} booked {{ dayText(from) }} to {{ dayText(to) }}</p>
          <p class="text-4xl font-bold mt-1">You need {{ headline.needed }} instructor{{ headline.needed === 1 ? '' : 's' }}</p>
          <p class="mt-2 text-lg">
            <template v-if="headline.hire > 0">You have <strong>{{ headline.team }}</strong>, so <strong class="text-red-600">hire {{ headline.hire }} more</strong>.</template>
            <template v-else-if="headline.gaps">You have <strong>{{ headline.team }}</strong>, which is enough people, but their hours don’t line up with your lessons for {{ headline.gaps }} hour{{ headline.gaps === 1 ? '' : 's' }} in this range. Add hours (below) instead of hiring.</template>
            <template v-else>You have <strong>{{ headline.team }}</strong> with hours set, and that covers every lesson. <strong class="text-green-700">No hiring needed.</strong></template>
          </p>
          <p class="text-sm text-gray-500 mt-2">
            The busiest day is {{ headline.when }}, with {{ headline.peakLessons }} lesson{{ headline.peakLessons === 1 ? '' : 's' }} that day.
            <template v-if="headline.noHours"> {{ headline.noHours }} instructor{{ headline.noHours === 1 ? ' has' : 's have' }} no hours set and {{ headline.noHours === 1 ? 'isn’t' : 'aren’t' }} counted.</template>
          </p>
        </template>
      </section>

      <!-- Summary -->
      <div class="grid sm:grid-cols-2 lg:grid-cols-4 gap-4 mb-6">
        <div class="card p-5"><p class="text-sm text-gray-500">Lessons in range</p><p class="text-3xl font-bold mt-1">{{ data.jobs.length }}</p>
          <p class="text-sm text-gray-500 mt-1">{{ data.jobs.length - unassignedCount }} assigned · {{ unassignedCount }} waiting</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Nobody scheduled then</p><p class="text-3xl font-bold mt-1" :class="breakdown.nobody ? 'text-red-600' : 'text-green-700'">{{ breakdown.nobody }}</p>
          <p class="text-sm text-gray-500 mt-1">unassigned lessons outside everyone’s hours</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Everyone scheduled is full</p><p class="text-3xl font-bold mt-1" :class="breakdown.full ? 'text-yellow-700' : 'text-green-700'">{{ breakdown.full }}</p>
          <p class="text-sm text-gray-500 mt-1">unassigned lessons no scheduled instructor can fit</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Capacity in use</p><p class="text-3xl font-bold mt-1">{{ Math.round(overallUtil * 100) }}%</p>
          <p class="text-sm text-gray-500 mt-1">{{ breakdown.ready }} waiting lesson{{ breakdown.ready === 1 ? '' : 's' }} could be assigned today</p></div>
      </div>

      <!-- Recommendation -->
      <section class="card p-6 mb-6" :class="shortBlocks.length || breakdown.nobody ? 'border-l-4 border-l-red-400' : 'border-l-4 border-l-green-500'">
        <h2 class="font-semibold text-lg mb-2">{{ shortBlocks.length || breakdown.nobody ? 'Where you need more instructor time' : 'Your scheduled hours cover your bookings' }}</h2>
        <template v-if="shortBlocks.length || breakdown.nobody">
          <ul class="space-y-1 text-sm">
            <li v-for="b in shortBlocks.slice(0, 5)" :key="b.key">
              <strong>{{ b.dayName }} {{ b.range }}</strong>: up to {{ b.peakLessons }} lesson{{ b.peakLessons === 1 ? '' : 's' }} at once but only {{ b.scheduled }} instructor{{ b.scheduled === 1 ? '' : 's' }} scheduled, so add {{ b.short }} more.
            </li>
          </ul>
          <p v-if="hotZones.length" class="text-sm mt-3">
            <strong>Where the unmet lessons are:</strong>
            <span v-for="(z, n) in hotZones" :key="z.id"><template v-if="n">, </template> {{ zoneLabel(data, z.id) }} ({{ z.count }})</span>.
            Everyone can drive anywhere, so hire (or add hours) for the times above, and prefer someone who lives near {{ zoneLabel(data, hotZones[0].id) }} to keep drives short.
          </p>
          <p class="text-xs text-gray-500 mt-3">“Short” means that at that weekday and hour, the lessons booked in your date range need more instructors than you have scheduled. Easiest fixes first: extend an existing instructor’s hours (Instructors page), then hire.</p>
        </template>
        <p v-else class="text-sm text-gray-600">No weekday and hour in this date range needs more instructors than you have scheduled. If you expect to get busier, widen the date range to see where you’d run out first.</p>
      </section>

      <!-- Settings -->
      <div class="flex flex-wrap items-end gap-4 mb-3">
        <div>
          <label class="label" for="c-mode">Plan for</label>
          <select id="c-mode" v-model="mode" class="input"><option value="peak">The busiest day of each weekday</option><option value="avg">A typical day (average)</option></select>
        </div>
        <p class="text-xs text-gray-500 max-w-xl pb-2">Every lesson is 30 minutes. To count instructors, lessons are packed onto as few people as possible, leaving the drive time plus your buffer between homes. Lessons at the same address (like siblings) run back to back.</p>
      </div>

      <!-- Heat map -->
      <section class="card p-4 mb-6 overflow-x-auto">
        <h2 class="font-semibold mb-1">Scheduled instructors vs. lessons needed</h2>
        <p class="text-xs text-gray-500 mb-3">Each box: big number = instructors scheduled, small = instructors the lessons need. <span class="inline-block px-1.5 rounded bg-red-100 text-red-800">Red</span> = short · <span class="inline-block px-1.5 rounded bg-green-100 text-green-800">Green</span> = covered · <span class="inline-block px-1.5 rounded bg-yellow-50 text-yellow-800">Yellow</span> = scheduled but no lessons (room to sell more) · blank = nobody.</p>
        <table class="text-center text-sm border-separate border-spacing-1 min-w-[640px]">
          <thead>
            <tr><th class="w-16"></th><th v-for="d in DAY_ORDER" :key="d" class="font-medium text-gray-600 w-20">{{ DAY_SHORT[d] }}</th></tr>
          </thead>
          <tbody>
            <tr v-for="h in hourList" :key="h">
              <th class="text-right pr-2 text-xs font-normal text-gray-500 whitespace-nowrap">{{ hourLabel(h) }}</th>
              <td v-for="d in DAY_ORDER" :key="d" class="rounded h-11 align-middle" :class="cellClass(cell(d, h))" :title="cellTitle(d, h)">
                <template v-if="cell(d, h).scheduled || cell(d, h).needed">
                  <span class="font-semibold">{{ cell(d, h).scheduled }}</span>
                  <span class="block text-[10px] leading-none opacity-75">need {{ cell(d, h).needed }}</span>
                </template>
              </td>
            </tr>
          </tbody>
        </table>
      </section>

      <!-- Instructors -->
      <section class="card p-4 mb-6 overflow-x-auto">
        <h2 class="font-semibold mb-1">Each instructor’s hours</h2>
        <p class="text-xs text-gray-500 mb-3">How much of their scheduled time is booked in this date range. Instructors with room are your cheapest way to take more lessons.</p>
        <p v-if="!instructorRows.length" class="text-sm text-gray-600">No active instructors.</p>
        <table v-else class="w-full text-sm">
          <thead><tr class="text-left text-gray-500"><th class="py-2 pr-3">Instructor</th><th class="pr-3">Scheduled</th><th class="pr-3">Lessons</th><th class="pr-3 w-48">Used</th><th>Room for more</th></tr></thead>
          <tbody>
            <tr v-for="r in instructorRows" :key="r.id" class="border-t border-gray-100">
              <td class="py-2 pr-3 font-medium">{{ r.name }}</td>
              <td class="pr-3">{{ r.scheduledHours }} h<span class="text-gray-400"> · {{ r.weeklyHours }} h/wk</span></td>
              <td class="pr-3">{{ r.lessons }}<span v-if="r.outside" class="block text-xs text-yellow-700">{{ r.outside }} outside their hours</span></td>
              <td class="pr-3">
                <div class="h-2 bg-gray-100 rounded overflow-hidden"><div class="h-2" :class="r.util > 0.9 ? 'bg-red-500' : r.util > 0.6 ? 'bg-yellow-500' : 'bg-green-500'" :style="{ width: Math.min(100, Math.round(r.util * 100)) + '%' }" /></div>
                <span class="text-xs text-gray-500">{{ Math.round(r.util * 100) }}%</span>
              </td>
              <td>
                <span v-if="!r.scheduledHours" class="text-yellow-700">No hours set. Add them on the Instructors page.</span>
                <span v-else-if="r.room > 0">about {{ r.room }} more 30-minute lesson{{ r.room === 1 ? '' : 's' }}</span>
                <span v-else class="text-gray-500">Full</span>
              </td>
            </tr>
          </tbody>
        </table>
      </section>

      <!-- Zones -->
      <section class="card p-4 mb-6 overflow-x-auto">
        <h2 class="font-semibold mb-1">Demand by zone</h2>
        <p class="text-xs text-gray-500 mb-3">Everyone can teach everywhere. This shows where your lessons are, so you know where a new instructor should live.</p>
        <table class="w-full text-sm">
          <thead><tr class="text-left text-gray-500"><th class="py-2 pr-3">Zone</th><th class="pr-3">Lessons</th><th class="pr-3 w-48">Share</th><th class="pr-3">Waiting for an instructor</th><th>Nobody scheduled then</th></tr></thead>
          <tbody>
            <tr v-for="z in zoneRows" :key="z.id" class="border-t border-gray-100">
              <td class="py-2 pr-3 font-medium">{{ zoneLabel(data, z.id) }}</td>
              <td class="pr-3">{{ z.lessons }}</td>
              <td class="pr-3"><div class="h-2 bg-gray-100 rounded overflow-hidden"><div class="h-2 bg-primary" :style="{ width: Math.round((z.lessons / maxZone) * 100) + '%' }" /></div></td>
              <td class="pr-3">{{ z.waiting }}</td>
              <td :class="z.nobody ? 'text-red-600 font-medium' : ''">{{ z.nobody }}</td>
            </tr>
            <tr v-if="!zoneRows.length"><td colspan="5" class="py-3 text-gray-500">No lessons in this date range.</td></tr>
          </tbody>
        </table>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import BufferSetting from '@/components/BufferSetting.vue'
import { computed, onMounted, ref } from 'vue'
import { loadPlanData, zoneLabel, type PlanData } from '@/utils/planData'
import { workRules } from '@/utils/rules'
import { DEFAULT_ROUTING, bestPlacement, blocksOn, etDayMinutes, minInstructorsForDay, withinHours, type Job } from '@/utils/routing'
import { addDays, todayET } from '@/utils/format'
import { dayText } from '@/utils/availability'

const DAY_ORDER = [1, 2, 3, 4, 5, 6, 0]
const DAY_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const DAY_FULL = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']

const from = ref(todayET())
const to = ref(addDays(todayET(), 27))
const data = ref<PlanData | null>(null)
const loading = ref(true)
const error = ref('')
const mode = ref<'peak' | 'avg'>('peak')
const MAXDAILY_DEFAULT = 6
/** One 30-minute lesson plus about 15 minutes of driving and buffer, used to estimate how much more an instructor could take. */
const CYCLE_MINUTES = 45

/** Per date: the fewest instructors the lessons need, and how many of them are busy in each hour. */
const lanesByDate = computed(() => {
  const d = data.value
  const out = new Map<string, { count: number; byHour: Map<number, { lanes: number; lessons: number }> }>()
  if (!d) return out
  const maxDaily = d.workers.length ? Math.max(...d.workers.map((w) => w.maxDaily)) : MAXDAILY_DEFAULT
  const byDate = new Map<string, Job[]>()
  for (const j of d.jobs) (byDate.get(j.date) ?? byDate.set(j.date, []).get(j.date)!).push(j)
  for (const [date, jobs] of byDate) {
    const lanes = minInstructorsForDay(jobs, d.zones, { ...DEFAULT_ROUTING, changeoverMinutes: d.bufferMinutes, startGridMinutes: d.startGridMinutes }, maxDaily, workRules('adult', d.breakRule))
    const byHour = new Map<number, { lanes: number; lessons: number }>()
    lanes.forEach((lane) => {
      const hours = new Set<number>()
      for (const j of lane) {
        const a = etDayMinutes(j.start), b = etDayMinutes(j.end)
        for (let h = Math.floor(a.minutes / 60); h <= Math.floor((b.minutes - 1) / 60); h++) {
          hours.add(h)
          const cur = byHour.get(h) ?? { lanes: 0, lessons: 0 }
          cur.lessons++
          byHour.set(h, cur)
        }
      }
      for (const h of hours) byHour.get(h)!.lanes++
    })
    out.set(date, { count: lanes.length, byHour })
  }
  return out
})

async function load() {
  loading.value = true; error.value = ''
  try {
    if (to.value < from.value) throw new Error('The end date is before the start date.')
    if (new Date(to.value).getTime() - new Date(from.value).getTime() > 120 * 86400000) throw new Error('Pick a range of 120 days or less.')
    data.value = await loadPlanData(from.value, to.value)
  } catch (e: any) {
    error.value = e?.message ?? 'Could not load'
    data.value = null
  } finally { loading.value = false }
}

const dates = computed(() => {
  const out: string[] = []
  for (let d = from.value; d <= to.value && out.length < 200; d = addDays(d, 1)) out.push(d)
  return out
})
const dowOf = (date: string) => new Date(`${date}T12:00:00Z`).getUTCDay()
/** Lessons in the range that nobody is assigned to (or whose instructor is no longer active). */
const isWaiting = (j: { instructorId: string | null }) => !j.instructorId || !data.value!.workers.some((w) => w.id === j.instructorId)
const unassignedCount = computed(() => (data.value?.jobs ?? []).filter(isWaiting).length)

// ---- Why is each waiting lesson still waiting? --------------------------------
const waitingInfo = computed(() => {
  const d = data.value
  if (!d) return []
  const fixed = new Map<string, Job[]>()
  for (const j of d.jobs) if (!isWaiting(j)) (fixed.get(`${j.instructorId}|${j.date}`) ?? fixed.set(`${j.instructorId}|${j.date}`, []).get(`${j.instructorId}|${j.date}`)!).push(j)
  return d.jobs.filter(isWaiting).map((j) => {
    const cfg = { ...DEFAULT_ROUTING, changeoverMinutes: d.bufferMinutes, startGridMinutes: d.startGridMinutes }
    const anyoneWorks = d.workers.some((w) => bestPlacement([], j, w, d.zones, cfg) !== null)
    const canFit = d.workers.some((w) => bestPlacement(fixed.get(`${w.id}|${j.date}`) ?? [], j, w, d.zones, cfg) !== null)
    return { job: j, kind: canFit ? 'ready' : anyoneWorks ? 'full' : 'nobody' } as const
  })
})
const breakdown = computed(() => ({
  nobody: waitingInfo.value.filter((w) => w.kind === 'nobody').length,
  full: waitingInfo.value.filter((w) => w.kind === 'full').length,
  ready: waitingInfo.value.filter((w) => w.kind === 'ready').length,
}))

// ---- The one-line answer: how many instructors do the booked lessons need? ------------------
const DOW_NAME = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const headline = computed(() => {
  const d = data.value
  const empty = { needed: 0, team: 0, hire: 0, gaps: 0, when: '', peakLessons: 0, noHours: 0 }
  if (!d) return empty
  let needed = 0, peakDate = '', gaps = 0
  for (const [date, v] of lanesByDate.value) {
    if (v.count > needed) { needed = v.count; peakDate = date }
    for (const [h, x] of v.byHour) {
      const have = d.workers.filter((w) => blocksOn(w, date, dowOf(date)).reduce((sum, b) => sum + Math.max(0, Math.min(b.end, (h + 1) * 60) - Math.max(b.start, h * 60)), 0) >= 30).length
      if (x.lanes > have) gaps++
    }
  }
  const withHours = d.workers.filter((w) => (w.hours?.length ?? 0) > 0 || (w.dated?.size ?? 0) > 0)
  const team = withHours.length
  const peakJobs = d.jobs.filter((j) => j.date === peakDate)
  const peakLessons = peakJobs.length
  return { needed, team, hire: Math.max(0, needed - team), gaps, when: peakDate ? `${DOW_NAME[dowOf(peakDate)]} ${dayText(peakDate)}` : '', peakLessons, noHours: d.workers.length - team }
})

// ---- Heat map -------------------------------------------------------------------
const hourList = computed(() => {
  let lo = 7, hi = 20
  for (const w of data.value?.workers ?? []) {
    const all = [...(w.hours ?? []), ...[...(w.dated?.values() ?? [])].flat()]
    for (const h of all) { lo = Math.min(lo, Math.floor(h.start / 60)); hi = Math.max(hi, Math.ceil(h.end / 60) - 1) }
  }
  for (const j of data.value?.jobs ?? []) { lo = Math.min(lo, Math.floor(etDayMinutes(j.start).minutes / 60)); hi = Math.max(hi, Math.floor((etDayMinutes(j.end).minutes - 1) / 60)) }
  lo = Math.max(0, lo); hi = Math.min(23, hi)
  return Array.from({ length: hi - lo + 1 }, (_, i) => lo + i)
})
const hourLabel = (h: number) => `${((h + 11) % 12) + 1} ${h < 12 ? 'AM' : 'PM'}`

interface Cell { scheduled: number; needed: number; peakLessons: number; names: string[] }
const grid = computed(() => {
  const d = data.value
  const g = new Map<string, Cell>()
  if (!d) return g
  for (const day of DAY_ORDER) {
    const days = dates.value.filter((dt) => dowOf(dt) === day)
    for (const h of hourList.value) {
      const overlapIn = (blocks: { start: number; end: number }[]) => blocks.reduce((sum, x) => sum + Math.max(0, Math.min(x.end, (h + 1) * 60) - Math.max(x.start, h * 60)), 0) >= 30
      if (!days.length) {
        const names = d.workers.filter((w) => overlapIn((w.hours ?? []).filter((x) => x.day === day))).map((w) => w.name)
        g.set(`${day}|${h}`, { scheduled: names.length, needed: 0, peakLessons: 0, names })
        continue
      }
      const per = days.map((dt) => {
        const names = d.workers.filter((w) => overlapIn(blocksOn(w, dt, day))).map((w) => w.name)
        const v = lanesByDate.value.get(dt)?.byHour.get(h)
        return { names, needed: v?.lanes ?? 0, lessons: v?.lessons ?? 0 }
      }).map((x) => ({ ...x, scheduled: x.names.length }))
      if (mode.value === 'peak') {
        const worst = [...per].sort((a, b) => (b.needed - b.scheduled) - (a.needed - a.scheduled) || b.needed - a.needed || b.scheduled - a.scheduled)[0]
        g.set(`${day}|${h}`, { scheduled: worst.scheduled, needed: worst.needed, peakLessons: Math.max(...per.map((x) => x.lessons)), names: worst.names })
      } else {
        const avgNeed = per.reduce((sum, x) => sum + x.needed, 0) / per.length
        const avgSched = per.reduce((sum, x) => sum + x.scheduled, 0) / per.length
        g.set(`${day}|${h}`, { scheduled: Math.round(avgSched), needed: Math.ceil(avgNeed - 1e-9), peakLessons: Math.max(...per.map((x) => x.lessons)), names: per[0].names })
      }
    }
  }
  return g
})
const empty: Cell = { scheduled: 0, needed: 0, peakLessons: 0, names: [] }
const cell = (day: number, h: number) => grid.value.get(`${day}|${h}`) ?? empty
const cellClass = (c: Cell) =>
  c.needed > c.scheduled ? 'bg-red-100 text-red-800'
    : c.needed > 0 ? 'bg-green-100 text-green-800'
      : c.scheduled > 0 ? 'bg-yellow-50 text-yellow-800' : 'bg-gray-50'
const cellTitle = (day: number, h: number) => {
  const c = cell(day, h)
  return `${DAY_FULL[day]} ${hourLabel(h)}: ${c.scheduled} scheduled${c.names.length ? ` (${c.names.join(', ')})` : ''}, ${c.needed} needed, up to ${c.peakLessons} lesson${c.peakLessons === 1 ? '' : 's'} in that hour`
}

/** Merge neighbouring short hours (same weekday and same shortfall) into blocks like "Fri 2–5 PM". */
const shortBlocks = computed(() => {
  const out: { key: string; day: number; dayName: string; range: string; short: number; scheduled: number; peakLessons: number; from: number; to: number }[] = []
  for (const day of DAY_ORDER) {
    let cur: (typeof out)[number] | null = null
    for (const h of hourList.value) {
      const c = cell(day, h)
      const short = Math.max(0, c.needed - c.scheduled)
      if (short > 0) {
        if (cur && cur.to === h && cur.short === short && cur.scheduled === c.scheduled) { cur.to = h + 1; cur.peakLessons = Math.max(cur.peakLessons, c.peakLessons) }
        else { cur = { key: `${day}-${h}`, day, dayName: DAY_FULL[day], range: '', short, scheduled: c.scheduled, peakLessons: c.peakLessons, from: h, to: h + 1 }; out.push(cur) }
      } else cur = null
    }
  }
  for (const b of out) b.range = `${hourLabel(b.from).replace(' AM', '').replace(' PM', '')}–${hourLabel(b.to)}`.replace(/^(\d+)–(\d+ )(AM|PM)$/, (_m, a, bb, ap) => `${a}–${bb}${ap}`)
  return out.sort((a, b) => b.short - a.short || (b.to - b.from) - (a.to - a.from))
})

// ---- Instructors ----------------------------------------------------------------
const lessonMinutes = 30
const instructorRows = computed(() => {
  const d = data.value
  if (!d) return []
  return d.workers.map((w) => {
    const weeklyMin = (w.hours ?? []).reduce((s, h) => s + (h.end - h.start), 0)
    let schedMin = 0
    for (const dt of dates.value) schedMin += blocksOn(w, dt, dowOf(dt)).reduce((sum, h) => sum + (h.end - h.start), 0)
    const mine = d.jobs.filter((j) => j.instructorId === w.id)
    const booked = mine.reduce((s, j) => s + (j.end - j.start) / 60000, 0)
    const capacity = schedMin / CYCLE_MINUTES * lessonMinutes
    return {
      id: w.id, name: w.name, weeklyHours: Math.round((weeklyMin / 60) * 10) / 10, scheduledHours: Math.round((schedMin / 60) * 10) / 10,
      lessons: mine.length, outside: mine.filter((j) => !withinHours(w, j.start, j.end)).length,
      util: capacity > 0 ? booked / capacity : 0, room: Math.max(0, Math.floor((capacity - booked) / lessonMinutes)),
      capacity, booked,
    }
  }).sort((a, b) => a.util - b.util)
})
const overallUtil = computed(() => {
  const cap = instructorRows.value.reduce((s, r) => s + r.capacity, 0)
  const booked = instructorRows.value.reduce((s, r) => s + r.booked, 0)
  return cap > 0 ? booked / cap : 0
})

// ---- Zones ----------------------------------------------------------------------
const zoneRows = computed(() => {
  const m = new Map<string, { id: string; lessons: number; waiting: number; nobody: number }>()
  for (const j of data.value?.jobs ?? []) {
    const r = m.get(j.zoneId) ?? m.set(j.zoneId, { id: j.zoneId, lessons: 0, waiting: 0, nobody: 0 }).get(j.zoneId)!
    r.lessons++
  }
  for (const w of waitingInfo.value) {
    const r = m.get(w.job.zoneId)!
    r.waiting++
    if (w.kind === 'nobody') r.nobody++
  }
  return [...m.values()].sort((a, b) => b.nobody - a.nobody || b.waiting - a.waiting || b.lessons - a.lessons)
})
const maxZone = computed(() => Math.max(1, ...zoneRows.value.map((z) => z.lessons)))

/** Zones holding the lessons that fall in short hours or that nobody is scheduled for. */
const hotZones = computed(() => {
  const d = data.value
  if (!d) return []
  const counts = new Map<string, number>()
  const isShort = (j: Job) => {
    const a = etDayMinutes(j.start)
    for (let h = Math.floor(a.minutes / 60); h <= Math.floor((etDayMinutes(j.end).minutes - 1) / 60); h++) {
      const c = cell(a.day, h)
      if (c.needed > c.scheduled) return true
    }
    return false
  }
  const nobody = new Set(waitingInfo.value.filter((w) => w.kind === 'nobody').map((w) => w.job.id))
  for (const j of d.jobs) if (nobody.has(j.id) || isShort(j)) counts.set(j.zoneId, (counts.get(j.zoneId) ?? 0) + 1)
  return [...counts.entries()].sort((a, b) => b[1] - a[1]).slice(0, 3).map(([id, count]) => ({ id, count }))
})

onMounted(load)
</script>

<template>
  <div>
    <div class="mb-6">
      <h1 class="text-3xl font-bold">Pools &amp; hiring</h1>
      <p class="text-gray-600 max-w-2xl">Each zone is a pool. Families pick times from the hours below; this page shows how full each pool is, so you know when to hire and how to keep every instructor busy. Confirm each month about {{ rules.lead }} days ahead.</p>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>

    <!-- Month -->
    <div class="flex flex-wrap gap-2 mb-4" role="tablist" aria-label="Month">
      <button v-for="m in months" :key="m" type="button" role="tab" :aria-selected="month === m" class="px-4 py-2 rounded-lg border text-sm"
        :class="month === m ? 'bg-primary text-white border-primary' : 'border-gray-300 hover:border-primary'" @click="pick(m)">{{ monthLabel(m) }}</button>
    </div>

    <p v-if="loading" class="text-gray-500">Loading…</p>
    <template v-else-if="data">
      <!-- The answer -->
      <section class="card p-6 mb-6 border-l-4" :class="totals.hire > 0 ? 'border-l-red-500' : 'border-l-green-500'" aria-live="polite">
        <p class="text-sm text-gray-500">{{ monthLabel(month) }} · confirm by {{ dayFull(confirmBy) }}<span v-if="daysLeft !== null"> ({{ daysLeft >= 0 ? `${daysLeft} days left` : `${-daysLeft} days ago` }})</span></p>
        <template v-if="!totals.lessons">
          <p class="text-2xl font-bold mt-1">No lessons requested for {{ monthLabel(month) }} yet</p>
          <p class="text-gray-600 mt-1">Families can book up to {{ rules.horizon }} days ahead. Check back as requests come in.</p>
        </template>
        <template v-else>
          <p class="text-4xl font-bold mt-1">{{ totals.instructors }} instructor{{ totals.instructors === 1 ? '' : 's' }} needed</p>
          <p class="mt-2 text-lg">
            <template v-if="totals.hire > 0">You have <strong>{{ data.workers.length }}</strong>, so <strong class="text-red-600">hire {{ totals.hire }} more</strong> (or fill gaps first: see below).</template>
            <template v-else>You have <strong>{{ data.workers.length }}</strong>. That covers it.</template>
          </p>
          <p class="text-sm text-gray-600 mt-2">{{ totals.lessons }} lessons requested, {{ totals.confirmed }} already confirmed with an instructor. About <strong>{{ hrs(totals.emptyMinutes) }}</strong> of instructor time would sit empty at today’s bookings{{ totals.emptyCost ? ` (≈ ${money(totals.emptyCost)} at their pay)` : '' }}. Fill the gaps below and that drops.</p>
          <router-link :to="{ path: '/owner/routes', query: { from: month, to: monthEnd } }" class="btn-primary inline-block px-5 py-3 mt-4">Build {{ monthLabel(month) }} schedule</router-link>
        </template>
      </section>

      <!-- Pools -->
      <h2 class="text-xl font-semibold mb-3">Pools</h2>
      <p v-if="!pools.length" class="text-gray-600 mb-6">No zones yet.</p>
      <ul class="space-y-4 mb-10">
        <li v-for="p in pools" :key="p.id" class="card p-5">
          <div class="flex flex-wrap items-start justify-between gap-3">
            <div>
              <h3 class="font-semibold text-lg">{{ p.name }}</h3>
              <p class="text-sm text-gray-600">{{ p.lessons }} lesson{{ p.lessons === 1 ? '' : 's' }} requested · {{ p.confirmed }} confirmed · {{ p.days.length }} day{{ p.days.length === 1 ? '' : 's' }} with demand</p>
            </div>
            <div class="text-right">
              <p class="text-2xl font-bold">{{ p.instructors }} <span class="text-sm font-normal text-gray-500">instructor{{ p.instructors === 1 ? '' : 's' }}</span></p>
              <p class="text-sm" :class="p.fill >= 0.9 ? 'text-green-700' : 'text-yellow-700'">{{ p.lessons ? `${Math.round(p.fill * 100)}% of instructor time filled` : 'no demand yet' }}</p>
            </div>
          </div>
          <details v-if="p.days.length" class="mt-3">
            <summary class="cursor-pointer text-sm text-primary">Day by day</summary>
            <div class="overflow-x-auto mt-2">
              <table class="w-full text-sm">
                <thead class="text-left text-gray-600"><tr><th class="py-1 pr-3">Day</th><th class="py-1 pr-3">Lessons at each time</th><th class="py-1 pr-3 text-right">Instructors</th><th class="py-1 text-right">Filled</th></tr></thead>
                <tbody>
                  <tr v-for="d in p.days" :key="d.date" class="border-t border-gray-100 align-top">
                    <td class="py-2 pr-3 whitespace-nowrap">{{ dayFull(d.date) }}</td>
                    <td class="py-2 pr-3">
                      <span v-for="s in d.slots" :key="s.slot.startMin" class="inline-block mr-2 mb-1 px-2 py-0.5 rounded text-xs"
                        :class="s.count === 0 ? 'bg-red-50 text-red-700' : s.count < d.lanes ? 'bg-yellow-50 text-yellow-800' : 'bg-green-50 text-green-800'"
                        :title="s.count < d.lanes ? `${d.lanes - s.count} open spot(s)` : 'full'">{{ clock(s.slot.startMin) }} · {{ s.count }}/{{ d.lanes }}</span>
                    </td>
                    <td class="py-2 pr-3 text-right">{{ d.lanes }}</td>
                    <td class="py-2 text-right">{{ Math.round(d.fill * 100) }}%</td>
                  </tr>
                </tbody>
              </table>
            </div>
            <p class="text-xs text-gray-500 mt-2">Red/yellow times are open spots: each costs you instructor time with nothing booked. Families see those times marked “Helps fill our schedule”.</p>
          </details>
        </li>
      </ul>
    </template>

    <!-- Hours -->
    <h2 class="text-xl font-semibold mb-3">Lesson hours by season</h2>
    <p class="text-gray-600 text-sm max-w-2xl mb-3">When families can book. Add a season (for example summer) with its own dates and hours; the times offered to families come from here. Lessons are packed back to back from opening time, with each drive and buffer built in.</p>
    <ul class="space-y-3 mb-4">
      <li v-for="g in seasons" :key="g.key" class="card p-4 flex flex-wrap items-center justify-between gap-3">
        <div>
          <p class="font-medium">{{ g.label }} <span class="text-gray-500 font-normal">· {{ dayFull(g.start) }} – {{ dayFull(g.end) }}</span></p>
          <p class="text-sm text-gray-600">{{ g.days.map((d) => DOW_SHORT[d]).join(', ') }} · {{ t12(g.open) }} – {{ t12(g.close) }}</p>
        </div>
        <div class="flex gap-2">
          <button type="button" class="btn-outline px-3 py-2 text-sm" @click="editSeason(g)">Edit</button>
          <button type="button" class="btn-ghost px-3 py-2 text-sm text-red-600" :disabled="busy" @click="removeSeason(g)">Delete</button>
        </div>
      </li>
      <li v-if="!seasons.length" class="text-yellow-800 text-sm">No hours set: families won’t see any times. Add a season below.</li>
    </ul>
    <form class="card p-5 mb-10 space-y-4" @submit.prevent="saveSeason">
      <h3 class="font-semibold">{{ draft.replaceKey ? 'Edit season' : 'Add a season' }}</h3>
      <div class="grid sm:grid-cols-5 gap-3">
        <div class="sm:col-span-2"><label class="label" for="h-label">Name</label><input id="h-label" v-model="draft.label" class="input" placeholder="School year, Summer…" required /></div>
        <div><label class="label" for="h-start">From</label><input id="h-start" v-model="draft.start" type="date" class="input" required /></div>
        <div><label class="label" for="h-end">To</label><input id="h-end" v-model="draft.end" type="date" class="input" required /></div>
      </div>
      <div class="grid sm:grid-cols-5 gap-3 items-end">
        <div><label class="label" for="h-open">Opens</label><input id="h-open" v-model="draft.open" type="time" class="input" required /></div>
        <div><label class="label" for="h-close">Closes</label><input id="h-close" v-model="draft.close" type="time" class="input" required /></div>
        <fieldset class="sm:col-span-3"><legend class="label">Days</legend>
          <div class="flex flex-wrap gap-3"><label v-for="(n, d) in DOW_SHORT" :key="d" class="flex items-center gap-1 text-sm"><input v-model="draft.days" type="checkbox" :value="d" class="w-4 h-4" /> {{ n }}</label></div>
        </fieldset>
      </div>
      <div class="flex gap-2">
        <button class="btn-primary px-5 py-3" :disabled="busy">{{ busy ? 'Saving…' : 'Save hours' }}</button>
        <button v-if="draft.replaceKey" type="button" class="btn-ghost px-4 py-3" @click="resetDraft">Cancel</button>
      </div>
    </form>

    <!-- Rules -->
    <h2 class="text-xl font-semibold mb-3">Booking and break rules</h2>
    <form class="card p-5 mb-6 space-y-4 max-w-3xl" @submit.prevent="saveRules">
      <div class="grid sm:grid-cols-2 gap-4">
        <div><label class="label" for="r-lead">Families must book at least (days ahead)</label><input id="r-lead" v-model.number="rules.lead" type="number" min="0" max="120" class="input" /></div>
        <div><label class="label" for="r-max">…and up to (days ahead)</label><input id="r-max" v-model.number="rules.horizon" type="number" min="1" max="365" class="input" /></div>
        <div class="sm:col-span-2"><label class="label" for="r-open">Start accepting new lessons on</label><input id="r-open" v-model="rules.openFrom" type="date" class="input max-w-xs" /><p class="text-xs text-gray-500 mt-1">Families can't book lessons before this date. Leave it empty to accept lessons as soon as the booking days above allow.</p></div>
      </div>
      <div>
        <label class="flex items-center gap-2 font-medium"><input v-model="rules.breakOn" type="checkbox" class="w-4 h-4" /> Give every instructor a break</label>
        <div v-if="rules.breakOn" class="grid sm:grid-cols-2 gap-4 mt-3">
          <div><label class="label" for="r-after">After this many minutes of work</label><input id="r-after" v-model.number="rules.breakAfter" type="number" min="60" max="600" step="15" class="input" /></div>
          <div><label class="label" for="r-min">Break length (minutes)</label><input id="r-min" v-model.number="rules.breakMin" type="number" min="5" max="120" step="5" class="input" /></div>
        </div>
        <p class="text-xs text-gray-500 mt-2">Florida requires no break for instructors 18 and over. Legal limits for 16–17 and under-16 instructors are applied automatically from the age you set on each instructor. Breaks of 30 minutes or more can be unpaid if the instructor is completely off duty; shorter breaks are paid. Check with a payroll adviser.</p>
      </div>
      <button class="btn-primary px-5 py-3" :disabled="busy">{{ busy ? 'Saving…' : 'Save rules' }}</button>
    </form>
    <BufferSetting @saved="load()" />
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import BufferSetting from '@/components/BufferSetting.vue'
import { DOW_SHORT, monthLabel, t12, nextMonths } from '@/utils/availability'
import { addDays, money, todayET } from '@/utils/format'
import { loadPlanData, type PlanData } from '@/utils/planData'
import { cycleMinutes, dateRange, poolDay, type HoursRow, type PoolDay } from '@/utils/slots'
import { etDayMinutes, DEFAULT_ROUTING } from '@/utils/routing'

const LESSON = 30
const months = nextMonths(4)
const month = ref(months[0])
const data = ref<PlanData | null>(null)
const hoursRows = ref<(HoursRow & { id: string })[]>([])
const loading = ref(true)
const busy = ref(false)
const error = ref('')
const notice = ref('')
const rules = reactive({ lead: 30, horizon: 90, breakOn: false, breakAfter: 240, breakMin: 30, openFrom: '' })

const monthEnd = computed(() => { const [y, m] = month.value.split('-').map(Number); return new Date(Date.UTC(y, m, 0)).toISOString().slice(0, 10) })
const confirmBy = computed(() => addDays(month.value, -rules.lead))
const daysLeft = computed(() => Math.round((new Date(`${confirmBy.value}T12:00:00Z`).getTime() - new Date(`${todayET()}T12:00:00Z`).getTime()) / 86400000))
const dayFull = (d: string) => new Date(`${d}T12:00:00Z`).toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric', timeZone: 'UTC' })
const clock = (min: number) => `${((Math.floor(min / 60) + 11) % 12) + 1}:${String(min % 60).padStart(2, '0')} ${min < 720 ? 'AM' : 'PM'}`
const hrs = (m: number) => `${Math.floor(m / 60)}h ${String(Math.round(m % 60)).padStart(2, '0')}m`

interface Pool { id: string; name: string; lessons: number; confirmed: number; days: PoolDay[]; instructors: number; fill: number; emptySlots: number }
const pools = computed<Pool[]>(() => {
  const d = data.value
  if (!d) return []
  const cycle = cycleMinutes(LESSON, DEFAULT_ROUTING.intraZoneMinutes, d.bufferMinutes, d.startGridMinutes)
  const brk = d.breakRule.enabled ? { after: d.breakRule.after_minutes, minutes: d.breakRule.minutes } : undefined
  const dates = dateRange(month.value, monthEnd.value)
  return [...d.zones.keys()].filter((id) => d.zoneActive[id] !== false).map((id) => {
    const jobs = d.jobs.filter((j) => j.zoneId === id)
    const days: PoolDay[] = []
    for (const date of dates) {
      const todays = jobs.filter((j) => j.date === date)
      if (!todays.length) continue
      const counts = new Map<number, number>()
      for (const j of todays) { const m = etDayMinutes(j.start).minutes; counts.set(m, (counts.get(m) ?? 0) + 1) }
      days.push(poolDay(hoursRows.value, date, LESSON, cycle, counts, brk))
    }
    const total = days.reduce((a, x) => a + x.lanes * x.slots.length, 0)
    const lessons = jobs.length
    return {
      id, name: d.zoneNames[id] ?? id, lessons, confirmed: jobs.filter((j) => j.instructorId).length, days,
      instructors: days.reduce((a, x) => Math.max(a, x.lanes), 0),
      fill: total > 0 ? days.reduce((a, x) => a + x.lessons, 0) / total : 0,
      emptySlots: days.reduce((a, x) => a + x.emptySlots, 0),
    }
  }).sort((a, b) => b.lessons - a.lessons)
})
const totals = computed(() => {
  const d = data.value
  const lessons = pools.value.reduce((a, p) => a + p.lessons, 0)
  const instructors = pools.value.reduce((a, p) => a + p.instructors, 0)
  const cycle = d ? cycleMinutes(LESSON, DEFAULT_ROUTING.intraZoneMinutes, d.bufferMinutes, d.startGridMinutes) : 45
  const emptyMinutes = pools.value.reduce((a, p) => a + p.emptySlots, 0) * cycle
  const avgRate = d && d.workers.length ? d.workers.reduce((a, w) => a + w.rateCents, 0) / d.workers.length : 0
  return {
    lessons, instructors, confirmed: pools.value.reduce((a, p) => a + p.confirmed, 0),
    hire: Math.max(0, instructors - (d?.workers.length ?? 0)), emptyMinutes, emptyCost: Math.round((emptyMinutes / 60) * avgRate),
  }
})

// ---- Seasons ----
interface Season { key: string; label: string; start: string; end: string; open: string; close: string; days: number[]; ids: string[] }
const seasons = computed<Season[]>(() => {
  const m = new Map<string, Season>()
  for (const r of hoursRows.value) {
    const open = String(r.open_time).slice(0, 5), close = String(r.close_time).slice(0, 5)
    const key = [r.label, r.start_date, r.end_date, open, close].join('|')
    const g = m.get(key) ?? m.set(key, { key, label: r.label ?? 'Hours', start: r.start_date, end: r.end_date, open, close, days: [], ids: [] }).get(key)!
    g.days.push(r.weekday); g.ids.push(r.id)
  }
  return [...m.values()].map((g) => ({ ...g, days: g.days.sort() })).sort((a, b) => a.start.localeCompare(b.start))
})
const draft = reactive({ label: '', start: todayET(), end: addDays(todayET(), 120), open: '14:00', close: '18:30', days: [1, 2, 3, 4, 5] as number[], replaceKey: '' })
function resetDraft() { Object.assign(draft, { label: '', start: todayET(), end: addDays(todayET(), 120), open: '14:00', close: '18:30', days: [1, 2, 3, 4, 5], replaceKey: '' }) }
function editSeason(g: Season) { Object.assign(draft, { label: g.label, start: g.start, end: g.end, open: g.open, close: g.close, days: [...g.days], replaceKey: g.key }); window.scrollTo({ top: document.body.scrollHeight, behavior: 'smooth' }) }
async function saveSeason() {
  error.value = ''; notice.value = ''
  if (!draft.days.length) { error.value = 'Pick at least one day.'; return }
  if (draft.close <= draft.open) { error.value = 'Closing time must be after opening time.'; return }
  if (draft.end < draft.start) { error.value = 'The end date must be on or after the start date.'; return }
  // A lesson (30 min) has to fit
  if ((Number(draft.close.slice(0, 2)) * 60 + Number(draft.close.slice(3))) - (Number(draft.open.slice(0, 2)) * 60 + Number(draft.open.slice(3))) < LESSON) { error.value = 'The hours must be at least one lesson long.'; return }
  busy.value = true
  try {
    const old = seasons.value.find((s) => s.key === draft.replaceKey)
    const rows = draft.days.map((d) => ({ label: draft.label.trim(), start_date: draft.start, end_date: draft.end, weekday: d, open_time: draft.open, close_time: draft.close }))
    const { error: iErr } = await supabase.from('operating_hours').insert(rows)
    if (iErr) throw iErr
    if (old) { const { error: dErr } = await supabase.from('operating_hours').delete().in('id', old.ids); if (dErr) throw dErr }
    notice.value = 'Hours saved. Families see them right away.'
    resetDraft(); await load()
  } catch (e: any) { error.value = e?.message ?? 'Could not save' } finally { busy.value = false }
}
async function removeSeason(g: Season) {
  if (!window.confirm(`Delete “${g.label}”? Families won’t see times on those days. Lessons already booked stay.`)) return
  busy.value = true
  const { error: err } = await supabase.from('operating_hours').delete().in('id', g.ids)
  busy.value = false
  if (err) { error.value = err.message; return }
  await load()
}

// ---- Rules ----
async function saveRules() {
  error.value = ''; notice.value = ''
  if (!(rules.lead >= 0 && rules.lead <= 120) || !(rules.horizon >= 1 && rules.horizon <= 365)) { error.value = 'Check the booking days.'; return }
  busy.value = true
  const { error: err } = await supabase.from('app_settings').upsert([
    { key: 'min_booking_lead_days', value: Math.round(rules.lead) },
    { key: 'max_booking_days', value: Math.round(rules.horizon) },
    { key: 'break_rule', value: { enabled: rules.breakOn, after_minutes: Math.round(rules.breakAfter), minutes: Math.round(rules.breakMin) } },
    ...(rules.openFrom ? [{ key: 'bookings_open_from', value: rules.openFrom }] : []),
  ], { onConflict: 'key' })
  if (!err && !rules.openFrom) await supabase.from('app_settings').delete().eq('key', 'bookings_open_from')
  busy.value = false
  if (err) { error.value = err.message; return }
  notice.value = 'Saved.'; await load()
}

function pick(m: string) { month.value = m; load() }
async function load() {
  loading.value = true; error.value = ''
  try {
    const [pd, oh, st] = await Promise.all([
      loadPlanData(month.value, monthEnd.value),
      supabase.from('operating_hours').select('id, label, start_date, end_date, weekday, open_time, close_time').order('start_date'),
      supabase.from('app_settings').select('key, value').in('key', ['min_booking_lead_days', 'max_booking_days', 'break_rule', 'bookings_open_from']),
    ])
    if (oh.error) throw oh.error
    data.value = pd
    hoursRows.value = (oh.data ?? []) as any
    for (const r of (st.data ?? []) as any[]) {
      if (r.key === 'min_booking_lead_days') rules.lead = Number(r.value)
      if (r.key === 'max_booking_days') rules.horizon = Number(r.value)
      if (r.key === 'bookings_open_from') rules.openFrom = String(r.value)
      if (r.key === 'break_rule') { rules.breakOn = !!r.value.enabled; rules.breakAfter = Number(r.value.after_minutes); rules.breakMin = Number(r.value.minutes) }
    }
  } catch (e: any) { error.value = e?.message ?? 'Could not load' } finally { loading.value = false }
}
onMounted(load)
</script>

<template>
  <section class="mb-10" aria-labelledby="pm-h">
    <div class="flex flex-wrap items-end justify-between gap-4 mb-3">
      <div>
        <h2 id="pm-h" class="text-xl font-semibold">Predicted margin from booked lessons</h2>
        <p class="text-sm text-gray-600">Upcoming lessons that are pending or confirmed. Instructors are paid from their first lesson’s start to their last lesson’s end each day.</p>
      </div>
    </div>

    <div v-if="levels.length" class="mb-4 max-w-sm">
      <label class="label" for="pm-level">Price lessons with no instructor yet at</label>
      <select id="pm-level" v-model="assumeLevel" class="input">
        <option value="avg">Average of my instructors’ pay levels ({{ money(avgRate) }}/hr)</option>
        <option v-for="l in levels" :key="l.id" :value="l.id">{{ l.name }} ({{ money(l.hourly_rate_cents) }}/hr)</option>
      </select>
    </div>

    <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
    <p v-else-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!totals.lessons" class="text-gray-600">No upcoming booked lessons yet.</p>

    <template v-else>
      <div class="grid sm:grid-cols-2 lg:grid-cols-5 gap-4 mb-4">
        <div class="card p-5"><p class="text-sm text-gray-500">Booked lessons</p><p class="text-3xl font-bold mt-1">{{ totals.lessons }}</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Predicted revenue</p><p class="text-3xl font-bold mt-1">{{ money(totals.revenue) }}</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Card fees (Stripe)</p><p class="text-3xl font-bold mt-1">{{ money(totals.fees) }}</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Instructor cost</p><p class="text-3xl font-bold mt-1">{{ money(totals.cost) }}</p><p class="text-xs text-gray-500 mt-1">{{ money(totals.pay) }} lessons + {{ money(totals.drive) }} gaps + {{ money(totals.tax) }} taxes</p></div>
        <div class="card p-5">
          <p class="text-sm text-gray-500">Predicted margin</p>
          <p class="text-3xl font-bold mt-1" :class="totals.margin < 0 ? 'text-red-600' : 'text-green-700'">{{ money(totals.margin) }}</p>
          <p class="text-xs text-gray-500 mt-1">{{ totals.pct }}% of revenue</p>
        </div>
      </div>

      <div class="card overflow-x-auto">
        <table class="w-full text-sm">
          <thead class="bg-gray-50 text-left text-gray-600">
            <tr><th class="p-3">Month</th><th class="p-3 text-right">Lessons</th><th class="p-3 text-right">Revenue</th><th class="p-3 text-right">Card fees</th><th class="p-3 text-right">Lesson pay</th><th class="p-3 text-right">Paid gaps</th><th class="p-3 text-right">Employer taxes</th><th class="p-3 text-right">Margin</th><th class="p-3 text-right">%</th></tr>
          </thead>
          <tbody>
            <tr v-for="m in months" :key="m.key" class="border-t border-gray-100">
              <td class="p-3 font-medium">{{ m.title }}</td>
              <td class="p-3 text-right">{{ m.lessons }}</td>
              <td class="p-3 text-right">{{ money(m.revenue) }}</td>
              <td class="p-3 text-right">{{ money(m.fees) }}</td>
              <td class="p-3 text-right">{{ money(m.pay) }}</td>
              <td class="p-3 text-right">{{ money(m.drive) }}</td>
              <td class="p-3 text-right">{{ money(m.tax) }}</td>
              <td class="p-3 text-right font-semibold" :class="m.margin < 0 ? 'text-red-600' : 'text-green-700'">{{ money(m.margin) }}</td>
              <td class="p-3 text-right">{{ m.pct }}%</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p class="text-xs text-gray-500 mt-3">
        Revenue per lesson is the package price divided by its lessons. Card fees are 2.9% + 30¢ on each package paid online, spread across its lessons.
        Lesson pay is the lesson time at the instructor’s hourly rate. An instructor is paid from the start of their first lesson to the end of their last one each day, so a day with a single lesson is paid for just that lesson, with no driving before or after it.
        Time between lessons in a day is paid at their travel rate when it is under {{ unpaidBreak }} minutes; a longer break is unpaid. Employer taxes ({{ taxPct }}%) are added on top.
        Pay rates come from each instructor’s pay level. {{ assigned }} of {{ totals.lessons }} lessons have an instructor; the rest are priced at {{ assumeLevel === 'avg' ? 'the average of your instructors’ pay levels' : 'the level you chose above' }} ({{ money(unassignedRates.hourly) }}/hr) and are grouped by area and day as if one instructor took them. Real gaps depend on how routes are built.
      </p>
    </template>
  </section>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { dateET, money } from '@/utils/format'

const unpaidBreak = ref(30)
const payGaps = ref(true)
const loading = ref(true)
const error = ref('')
const taxPct = ref(7.65)
const FALLBACK_RATE = 2000 // $20/hr entry level, used only when no instructor rates exist

type Row = Record<string, any>
const bookings = ref<Row[]>([])
const credits = ref<Record<string, Row>>({})
const packages = ref<Record<string, Row>>({})
const instructors = ref<Record<string, Row>>({})
const levels = ref<Row[]>([])
const assumeLevel = ref('avg')

/** Reads every row, 1000 at a time */
async function fetchAll(build: (from: number, to: number) => PromiseLike<{ data: any[] | null; error: any }>): Promise<Row[]> {
  const out: Row[] = []
  for (let from = 0; ; from += 1000) {
    const { data, error: err } = await build(from, from + 999)
    if (err) throw err
    out.push(...(data ?? []))
    if (!data || data.length < 1000) break
  }
  return out
}

async function load() {
  try {
    const now = new Date().toISOString()
    const [b, c, p, i, s, pl] = await Promise.all([
      fetchAll((f, t) => supabase.from('bookings').select('id, scheduled_start, scheduled_end, instructor_id, credit_id, route_no, zone_id').in('status', ['pending', 'confirmed']).gte('scheduled_start', now).order('scheduled_start').range(f, t)),
      fetchAll((f, t) => supabase.from('client_credits').select('id, package_id, stripe_checkout_session_id').order('id').range(f, t)),
      supabase.from('packages').select('id, price_cents, lesson_count'),
      supabase.from('instructor_profiles').select('id, hourly_rate_cents, travel_rate_cents, is_active, pay_level_id'),
      supabase.from('payroll_settings').select('settings').eq('id', true).maybeSingle(),
      supabase.from('pay_levels').select('id, name, hourly_rate_cents, travel_rate_cents, sort_order').order('sort_order'),
    ])
    levels.value = pl.data ?? []
    bookings.value = b
    credits.value = Object.fromEntries(c.map((x) => [x.id, x]))
    packages.value = Object.fromEntries((p.data ?? []).map((x: any) => [x.id, x]))
    instructors.value = Object.fromEntries((i.data ?? []).map((x: any) => [x.id, x]))
    const emp = (s.data as any)?.settings?.employee ?? {}
    taxPct.value = Number(emp.employer_fica_pct ?? 7.65) + Number(emp.employer_unemployment_pct ?? 0)
    const pay = (s.data as any)?.settings?.pay ?? {}
    unpaidBreak.value = Number(pay.unpaid_break_minutes ?? 30)
    payGaps.value = pay.pay_gaps !== false
  } catch (e: any) {
    error.value = e?.message ?? 'Could not load booked lessons'
  } finally {
    loading.value = false
  }
}

/** An instructor's rates follow their pay level (so changing a level changes the prediction); own rates are only a fallback */
function ratesOf(x: Row): { hourly: number; travel: number } {
  const lv = x.pay_level_id ? levels.value.find((l) => l.id === x.pay_level_id) : null
  return { hourly: lv?.hourly_rate_cents ?? x.hourly_rate_cents, travel: lv?.travel_rate_cents ?? x.travel_rate_cents ?? x.hourly_rate_cents }
}
const activeRates = computed(() => Object.values(instructors.value).filter((x) => x.is_active && x.hourly_rate_cents > 0).map(ratesOf))
const avgRate = computed(() => activeRates.value.length ? Math.round(activeRates.value.reduce((n, x) => n + x.hourly, 0) / activeRates.value.length) : FALLBACK_RATE)
const avgTravel = computed(() => activeRates.value.length ? Math.round(activeRates.value.reduce((n, x) => n + x.travel, 0) / activeRates.value.length) : avgRate.value)
/** What a lesson with no instructor is priced at */
const unassignedRates = computed(() => {
  const lv = assumeLevel.value === 'avg' ? null : levels.value.find((l) => l.id === assumeLevel.value)
  return lv ? { hourly: lv.hourly_rate_cents as number, travel: lv.travel_rate_cents as number } : { hourly: avgRate.value, travel: avgTravel.value }
})
const assigned = computed(() => bookings.value.filter((b) => b.instructor_id && instructors.value[b.instructor_id]).length)

const rows = computed(() => {
  // A "workday" is one instructor (or, until one is assigned, one route or area) on one date
  const dayKey = (b: Row) => `${b.instructor_id ?? (b.route_no ? `route-${b.route_no}` : `zone-${b.zone_id}`)}|${dateET(b.scheduled_start)}`
  const sorted = [...bookings.value].sort((a, b) => dayKey(a).localeCompare(dayKey(b)) || a.scheduled_start.localeCompare(b.scheduled_start))
  let prev: Row | null = null
  return sorted.map((b) => {
    const cr = credits.value[b.credit_id]
    const pk = cr ? packages.value[cr.package_id] : null
    const n = Math.max(1, Number(pk?.lesson_count ?? 1))
    const revenue = pk ? Math.round(pk.price_cents / n) : 0
    const fees = pk && cr?.stripe_checkout_session_id ? Math.round((pk.price_cents * 0.029 + 30) / n) : 0
    const ins = b.instructor_id ? instructors.value[b.instructor_id] : null
    const { hourly, travel } = ins ? ratesOf(ins) : unassignedRates.value
    const minutes = Math.max(0, (new Date(b.scheduled_end).getTime() - new Date(b.scheduled_start).getTime()) / 60000)
    // Time since this workday's previous lesson ended: paid when short, unpaid break when long.
    // The first lesson of a day has no gap, so nothing is paid for getting there.
    const gap = prev && dayKey(prev) === dayKey(b) ? (new Date(b.scheduled_start).getTime() - new Date(prev.scheduled_end).getTime()) / 60000 : 0
    prev = b
    const paidGap = payGaps.value && gap > 0 && gap < unpaidBreak.value ? gap : 0
    const pay = Math.round((hourly * minutes) / 60)
    const drive = Math.round((travel * paidGap) / 60)
    const tax = Math.round((pay + drive) * (taxPct.value / 100))
    return { day: dateET(b.scheduled_start), revenue, fees, pay, drive, tax }
  })
})

const pctOf = (margin: number, revenue: number) => (revenue > 0 ? Math.round((margin / revenue) * 1000) / 10 : 0)
const months = computed(() => {
  const map = new Map<string, { key: string; title: string; lessons: number; revenue: number; fees: number; pay: number; drive: number; tax: number; cost: number; margin: number; pct: number }>()
  for (const r of rows.value) {
    const key = r.day.slice(0, 7)
    let m = map.get(key)
    if (!m) {
      m = { key, title: new Date(`${r.day}T12:00:00`).toLocaleDateString('en-US', { month: 'long', year: 'numeric' }), lessons: 0, revenue: 0, fees: 0, pay: 0, drive: 0, tax: 0, cost: 0, margin: 0, pct: 0 }
      map.set(key, m)
    }
    m.lessons++; m.revenue += r.revenue; m.fees += r.fees; m.pay += r.pay; m.drive += r.drive; m.tax += r.tax
  }
  return [...map.values()].sort((a, b) => a.key.localeCompare(b.key)).map((m) => {
    const cost = m.pay + m.drive + m.tax
    const margin = m.revenue - m.fees - cost
    return { ...m, cost, margin, pct: pctOf(margin, m.revenue) }
  })
})
const totals = computed(() => {
  const t = months.value.reduce((a, m) => ({ lessons: a.lessons + m.lessons, revenue: a.revenue + m.revenue, fees: a.fees + m.fees, pay: a.pay + m.pay, drive: a.drive + m.drive, tax: a.tax + m.tax }), { lessons: 0, revenue: 0, fees: 0, pay: 0, drive: 0, tax: 0 })
  const cost = t.pay + t.drive + t.tax
  const margin = t.revenue - t.fees - cost
  return { ...t, cost, margin, pct: pctOf(margin, t.revenue) }
})

onMounted(load)
</script>

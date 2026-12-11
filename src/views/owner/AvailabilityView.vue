<template>
  <div>
    <div class="mb-6">
      <h1 class="text-3xl font-bold">Instructor availability</h1>
      <p class="text-gray-600 max-w-2xl">Instructors send the days and hours they can work for the coming months (due {{ DUE_DAYS_BEFORE }} days before the month starts). When you approve a month, those dates become that instructor’s schedule, so lessons are only booked inside them. Months you haven’t approved use the instructor’s usual weekly hours.</p>
    </div>

    <div class="flex flex-wrap gap-2 mb-6" role="tablist">
      <button v-for="m in months" :key="m" type="button" role="tab" :aria-selected="month === m" class="px-4 py-2 rounded-lg border text-sm font-medium"
        :class="month === m ? 'bg-primary text-white border-primary' : 'border-gray-200 hover:bg-gray-50'" @click="pick(m)">{{ monthLabel(m) }}</button>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <p class="text-sm text-gray-600 mb-4">
        Due <strong>{{ dayText(dueDate(month)) }}</strong>{{ dueDate(month) < todayET() ? ' (past)' : '' }} ·
        {{ counts.approved }} approved · {{ counts.submitted }} waiting for you · {{ counts.none }} haven’t sent it
      </p>
      <p v-if="!people.length" class="text-gray-600">No active instructors yet.</p>

      <ul class="space-y-4">
        <li v-for="p in people" :key="p.id" class="card p-5">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <div>
              <p class="font-semibold">{{ p.name }}</p>
              <p class="text-sm text-gray-500">
                <template v-if="p.status === 'approved'">Approved · {{ p.days }} days, {{ p.hours }} hours</template>
                <template v-else-if="p.status === 'submitted'">Sent {{ p.sent }} · {{ p.days }} days, {{ p.hours }} hours</template>
                <template v-else>Hasn’t sent {{ monthLabel(month) }} yet</template>
              </p>
            </div>
            <div class="flex flex-wrap items-center gap-2">
              <span :class="p.status === 'approved' ? 'badge-success' : p.status === 'submitted' ? 'badge-warning' : 'badge-danger'">{{ p.status === 'approved' ? 'Approved' : p.status === 'submitted' ? 'Needs approval' : 'Not sent' }}</span>
              <button v-if="p.status === 'submitted'" type="button" class="btn-primary px-4 py-2" :disabled="busy === p.id" @click="approve(p)">Approve</button>
              <button v-if="p.status === 'approved'" type="button" class="btn-outline px-4 py-2" :disabled="busy === p.id" @click="reopen(p)">Reopen</button>
              <a v-if="p.status === 'none' && p.email" class="btn-outline px-4 py-2" :href="remind(p)">Send reminder</a>
            </div>
          </div>
          <p v-if="p.note" class="mt-2 text-sm bg-gray-50 rounded px-3 py-2"><span class="text-gray-500">Note:</span> {{ p.note }}</p>
          <details v-if="p.status !== 'none'" class="mt-3">
            <summary class="cursor-pointer text-sm text-primary">See the dates</summary>
            <ul class="mt-2 grid sm:grid-cols-2 gap-x-6 gap-y-1 text-sm">
              <li v-for="d in datesInMonth(month)" :key="d" class="flex justify-between border-b border-gray-50 py-0.5">
                <span>{{ DOW_SHORT[dowOfDate(d)] }} {{ dayText(d) }}</span>
                <span :class="p.blocks[d]?.length ? '' : 'text-gray-400'">{{ p.blocks[d]?.length ? p.blocks[d].map((b) => `${t12(b.start)}–${t12(b.end)}`).join(', ') : 'Off' }}</span>
              </li>
            </ul>
          </details>
        </li>
      </ul>
      <p v-if="people.length" class="text-xs text-gray-500 mt-4">“Send reminder” opens an email to them. The app can’t send email by itself yet; instructors also see a banner on their own page once the due date is near.</p>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { todayET } from '@/utils/format'
import { DOW_SHORT, DUE_DAYS_BEFORE, datesInMonth, dayText, dowOfDate, dueDate, hhmm, monthLabel, nextMonths, t12, toMin } from '@/utils/availability'

interface Person { id: string; name: string; email: string; status: 'none' | 'submitted' | 'approved'; note: string | null; sent: string; days: number; hours: number; blocks: Record<string, { start: string; end: string }[]> }

const months = [`${todayET().slice(0, 7)}-01`, ...nextMonths(3)]
const month = ref(months[1])
const people = ref<Person[]>([])
const loading = ref(true)
const busy = ref('')
const error = ref('')
const notice = ref('')

const counts = computed(() => ({
  approved: people.value.filter((p) => p.status === 'approved').length,
  submitted: people.value.filter((p) => p.status === 'submitted').length,
  none: people.value.filter((p) => p.status === 'none').length,
}))

async function pick(m: string) {
  month.value = m; error.value = ''; notice.value = ''; loading.value = true
  try {
    const dates = datesInMonth(m)
    const [ins, mon, dts] = await Promise.all([
      supabase.from('instructor_profiles').select('id, profiles(full_name, email)').eq('is_active', true),
      supabase.from('instructor_availability_months').select('instructor_id, status, note, submitted_at').eq('month', m),
      supabase.from('instructor_availability_dates').select('instructor_id, work_date, start_time, end_time').gte('work_date', dates[0]).lte('work_date', dates[dates.length - 1]).order('start_time'),
    ])
    const err = ins.error ?? mon.error ?? dts.error
    if (err) throw err
    const byMonth = new Map((mon.data ?? []).map((x: any) => [x.instructor_id, x]))
    people.value = ((ins.data ?? []) as any[]).map((i) => {
      const row: any = byMonth.get(i.id)
      const blocks: Person['blocks'] = {}
      let mins = 0
      for (const x of (dts.data ?? []) as any[]) if (x.instructor_id === i.id) {
        ;(blocks[x.work_date] ??= []).push({ start: hhmm(x.start_time), end: hhmm(x.end_time) })
        mins += toMin(hhmm(x.end_time)) - toMin(hhmm(x.start_time))
      }
      return {
        id: i.id, name: i.profiles?.full_name ?? 'Unnamed', email: i.profiles?.email ?? '', status: (row?.status ?? 'none') as Person['status'], note: row?.note ?? null,
        sent: row ? new Date(row.submitted_at).toLocaleDateString('en-US', { month: 'short', day: 'numeric', timeZone: 'America/New_York' }) : '',
        days: Object.keys(blocks).length, hours: Math.round((mins / 60) * 10) / 10, blocks,
      }
    }).sort((a, b) => ({ submitted: 0, none: 1, approved: 2 })[a.status] - ({ submitted: 0, none: 1, approved: 2 })[b.status] || a.name.localeCompare(b.name))
  } catch (e: any) { error.value = e?.message ?? 'Could not load' } finally { loading.value = false }
}

async function act(fn: 'approve_availability_month' | 'reopen_availability_month', p: Person, msg: string) {
  busy.value = p.id; error.value = ''; notice.value = ''
  const { error: err } = await supabase.rpc(fn, { p_instructor: p.id, p_month: month.value })
  busy.value = ''
  if (err) { error.value = err.message; return }
  notice.value = msg
  await pick(month.value)
}
const approve = (p: Person) => act('approve_availability_month', p, `${p.name}’s ${monthLabel(month.value)} is approved. Lessons will only be booked inside those hours.`)
const reopen = (p: Person) => act('reopen_availability_month', p, `${p.name}’s ${monthLabel(month.value)} is reopened. They can change it and send it again; until you approve it, their usual weekly hours apply.`)

const remind = (p: Person) =>
  `mailto:${encodeURIComponent(p.email)}?subject=${encodeURIComponent(`Please send your availability for ${monthLabel(month.value)}`)}&body=${encodeURIComponent(`Hi ${p.name.split(' ')[0]},\n\nPlease send your availability for ${monthLabel(month.value)} (it was due ${dayText(dueDate(month.value))}). Sign in and open My Availability.\n\nThank you!`)}`

onMounted(() => pick(month.value))
</script>

<template>
  <div>
    <h1 class="text-3xl font-bold mb-1">My availability</h1>
    <p class="text-gray-600 max-w-2xl mb-6">Tell us which days and hours you can teach next month. Please send each month at least {{ DUE_DAYS_BEFORE }} days before it starts so the schedule can be built in advance. The owner approves it, and after that lessons are only booked inside the hours you gave.</p>

    <div class="flex flex-wrap gap-2 mb-6" role="tablist">
      <button v-for="m in months" :key="m" type="button" role="tab" :aria-selected="month === m" class="px-4 py-2 rounded-lg border text-sm font-medium"
        :class="month === m ? 'bg-primary text-white border-primary' : 'border-gray-200 hover:bg-gray-50'" @click="pick(m)">
        {{ monthLabel(m) }}
        <span class="ml-1 text-xs opacity-80">{{ statusText(m) }}</span>
      </button>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <div class="mb-4 p-4 rounded-lg" :class="status === 'approved' ? 'bg-green-50 text-green-800' : status === 'submitted' ? 'bg-blue-50 text-blue-800' : isLate ? 'bg-red-50 text-red-700' : 'bg-yellow-50 text-yellow-800'">
        <template v-if="status === 'approved'">{{ monthLabel(month) }} is <strong>approved</strong>. Lessons will only be booked inside the hours below. To change it, ask the owner to reopen it.</template>
        <template v-else-if="status === 'submitted'">You sent {{ monthLabel(month) }} {{ sentAt }}. The owner hasn’t approved it yet. You can still change it and send again.</template>
        <template v-else>You haven’t sent {{ monthLabel(month) }} yet. It was due <strong>{{ dayText(dueDate(month)) }}</strong>{{ isLate ? ' (late, please send it as soon as you can)' : '' }}.</template>
      </div>

      <div class="flex flex-wrap items-center gap-2 mb-4" v-if="status !== 'approved'">
        <button type="button" class="btn-outline px-4 py-2 text-sm" @click="fromWeekly">Start from my usual weekly hours</button>
        <button type="button" class="btn-ghost px-4 py-2 text-sm" @click="weekendsOff">Weekends off</button>
        <button type="button" class="btn-ghost px-4 py-2 text-sm" @click="clearAll">Clear everything</button>
        <span class="text-sm text-gray-500 ml-auto">{{ totalText }}</span>
      </div>

      <ul class="divide-y divide-gray-100 card">
        <li v-for="d in dates" :key="d" class="px-4 py-3 flex flex-wrap items-center gap-2" :class="dowOfDate(d) === 0 || dowOfDate(d) === 6 ? 'bg-gray-50/60' : ''">
          <span class="w-24 text-sm font-medium">{{ DOW_SHORT[dowOfDate(d)] }} {{ dayText(d) }}</span>
          <template v-if="model[d]?.length">
            <span v-for="(b, bi) in model[d]" :key="bi" class="inline-flex items-center gap-1">
              <input v-model="b.start" type="time" step="900" class="input !py-1 !w-32" :disabled="status === 'approved'" :aria-label="`${d} start`" />
              <span class="text-gray-400">to</span>
              <input v-model="b.end" type="time" step="900" class="input !py-1 !w-32" :disabled="status === 'approved'" :aria-label="`${d} end`" />
              <button v-if="status !== 'approved'" type="button" class="text-red-600 text-sm px-1" :aria-label="`Remove block on ${d}`" @click="model[d].splice(bi, 1)">✕</button>
            </span>
          </template>
          <span v-else class="text-sm text-gray-400">Off</span>
          <button v-if="status !== 'approved'" type="button" class="btn-ghost px-2 py-1 text-sm" @click="addBlock(d)">+ Add hours</button>
        </li>
      </ul>

      <div v-if="status !== 'approved'" class="mt-6 max-w-xl space-y-3">
        <div><label class="label" for="av-note">Note for the owner (optional)</label><textarea id="av-note" v-model="note" class="input" rows="2" maxlength="500" placeholder="e.g. Out of town the 14th–16th" /></div>
        <div class="flex items-center gap-3">
          <button type="button" class="btn-primary px-6 py-3" :disabled="saving" @click="send">{{ saving ? 'Sending…' : status === 'submitted' ? 'Send updated availability' : 'Send availability' }}</button>
          <span v-if="done" class="text-sm text-green-700" role="status">Sent. Thank you!</span>
        </div>
      </div>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { todayET } from '@/utils/format'
import { DOW_SHORT, DUE_DAYS_BEFORE, datesInMonth, dayText, dowOfDate, dueDate, hhmm, monthLabel, nextMonths, toMin } from '@/utils/availability'

const auth = useAuthStore()
const months = nextMonths(3)
const month = ref(months[0])
const rows = ref<Record<string, { status: string; note: string | null; submitted_at: string }>>({})
const model = reactive<Record<string, { start: string; end: string }[]>>({})
const note = ref('')
const loading = ref(true)
const saving = ref(false)
const done = ref(false)
const error = ref('')

const dates = computed(() => datesInMonth(month.value))
const status = computed(() => rows.value[month.value]?.status ?? 'none')
const isLate = computed(() => dueDate(month.value) < todayET())
const sentAt = computed(() => {
  const t = rows.value[month.value]?.submitted_at
  return t ? 'on ' + new Date(t).toLocaleDateString('en-US', { month: 'short', day: 'numeric', timeZone: 'America/New_York' }) : ''
})
const statusText = (m: string) => (rows.value[m]?.status === 'approved' ? '✓ approved' : rows.value[m]?.status === 'submitted' ? '· sent' : '· needed')
const totalText = computed(() => {
  let mins = 0, days = 0
  for (const d of dates.value) { const l = model[d] ?? []; if (l.length) days++; for (const b of l) if (b.start && b.end && toMin(b.end) > toMin(b.start)) mins += toMin(b.end) - toMin(b.start) }
  return `${days} day${days === 1 ? '' : 's'} · ${Math.round((mins / 60) * 10) / 10} hours`
})

function reset(list: string[]) { for (const k of Object.keys(model)) delete model[k]; for (const d of list) model[d] = [] }

async function loadMonthRows() {
  const { data } = await supabase.from('instructor_availability_months').select('month, status, note, submitted_at').in('month', months)
  const r: typeof rows.value = {}
  for (const x of (data ?? []) as any[]) r[String(x.month).slice(0, 10)] = { status: x.status, note: x.note, submitted_at: x.submitted_at }
  rows.value = r
}

async function pick(m: string) {
  month.value = m; done.value = false; error.value = ''; loading.value = true
  try {
    reset(datesInMonth(m))
    const first = m, last = datesInMonth(m).slice(-1)[0]
    const { data, error: err } = await supabase.from('instructor_availability_dates').select('work_date, start_time, end_time').gte('work_date', first).lte('work_date', last).order('start_time')
    if (err) throw err
    for (const x of (data ?? []) as any[]) model[x.work_date]?.push({ start: hhmm(x.start_time), end: hhmm(x.end_time) })
    note.value = rows.value[m]?.note ?? ''
  } catch (e: any) { error.value = e?.message ?? 'Could not load' } finally { loading.value = false }
}

function addBlock(d: string) { (model[d] ??= []).push(model[d]?.length ? { start: model[d][model[d].length - 1].end, end: '20:00' } : { start: '09:00', end: '17:00' }) }
function clearAll() { reset(dates.value) }
function weekendsOff() { for (const d of dates.value) if (dowOfDate(d) === 0 || dowOfDate(d) === 6) model[d] = [] }

async function fromWeekly() {
  error.value = ''
  if (!auth.user) return
  const { data, error: err } = await supabase.from('instructor_availability').select('weekday, start_time, end_time').eq('instructor_id', auth.user.id).order('start_time')
  if (err) { error.value = err.message; return }
  if (!data?.length) { error.value = 'You don’t have usual weekly hours yet. Add hours below for each day you can teach.'; return }
  for (const d of dates.value) model[d] = (data as any[]).filter((w) => w.weekday === dowOfDate(d)).map((w) => ({ start: hhmm(w.start_time), end: hhmm(w.end_time) }))
}

async function send() {
  error.value = ''; done.value = false
  const blocks: { date: string; start: string; end: string }[] = []
  for (const d of dates.value) for (const b of model[d] ?? []) {
    if (!b.start || !b.end || toMin(b.end) <= toMin(b.start)) { error.value = `On ${dayText(d)}, the end time must be after the start time.`; return }
    blocks.push({ date: d, start: b.start, end: b.end })
  }
  if (!blocks.length && !confirm(`You haven’t listed any hours, which means you can’t work at all in ${monthLabel(month.value)}. Send it anyway?`)) return
  saving.value = true
  try {
    const { error: err } = await supabase.rpc('submit_my_availability', { p_month: month.value, p_blocks: blocks, p_note: note.value })
    if (err) throw err
    await loadMonthRows()
    done.value = true
  } catch (e: any) { error.value = e?.message ?? 'Could not send' } finally { saving.value = false }
}

onMounted(async () => { await loadMonthRows(); await pick(month.value) })
</script>

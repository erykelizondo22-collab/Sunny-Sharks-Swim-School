<template>
  <div>
    <div class="flex flex-wrap items-center justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">My bookings</h1>
        <p class="text-gray-600">Upcoming lessons and your history.</p>
      </div>
      <router-link to="/client/book" class="btn-primary">Book lessons</router-link>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>
    <p v-if="owedTotal" class="mb-4 rounded border border-amber-300 bg-amber-50 text-amber-900 p-3" role="alert">You have {{ money(owedTotal) }} in late-cancellation fees. Please pay it to {{ brandName }} (or contact us){{ blockOwed ? ' before booking more lessons' : '' }}.</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <section class="mb-10">
        <h2 class="text-xl font-semibold mb-3">Upcoming</h2>
        <p v-if="!upcoming.length" class="text-gray-600">Nothing scheduled. <router-link to="/client/book" class="text-primary hover:underline">Book a lesson</router-link></p>
        <div v-for="m in upcomingByMonth" :key="m.key" class="mb-6">
        <h3 class="text-sm font-semibold uppercase tracking-wide text-gray-500 mb-2">{{ m.title }} · {{ m.items.length }} lesson{{ m.items.length === 1 ? '' : 's' }}</h3>
        <ul class="space-y-3">
          <li v-for="b in m.items" :key="b.id" class="card p-5">
            <div class="flex flex-wrap items-start justify-between gap-3">
              <div>
                <p v-if="b.time_pending" class="font-semibold">{{ fmtDate(b.window_start) }} · {{ fmtTime(b.window_start) }} – {{ fmtTime(b.window_end) }}</p>
                <p v-if="b.time_pending" class="text-sm text-primary">Exact start time coming soon: it will be somewhere in this window.</p>
                <p v-else class="font-semibold">{{ fmtDateTime(b.scheduled_start) }}</p>
                <p v-if="!b.instructor_id" class="text-sm text-yellow-700">This lesson has not been assigned an instructor yet. We’ll confirm it once your instructor is set; until then it is requested, not guaranteed.</p>
                <p class="text-sm text-gray-600">{{ b.swimmer?.nickname }} · <template v-if="b.address">{{ b.address.label }}, {{ b.address.city }}</template><template v-else>host family's pool</template><span v-if="b.group_lesson_id" class="ml-2 badge-success">Group lesson</span></p>
                <p class="text-sm text-gray-600">{{ b.instructor_id ? `with ${instructors[b.instructor_id] ?? 'your instructor'}` : 'Instructor: not assigned yet' }}</p>
              </div>
              <span :class="statusBadge(b.status)">{{ label(b.status) }}</span>
            </div>

            <div class="mt-4 flex flex-wrap gap-3 text-sm">
              <button v-if="canChange(b) && !b.group_lesson_id" type="button" class="btn-outline px-4 py-2" @click="openReschedule(b)">Reschedule</button>
              <button type="button" class="btn-ghost px-4 py-2 text-red-600" :disabled="busy === b.id" @click="cancel(b)">Cancel</button>
            </div>
            <p v-if="b.group_lesson_id" class="mt-3 text-sm text-gray-500">Group lessons move together, so contact us to change the time. Cancelling only removes {{ b.swimmer?.nickname }}; the other kids still swim.</p>
            <p v-else-if="!canChange(b)" class="mt-3 text-sm text-gray-500">Rescheduling closes {{ Math.max(24, cutoff) }} hours before the lesson.<template v-if="feeFor(b)"> Cancelling now costs a late fee of {{ money(feeFor(b)) }}.</template></p>

            <form v-if="resched.id === b.id" class="mt-4 border-t border-gray-100 pt-4 flex flex-wrap items-end gap-3" @submit.prevent="doReschedule(b)">
              <div><label class="label" :for="`rd-${b.id}`">New date</label><input :id="`rd-${b.id}`" v-model="resched.date" type="date" class="input" :min="minDate" required @change="loadResched(b)" /></div>
              <div>
                <label class="label" :for="`rt-${b.id}`">New time</label>
                <p v-if="reschedLoading" class="text-sm text-gray-500 py-3">Finding times…</p>
                <select v-else-if="reschedSlots.length" :id="`rt-${b.id}`" v-model="resched.time" class="input" required><option v-for="t in reschedSlots" :key="t.iso" :value="t.iso">{{ t.label }}</option></select>
                <p v-else class="text-sm text-yellow-800 py-3">No times open that day. Try another date.</p>
              </div>
              <button class="btn-primary px-5 py-3" :disabled="busy === b.id || !resched.time">{{ busy === b.id ? 'Saving…' : 'Confirm' }}</button>
              <button type="button" class="btn-ghost px-4 py-3" @click="resched.id = ''">Never mind</button>
            </form>
          </li>
        </ul>
        </div>
      </section>

      <section>
        <h2 class="text-xl font-semibold mb-3">History</h2>
        <p v-if="!past.length" class="text-gray-600">No past lessons yet.</p>
        <ul class="space-y-2">
          <li v-for="b in past" :key="b.id" class="card p-4 flex flex-wrap items-center justify-between gap-2">
            <span>{{ fmtDateTime(b.scheduled_start) }} · {{ b.swimmer?.nickname }}</span>
            <span :class="statusBadge(b.status)">{{ label(b.status) }}</span>
          </li>
        </ul>
        <p v-if="past.length" class="text-sm text-gray-500 mt-3">Lesson notes and progress appear on your <router-link to="/client/dashboard" class="text-primary hover:underline">dashboard</router-link>.</p>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useClientStore } from '@/stores/client'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { addDays, dateET, etToIso, fmtDate, fmtDateTime, fmtTime, label, statusBadge, todayET } from '@/utils/format'


const store = useClientStore()
const siteConfig = useSiteConfigStore()
const cutoff = computed(() => Number((siteConfig.config?.policies as any)?.reschedule_cutoff_hours ?? 24))

const bookings = ref<any[]>([])
const instructors = ref<Record<string, string>>({})
const loading = ref(true)
const busy = ref('')
const error = ref('')
const notice = ref('')
const minDate = addDays(todayET(), 1)
const resched = reactive({ id: '', date: minDate, time: '' })
const reschedSlots = ref<{ iso: string; label: string }[]>([])
const reschedLoading = ref(false)

// Soonest lesson first, grouped under a month heading
const upcoming = computed(() => bookings.value
  .filter((b) => ['pending', 'confirmed'].includes(b.status) && new Date(b.scheduled_end) > new Date())
  .sort((a, b) => new Date(a.scheduled_start).getTime() - new Date(b.scheduled_start).getTime()))
const upcomingByMonth = computed(() => {
  const groups: { key: string; title: string; items: any[] }[] = []
  for (const b of upcoming.value) {
    const day = dateET(b.scheduled_start)
    const key = day.slice(0, 7)
    let g = groups[groups.length - 1]
    if (!g || g.key !== key) {
      g = { key, title: new Date(`${day}T12:00:00`).toLocaleDateString('en-US', { month: 'long', year: 'numeric' }), items: [] }
      groups.push(g)
    }
    g.items.push(b)
  }
  return groups
})
const past = computed(() => bookings.value.filter((b) => !upcoming.value.includes(b)).sort((a, b) => b.scheduled_start.localeCompare(a.scheduled_start)))
const lateFee = computed(() => Number((siteConfig.config?.policies as any)?.late_cancel_fee_cents ?? 0))
const blockOwed = computed(() => Number((siteConfig.config?.policies as any)?.block_booking_when_fee_owed ?? 1) > 0)
const brandName = computed(() => (siteConfig.config?.branding as any)?.brand_name || 'us')
const owedTotal = ref(0)
const money = (c: number) => `$${(c / 100).toFixed(2)}`
// A fee only applies to a lesson we have confirmed, cancelled inside the cutoff
const feeFor = (b: any) => (b.status === 'confirmed' && !canChange(b) ? lateFee.value : 0)
const canChange = (b: any) => new Date(b.scheduled_start).getTime() - Date.now() > Math.max(24, cutoff.value) * 3600000

async function load() {
  const [b, i] = await Promise.all([
    supabase.from('bookings').select('id, address_id, group_lesson_id, status, scheduled_start, scheduled_end, window_start, window_end, time_pending, instructor_id, swimmer:swimmers(nickname), address:client_addresses(label, city)').order('scheduled_start'),
    supabase.from('my_instructors').select('id, full_name'),
  ])
  if (b.error) error.value = b.error.message
  bookings.value = b.data ?? []
  const fe = await supabase.from('cancellation_fees').select('amount_cents').eq('status', 'owed')
  owedTotal.value = (fe.data ?? []).reduce((t: number, x: any) => t + x.amount_cents, 0)
  instructors.value = Object.fromEntries((i.data ?? []).map((x: any) => [x.id, x.full_name]))
  loading.value = false
}

async function loadResched(b: any) {
  resched.time = ''; reschedSlots.value = []
  if (!resched.date || !b.address_id) return
  reschedLoading.value = true
  const len = Math.round((new Date(b.scheduled_end).getTime() - new Date(b.scheduled_start).getTime()) / 60000)
  const { data, error: err } = await supabase.rpc('get_open_slots', { p_address: b.address_id, p_from: resched.date, p_to: resched.date, p_minutes: len, p_exclude: b.id })
  reschedLoading.value = false
  if (err) { error.value = err.message; return }
  reschedSlots.value = ((data ?? []) as any[]).map((r) => ({ iso: new Date(r.slot_start).toISOString(), label: new Date(r.slot_start).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit', timeZone: 'America/New_York' }) }))
  resched.time = reschedSlots.value[0]?.iso ?? ''
}

function openReschedule(b: any) {
  resched.id = b.id
  resched.date = dateET(b.scheduled_start) > minDate ? dateET(b.scheduled_start) : minDate
  error.value = ''
  loadResched(b)
}

async function doReschedule(b: any) {
  error.value = ''; notice.value = ''; busy.value = b.id
  try {
    const { error: err } = await supabase.rpc('reschedule_lesson_slot', { p_booking: b.id, p_start: resched.time })
    if (err) throw err
    notice.value = 'Lesson rescheduled.'
    resched.id = ''
    await load()
  } catch (e) {
    error.value = e instanceof Error ? e.message : (e as any)?.message ?? 'Could not reschedule'
  } finally { busy.value = '' }
}

async function cancel(b: any) {
  const fee = feeFor(b)
  const msg = fee
    ? `This lesson is less than ${Math.max(24, cutoff.value)} hours away, so cancelling now costs a ${money(fee)} late-cancellation fee. Your lesson credit is kept. Cancel anyway?`
    : 'Cancel this lesson? Your credit is kept.'
  if (!window.confirm(msg)) return
  error.value = ''; notice.value = ''; busy.value = b.id
  const { data, error: err } = await supabase.rpc('cancel_booking', { p_booking: b.id })
  busy.value = ''
  if (err) { error.value = err.message; return }
  const r: any = data ?? {}
  notice.value = r.late ? `Lesson cancelled. A ${money(r.fee_cents)} late-cancellation fee was added to your account.` : 'Lesson cancelled.'
  await load()
}

onMounted(async () => {
  siteConfig.fetchConfig().catch(() => {})
  await load()
})
</script>

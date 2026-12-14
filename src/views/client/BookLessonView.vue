<template>
  <div class="max-w-2xl">
    <h1 class="text-3xl font-bold mb-1">Book lessons</h1>
    <p class="text-gray-600 mb-8">Pick a swimmer, your pool and a time. Most families choose the same day and time every week. Times are set up for your area so your instructor can go from one family to the next without waiting around.</p>

    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <!-- Anything missing before booking is possible -->
      <div v-if="blockers.length" class="card p-6 space-y-3">
        <p class="font-semibold">Before you can book:</p>
        <ul class="space-y-2">
          <li v-for="b in blockers" :key="b.to" class="flex items-center justify-between gap-3">
            <span>{{ b.text }}</span><router-link :to="b.to" class="btn-outline px-4 py-2 text-sm">{{ b.action }}</router-link>
          </li>
        </ul>
      </div>

      <form v-else class="card p-6 space-y-5" @submit.prevent="submit">
        <div class="grid grid-cols-2 gap-2" role="radiogroup" aria-label="How often">
          <button type="button" role="radio" :aria-checked="mode === 'weekly'" class="rounded-lg border px-4 py-3 text-sm font-medium"
            :class="mode === 'weekly' ? 'border-primary bg-primary text-white' : 'border-gray-300 hover:border-primary'" @click="setMode('weekly')">Same day every week</button>
          <button type="button" role="radio" :aria-checked="mode === 'once'" class="rounded-lg border px-4 py-3 text-sm font-medium"
            :class="mode === 'once' ? 'border-primary bg-primary text-white' : 'border-gray-300 hover:border-primary'" @click="setMode('once')">One lesson</button>
        </div>
        <div>
          <label class="label" for="bk-sw">Swimmer</label>
          <select id="bk-sw" v-model="form.swimmerId" class="input" required>
            <option v-for="s in swimmers" :key="s.id" :value="s.id">{{ s.nickname }}</option>
          </select>
        </div>
        <div>
          <label class="label" for="bk-ad">Pool</label>
          <select id="bk-ad" v-model="form.addressId" class="input" required>
            <option v-for="a in addresses" :key="a.id" :value="a.id">{{ a.label }} — {{ a.address_line1 }}, {{ a.city }}</option>
          </select>
        </div>
        <div>
          <label class="label" for="bk-cr">Use credits from</label>
          <select id="bk-cr" v-model="form.creditId" class="input" required>
            <option v-for="c in usableCredits" :key="c.id" :value="c.id">{{ names[c.package_id] ?? (c.package_id === 'referral_1' ? 'Free referral lesson' : c.package_id) }} — {{ c.available }} available</option>
          </select>
        </div>
        <div v-if="mode === 'once'">
          <label class="label" for="bk-d">Date</label>
          <input id="bk-d" v-model="form.date" type="date" class="input max-w-xs" :min="minDate" :max="maxDate" required />
          <p class="text-xs text-gray-500 mt-1">Book at least {{ cfg.lead }} days ahead so we can confirm your instructor.<template v-if="cfg.openFrom"> We are accepting new lessons starting {{ longDate(cfg.openFrom) }}.</template></p>
        </div>
        <div v-else class="grid sm:grid-cols-2 gap-4">
          <div>
            <label class="label" for="bk-wd">Day of the week</label>
            <select id="bk-wd" v-model.number="weekday" class="input" required>
              <option v-for="w in openWeekdays" :key="w" :value="w">{{ WEEKDAYS[w] }}s</option>
            </select>
          </div>
          <div>
            <label class="label" for="bk-n">How many weeks</label>
            <input id="bk-n" v-model.number="weeks" type="number" class="input" min="1" :max="maxWeeks" required />
            <p class="text-xs text-gray-500 mt-1">One lesson credit per week. You have {{ chosenAvailable }} available.</p>
          </div>
          <p class="sm:col-span-2 text-xs text-gray-500">Your first lesson can be on {{ longDate(form.date) }} (we need at least {{ cfg.lead }} days to confirm your instructor<template v-if="cfg.openFrom"> and we are accepting new lessons starting {{ longDate(cfg.openFrom) }}</template>).</p>
        </div>
        <div>
          <p class="label" id="bk-t-label">Time (Eastern)</p>
          <p v-if="loadingSlots" class="text-sm text-gray-500">Loading times…</p>
          <p v-else-if="!slots.length" class="text-sm text-yellow-800">We don’t have lessons in your area on that day. Please pick another {{ mode === 'weekly' ? 'day' : 'date' }}.</p>
          <div v-else class="flex flex-wrap gap-2" role="radiogroup" aria-labelledby="bk-t-label">
            <button v-for="sl in slots" :key="sl.startMin" type="button" role="radio" :aria-checked="form.slot === sl.startMin"
              class="rounded-lg border px-4 py-2 text-sm text-left" :class="form.slot === sl.startMin ? 'border-primary bg-primary text-white' : 'border-gray-300 hover:border-primary'"
              @click="form.slot = sl.startMin">
              <span class="font-medium">{{ clock(sl.startMin) }}</span>
              <span v-if="sl.helps" class="block text-xs" :class="form.slot === sl.startMin ? 'text-white/90' : 'text-green-700'">Helps fill our schedule</span>
            </button>
          </div>
        </div>

        <div v-if="mode === 'weekly' && form.slot !== null && plan.length" class="rounded-lg bg-gray-50 border border-gray-200 p-4 text-sm">
          <p class="font-semibold mb-2">Your {{ planOk.length }} lesson{{ planOk.length === 1 ? '' : 's' }}, every {{ WEEKDAYS[weekday] }} at {{ clock(form.slot) }}</p>
          <ul class="flex flex-wrap gap-x-4 gap-y-1">
            <li v-for="p in plan" :key="p.date" :class="p.ok ? '' : 'text-gray-400 line-through'">{{ shortDate(p.date) }}<span v-if="!p.ok"> (not available)</span></li>
          </ul>
        </div>

        <div class="rounded-lg bg-yellow-50 border border-yellow-200 p-4 text-sm text-yellow-900" role="note">
          <p class="font-semibold mb-1">Your lesson time is requested, not guaranteed yet</p>
          <p>We run each pool time once enough families in your area have booked, so every instructor’s day is full. We confirm each month’s schedule about {{ cfg.lead }} days ahead. If we can’t run your time, we’ll offer you another nearby time, or you keep your lesson credit. You’re never charged for a lesson that doesn’t happen. Lessons are {{ LESSON_MINUTES }} minutes; you can change your request up to {{ cutoff }} hours before.</p>
        </div>

        <p v-if="needsWaiver" class="text-amber-900 bg-amber-50 border border-amber-300 rounded p-3" role="alert">This swimmer needs a signed liability waiver before lessons can be booked. <router-link :to="`/client/waiver?swimmer=${form.swimmerId}`" class="underline font-medium">Sign the waiver</router-link></p>
        <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
        <p v-if="success" class="text-green-700" role="status">
          {{ doneCount > 1 ? `${doneCount} weekly lessons requested!` : 'Request received!' }} They show as “pending” until we confirm the schedule and your instructor.
          <router-link to="/client/bookings" class="underline font-medium">View my bookings</router-link>
        </p>
        <button class="btn-primary w-full" :disabled="needsWaiver || submitting || form.slot === null || (mode === 'weekly' && !planOk.length)">{{ submitting ? 'Booking…' : mode === 'weekly' ? `Request ${planOk.length || ''} weekly lesson${planOk.length === 1 ? '' : 's'}` : 'Request this time' }}</button>
      </form>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { cycleMinutes, slotsOn, windowsOn, type HoursRow } from '@/utils/slots'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { addDays, etToIso, todayET } from '@/utils/format'

const LESSON_MINUTES = 30
const display = (t: string) => {
  const [h, m] = t.split(':').map(Number)
  return `${h % 12 || 12}:${String(m).padStart(2, '0')} ${h < 12 ? 'AM' : 'PM'}`
}
const clock = (min: number) => display(`${String(Math.floor(min / 60)).padStart(2, '0')}:${String(min % 60).padStart(2, '0')}`)
const hhmm = (min: number) => `${String(Math.floor(min / 60)).padStart(2, '0')}:${String(min % 60).padStart(2, '0')}`

const auth = useAuthStore()
const siteConfig = useSiteConfigStore()
const cutoff = computed(() => Number((siteConfig.config?.policies as any)?.reschedule_cutoff_hours ?? 24))

const swimmers = ref<any[]>([])
const signedIds = ref<Set<string>>(new Set())
const addresses = ref<any[]>([])
const credits = ref<any[]>([])
const names = ref<Record<string, string>>({})
const loading = ref(true)
const submitting = ref(false)
const error = ref('')
const success = ref(false)
const cfg = reactive({ lead: 30, horizon: 90, buffer: 5, grid: 5, breakOn: false, breakAfter: 240, breakMin: 30, openFrom: '' })
const minDate = computed(() => {
  const byLead = addDays(todayET(), cfg.lead)
  return cfg.openFrom && cfg.openFrom > byLead ? cfg.openFrom : byLead
})
const maxDate = computed(() => addDays(todayET(), cfg.horizon))
const WEEKDAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
const mode = ref<'weekly' | 'once'>('weekly')
const weekday = ref(1)
const weeks = ref(4)
const doneCount = ref(0)
const dowOf = (d: string) => new Date(`${d}T12:00:00`).getDay()
const longDate = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric', year: 'numeric' })
const shortDate = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
const form = reactive<{ swimmerId: string; addressId: string; creditId: string; date: string; slot: number | null }>({ swimmerId: '', addressId: '', creditId: '', date: addDays(todayET(), 30), slot: null })
const hoursRows = ref<HoursRow[]>([])
const slots = ref<{ startMin: number; endMin: number; helps: boolean }[]>([])
const loadingSlots = ref(false)
const zoneOf = (id: string) => addresses.value.find((a) => a.id === id)?.zone_id as string | undefined

const daySlots = (date: string) => slotsOn(hoursRows.value, date, LESSON_MINUTES, cycleMinutes(LESSON_MINUTES, 8, cfg.buffer, cfg.grid), cfg.breakOn ? { after: cfg.breakAfter, minutes: cfg.breakMin } : undefined)

/** First date on or after the earliest bookable day that falls on this weekday */
function firstOn(wd: number): string {
  let d = minDate.value
  for (let i = 0; i < 7 && dowOf(d) !== wd; i++) d = addDays(d, 1)
  return d
}
/** Weekdays on which we have lessons */
const openWeekdays = computed(() => [1, 2, 3, 4, 5, 6, 0].filter((w) => windowsOn(hoursRows.value, firstOn(w)).length))
const chosenAvailable = computed(() => credits.value.find((c) => c.id === form.creditId)?.available ?? 0)
const maxWeeks = computed(() => Math.max(1, Math.min(chosenAvailable.value, Math.floor((new Date(`${maxDate.value}T12:00:00`).getTime() - new Date(`${minDate.value}T12:00:00`).getTime()) / 86400000 / 7) + 1)))
/** One lesson per week at the chosen time; weeks where that time isn't offered are skipped */
const plan = computed(() => {
  if (mode.value !== 'weekly' || form.slot === null) return [] as { date: string; ok: boolean }[]
  const out: { date: string; ok: boolean }[] = []
  for (let i = 0; i < Math.max(1, weeks.value || 1); i++) {
    const date = addDays(form.date, 7 * i)
    if (date > maxDate.value) break
    out.push({ date, ok: daySlots(date).some((x) => x.startMin === form.slot) })
  }
  return out
})
const planOk = computed(() => plan.value.filter((p) => p.ok).slice(0, chosenAvailable.value))

function setMode(m: 'weekly' | 'once') { mode.value = m; success.value = false; error.value = ''; if (m === 'weekly') form.date = firstOn(weekday.value) }
watch(weekday, (w) => { if (mode.value === 'weekly') form.date = firstOn(w) })
watch(maxWeeks, (m) => { if (weeks.value > m) weeks.value = m })

/** The times offered for the chosen pool and date, and which ones help the pool run with no gaps */
async function loadSlots() {
  form.slot = null
  const zone = zoneOf(form.addressId)
  if (!zone || !form.date) { slots.value = []; return }
  loadingSlots.value = true
  const day = daySlots(form.date)
  const { data } = day.length ? await supabase.rpc('pool_slot_counts', { p_zone: zone, p_from: form.date, p_to: form.date }) : { data: [] }
  const counts = new Map<number, number>()
  for (const r of (data ?? []) as any[]) {
    const d = new Date(r.slot_start)
    const et = new Date(d.toLocaleString('en-US', { timeZone: 'America/New_York' }))
    counts.set(et.getHours() * 60 + et.getMinutes(), r.n)
  }
  const top = Math.max(0, ...day.map((s) => counts.get(s.startMin) ?? 0))
  // A time helps when the pool already needs an instructor then but has an open spot in a quieter slot
  slots.value = day.map((s) => ({ startMin: s.startMin, endMin: s.endMin, helps: top > 0 && (counts.get(s.startMin) ?? 0) < top }))
  loadingSlots.value = false
}
watch(() => [form.addressId, form.date], loadSlots)

// A credit is only available if it isn't already spoken for by upcoming bookings
const usableCredits = computed(() => credits.value.filter((c) => c.available > 0))
const needsWaiver = computed(() => !!form.swimmerId && !signedIds.value.has(form.swimmerId))
const blockers = computed(() => {
  const out: { text: string; to: string; action: string }[] = []
  if (!swimmers.value.length) out.push({ text: 'Add a swimmer.', to: '/client/swimmers', action: 'Add swimmer' })
  if (!addresses.value.length) out.push({ text: 'Add the address of your pool.', to: '/client/profile', action: 'Add address' })
  if (!usableCredits.value.length) out.push({ text: 'You have no lesson credits available.', to: '/packages', action: 'Buy lessons' })
  return out
})

async function load() {
  const now = new Date().toISOString()
  const [s, a, c, p, open] = await Promise.all([
    supabase.from('swimmers').select('id, nickname').eq('is_active', true).order('created_at'),
    supabase.from('client_addresses').select('id, label, address_line1, city, is_primary, zone_id').eq('is_active', true).order('is_primary', { ascending: false }),
    supabase.from('client_credits').select('id, package_id, remaining_lessons, expires_at').gt('remaining_lessons', 0).order('purchased_at'),
    supabase.from('packages').select('id, name'),
    supabase.from('bookings').select('credit_id').in('status', ['pending', 'confirmed']).gte('scheduled_start', now),
  ])
  swimmers.value = s.data ?? []
  {
    const [sg, cv] = await Promise.all([supabase.from('waiver_signatures').select('swimmer_id, waiver_version'), supabase.from('waiver_versions').select('version, requires_resign')])
    const need = Math.max(1, ...((cv.data ?? []).filter((v: any) => v.requires_resign).map((v: any) => v.version)))
    signedIds.value = (cv.data ?? []).length ? new Set((sg.data ?? []).filter((x: any) => x.waiver_version >= need).map((x: any) => x.swimmer_id)) : new Set((s.data ?? []).map((x: any) => x.id))
  }
  addresses.value = a.data ?? []
  names.value = Object.fromEntries((p.data ?? []).map((x: any) => [x.id, x.name]))
  const held: Record<string, number> = {}
  for (const b of open.data ?? []) held[(b as any).credit_id] = (held[(b as any).credit_id] ?? 0) + 1
  credits.value = (c.data ?? [])
    .filter((x: any) => !x.expires_at || new Date(x.expires_at) > new Date())
    .map((x: any) => ({ ...x, available: x.remaining_lessons - (held[x.id] ?? 0) }))
  form.swimmerId = swimmers.value[0]?.id ?? ''
  form.addressId = addresses.value[0]?.id ?? ''
  form.creditId = usableCredits.value[0]?.id ?? ''
  const [conf, hrs] = await Promise.all([supabase.rpc('pool_config'), supabase.from('operating_hours').select('start_date, end_date, weekday, open_time, close_time')])
  const pc: any = conf.data ?? {}
  cfg.lead = Number(pc.min_booking_lead_days ?? 30); cfg.horizon = Number(pc.max_booking_days ?? 90)
  cfg.buffer = Number(pc.buffer_minutes ?? 5); cfg.grid = Number(pc.start_grid_minutes ?? 5)
  cfg.openFrom = typeof pc.bookings_open_from === 'string' ? pc.bookings_open_from : ''
  cfg.breakOn = !!pc.break_rule?.enabled; cfg.breakAfter = Number(pc.break_rule?.after_minutes ?? 240); cfg.breakMin = Number(pc.break_rule?.minutes ?? 30)
  hoursRows.value = (hrs.data ?? []) as HoursRow[]
  // Start on the first open day at or after the earliest bookable date
  let d = minDate.value
  for (let i = 0; i < 21 && !windowsOn(hoursRows.value, d).length; i++) d = addDays(d, 1)
  form.date = d
  const days = openWeekdays.value
  weekday.value = days.includes(dowOf(d)) ? dowOf(d) : (days[0] ?? 1)
  weeks.value = Math.max(1, Math.min(4, maxWeeks.value))
  if (mode.value === 'weekly') form.date = firstOn(weekday.value)
  loading.value = false
  await loadSlots()
}

async function submit() {
  error.value = ''; success.value = false
  if (!auth.user) return
  const address = addresses.value.find((a) => a.id === form.addressId)
  const credit = credits.value.find((c) => c.id === form.creditId)
  if (!address || !credit) { error.value = 'Please choose a pool and a credit.'; return }

  if (form.slot === null) { error.value = 'Please pick a time.'; return }

  const { data: zoneRow } = await supabase.from('client_addresses').select('zone_id').eq('id', address.id).single()
  const dates = mode.value === 'weekly' ? planOk.value.map((p) => p.date) : [form.date]
  if (!dates.length) { error.value = 'None of those weeks has that time available.'; return }
  const rows = dates.map((d) => {
    const start = etToIso(d, hhmm(form.slot as number))
    return {
      client_id: auth.user!.id, swimmer_id: form.swimmerId, address_id: address.id, credit_id: credit.id,
      package_id: credit.package_id, zone_id: zoneRow?.zone_id, status: 'pending', scheduled_start: start,
      scheduled_end: new Date(new Date(start).getTime() + LESSON_MINUTES * 60000).toISOString(),
    }
  })
  submitting.value = true
  const { error: err } = await supabase.from('bookings').insert(rows)
  submitting.value = false
  if (err) { error.value = err.message; return }
  doneCount.value = rows.length
  success.value = true
  await load()
}

onMounted(async () => {
  siteConfig.fetchConfig().catch(() => {})
  await load()
})
</script>

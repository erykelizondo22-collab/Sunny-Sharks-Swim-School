<template>
  <div class="max-w-2xl">
    <h1 class="text-3xl font-bold mb-1">Book a lesson</h1>
    <p class="text-gray-600 mb-8">Pick a swimmer, your pool and a time. Times are set up for your area so your instructor can go from one family to the next without waiting around.</p>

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
            <option v-for="c in usableCredits" :key="c.id" :value="c.id">{{ names[c.package_id] ?? c.package_id }} — {{ c.available }} available</option>
          </select>
        </div>
        <div>
          <label class="label" for="bk-d">Date</label>
          <input id="bk-d" v-model="form.date" type="date" class="input max-w-xs" :min="minDate" :max="maxDate" required />
          <p class="text-xs text-gray-500 mt-1">Book at least {{ cfg.lead }} days ahead so we can confirm your instructor.</p>
        </div>
        <div>
          <p class="label" id="bk-t-label">Time (Eastern)</p>
          <p v-if="loadingSlots" class="text-sm text-gray-500">Loading times…</p>
          <p v-else-if="!slots.length" class="text-sm text-yellow-800">We don’t have lessons in your area on that day. Please pick another date.</p>
          <div v-else class="flex flex-wrap gap-2" role="radiogroup" aria-labelledby="bk-t-label">
            <button v-for="sl in slots" :key="sl.startMin" type="button" role="radio" :aria-checked="form.slot === sl.startMin"
              class="rounded-lg border px-4 py-2 text-sm text-left" :class="form.slot === sl.startMin ? 'border-primary bg-primary text-white' : 'border-gray-300 hover:border-primary'"
              @click="form.slot = sl.startMin">
              <span class="font-medium">{{ clock(sl.startMin) }}</span>
              <span v-if="sl.helps" class="block text-xs" :class="form.slot === sl.startMin ? 'text-white/90' : 'text-green-700'">Helps fill our schedule</span>
            </button>
          </div>
        </div>

        <div class="rounded-lg bg-yellow-50 border border-yellow-200 p-4 text-sm text-yellow-900" role="note">
          <p class="font-semibold mb-1">Your lesson time is requested, not guaranteed yet</p>
          <p>We run each pool time once enough families in your area have booked, so every instructor’s day is full. We confirm each month’s schedule about {{ cfg.lead }} days ahead. If we can’t run your time, we’ll offer you another nearby time, or you keep your lesson credit. You’re never charged for a lesson that doesn’t happen. Lessons are {{ LESSON_MINUTES }} minutes; you can change your request up to {{ cutoff }} hours before.</p>
        </div>

        <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
        <p v-if="success" class="text-green-700" role="status">
          Request received! It shows as “pending” until we confirm the schedule and your instructor.
          <router-link to="/client/bookings" class="underline font-medium">View my bookings</router-link>
        </p>
        <button class="btn-primary w-full" :disabled="submitting || form.slot === null">{{ submitting ? 'Booking…' : 'Request this time' }}</button>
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
const addresses = ref<any[]>([])
const credits = ref<any[]>([])
const names = ref<Record<string, string>>({})
const loading = ref(true)
const submitting = ref(false)
const error = ref('')
const success = ref(false)
const cfg = reactive({ lead: 30, horizon: 90, buffer: 5, grid: 5, breakOn: false, breakAfter: 240, breakMin: 30 })
const minDate = computed(() => addDays(todayET(), cfg.lead))
const maxDate = computed(() => addDays(todayET(), cfg.horizon))
const form = reactive<{ swimmerId: string; addressId: string; creditId: string; date: string; slot: number | null }>({ swimmerId: '', addressId: '', creditId: '', date: addDays(todayET(), 30), slot: null })
const hoursRows = ref<HoursRow[]>([])
const slots = ref<{ startMin: number; endMin: number; helps: boolean }[]>([])
const loadingSlots = ref(false)
const zoneOf = (id: string) => addresses.value.find((a) => a.id === id)?.zone_id as string | undefined

/** The times offered for the chosen pool and date, and which ones help the pool run with no gaps */
async function loadSlots() {
  form.slot = null
  const zone = zoneOf(form.addressId)
  if (!zone || !form.date) { slots.value = []; return }
  loadingSlots.value = true
  const cycle = cycleMinutes(LESSON_MINUTES, 8, cfg.buffer, cfg.grid)
  const day = slotsOn(hoursRows.value, form.date, LESSON_MINUTES, cycle, cfg.breakOn ? { after: cfg.breakAfter, minutes: cfg.breakMin } : undefined)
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
  cfg.breakOn = !!pc.break_rule?.enabled; cfg.breakAfter = Number(pc.break_rule?.after_minutes ?? 240); cfg.breakMin = Number(pc.break_rule?.minutes ?? 30)
  hoursRows.value = (hrs.data ?? []) as HoursRow[]
  // Start on the first open day at or after the earliest bookable date
  let d = minDate.value
  for (let i = 0; i < 21 && !windowsOn(hoursRows.value, d).length; i++) d = addDays(d, 1)
  form.date = d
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
  const start = etToIso(form.date, hhmm(form.slot))
  const end = new Date(new Date(start).getTime() + LESSON_MINUTES * 60000).toISOString()

  const { data: zoneRow } = await supabase.from('client_addresses').select('zone_id').eq('id', address.id).single()
  submitting.value = true
  const { error: err } = await supabase.from('bookings').insert({
    client_id: auth.user.id, swimmer_id: form.swimmerId, address_id: address.id, credit_id: credit.id,
    package_id: credit.package_id, zone_id: zoneRow?.zone_id, status: 'pending', scheduled_start: start, scheduled_end: end,
  })
  submitting.value = false
  if (err) { error.value = err.message; return }
  success.value = true
  await loadSlots()
}

onMounted(async () => {
  siteConfig.fetchConfig().catch(() => {})
  await load()
})
</script>

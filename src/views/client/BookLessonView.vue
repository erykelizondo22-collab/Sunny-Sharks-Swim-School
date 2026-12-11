<template>
  <div class="max-w-2xl">
    <h1 class="text-3xl font-bold mb-1">Book a lesson</h1>
    <p class="text-gray-600 mb-8">Pick a swimmer, a pool and a two-hour window when you’re free. We’ll choose the exact start time inside it so your instructor can come straight from a nearby lesson, then confirm it with you.</p>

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
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="bk-d">Date</label><input id="bk-d" v-model="form.date" type="date" class="input" :min="minDate" required /></div>
          <div>
            <label class="label" for="bk-t">I’m free between (Eastern)</label>
            <select id="bk-t" v-model="form.time" class="input" required>
              <option v-for="t in SLOTS" :key="t" :value="t">{{ display(t) }} – {{ display(plus(t, WINDOW_MINUTES)) }}</option>
            </select>
          </div>
        </div>
        <p class="text-sm text-gray-500">Lessons are {{ LESSON_MINUTES }} minutes and will start somewhere inside your window. Times are Eastern. You can change your window up to {{ cutoff }} hours before the lesson.</p>

        <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
        <p v-if="success" class="text-green-700" role="status">
          Request received! It shows as “pending” until we pick your exact start time and instructor.
          <router-link to="/client/bookings" class="underline font-medium">View my bookings</router-link>
        </p>
        <button class="btn-primary w-full" :disabled="submitting">{{ submitting ? 'Booking…' : 'Request this time' }}</button>
      </form>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { addDays, etToIso, todayET } from '@/utils/format'

const LESSON_MINUTES = 30
const WINDOW_MINUTES = 120
const SLOTS: string[] = []
for (let m = 8 * 60; m <= 17 * 60; m += 30) SLOTS.push(`${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`)
const plus = (t: string, mins: number) => { const [h, m] = t.split(':').map(Number); const x = h * 60 + m + mins; return `${String(Math.floor(x / 60)).padStart(2, '0')}:${String(x % 60).padStart(2, '0')}` }
const display = (t: string) => {
  const [h, m] = t.split(':').map(Number)
  return `${h % 12 || 12}:${String(m).padStart(2, '0')} ${h < 12 ? 'AM' : 'PM'}`
}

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
const minDate = addDays(todayET(), 1)
const form = reactive({ swimmerId: '', addressId: '', creditId: '', date: minDate, time: '09:00' })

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
    supabase.from('client_addresses').select('id, label, address_line1, city, is_primary').eq('is_active', true).order('is_primary', { ascending: false }),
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
  loading.value = false
}

async function submit() {
  error.value = ''; success.value = false
  if (!auth.user) return
  const address = addresses.value.find((a) => a.id === form.addressId)
  const credit = credits.value.find((c) => c.id === form.creditId)
  if (!address || !credit) { error.value = 'Please choose a pool and a credit.'; return }

  const start = etToIso(form.date, form.time)
  if (new Date(start).getTime() <= Date.now() + 60 * 60 * 1000) { error.value = 'Please choose a time in the future.'; return }
  const end = new Date(new Date(start).getTime() + LESSON_MINUTES * 60000).toISOString()
  const windowEnd = new Date(new Date(start).getTime() + WINDOW_MINUTES * 60000).toISOString()

  const { data: zoneRow } = await supabase.from('client_addresses').select('zone_id').eq('id', address.id).single()
  submitting.value = true
  const { error: err } = await supabase.from('bookings').insert({
    client_id: auth.user.id, swimmer_id: form.swimmerId, address_id: address.id, credit_id: credit.id,
    package_id: credit.package_id, zone_id: zoneRow?.zone_id, status: 'pending', scheduled_start: start, scheduled_end: end, window_start: start, window_end: windowEnd,
  })
  submitting.value = false
  if (err) { error.value = err.message; return }
  success.value = true
  await load()
}

onMounted(async () => {
  siteConfig.fetchConfig().catch(() => {})
  await load()
})
</script>

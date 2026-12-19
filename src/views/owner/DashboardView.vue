<template>
  <div class="space-y-8">
    <header class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <h1 class="text-3xl font-bold">Dashboard</h1>
        <p class="text-gray-500">{{ todayLabel }}</p>
      </div>
      <div class="flex flex-wrap gap-2">
        <router-link to="/owner/lessons" class="btn-primary px-4 py-2">Add a lesson</router-link>
        <router-link to="/owner/seats" class="btn-outline px-4 py-2">Seats</router-link>
        <router-link to="/owner/payroll" class="btn-outline px-4 py-2">Payroll</router-link>
      </div>
    </header>
    <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>

    <section v-if="todo.length" class="card p-5 border-accent-300" aria-label="Needs your attention">
      <h2 class="font-semibold text-lg mb-2">Needs your attention</h2>
      <ul class="divide-y divide-gray-100">
        <li v-for="t in todo" :key="t.text"><router-link :to="t.to" class="flex items-center justify-between gap-3 py-2 text-primary hover:underline"><span>{{ t.text }}</span><span aria-hidden="true">→</span></router-link></li>
      </ul>
    </section>
    <p v-else-if="loaded" class="card p-4 text-gray-600">All clear. Nothing needs your attention right now.</p>

    <div class="grid grid-cols-2 lg:grid-cols-4 gap-4">
      <div class="card p-5"><p class="text-sm text-gray-500">Lessons today</p><p class="text-3xl font-bold mt-1">{{ stats.today }}</p></div>
      <div class="card p-5"><p class="text-sm text-gray-500">Next 7 days</p><p class="text-3xl font-bold mt-1">{{ stats.week }}</p></div>
      <router-link to="/owner/clients" class="card p-5 block"><p class="text-sm text-gray-500">Clients</p><p class="text-3xl font-bold mt-1">{{ stats.clients }}</p></router-link>
      <router-link to="/owner/seats" class="card p-5 block"><p class="text-sm text-gray-500">On the waitlist</p><p class="text-3xl font-bold mt-1">{{ stats.waitlist }}</p></router-link>
    </div>

    <div class="grid lg:grid-cols-5 gap-6">
      <section class="card p-6 lg:col-span-2">
        <div class="flex items-center justify-between mb-4"><h2 class="font-semibold text-lg">Last 30 days</h2><router-link to="/owner/payouts" class="text-sm text-primary hover:underline">Details →</router-link></div>
        <dl v-if="owner.payouts" class="space-y-3">
          <div class="flex justify-between"><dt class="text-gray-500">Lessons</dt><dd class="font-semibold">{{ owner.totalLessons }}</dd></div>
          <div class="flex justify-between"><dt class="text-gray-500">Revenue</dt><dd class="font-semibold">{{ money(owner.totalRevenue) }}</dd></div>
          <div class="flex justify-between"><dt class="text-gray-500">Card fees</dt><dd class="font-semibold">{{ money(owner.totalCardFees) }}</dd></div>
          <div class="flex justify-between"><dt class="text-gray-500">Instructor pay</dt><dd class="font-semibold">{{ money(owner.totalInstructorPay + owner.totalMileagePay) }}</dd></div>
          <div class="flex justify-between border-t border-gray-100 pt-3"><dt class="font-medium">Net margin</dt><dd class="text-xl font-bold">{{ money(owner.netMargin) }}</dd></div>
        </dl>
        <p v-else class="text-gray-500">Loading…</p>
      </section>

      <section class="card p-6 lg:col-span-3">
        <div class="flex items-center justify-between mb-4"><h2 class="font-semibold text-lg">Next 7 days</h2><router-link to="/owner/lessons" class="text-sm text-primary hover:underline">All lessons →</router-link></div>
        <p v-if="!upcoming.length" class="text-gray-600">No lessons scheduled.</p>
        <ul class="divide-y divide-gray-100">
          <li v-for="b in upcoming" :key="b.id" class="flex flex-wrap items-center justify-between gap-2 py-2.5">
            <span><span class="font-medium">{{ fmtDateTime(b.scheduled_start) }}</span> <span class="text-gray-600">· {{ b.swimmer?.nickname }} · {{ b.address?.city }}</span></span>
            <span :class="b.instructor_id ? 'badge-primary' : 'badge-warning'">{{ b.instructor_id ? 'Assigned' : 'Needs instructor' }}</span>
          </li>
        </ul>
      </section>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useOwnerStore } from '@/stores/owner'
import { addDays, etToIso, fmtDateTime, money, todayET } from '@/utils/format'

const owner = useOwnerStore()
const stats = reactive({ today: 0, week: 0, clients: 0, credAlerts: 0, owed: 0, soon: 0, avail: 0, waitlist: 0 })
const loaded = ref(false)
const todayLabel = new Date().toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric', timeZone: 'America/New_York' })
const todo = computed(() => {
  const l: { text: string; to: string }[] = []
  const n = (c: number, one: string, many: string) => `${c} ${c === 1 ? one : many}`
  if (stats.soon) l.push({ text: `${n(stats.soon, 'lesson in the next 30 days has', 'lessons in the next 30 days have')} no instructor. Assign one to the seat.`, to: '/owner/seats' })
  if (stats.waitlist) l.push({ text: `${n(stats.waitlist, 'family is', 'families are')} on the waitlist with no open times`, to: '/owner/seats' })
  if (stats.avail) l.push({ text: `${n(stats.avail, 'instructor is', 'instructors are')} waiting for availability approval`, to: '/owner/availability' })
  if (stats.credAlerts) l.push({ text: `${n(stats.credAlerts, 'credential is', 'credentials are')} expired or expiring within 30 days`, to: '/owner/instructors' })
  if (stats.owed > 0) l.push({ text: `${money(stats.owed)} is owed to instructors and not yet paid`, to: '/owner/payroll' })
  return l
})
const upcoming = ref<any[]>([])
const error = ref('')

onMounted(async () => {
  const today = todayET()
  const dayStart = etToIso(today, '00:00')
  const dayEnd = etToIso(addDays(today, 1), '00:00')
  const weekEnd = etToIso(addDays(today, 8), '00:00')
  const monthEnd = etToIso(addDays(today, 31), '00:00')
  const now = new Date().toISOString()

  const [wk, td, cl, cr, up, owed, soon, av, wl] = await Promise.all([
    supabase.from('bookings').select('id', { count: 'exact', head: true }).in('status', ['pending', 'confirmed']).gte('scheduled_start', now).lt('scheduled_start', weekEnd),
    supabase.from('bookings').select('id', { count: 'exact', head: true }).in('status', ['pending', 'confirmed', 'completed']).gte('scheduled_start', dayStart).lt('scheduled_start', dayEnd),
    supabase.from('profiles').select('id', { count: 'exact', head: true }).eq('role', 'client'),
    supabase.from('instructor_credentials').select('id', { count: 'exact', head: true }).lte('expiry_date', addDays(today, 30)),
    supabase.from('bookings').select('id, instructor_id, scheduled_start, swimmer:swimmers(nickname), address:client_addresses(city)').in('status', ['pending', 'confirmed']).gte('scheduled_start', now).lt('scheduled_start', weekEnd).order('scheduled_start').limit(20),
    supabase.from('lesson_logs').select('instructor_pay_cents, mileage_pay_cents').is('payment_id', null),
    supabase.from('bookings').select('id', { count: 'exact', head: true }).is('instructor_id', null).in('status', ['pending', 'confirmed']).gte('scheduled_start', now).lt('scheduled_start', monthEnd),
    supabase.from('instructor_availability_months').select('instructor_id', { count: 'exact', head: true }).eq('status', 'submitted'),
    supabase.from('waitlist').select('id', { count: 'exact', head: true }).eq('status', 'waiting'),
  ])
  const err = wk.error ?? td.error ?? cl.error ?? cr.error ?? up.error
  if (err) error.value = err.message
  stats.week = wk.count ?? 0; stats.waitlist = wl.count ?? 0; stats.today = td.count ?? 0; stats.clients = cl.count ?? 0; stats.credAlerts = cr.count ?? 0
  stats.soon = soon.count ?? 0; stats.avail = av.count ?? 0
  upcoming.value = up.data ?? []
  stats.owed = (owed.data ?? []).reduce((n: number, r: any) => n + (r.instructor_pay_cents ?? 0) + (r.mileage_pay_cents ?? 0), 0)
  loaded.value = true
  owner.fetchPayoutsForPeriod('month').catch(() => {})
})
</script>

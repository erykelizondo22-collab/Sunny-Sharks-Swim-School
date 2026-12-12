<template>
  <div>
    <h1 class="text-3xl font-bold mb-2">Owner dashboard</h1>
    <p class="text-gray-600 mb-8">What needs your attention today.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>

    <section v-if="todo.length" class="card p-5 mb-6 border-accent-300" aria-label="Needs your attention">
      <h2 class="font-semibold text-lg mb-2">Needs your attention</h2>
      <ul class="space-y-1.5">
        <li v-for="t in todo" :key="t.text"><router-link :to="t.to" class="text-primary hover:underline">{{ t.text }} →</router-link></li>
      </ul>
    </section>
    <div class="grid sm:grid-cols-2 lg:grid-cols-5 gap-4 mb-10">
      <router-link to="/owner/routes" class="card p-5 block">
        <p class="text-sm text-gray-500">Lessons needing an instructor</p>
        <p class="text-3xl font-bold mt-1" :class="stats.unassigned ? 'text-accent-600' : ''">{{ stats.unassigned }}</p>
      </router-link>
      <div class="card p-5"><p class="text-sm text-gray-500">Lessons today</p><p class="text-3xl font-bold mt-1">{{ stats.today }}</p></div>
      <router-link to="/owner/payroll" class="card p-5 block"><p class="text-sm text-gray-500">Owed to instructors (unpaid)</p><p class="text-3xl font-bold mt-1">{{ money(stats.owed) }}</p></router-link>
      <router-link to="/owner/clients" class="card p-5 block"><p class="text-sm text-gray-500">Clients</p><p class="text-3xl font-bold mt-1">{{ stats.clients }}</p></router-link>
      <router-link to="/owner/instructors" class="card p-5 block">
        <p class="text-sm text-gray-500">Credentials expired / expiring (30 days)</p>
        <p class="text-3xl font-bold mt-1" :class="stats.credAlerts ? 'text-red-600' : ''">{{ stats.credAlerts }}</p>
      </router-link>
    </div>

    <div class="grid lg:grid-cols-2 gap-6 mb-10">
      <section class="card p-6">
        <div class="flex items-center justify-between mb-4"><h2 class="font-semibold text-lg">Last 30 days</h2><router-link to="/owner/payouts" class="text-sm text-primary hover:underline">Payouts →</router-link></div>
        <dl v-if="owner.payouts" class="grid grid-cols-2 gap-4">
          <div><dt class="text-sm text-gray-500">Lessons</dt><dd class="text-2xl font-bold">{{ owner.totalLessons }}</dd></div>
          <div><dt class="text-sm text-gray-500">Revenue</dt><dd class="text-2xl font-bold">{{ money(owner.totalRevenue) }}</dd></div>
          <div><dt class="text-sm text-gray-500">Card fees</dt><dd class="text-2xl font-bold">{{ money(owner.totalCardFees) }}</dd></div>
          <div><dt class="text-sm text-gray-500">Instructor pay</dt><dd class="text-2xl font-bold">{{ money(owner.totalInstructorPay + owner.totalMileagePay) }}</dd></div>
          <div><dt class="text-sm text-gray-500">Net margin</dt><dd class="text-2xl font-bold">{{ money(owner.netMargin) }}</dd></div>
        </dl>
        <p v-else class="text-gray-500">Loading…</p>
      </section>

      <section class="card p-6">
        <h2 class="font-semibold text-lg mb-4">Quick actions</h2>
        <div class="grid grid-cols-2 gap-3">
          <router-link to="/owner/lessons" class="btn-outline">Add a lesson</router-link>
          <router-link to="/owner/routes" class="btn-outline">Plan routes</router-link>
          <router-link to="/owner/payroll" class="btn-outline">Run payroll</router-link>
          <router-link to="/owner/zones" class="btn-outline">Add / remove zones</router-link>
          <router-link to="/owner/content" class="btn-outline">Edit site content</router-link>
          <router-link to="/owner/content" class="btn-outline">Add a promo or banner</router-link>
          <router-link to="/owner/media" class="btn-outline">Change photos</router-link>
          <router-link to="/owner/theme" class="btn-outline">Colors & fonts</router-link>
          <router-link to="/owner/packages" class="btn-outline">Edit prices</router-link>
          <router-link to="/" class="btn-outline">View public site</router-link>
        </div>
      </section>
    </div>

    <section>
      <h2 class="font-semibold text-lg mb-3">Next 7 days</h2>
      <p v-if="!upcoming.length" class="text-gray-600">No lessons scheduled.</p>
      <ul class="space-y-2">
        <li v-for="b in upcoming" :key="b.id" class="card p-4 flex flex-wrap items-center justify-between gap-2">
          <span>{{ fmtDateTime(b.scheduled_start) }} · {{ b.swimmer?.nickname }} · {{ b.address?.city }}</span>
          <span :class="b.instructor_id ? 'badge-primary' : 'badge-warning'">{{ b.instructor_id ? 'Assigned' : 'Unassigned' }}</span>
        </li>
      </ul>
    </section>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useOwnerStore } from '@/stores/owner'
import { addDays, etToIso, fmtDateTime, money, todayET } from '@/utils/format'

const owner = useOwnerStore()
const stats = reactive({ unassigned: 0, today: 0, clients: 0, credAlerts: 0, owed: 0, soon: 0, avail: 0 })
const todo = computed(() => {
  const l: { text: string; to: string }[] = []
  const n = (c: number, one: string, many: string) => `${c} ${c === 1 ? one : many}`
  if (stats.soon) l.push({ text: `${n(stats.soon, 'lesson in the next 7 days has', 'lessons in the next 7 days have')} no instructor`, to: '/owner/routes?tab=draft' })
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
  const now = new Date().toISOString()

  const [un, td, cl, cr, up, owed, soon, av] = await Promise.all([
    supabase.from('bookings').select('id', { count: 'exact', head: true }).is('instructor_id', null).in('status', ['pending', 'confirmed']).gte('scheduled_start', now),
    supabase.from('bookings').select('id', { count: 'exact', head: true }).in('status', ['pending', 'confirmed', 'completed']).gte('scheduled_start', dayStart).lt('scheduled_start', dayEnd),
    supabase.from('profiles').select('id', { count: 'exact', head: true }).eq('role', 'client'),
    supabase.from('instructor_credentials').select('id', { count: 'exact', head: true }).lte('expiry_date', addDays(today, 30)),
    supabase.from('bookings').select('id, instructor_id, scheduled_start, swimmer:swimmers(nickname), address:client_addresses(city)').in('status', ['pending', 'confirmed']).gte('scheduled_start', now).lt('scheduled_start', weekEnd).order('scheduled_start').limit(20),
    supabase.from('lesson_logs').select('instructor_pay_cents, mileage_pay_cents').is('payment_id', null),
    supabase.from('bookings').select('id', { count: 'exact', head: true }).is('instructor_id', null).in('status', ['pending', 'confirmed']).gte('scheduled_start', now).lt('scheduled_start', weekEnd),
    supabase.from('instructor_availability_months').select('instructor_id', { count: 'exact', head: true }).eq('status', 'submitted'),
  ])
  const err = un.error ?? td.error ?? cl.error ?? cr.error ?? up.error
  if (err) error.value = err.message
  stats.unassigned = un.count ?? 0; stats.today = td.count ?? 0; stats.clients = cl.count ?? 0; stats.credAlerts = cr.count ?? 0
  stats.soon = soon.count ?? 0; stats.avail = av.count ?? 0
  upcoming.value = up.data ?? []
  stats.owed = (owed.data ?? []).reduce((n: number, r: any) => n + (r.instructor_pay_cents ?? 0) + (r.mileage_pay_cents ?? 0), 0)
  owner.fetchPayoutsForPeriod('month').catch(() => {})
})
</script>

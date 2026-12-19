<template>
  <div>
    <div class="flex flex-wrap items-center justify-between gap-4 mb-8">
      <div>
        <h1 class="text-3xl font-bold">Welcome{{ firstName ? `, ${firstName}` : '' }}</h1>
        <p class="text-gray-600">Your lessons, credits and swimmers at a glance.</p>
      </div>
      <router-link to="/packages" class="btn-primary">Buy lessons</router-link>
    </div>

    <p v-if="store.error" class="text-red-600 mb-6" role="alert">{{ store.error }}</p>
    <p v-if="store.loading && !store.dashboard" class="text-gray-500">Loading…</p>

    <div v-if="store.dashboard" class="space-y-10">
      <section>
        <h2 class="text-xl font-semibold mb-4">Lesson credits</h2>
        <p v-if="!store.dashboard.credits.length" class="text-gray-600">
          No active credits yet. <router-link to="/packages" class="text-primary hover:underline">Choose a package</router-link> to get started.
        </p>
        <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
          <div v-for="c in store.dashboard.credits" :key="c.id" class="card p-6">
            <p class="font-medium">{{ c.packageName }}</p>
            <p class="text-3xl font-bold text-primary mt-2">{{ Math.max(0, c.remainingLessons - (heldByCredit[c.id] ?? 0)) }}<span class="text-base text-gray-500 font-normal"> / {{ c.totalLessons }} left to book</span></p>
            <p v-if="waitingIds.has(c.id)" class="text-sm text-yellow-800 mt-1 font-medium">Waiting for payment. You can book once we receive it. <router-link to="/client/credits" class="underline">Pay now by card</router-link></p>
            <p v-if="heldByCredit[c.id]" class="text-sm text-gray-500 mt-1">{{ heldByCredit[c.id] }} already booked</p>
            <p v-if="c.expiresAt" class="text-sm text-gray-500 mt-1">Expires {{ formatDate(c.expiresAt) }}</p>
          </div>
          <router-link to="/client/bookings" class="card p-6 block border-yellow-300 bg-yellow-50/50">
            <p class="font-medium">Pending lessons</p>
            <p class="text-3xl font-bold text-yellow-800 mt-2">{{ pendingCount }}<span class="text-base text-gray-500 font-normal"> booked</span></p>
            <p class="text-sm text-gray-600 mt-1">{{ pendingCount ? (nextPending ? `Next: ${formatDateTime(nextPending)}` : '') : 'Nothing booked yet.' }}</p>
          </router-link>
        </div>
      </section>

      <section>
        <h2 class="text-xl font-semibold mb-4">Upcoming lessons</h2>
        <p v-if="!store.dashboard.upcomingBookings.length" class="text-gray-600">Nothing scheduled yet.</p>
        <ul class="space-y-3">
          <li v-for="b in store.dashboard.upcomingBookings" :key="b.id" class="card p-5 flex flex-wrap items-center justify-between gap-3">
            <div>
              <p class="font-medium">{{ formatDateTime(b.scheduledStart) }}</p>
              <p class="text-sm text-gray-600">
                {{ b.swimmer.nickname }} · {{ b.address.label }}, {{ b.address.city }}
                <span v-if="b.instructor?.fullName"> · with {{ b.instructor.fullName }}</span>
              </p>
            </div>
            <span :class="b.status === 'confirmed' ? 'badge-success' : 'badge-warning'">{{ b.status }}</span>
          </li>
        </ul>
      </section>

      <section>
        <h2 class="text-xl font-semibold mb-4">Swimmers</h2>
        <p v-if="!store.dashboard.swimmers.length" class="text-gray-600">No swimmers added yet.</p>
        <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
          <div v-for="s in store.dashboard.swimmers" :key="s.id" class="card p-5">
            <p class="font-medium">{{ s.nickname }}</p>
            <p class="text-sm text-gray-600">{{ s.ageGroup }} · {{ s.skillLevel.replace('_', ' ') }}</p>
          </div>
        </div>
      </section>

      <section>
        <h2 class="text-xl font-semibold mb-4">Recent progress</h2>
        <p v-if="!store.dashboard.recentLogs.length" class="text-gray-600">Lesson notes will appear here after each lesson.</p>
        <ul class="space-y-3">
          <li v-for="l in store.dashboard.recentLogs" :key="l.id" class="card p-5">
            <p class="font-medium">{{ l.date ? formatDate(l.date) : '' }} · {{ l.status.replace('_', ' ') }}</p>
            <p v-if="l.skillsCovered?.length" class="text-sm text-gray-600 mt-1">Skills: {{ l.skillsCovered.join(', ') }}</p>
            <p v-if="l.progressNotes" class="text-gray-700 mt-2">{{ l.progressNotes }}</p>
            <p v-if="l.nextFocus" class="text-sm text-primary mt-2">Next focus: {{ l.nextFocus }}</p>
          </li>
        </ul>
      </section>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useClientStore } from '@/stores/client'
import { useAuthStore } from '@/stores/auth'

const store = useClientStore()
const authStore = useAuthStore()

const firstName = computed(() => authStore.user?.full_name?.split(' ')[0] ?? '')

const TZ = 'America/New_York'
const formatDate = (iso: string) =>
  new Date(iso).toLocaleDateString('en-US', { timeZone: TZ, month: 'short', day: 'numeric', year: 'numeric' })
const formatDateTime = (iso: string) =>
  new Date(iso).toLocaleString('en-US', { timeZone: TZ, weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })

// Lessons already booked and not yet taught. Each one holds a credit from the moment it is booked.
const heldByCredit = ref<Record<string, number>>({})
const pendingCount = ref(0)
const waitingIds = ref<Set<string>>(new Set())
const nextPending = ref<string | null>(null)
async function loadPending() {
  const { data } = await supabase.from('bookings').select('credit_id, scheduled_start').in('status', ['pending', 'confirmed']).gte('scheduled_end', new Date().toISOString()).order('scheduled_start')
  const m: Record<string, number> = {}
  for (const b of data ?? []) m[(b as any).credit_id] = (m[(b as any).credit_id] ?? 0) + 1
  heldByCredit.value = m
  pendingCount.value = (data ?? []).length
  nextPending.value = (data ?? [])[0]?.scheduled_start ?? null
  const hu = await supabase.rpc('credit_needs_payment', { p_credit_status: 'unpaid' })
  if (hu.data !== false) {
    const un = await supabase.from('client_credits').select('id').eq('payment_status', 'unpaid')
    waitingIds.value = new Set((un.data ?? []).map((x: any) => x.id))
  }
}

onMounted(() => {
  store.fetchDashboard().catch(() => {})
  loadPending().catch(() => {})
})
</script>

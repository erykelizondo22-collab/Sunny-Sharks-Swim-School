<template>
  <div>
    <div class="flex flex-wrap items-center justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Lesson credits</h1>
        <p class="text-gray-600">One credit is used each time a lesson is completed.</p>
      </div>
      <router-link to="/packages" class="btn-primary">Buy more lessons</router-link>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <div v-else>
      <div class="grid sm:grid-cols-2 gap-4 mb-8 max-w-xl">
        <div class="card p-6">
          <p class="text-sm text-gray-500">Lessons left to book</p>
          <p class="text-4xl font-bold text-primary">{{ leftToBook }}</p>
        </div>
        <router-link to="/client/bookings" class="card p-6 block border-yellow-300 bg-yellow-50/50">
          <p class="text-sm text-gray-500">Pending lessons</p>
          <p class="text-4xl font-bold text-yellow-800">{{ pendingTotal }}</p>
          <p class="text-xs text-gray-500 mt-1">Booked, not taught yet</p>
        </router-link>
      </div>

      <p v-if="credits.some(waiting)" class="mb-6 rounded-lg border border-yellow-300 bg-yellow-50 p-4 text-sm text-yellow-900" role="note">A package is waiting for payment. You can book its lessons as soon as we have received it. Bookings are not guaranteed until your package is paid in full. If payment has not been received, we may release or reassign the times you reserved.</p>

      <p v-if="!credits.length" class="text-gray-600">No credits yet. <router-link to="/packages" class="text-primary hover:underline">Choose a package</router-link> to get started.</p>

      <ul class="space-y-4">
        <li v-for="c in credits" :key="c.id" class="card p-5" :class="c.remaining_lessons === 0 || isExpired(c) ? 'opacity-70' : ''">
          <div class="flex flex-wrap items-center justify-between gap-2">
            <p class="font-semibold">{{ c.metadata?.source === 'referral' ? 'Free referral lesson' : (names[c.package_id] ?? c.package_id) }}</p>
            <span v-if="isExpired(c)" class="badge-danger">Expired</span>
            <span v-else-if="c.remaining_lessons === 0" class="badge-warning">Used up</span>
            <span v-else-if="waiting(c) && c.metadata?.payment_processing" class="badge-warning">Bank payment processing</span>
            <span v-else-if="waiting(c)" class="badge-warning">Waiting for payment{{ c.amount_cents ? ' · ' + money(c.amount_cents) : '' }}</span>
            <span v-else class="badge-success">Active</span>
          </div>
          <p class="text-sm text-gray-600 mt-1">{{ c.metadata?.source === 'referral' ? 'Earned' : 'Bought' }} {{ fmtDate(c.purchased_at) }}<span v-if="c.expires_at"> · expires {{ fmtDate(c.expires_at) }}</span></p>
          <div class="mt-3 h-2 rounded-full bg-gray-100 overflow-hidden" role="progressbar" :aria-valuenow="c.total_lessons - c.remaining_lessons" aria-valuemin="0" :aria-valuemax="c.total_lessons">
            <div class="h-full bg-primary" :style="{ width: `${c.total_lessons ? ((c.total_lessons - c.remaining_lessons) / c.total_lessons) * 100 : 0}%` }"></div>
          </div>
          <p class="text-sm mt-2"><strong>{{ Math.max(0, c.remaining_lessons - (held[c.id] ?? 0)) }}</strong> of {{ c.total_lessons }} lessons left to book<span v-if="held[c.id]" class="text-gray-500"> · {{ held[c.id] }} booked</span></p>
          <p v-if="c.payment_status === 'unpaid' && c.metadata?.payment_processing" class="mt-3 text-sm text-yellow-900">Your bank payment is on its way. Banks can take a few business days to confirm. Your lessons unlock as soon as it clears.</p>
          <div v-else-if="c.payment_status === 'unpaid' && !isExpired(c) && c.remaining_lessons > 0" class="mt-3">
            <label class="block text-sm font-medium mb-1" :for="'pkg-' + c.id">Package</label>
            <select :id="'pkg-' + c.id" class="input max-w-xs mb-3" :value="c.package_id" :disabled="payingId === c.id || switchingId === c.id" @change="switchPackage(c, ($event.target as HTMLSelectElement).value)">
              <option v-for="o in switchOptions(c)" :key="o.id" :value="o.id">{{ o.lesson_count }} {{ o.lesson_count === 1 ? 'lesson' : 'lessons' }} · {{ money(o.price_cents) }}</option>
            </select>
            <p class="text-xs text-gray-500 -mt-2 mb-3">Want more lessons? Pick a bigger package here before you pay.</p>
            <button type="button" class="btn-primary" :disabled="payingId === c.id" @click="payNow(c)">{{ payingId === c.id ? 'Opening secure checkout…' : 'Pay now' + (c.amount_cents ? ' · ' + money(c.amount_cents) : '') }}</button>
            <p class="text-xs text-gray-500 mt-1">Pay by card or bank account through Stripe. Your lessons unlock as soon as it goes through.</p>
          </div>
        </li>
      </ul>
      <router-link v-if="leftToBook > 0" to="/client/book" class="btn-outline mt-8 inline-flex">Book a lesson</router-link>
      <p class="mt-6 text-sm text-gray-600">Know a family that wants swim lessons? <router-link to="/client/refer" class="text-primary hover:underline font-medium">Refer a friend and earn a free lesson</router-link>.</p>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase, createCheckout } from '@/utils/supabase'
import { fmtDate } from '@/utils/format'

const credits = ref<any[]>([])
const names = ref<Record<string, string>>({})
const loading = ref(true)
const error = ref('')
const payingId = ref('')
const switchingId = ref('')
const pkgList = ref<any[]>([])
// packages a family can switch an unpaid package to: normal paid packages with at least as many lessons as are already booked
function switchOptions(c: any) {
  const floor = c.total_lessons - c.remaining_lessons + (held.value[c.id] ?? 0)
  const list = pkgList.value.filter((p) => p.is_active && p.lesson_count > 0 && p.price_cents > 0 && !['group_8', 'gift_lessons', 'referral_1'].includes(p.id) && p.lesson_count >= floor)
  if (!list.some((p) => p.id === c.package_id)) list.push({ id: c.package_id, lesson_count: c.total_lessons, price_cents: c.amount_cents ?? 0 })
  return list.sort((a, b) => a.lesson_count - b.lesson_count)
}
async function switchPackage(c: any, id: string) {
  if (id === c.package_id) return
  error.value = ''
  switchingId.value = c.id
  const { error: e } = await supabase.rpc('client_switch_unpaid_package', { p_credit: c.id, p_package: id })
  if (e) error.value = e.message
  await load()
  switchingId.value = ''
}
const money = (cents: number) => `$${(cents / 100).toFixed(cents % 100 ? 2 : 0)}`

async function payNow(c: any) {
  error.value = ''
  payingId.value = c.id
  try {
    const { checkoutUrl } = await createCheckout({
      creditId: c.id,
      successUrl: window.location.origin + '/checkout/success',
      cancelUrl: window.location.origin + '/client/credits',
    })
    window.location.href = checkoutUrl
  } catch (err) {
    error.value = err instanceof Error ? err.message : 'Could not open checkout. Please try again.'
    payingId.value = ''
  }
}

const holdUnpaid = ref(true)
const waiting = (c: any) => holdUnpaid.value && c.payment_status === 'unpaid'
const isExpired = (c: any) => !!c.expires_at && new Date(c.expires_at) < new Date()
const held = ref<Record<string, number>>({})
const pendingTotal = computed(() => Object.values(held.value).reduce((n, x) => n + x, 0))
const totalRemaining = computed(() => credits.value.filter((c) => !isExpired(c)).reduce((n, c) => n + c.remaining_lessons, 0))
const leftToBook = computed(() => credits.value.filter((c) => !isExpired(c) && !waiting(c)).reduce((n, c) => n + Math.max(0, c.remaining_lessons - (held.value[c.id] ?? 0)), 0))

async function load() {
  held.value = {}
  const hu = await supabase.rpc('credit_needs_payment', { p_credit_status: 'unpaid' })
  holdUnpaid.value = hu.data !== false
  const [c, p, hb] = await Promise.all([
    supabase.from('client_credits').select('*').order('purchased_at', { ascending: false }),
    supabase.from('packages').select('id, name, lesson_count, price_cents, is_active'),
    supabase.from('bookings').select('credit_id').in('status', ['pending', 'confirmed']).gte('scheduled_end', new Date().toISOString()),
  ])
  for (const b of hb.data ?? []) held.value[(b as any).credit_id] = (held.value[(b as any).credit_id] ?? 0) + 1
  if (c.error) error.value = c.error.message
  credits.value = c.data ?? []
  names.value = Object.fromEntries((p.data ?? []).map((x: any) => [x.id, x.name]))
  pkgList.value = p.data ?? []
  loading.value = false
}
onMounted(load)
</script>

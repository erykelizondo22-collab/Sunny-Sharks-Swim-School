<template>
  <div>
    <h1 class="text-3xl font-bold mb-2">My earnings</h1>
    <p class="text-gray-600 mb-6 max-w-2xl">What you’ve earned, what you’ll be paid next, and an estimate of taxes so you know what you actually keep.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <div class="mb-6 p-4 rounded-lg bg-primary-50 text-sm text-gray-700" role="note">
        <template v-if="isContractor">You’re paid as an <strong>independent contractor</strong>: nothing is taken out of your payments, so set aside the estimated tax amount below for your own tax filings.</template>
        <template v-else>You’re paid as an <strong>employee</strong>: taxes are withheld from your pay, shown below.</template>
        These are estimates, not tax advice; your actual tax depends on your whole year’s income and situation.
      </div>

      <!-- Next payment -->
      <section class="card p-6 mb-6">
        <h2 class="text-xl font-semibold mb-1">Earned, not yet paid</h2>
        <p class="text-sm text-gray-500 mb-4">{{ unpaid.lessons.length }} lesson{{ unpaid.lessons.length === 1 ? '' : 's' }} logged and waiting for the next payment.</p>
        <PayBreakdown v-if="unpaidEst" :est="unpaidEst" :wages="unpaid.wages" :mileage="unpaid.mileage" :adjustments="unpaid.adj" :contractor="isContractor" />
        <p v-else class="text-gray-500">Nothing waiting to be paid.</p>
      </section>

      <!-- Upcoming -->
      <section class="card p-6 mb-6">
        <h2 class="text-xl font-semibold mb-1">Coming up (next 14 days)</h2>
        <p class="text-sm text-gray-500 mb-4">{{ upcoming.length }} scheduled lesson{{ upcoming.length === 1 ? '' : 's' }}, if all go ahead. Mileage is added when you log it.</p>
        <PayBreakdown v-if="upcomingEst" :est="upcomingEst" :wages="upcomingWages" :mileage="0" :adjustments="0" :contractor="isContractor" />
        <p v-else class="text-gray-500">No lessons scheduled.</p>
      </section>

      <!-- Year to date -->
      <section class="card p-6 mb-6">
        <div class="flex flex-wrap items-center justify-between gap-2 mb-4"><h2 class="text-xl font-semibold">{{ year }} so far (paid)</h2>
          <button v-if="payments.length" type="button" class="btn-outline px-4 py-2 text-sm" @click="openYear">Year statement</button></div>
        <dl class="grid grid-cols-2 sm:grid-cols-4 gap-4 text-sm">
          <div><dt class="text-gray-500">Before taxes</dt><dd class="text-2xl font-bold">{{ money(ytd.gross) }}</dd></div>
          <div><dt class="text-gray-500">{{ isContractor ? 'Suggested tax set-aside' : 'Taxes withheld' }}</dt><dd class="text-2xl font-bold">{{ money(isContractor ? ytd.setAside : ytd.withheld) }}</dd></div>
          <div><dt class="text-gray-500">Paid to you</dt><dd class="text-2xl font-bold">{{ money(ytd.net) }}</dd></div>
          <div><dt class="text-gray-500">Lessons paid</dt><dd class="text-2xl font-bold">{{ ytd.lessons }}</dd></div>
        </dl>
      </section>

      <!-- History -->
      <section class="card overflow-x-auto mb-6">
        <h2 class="text-xl font-semibold p-6 pb-3">Payment history</h2>
        <p v-if="!payments.length" class="px-6 pb-6 text-gray-500">No payments yet.</p>
        <table v-else class="w-full text-sm">
          <thead class="bg-gray-50 text-left text-gray-600"><tr><th class="p-3">Paid</th><th class="p-3">Period</th><th class="p-3 text-right">Lessons</th><th class="p-3 text-right">Before taxes</th><th class="p-3 text-right">{{ isContractor ? 'Set aside (est.)' : 'Withheld' }}</th><th class="p-3 text-right">You received</th><th class="p-3">How</th></tr></thead>
          <tbody>
            <tr v-for="p in payments" :key="p.id" class="border-t border-gray-100">
              <td class="p-3">{{ fmtDate(p.paid_at) }}<button type="button" class="block text-xs text-primary hover:underline" @click="openReceipt(p)">Receipt</button></td>
              <td class="p-3 text-gray-600">{{ shortDate(p.period_start) }} – {{ shortDate(p.period_end) }}</td>
              <td class="p-3 text-right">{{ p.lessons_count }}</td>
              <td class="p-3 text-right">{{ money(p.wages_cents + p.mileage_cents + p.adjustments_cents) }}</td>
              <td class="p-3 text-right">{{ money(p.worker_type === 'contractor' ? p.set_aside_cents : p.withheld_cents) }}</td>
              <td class="p-3 text-right font-semibold">{{ money(p.net_paid_cents) }}</td>
              <td class="p-3">{{ methodLabel(p.method) }}<span v-if="p.reference" class="text-gray-500"> · {{ p.reference }}</span></td>
            </tr>
          </tbody>
        </table>
      </section>

      <!-- Unpaid lesson detail -->
      <section v-if="unpaid.lessons.length" class="card overflow-x-auto">
        <h2 class="text-xl font-semibold p-6 pb-3">Lessons waiting to be paid</h2>
        <table class="w-full text-sm">
          <thead class="bg-gray-50 text-left text-gray-600"><tr><th class="p-3">Date</th><th class="p-3">Swimmer</th><th class="p-3">Result</th><th class="p-3 text-right">Minutes</th><th class="p-3 text-right">Lesson pay</th><th class="p-3 text-right">Mileage</th></tr></thead>
          <tbody>
            <tr v-for="l in unpaid.lessons" :key="l.id" class="border-t border-gray-100">
              <td class="p-3">{{ fmtDateTime(l.started_at ?? l.created_at) }}</td><td class="p-3">{{ l.swimmer?.nickname }}</td><td class="p-3">{{ label(l.status) }}</td>
              <td class="p-3 text-right">{{ l.duration_minutes ?? '—' }}</td><td class="p-3 text-right">{{ money(l.instructor_pay_cents) }}</td><td class="p-3 text-right">{{ money(l.mileage_pay_cents) }}</td>
            </tr>
          </tbody>
        </table>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import PayBreakdown from '@/components/PayBreakdown.vue'
import { useAuthStore } from '@/stores/auth'
import { addDays, etToIso, fmtDate, fmtDateTime, label, money, todayET } from '@/utils/format'
import { methodLabel, type PayEstimate } from '@/utils/payroll'
import { buildReceiptHtml, buildYearStatementHtml, openDoc, type DocContext } from '@/utils/payDocs'
import { useSiteConfigStore } from '@/stores/siteConfig'

const auth = useAuthStore()
const loading = ref(true)
const error = ref('')
const me = computed(() => auth.user?.id ?? '')
const site = useSiteConfigStore()
const docCtx = (): DocContext => ({ business: site.branding?.brand_name || 'Sunny Sharks Swim School', email: site.branding?.contact_email, phone: site.branding?.contact_phone, area: site.branding?.service_area, worker: auth.user?.full_name || 'Instructor' })
const openReceipt = (p: any) => openDoc(buildReceiptHtml(p, payments.value, docCtx()))
const openYear = () => openDoc(buildYearStatementHtml(year, payments.value, docCtx()))
const workerType = ref<'contractor' | 'employee'>('contractor')
const isContractor = computed(() => workerType.value === 'contractor')
const year = todayET().slice(0, 4)
const payments = ref<any[]>([])
const unpaid = ref<{ lessons: any[]; wages: number; mileage: number; adj: number; taxableAdj: number; nonTaxableAdj: number }>({ lessons: [], wages: 0, mileage: 0, adj: 0, taxableAdj: 0, nonTaxableAdj: 0 })
const upcoming = ref<any[]>([])
const upcomingWages = ref(0)
const unpaidEst = ref<PayEstimate | null>(null)
const upcomingEst = ref<PayEstimate | null>(null)

const ytd = computed(() => {
  const rows = payments.value.filter((p) => String(p.paid_at).slice(0, 4) === year)
  const sum = (f: (p: any) => number) => rows.reduce((n, p) => n + f(p), 0)
  return {
    gross: sum((p) => p.wages_cents + p.mileage_cents + p.adjustments_cents), net: sum((p) => p.net_paid_cents),
    setAside: sum((p) => p.set_aside_cents), withheld: sum((p) => p.withheld_cents), lessons: sum((p) => p.lessons_count),
  }
})
const shortDate = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })

async function estimate(wages: number, mileage: number, taxable: number, nonTaxable: number): Promise<PayEstimate> {
  const { data, error: err } = await supabase.rpc('payroll_estimate', { p_instructor: me.value, p_wages: wages, p_mileage: mileage, p_taxable_adj: taxable, p_nontaxable_adj: nonTaxable })
  if (err) throw err
  return data as PayEstimate
}

onMounted(async () => {
  try {
    if (!auth.user) await auth.initialize()
    const now = new Date().toISOString()
    const [ip, logs, pays, adj, up] = await Promise.all([
      supabase.from('instructor_profiles').select('worker_type, hourly_rate_cents').eq('id', me.value).single(),
      supabase.from('lesson_logs').select('id, status, started_at, created_at, duration_minutes, instructor_pay_cents, mileage_pay_cents, swimmer:swimmers(nickname)').is('payment_id', null).order('started_at'),
      supabase.from('payroll_payments').select('*').order('paid_at', { ascending: false }),
      supabase.from('payroll_adjustments').select('amount_cents, taxable').is('payment_id', null),
      supabase.from('bookings').select('id, scheduled_start, scheduled_end').in('status', ['pending', 'confirmed']).gte('scheduled_start', now).lt('scheduled_start', etToIso(addDays(todayET(), 15), '00:00')),
    ])
    const err = ip.error ?? logs.error ?? pays.error ?? adj.error ?? up.error
    if (err) throw err
    workerType.value = ((ip.data as any).worker_type ?? 'contractor') as any
    payments.value = pays.data ?? []

    const lessons = logs.data ?? []
    const wages = lessons.reduce((n: number, l: any) => n + (l.instructor_pay_cents ?? 0), 0)
    const mileage = lessons.reduce((n: number, l: any) => n + (l.mileage_pay_cents ?? 0), 0)
    const taxableAdj = (adj.data ?? []).filter((a: any) => a.taxable).reduce((n: number, a: any) => n + a.amount_cents, 0)
    const nonTaxableAdj = (adj.data ?? []).filter((a: any) => !a.taxable).reduce((n: number, a: any) => n + a.amount_cents, 0)
    unpaid.value = { lessons, wages, mileage, adj: taxableAdj + nonTaxableAdj, taxableAdj, nonTaxableAdj }
    if (lessons.length || (adj.data ?? []).length) unpaidEst.value = await estimate(wages, mileage, taxableAdj, nonTaxableAdj)

    upcoming.value = up.data ?? []
    const rate = (ip.data as any).hourly_rate_cents as number
    upcomingWages.value = upcoming.value.reduce((n: number, b: any) => n + Math.round((rate * (new Date(b.scheduled_end).getTime() - new Date(b.scheduled_start).getTime())) / 3600000), 0)
    if (upcoming.value.length) upcomingEst.value = await estimate(upcomingWages.value, 0, 0, 0)
  } catch (e: any) {
    error.value = e?.message ?? 'Could not load your earnings'
  } finally {
    loading.value = false
  }
})
</script>

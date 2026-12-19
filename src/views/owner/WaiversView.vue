<template>
  <div>
    <h1 class="text-3xl font-bold mb-1">Waivers &amp; fees</h1>
    <p class="text-gray-600 mb-6">Every signed liability waiver, saved exactly as the family saw it. Signed copies can’t be edited or deleted.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>

    <div v-if="current" class="card p-5 mb-6">
      <p class="font-semibold">Current version: {{ current.version }} · published {{ new Date(current.published_at).toLocaleDateString('en-US') }}</p>
      <p v-if="current.notice_verified" class="mt-2 text-sm text-green-700">The parent notice matches the wording in Fla. Stat. § 744.301(3)(b). This waiver has not been reviewed by a Florida attorney.</p>
      <p v-else class="mt-2 text-sm bg-amber-50 border border-amber-300 text-amber-900 rounded p-2">The parent notice has not been checked against the statute.</p>
      <p class="text-sm text-gray-600 mt-2">{{ signed }} swimmer(s) have signed · {{ unsigned }} active swimmer(s) have not.</p>
    </div>

    <h2 class="font-semibold text-lg mb-2">Late-cancellation fees</h2>
    <p v-if="!fees.length" class="text-gray-600 mb-6">None yet. Fee amount and notice period are in Settings.</p>
    <div v-else class="overflow-x-auto mb-8">
      <table class="w-full text-sm">
        <thead><tr class="text-left border-b"><th class="py-2 pr-3">Client</th><th class="pr-3">Amount</th><th class="pr-3">Notice given</th><th class="pr-3">Date</th><th class="pr-3">Status</th><th /></tr></thead>
        <tbody><tr v-for="f in fees" :key="f.id" class="border-b">
          <td class="py-2 pr-3">{{ names[f.client_id] ?? f.client_id.slice(0, 8) }}</td><td class="pr-3">${{ (f.amount_cents / 100).toFixed(2) }}</td>
          <td class="pr-3">{{ Number(f.hours_notice).toFixed(1) }} h</td><td class="pr-3">{{ new Date(f.created_at).toLocaleDateString('en-US') }}</td>
          <td class="pr-3 font-medium" :class="f.status === 'owed' ? 'text-red-700' : 'text-green-700'">{{ f.status }}</td>
          <td class="whitespace-nowrap">
            <button v-if="f.status !== 'paid'" type="button" class="text-primary hover:underline mr-3" @click="resolve(f, 'paid')">Mark paid</button>
            <button v-if="f.status === 'owed'" type="button" class="text-gray-600 hover:underline mr-3" @click="resolve(f, 'waived')">Waive</button>
            <button v-if="f.status !== 'owed'" type="button" class="text-gray-600 hover:underline" @click="resolve(f, 'owed')">Reopen</button>
          </td></tr></tbody>
      </table>
    </div>

    <h2 class="font-semibold text-lg mb-2">Signed waivers</h2>
    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!rows.length" class="text-gray-600">Nothing signed yet.</p>
    <div class="overflow-x-auto">
      <table v-if="rows.length" class="w-full text-sm">
        <thead><tr class="text-left border-b"><th class="py-2 pr-3">Swimmer</th><th class="pr-3">Signed by</th><th class="pr-3">Phone</th><th class="pr-3">Emergency</th><th class="pr-3">Signed</th><th class="pr-3">Ver.</th><th /></tr></thead>
        <tbody>
          <tr v-for="r in rows" :key="r.id" class="border-b align-top">
            <td class="py-2 pr-3">{{ r.swimmer_name }}</td>
            <td class="pr-3">{{ r.signer_name }} <span class="text-gray-500">({{ r.relationship }})</span></td>
            <td class="pr-3">{{ r.phone }}</td><td class="pr-3">{{ r.emergency_contact }}</td>
            <td class="pr-3">{{ new Date(r.signed_at).toLocaleString('en-US', { timeZone: 'America/New_York', dateStyle: 'medium', timeStyle: 'short' }) }}</td>
            <td class="pr-3">{{ r.waiver_version }}</td>
            <td><button type="button" class="text-primary hover:underline" @click="open = open === r.id ? '' : r.id">{{ open === r.id ? 'Hide' : 'View' }}</button></td>
          </tr>
          <tr v-for="r in rows.filter((x) => x.id === open)" :key="r.id + 'd'"><td colspan="7" class="bg-gray-50 p-4">
            <p class="font-semibold">Health: good health {{ r.health.good_health || 'not answered' }}; learning disability {{ r.health.learning_disability || 'not answered' }}</p>
            <p v-if="r.health.sensitive">Sensitivities: {{ r.health.sensitive }}</p><p v-if="r.health.trauma">Water experiences: {{ r.health.trauma }}</p><p v-if="r.health.other">Other: {{ r.health.other }}</p>
            <p class="mt-2 text-xs text-gray-600">Born {{ r.swimmer_dob }} · texting {{ r.text_ok ? 'okay' : 'not okay' }} · {{ r.email }} · fingerprint {{ r.document_hash }}</p>
            <details class="mt-2"><summary class="cursor-pointer">Signed text</summary>
              <p v-if="r.document.notice" class="mt-2 font-bold uppercase whitespace-pre-line">{{ r.document.notice }}</p><p class="mt-2">{{ r.document.intro }}</p>
              <ul class="list-disc pl-5 mt-2"><li v-for="c in r.document.clauses" :key="c.id">{{ c.text }}</li></ul>
              <p v-if="r.document.adult_text" class="mt-2">{{ r.document.adult_text }}</p><p v-if="r.document.minor_text" class="mt-2">{{ r.document.minor_text }}</p></details>
          </td></tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
const rows = ref<any[]>([]), current = ref<any>(null), loading = ref(true), error = ref(''), open = ref('')
const signed = ref(0), unsigned = ref(0)
const fees = ref<any[]>([]), names = ref<Record<string, string>>({})
async function loadFees() {
  const f = await supabase.from('cancellation_fees').select('*').order('created_at', { ascending: false })
  fees.value = f.data ?? []
  const ids = [...new Set(fees.value.map((x) => x.client_id))]
  if (ids.length) { const p = await supabase.from('profiles').select('id, full_name').in('id', ids); names.value = Object.fromEntries((p.data ?? []).map((x: any) => [x.id, x.full_name])) }
}
async function resolve(f: any, status: string) {
  const { error: err } = await supabase.rpc('resolve_cancellation_fee', { p_fee: f.id, p_status: status, p_note: null })
  if (err) { error.value = err.message; return }
  await loadFees()
}
onMounted(async () => {
  const [s, c, sw] = await Promise.all([
    supabase.from('waiver_signatures').select('*').order('signed_at', { ascending: false }).limit(500),
    supabase.from('waiver_versions').select('version, published_at, notice_verified').eq('is_current', true).maybeSingle(),
    supabase.from('swimmers').select('id').eq('is_active', true),
  ])
  if (s.error) error.value = s.error.message
  rows.value = s.data ?? []; current.value = c.data
  const ids = new Set(rows.value.map((r) => r.swimmer_id))
  const act = sw.data ?? []
  signed.value = act.filter((x: any) => ids.has(x.id)).length
  unsigned.value = act.length - signed.value
  await loadFees()
  loading.value = false
})
</script>

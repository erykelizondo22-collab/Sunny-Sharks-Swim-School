<template>
  <div class="max-w-3xl">
    <router-link to="/client/swimmers" class="text-sm text-primary hover:underline">← Swimmers</router-link>
    <h1 class="text-3xl font-bold mt-2 mb-1">Liability waiver</h1>
    <p class="text-gray-600 mb-6">Required once for each swimmer before lessons can be booked. A copy is saved to your account.</p>

    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="error && !doc" class="text-red-600" role="alert">{{ error }}</p>

    <div v-else-if="signed" class="card p-6">
      <p class="font-semibold text-green-700">✓ Signed for {{ signed.swimmer_name }} on {{ when(signed.signed_at) }}</p>
      <p class="text-sm text-gray-600 mt-1">Signed by {{ signed.signer_name }} (version {{ signed.waiver_version }}). You can read the signed copy below.</p>
      <div class="mt-4 flex gap-3">
        <button type="button" class="btn-primary" @click="printIt">Print / save as PDF</button>
        <router-link to="/client/book" class="btn-ghost">Book lessons</router-link>
      </div>
      <article class="waiver-doc mt-6 text-sm leading-relaxed space-y-3">
        <h2 class="font-bold text-base">{{ signed.document.title }}</h2>
        <p v-if="signed.document.notice" class="notice">{{ signed.document.notice }}</p>
        <div v-if="signed.document.fees" class="border rounded p-3 bg-gray-50">
          <p class="font-semibold">Lesson prices and cancellation fee at signing</p>
          <ul class="list-disc pl-5"><li v-for="p in signed.document.fees.packages" :key="p.name">{{ p.name }}: {{ money(p.price_cents) }} for {{ p.lessons }} lesson{{ p.lessons === 1 ? '' : 's' }}</li></ul>
          <p v-if="signed.document.fees.late_cancel_fee_cents">Late cancellation (under {{ signed.document.fees.cancel_cutoff_hours }} hours): {{ money(signed.document.fees.late_cancel_fee_cents) }} per lesson.</p>
        </div>
        <p>{{ signed.document.intro }}</p>
        <ul class="list-disc pl-5 space-y-2"><li v-for="c in signed.document.clauses" :key="c.id">{{ c.text }}</li></ul>
        <p v-if="signed.document.adult_text">{{ signed.document.adult_text }}</p>
        <p v-if="signed.document.minor_text">{{ signed.document.minor_text }}</p>
        <p class="font-semibold">{{ signed.document.final_text }}</p>
        <p class="text-xs text-gray-500">Signed electronically by {{ signed.signer_name }}{{ signed.relationship !== 'self' ? ` (${signed.relationship} of ${signed.swimmer_name})` : '' }} · {{ when(signed.signed_at) }} · Fingerprint {{ signed.document_hash.slice(0, 16) }}</p>
      </article>
    </div>

    <form v-else-if="doc" class="space-y-6" @submit.prevent="submit">
      <div class="card p-6 space-y-4">
        <h2 class="font-semibold text-lg">About the swimmer</h2>
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="w-n">Swimmer’s full name</label><input id="w-n" v-model="f.swimmer_name" class="input" required maxlength="80" /></div>
          <div><label class="label" for="w-d">Date of birth</label><input id="w-d" v-model="f.dob" type="date" class="input" required :max="today" /></div>
        </div>
        <div v-if="age !== null" class="text-sm text-gray-600">{{ isMinor ? 'The swimmer is under 18, so a parent or legal guardian signs.' : 'The swimmer is an adult and signs for themselves.' }}</div>
        <div class="grid sm:grid-cols-2 gap-4">
          <div v-if="isMinor"><label class="label" for="w-p">Responsible parent / guardian name</label><input id="w-p" v-model="f.parent_name" class="input" :required="isMinor" maxlength="80" /></div>
          <div>
            <label class="label" for="w-r">Who is signing?</label>
            <select id="w-r" v-model="f.relationship" class="input" required>
              <option v-if="!isMinor" value="self">The swimmer (adult)</option>
              <option v-if="isMinor" value="parent">Parent</option>
              <option v-if="isMinor" value="guardian">Legal guardian</option>
            </select>
          </div>
        </div>
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="w-ph">Best phone number <span class="text-gray-500 font-normal">(optional)</span></label><input id="w-ph" v-model="f.phone" type="tel" class="input" maxlength="30" /></div>
          <div><label class="label" for="w-e">Email <span class="text-gray-500 font-normal">(optional)</span></label><input id="w-e" v-model="f.email" type="email" class="input" maxlength="120" /></div>
        </div>
        <fieldset>
          <legend class="label">Is texting that number okay?</legend>
          <label class="mr-4"><input v-model="f.text_ok" type="radio" :value="true" /> Yes</label>
          <label><input v-model="f.text_ok" type="radio" :value="false" /> No</label>
        </fieldset>
        <div><label class="label" for="w-ec">Emergency contact, name and phone <span class="text-gray-500 font-normal">(optional)</span></label><input id="w-ec" v-model="f.emergency" class="input" maxlength="160" /></div>
      </div>

      <div class="card p-6 space-y-4">
        <h2 class="font-semibold text-lg">Health information <span class="text-gray-500 font-normal text-base">(optional)</span></h2>
        <p class="text-sm text-gray-600">For your instructor only, so lessons can be adjusted to fit your swimmer. You can skip this section. If you answer, please answer truthfully.</p>
        <fieldset><legend class="label">Is the swimmer in good health?</legend>
          <label class="mr-4"><input v-model="f.good_health" type="radio" value="yes" /> Yes</label><label><input v-model="f.good_health" type="radio" value="no" /> No</label></fieldset>
        <fieldset><legend class="label">Any existing learning disability, including ADD / ADHD / autism / Down syndrome / Asperger’s, etc.?</legend>
          <label class="mr-4"><input v-model="f.learning" type="radio" value="yes" /> Yes</label><label><input v-model="f.learning" type="radio" value="no" /> No</label></fieldset>
        <div><label class="label" for="w-s">If yes, is the swimmer sensitive to touch, words, sound or bright lights?</label><textarea id="w-s" v-model="f.sensitive" class="input" rows="2" maxlength="500" /></div>
        <div><label class="label" for="w-t">Any frightening or traumatic experience with water (bath, pool, lake, ocean, etc.)? If yes, please explain.</label><textarea id="w-t" v-model="f.trauma" class="input" rows="2" maxlength="500" /></div>
        <div><label class="label" for="w-o">Anything else we should know (medical conditions, allergies, medications)?</label><textarea id="w-o" v-model="f.other" class="input" rows="2" maxlength="500" /></div>
      </div>

      <div class="card p-6 space-y-4">
        <h2 class="font-semibold text-lg">{{ doc.title }}</h2>
        
        <p v-if="isMinor" class="notice">{{ fill(doc.notice) }}</p>
        <div v-if="fees" class="text-sm leading-relaxed border rounded p-3 bg-gray-50">
          <p class="font-semibold">Lesson prices and cancellation fee (as listed on our website today)</p>
          <ul class="list-disc pl-5 mt-1"><li v-for="p in fees.packages" :key="p.name">{{ p.name }}: {{ money(p.price_cents) }} for {{ p.lessons }} lesson{{ p.lessons === 1 ? '' : 's' }}<template v-if="p.lessons > 1"> ({{ money(Math.round(p.price_cents / p.lessons)) }} per lesson)</template><template v-if="p.group"> per family, shared between families</template></li></ul>
          <p v-if="fees.late_cancel_fee_cents" class="mt-1">Cancelling a confirmed lesson less than {{ fees.cancel_cutoff_hours }} hours before it starts costs {{ money(fees.late_cancel_fee_cents) }} per lesson, and further bookings may be paused until it is paid. Cancelling earlier is free.</p>
        </div>
        <p class="text-sm leading-relaxed">{{ fill(doc.intro) }}</p>
        <p v-if="age === null" class="text-sm text-gray-600">Enter the swimmer’s date of birth above to see the agreement that applies.</p>
        <ul v-if="age !== null" class="list-disc pl-5 space-y-2 text-sm leading-relaxed"><li v-for="c in visibleClauses" :key="c.id">{{ fill(c.text) }}</li></ul>
        <template v-if="age !== null">
        <p class="text-sm leading-relaxed">{{ isMinor ? fill(doc.minor_text) : fill(doc.adult_text) }}</p>
        <div class="flex gap-3 items-start text-sm font-semibold leading-relaxed">
          <input id="c-final" v-model="agreed.final" type="checkbox" class="mt-1" />
          <label for="c-final">{{ fill(doc.final_text) }}</label>
        </div>
        </template>
        <div><label class="label" for="w-sig">Type your full name to sign</label><input id="w-sig" v-model="f.signer" class="input" required maxlength="80" autocomplete="name" /></div>
      </div>

      <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
      <button class="btn-primary w-full" :disabled="saving">{{ saving ? 'Saving…' : 'Sign and save waiver' }}</button>
    </form>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'

const auth = useAuthStore()
const route = useRoute()
const router = useRouter()
const loading = ref(true), saving = ref(false), error = ref('')
const fees = ref<any>(null)
const money = (c: number) => `$${(c / 100).toFixed(2)}`
const doc = ref<any>(null), signed = ref<any>(null), swimmer = ref<any>(null)
const today = new Date().toISOString().slice(0, 10)
const f = reactive<any>({ swimmer_name: '', dob: '', parent_name: '', relationship: 'parent', phone: '', email: '', text_ok: true, emergency: '', good_health: '', learning: '', sensitive: '', trauma: '', other: '', signer: '' })
const agreed = reactive<Record<string, boolean>>({})

const age = computed(() => {
  if (!f.dob) return null
  const b = new Date(f.dob + 'T00:00:00'); const n = new Date()
  let a = n.getFullYear() - b.getFullYear()
  if (n < new Date(n.getFullYear(), b.getMonth(), b.getDate())) a--
  return a
})
const visibleClauses = computed(() => age.value === null ? [] : (doc.value?.clauses ?? []).filter((c: any) => ['all', age.value! < 18 ? 'minor' : 'adult'].includes(c.for ?? 'all')))
const isMinor = computed(() => age.value !== null && age.value < 18)
const fill = (t: string) => (t ?? '').split('{{party}}').join(doc.value?.released_party ?? '')
const when = (d: string) => new Date(d).toLocaleString('en-US', { timeZone: 'America/New_York', dateStyle: 'medium', timeStyle: 'short' })
function printIt() { window.print() }

// Keep the "who is signing" choice valid when the birth date changes
import { watch } from 'vue'
watch(isMinor, (m) => { if (age.value === null) return; f.relationship = m ? (f.relationship === 'guardian' ? 'guardian' : 'parent') : 'self' })

onMounted(async () => {
  const id = String(route.query.swimmer ?? '')
  if (!id) { error.value = 'Choose a swimmer first.'; loading.value = false; return }
  const [sw, cur, sig] = await Promise.all([
    supabase.from('swimmers').select('id, nickname').eq('id', id).maybeSingle(),
    supabase.from('waiver_versions').select('*').eq('is_current', true).maybeSingle(),
    supabase.from('waiver_signatures').select('*').eq('swimmer_id', id).order('signed_at', { ascending: false }).limit(1).maybeSingle(),
  ])
  swimmer.value = sw.data; doc.value = cur.data
  fees.value = (await supabase.rpc('waiver_fees')).data
  if (!sw.data) error.value = 'Swimmer not found.'
  else if (!cur.data) error.value = 'No waiver has been published yet.'
  if (sig.data && cur.data && sig.data.waiver_version >= cur.data.version) signed.value = sig.data
  else if (sig.data) error.value = 'The waiver was updated, so please read and sign it again.'
  f.swimmer_name = sw.data?.nickname ?? ''
  f.phone = (auth.user as any)?.phone ?? ''
  f.email = (auth.user as any)?.email ?? ''
  f.signer = ''
  agreed.final = false
  loading.value = false
})

async function submit() {
  error.value = ''
  if (!doc.value) return
  if (age.value === null) { error.value = 'Please enter the swimmer’s date of birth so the right agreement shows.'; return }
  if (!agreed.final) { error.value = 'Please check the box at the bottom to accept the agreement.'; return }
  if (f.signer.trim().toLowerCase() !== (isMinor.value ? (f.parent_name || '') : f.swimmer_name).trim().toLowerCase()
      && !window.confirm('The name you typed is different from the parent/guardian (or adult swimmer) name above. Sign anyway?')) return
  saving.value = true
  const { error: err } = await supabase.rpc('sign_waiver', {
    p_swimmer: swimmer.value.id, p_swimmer_name: f.swimmer_name, p_dob: f.dob, p_relationship: f.relationship, p_signer_name: f.signer,
    p_parent_name: isMinor.value ? f.parent_name : null, p_phone: f.phone, p_text_ok: f.text_ok, p_emergency: f.emergency, p_email: f.email,
    p_health: { good_health: f.good_health || null, learning_disability: f.learning || null, sensitive: f.sensitive, trauma: f.trauma, other: f.other },
    p_agreed: { final: agreed.final }, p_user_agent: navigator.userAgent,
  })
  saving.value = false
  if (err) { error.value = err.message; return }
  router.replace('/client/swimmers?signed=1')
}
</script>

<style scoped>
/* Florida 744.301(3)(b): the parent notice must be uppercase, at least 5 points larger than the rest of the waiver (body text is 14px = 10.5pt; this is 22.4px = 16.8pt), and clearly distinguishable */
.notice { font-size: 1.4rem; line-height: 1.45; white-space: pre-line; font-weight: 700; text-transform: uppercase; border: 2px solid currentColor; padding: .75rem; border-radius: .375rem; }
@media print { .waiver-doc { font-size: 11pt } }
</style>

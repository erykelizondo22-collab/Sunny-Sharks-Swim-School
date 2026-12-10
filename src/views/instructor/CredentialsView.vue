<template>
  <div class="max-w-3xl">
    <h1 class="text-3xl font-bold mb-1">Credentials</h1>
    <p class="text-gray-600 mb-6">Keep your safety certifications current. The owner verifies each one, and you’ll see alerts here and on your schedule before anything expires.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <ul class="space-y-3 mb-8">
      <li v-for="c in rows" :key="c.id" class="card p-5 flex flex-wrap items-start justify-between gap-3">
        <div>
          <p class="font-semibold uppercase">{{ label(c.type) }}</p>
          <p class="text-sm text-gray-600">{{ c.issuer }}<span v-if="c.certificate_number"> · #{{ c.certificate_number }}</span></p>
          <p class="text-sm" :class="expiryClass(c.expiry_date)">{{ expiryText(c.expiry_date) }}</p>
        </div>
        <div class="flex items-center gap-3">
          <span :class="c.verified_at ? 'badge-success' : 'badge-warning'">{{ c.verified_at ? 'Verified' : 'Awaiting verification' }}</span>
          <button type="button" class="text-sm text-primary hover:underline" @click="edit(c)">Update</button>
        </div>
      </li>
    </ul>
    <p v-if="!loading && !rows.length" class="text-gray-600 mb-8">No credentials added yet.</p>

    <form class="card p-6 space-y-4" @submit.prevent="save">
      <h2 class="font-semibold text-lg">{{ editingType ? `Update ${label(form.type).toUpperCase()}` : 'Add a credential' }}</h2>
      <div class="grid sm:grid-cols-2 gap-4">
        <div>
          <label class="label" for="cr-t">Type</label>
          <select id="cr-t" v-model="form.type" class="input" :disabled="!!editingType">
            <option v-for="t in CREDENTIAL_TYPES" :key="t" :value="t">{{ label(t).toUpperCase() }}</option>
          </select>
        </div>
        <div><label class="label" for="cr-i">Issued by</label><input id="cr-i" v-model="form.issuer" class="input" placeholder="e.g. American Red Cross" required /></div>
        <div><label class="label" for="cr-n">Certificate number</label><input id="cr-n" v-model="form.certificate_number" class="input" /></div>
        <div></div>
        <div><label class="label" for="cr-d">Issue date</label><input id="cr-d" v-model="form.issue_date" type="date" class="input" required /></div>
        <div><label class="label" for="cr-e">Expiry date</label><input id="cr-e" v-model="form.expiry_date" type="date" class="input" required /></div>
      </div>
      <p class="text-xs text-gray-500">Changing a verified credential’s number or expiry date means the owner needs to verify it again.</p>
      <div class="flex gap-3">
        <button class="btn-primary" :disabled="saving">{{ saving ? 'Saving…' : editingType ? 'Save changes' : 'Add credential' }}</button>
        <button v-if="editingType" type="button" class="btn-ghost" @click="reset">Cancel</button>
      </div>
    </form>
  </div>
</template>

<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { CREDENTIAL_TYPES, daysUntil, fmtDate, label } from '@/utils/format'

const auth = useAuthStore()
const rows = ref<any[]>([])
const loading = ref(true)
const saving = ref(false)
const error = ref('')
const editingType = ref('')
const blank = () => ({ type: 'cpr', issuer: '', certificate_number: '', issue_date: '', expiry_date: '' })
const form = reactive(blank())

function expiryText(d: string) {
  const n = daysUntil(d)
  if (n < 0) return `Expired ${fmtDate(d)}`
  if (n <= 30) return `Expires in ${n} day${n === 1 ? '' : 's'} (${fmtDate(d)})`
  return `Expires ${fmtDate(d)}`
}
const expiryClass = (d: string) => (daysUntil(d) < 0 ? 'text-red-600 font-medium' : daysUntil(d) <= 30 ? 'text-yellow-700 font-medium' : 'text-gray-500')

async function load() {
  const { data, error: err } = await supabase.from('instructor_credentials').select('*').order('expiry_date')
  if (err) error.value = err.message
  rows.value = data ?? []
  loading.value = false
}

function edit(c: any) {
  editingType.value = c.type
  Object.assign(form, { type: c.type, issuer: c.issuer, certificate_number: c.certificate_number ?? '', issue_date: c.issue_date, expiry_date: c.expiry_date })
  window.scrollTo({ top: document.body.scrollHeight, behavior: 'smooth' })
}
function reset() { editingType.value = ''; Object.assign(form, blank()) }

async function save() {
  if (!auth.user) return
  error.value = ''
  if (form.expiry_date <= form.issue_date) { error.value = 'The expiry date must be after the issue date.'; return }
  saving.value = true
  // One credential per type: saving the same type updates it
  const { error: err } = await supabase.from('instructor_credentials').upsert({
    instructor_id: auth.user.id, type: form.type, issuer: form.issuer.trim(),
    certificate_number: form.certificate_number.trim() || null, issue_date: form.issue_date, expiry_date: form.expiry_date,
  }, { onConflict: 'instructor_id,type' })
  saving.value = false
  if (err) { error.value = err.message; return }
  reset()
  await load()
}

onMounted(load)
</script>

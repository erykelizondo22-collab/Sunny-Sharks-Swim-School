<template>
  <div class="max-w-3xl space-y-10">
    <div>
      <h1 class="text-3xl font-bold mb-1">Profile</h1>
      <p class="text-gray-600">Your contact details and the pools where lessons happen.</p>
    </div>

    <form class="card p-6 space-y-4" @submit.prevent="saveProfile">
      <h2 class="text-xl font-semibold">Your details</h2>
      <div><label class="label" for="pf-n">Full name</label><input id="pf-n" v-model="profile.full_name" class="input" required /></div>
      <div class="grid sm:grid-cols-2 gap-4">
        <div><label class="label" for="pf-e">Email</label><input id="pf-e" :value="auth.user?.email" class="input bg-gray-50" disabled /></div>
        <div><label class="label" for="pf-p">Phone</label><input id="pf-p" v-model="profile.phone" type="tel" class="input" autocomplete="tel" /></div>
      </div>
      <div class="flex items-center gap-3">
        <button class="btn-primary" :disabled="savingProfile">{{ savingProfile ? 'Saving…' : 'Save' }}</button>
        <span v-if="profileSaved" class="text-sm text-green-700">Saved</span>
      </div>
    </form>

    <section>
      <div class="flex items-center justify-between mb-4">
        <h2 class="text-xl font-semibold">Pool addresses</h2>
        <button v-if="!editing" type="button" class="btn-outline px-4 py-2" @click="startNew">+ Add address</button>
      </div>
      <p v-if="error && !editing" class="text-red-600 mb-4" role="alert">{{ error }}</p>

      <form v-if="editing" class="card p-6 mb-6 space-y-4" @submit.prevent="saveAddress">
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="pool-label">Label</label><input id="pool-label" v-model="form.label" class="input" placeholder="Home pool" required /></div>
          <div>
            <label class="label" for="pool-type">Pool type</label>
            <select id="pool-type" v-model="form.pool_type" class="input"><option value="residential">Residential</option><option value="community">Community / HOA</option><option value="other">Other</option></select>
          </div>
        </div>
        <div><label class="label" for="pool-street">Street address</label><input id="pool-street" v-model="form.address_line1" class="input" required /></div>
        <div><label class="label" for="pool-unit">Apt / unit (optional)</label><input id="pool-unit" v-model="form.address_line2" class="input" /></div>
        <div class="grid sm:grid-cols-3 gap-4">
          <div><label class="label" for="pool-city">City</label><input id="pool-city" v-model="form.city" class="input" required /></div>
          <div><label class="label" for="pool-zip">ZIP</label><input id="pool-zip" v-model="form.zip_code" class="input" inputmode="numeric" maxlength="5" pattern="\d{5}" required @input="onZip" @change="onZip" @blur="onZip" /></div>
          <div>
            <label class="label" for="pool-zone">Service zone</label>
            <select id="pool-zone" v-model="form.zone_id" class="input">
              <option value="" disabled>Filled in from your ZIP</option>
              <option v-for="z in zones" :key="z.id" :value="z.id">{{ z.display_name }}</option>
            </select>
          </div>
        </div>
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="pool-gate">Gate code (optional)</label><input id="pool-gate" v-model="form.gate_code" class="input" /></div>
          <div><label class="label" for="pool-parking">Parking notes (optional)</label><input id="pool-parking" v-model="form.parking_notes" class="input" /></div>
        </div>
        <p v-if="zipNote" class="text-sm" :class="zipOk ? 'text-green-700' : 'text-yellow-800'" role="status">{{ zipNote }}</p>
        <label class="flex items-center gap-2"><input v-model="form.is_primary" type="checkbox" class="w-4 h-4" /> Use as my main address</label>
        <p v-if="error" id="pool-form-error" class="text-red-600 font-medium" role="alert">{{ error }}</p>
        <div class="flex gap-3">
          <button class="btn-primary" :disabled="savingAddress">{{ savingAddress ? 'Saving…' : 'Save address' }}</button>
          <button type="button" class="btn-ghost" @click="editing = false">Cancel</button>
        </div>
      </form>

      <p v-if="!loading && !addresses.length && !editing" class="text-gray-600">Add the address of the pool where lessons will take place.</p>
      <ul class="space-y-3">
        <li v-for="a in addresses" :key="a.id" class="card p-5 flex flex-wrap items-start justify-between gap-3">
          <div>
            <p class="font-medium">{{ a.label }} <span v-if="a.is_primary" class="badge-primary ml-2">Main</span></p>
            <p class="text-sm text-gray-600">{{ a.address_line1 }}<span v-if="a.address_line2">, {{ a.address_line2 }}</span>, {{ a.city }}, {{ a.state }} {{ a.zip_code }}</p>
            <p v-if="a.gate_code || a.parking_notes" class="text-sm text-gray-500">{{ [a.gate_code && `Gate ${a.gate_code}`, a.parking_notes].filter(Boolean).join(' · ') }}</p>
          </div>
          <div class="flex gap-3 text-sm">
            <button type="button" class="text-primary hover:underline" @click="edit(a)">Edit</button>
            <button type="button" class="text-red-600 hover:underline" @click="remove(a)">Remove</button>
          </div>
        </li>
      </ul>
    </section>
  </div>
</template>

<script setup lang="ts">
import { nextTick, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'

const auth = useAuthStore()
const profile = reactive({ full_name: '', phone: '' })
const savingProfile = ref(false)
const profileSaved = ref(false)

const addresses = ref<any[]>([])
const zones = ref<any[]>([])
const loading = ref(true)
const editing = ref(false)
const savingAddress = ref(false)
const error = ref('')
const zipNote = ref('')
const zipOk = ref(true)
const blank = () => ({ id: '', label: 'Home pool', address_line1: '', address_line2: '', city: '', state: 'FL', zip_code: '', zone_id: '', gate_code: '', parking_notes: '', pool_type: 'residential', is_primary: false })
const form = reactive<any>(blank())

async function saveProfile() {
  error.value = ''; profileSaved.value = false; savingProfile.value = true
  try {
    await auth.updateProfile({ full_name: profile.full_name.trim(), phone: profile.phone.trim() || null })
    profileSaved.value = true
    setTimeout(() => { profileSaved.value = false }, 3000)
  } catch (e: any) {
    error.value = e?.message ?? 'Could not save profile'
  } finally { savingProfile.value = false }
}

async function loadAddresses() {
  const { data, error: err } = await supabase.from('client_addresses').select('*').eq('is_active', true).order('is_primary', { ascending: false }).order('created_at')
  if (err) error.value = err.message
  addresses.value = data ?? []
  loading.value = false
}

// Work out the service zone from the ZIP so customers can't pick a mismatched one
function onZip() {
  form.zip_code = String(form.zip_code).replace(/\D/g, '').slice(0, 5)
  zipNote.value = ''; zipOk.value = true
  if (form.zip_code.length !== 5) return
  const found = zones.value.filter((z) => z.zip_codes?.includes(form.zip_code))
  if (!found.length) { zipOk.value = false; zipNote.value = 'We don’t serve this ZIP code yet, so lessons can’t be booked there. Contact us and we’ll tell you when we reach your area.'; return }
  const byCity = found.find((z) => z.display_name.toLowerCase() === String(form.city).trim().toLowerCase())
  if (found.length === 1 || !found.some((z) => z.id === form.zone_id)) form.zone_id = (byCity ?? found[0]).id
  zipNote.value = `We serve this ZIP (${found.map((z) => z.display_name).join(', ')}).`
}

function startNew() { Object.assign(form, blank(), { is_primary: !addresses.value.length }); editing.value = true }
function edit(a: any) { Object.assign(form, blank(), { ...a, address_line2: a.address_line2 ?? '', gate_code: a.gate_code ?? '', parking_notes: a.parking_notes ?? '' }); editing.value = true }

async function scrollToError() {
  await nextTick()
  document.getElementById('pool-form-error')?.scrollIntoView({ behavior: 'smooth', block: 'center' })
}

async function saveAddress() {
  error.value = ''
  if (!auth.user) return
  // The zone always follows the ZIP (autofill can leave it empty or wrong). Only an unserved ZIP stops the save.
  form.zip_code = String(form.zip_code).replace(/\D/g, '').slice(0, 5)
  if (form.zip_code.length !== 5) { error.value = 'Enter the 5-digit ZIP code.'; await scrollToError(); return }
  const found = zones.value.filter((z) => z.zip_codes?.includes(form.zip_code))
  if (!found.length) {
    error.value = `We don’t serve ZIP code ${form.zip_code} yet, so lessons can’t be booked there. Check the ZIP, or contact us and we’ll tell you when we reach your area.`
    await scrollToError(); return
  }
  if (!found.some((z) => z.id === form.zone_id)) {
    const byCity = found.find((z) => z.display_name.toLowerCase() === String(form.city).trim().toLowerCase())
    form.zone_id = (byCity ?? found[0]).id
  }
  savingAddress.value = true
  try {
    const payload = {
      label: form.label.trim(), address_line1: form.address_line1.trim(), address_line2: form.address_line2.trim() || null,
      city: form.city.trim(), state: 'FL', zip_code: form.zip_code.trim(), zone_id: form.zone_id,
      gate_code: form.gate_code.trim() || null, parking_notes: form.parking_notes.trim() || null,
      pool_type: form.pool_type, is_primary: form.is_primary,
    }
    if (form.is_primary) await supabase.from('client_addresses').update({ is_primary: false }).eq('client_id', auth.user.id)
    const { error: err } = form.id
      ? await supabase.from('client_addresses').update(payload).eq('id', form.id)
      : await supabase.from('client_addresses').insert({ ...payload, client_id: auth.user.id })
    if (err) throw err
    editing.value = false
    await loadAddresses()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not save address'
    await scrollToError()
  } finally { savingAddress.value = false }
}

async function remove(a: any) {
  if (!window.confirm(`Remove “${a.label}”?`)) return
  // Archived rather than deleted: past bookings still reference the address
  const { error: err } = await supabase.from('client_addresses').update({ is_active: false, is_primary: false }).eq('id', a.id)
  if (err) { error.value = err.message; return }
  await loadAddresses()
}

onMounted(async () => {
  profile.full_name = auth.user?.full_name ?? ''
  profile.phone = auth.user?.phone ?? ''
  const { data } = await supabase.from('zones').select('id, display_name, zip_codes').eq('is_active', true).order('display_name')
  zones.value = data ?? []
  await loadAddresses()
})
</script>

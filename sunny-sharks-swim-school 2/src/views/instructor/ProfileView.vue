<template>
  <div class="max-w-3xl space-y-8">
    <div>
      <h1 class="text-3xl font-bold mb-1">Profile</h1>
      <p class="text-gray-600">Your details and bio. Whether you’re listed on the public site is decided by the owner.</p>
    </div>
    <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <form class="card p-6 space-y-4" @submit.prevent="save">
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="ip-n">Full name</label><input id="ip-n" v-model="f.full_name" class="input" required /></div>
          <div><label class="label" for="ip-p">Phone</label><input id="ip-p" v-model="f.phone" type="tel" class="input" /></div>
        </div>
        <div><label class="label" for="ip-b">Bio</label><textarea id="ip-b" v-model="f.bio" class="input" rows="5" placeholder="Your experience, teaching style, certifications…" /></div>
        <div><label class="label" for="ip-s">Specialties (comma separated)</label><input id="ip-s" v-model="f.specialties" class="input" placeholder="infant water safety, stroke refinement" /></div>
        <div class="flex items-center gap-3">
          <button class="btn-primary" :disabled="saving">{{ saving ? 'Saving…' : 'Save profile' }}</button>
          <span v-if="saved" class="text-sm text-green-700">Saved</span>
        </div>
      </form>

      <section class="card p-6">
        <h2 class="font-semibold mb-3">Your assignment</h2>
        <dl class="grid sm:grid-cols-2 gap-4 text-sm">
          <div><dt class="text-gray-500">Service zones</dt><dd class="font-medium">{{ zones.length ? zones.map(titleCase).join(', ') : '—' }}</dd></div>
          <div><dt class="text-gray-500">Max lessons per day</dt><dd class="font-medium">{{ info.max_daily_lessons }}</dd></div>
          <div><dt class="text-gray-500">Buffer between lessons</dt><dd class="font-medium">{{ info.buffer_minutes }} minutes</dd></div>
          <div><dt class="text-gray-500">Hourly rate</dt><dd class="font-medium">{{ money(info.hourly_rate_cents) }}</dd></div>
          <div><dt class="text-gray-500">Mileage rate</dt><dd class="font-medium">{{ money(info.mileage_rate_cents_per_mile) }} / mile</dd></div>
          <div><dt class="text-gray-500">Start date</dt><dd class="font-medium">{{ fmtDate(info.hire_date) }}</dd></div>
        </dl>
        <p class="text-xs text-gray-500 mt-4">Zones, rates and limits are set by the owner. Contact them to request changes.</p>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { fmtDate, money, titleCase } from '@/utils/format'

const auth = useAuthStore()
const f = reactive({ full_name: '', phone: '', bio: '', specialties: '' })
const info = ref<any>({})
const loading = ref(true)
const saving = ref(false)
const saved = ref(false)
const error = ref('')
const zones = computed<string[]>(() => info.value.service_zones ?? [])

async function save() {
  if (!auth.user) return
  error.value = ''; saved.value = false; saving.value = true
  try {
    await auth.updateProfile({ full_name: f.full_name.trim(), phone: f.phone.trim() || null })
    const { error: err } = await supabase.from('instructor_profiles').update({
      bio: f.bio.trim() || null,
      specialties: f.specialties.split(',').map((s) => s.trim()).filter(Boolean),
    }).eq('id', auth.user.id)
    if (err) throw err
    saved.value = true
    setTimeout(() => { saved.value = false }, 3000)
  } catch (e: any) {
    error.value = e?.message ?? 'Could not save'
  } finally { saving.value = false }
}

onMounted(async () => {
  if (!auth.user) { loading.value = false; return }
  f.full_name = auth.user.full_name ?? ''
  f.phone = auth.user.phone ?? ''
  const { data, error: err } = await supabase.from('instructor_profiles').select('*').eq('id', auth.user.id).maybeSingle()
  if (err) error.value = err.message
  if (!data) error.value = 'Your instructor profile hasn’t been set up yet. Please contact the owner.'
  info.value = data ?? {}
  f.bio = data?.bio ?? ''
  f.specialties = (data?.specialties ?? []).join(', ')
  loading.value = false
})
</script>

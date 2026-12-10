<template>
  <div>
    <h1 class="text-3xl font-bold mb-2">Service zones</h1>
    <p class="text-gray-600 mb-8">Where you teach. Customers can only book in active zones, and instructors are assigned by zone.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <div class="grid lg:grid-cols-2 gap-6">
      <form v-for="z in rows" :key="z.id" class="card p-6 space-y-4" @submit.prevent="save(z)">
        <div class="flex items-center justify-between">
          <h2 class="font-semibold text-lg">{{ z.city }}</h2>
          <label class="flex items-center gap-2 text-sm"><input v-model="z.is_active" type="checkbox" class="w-4 h-4" /> Active</label>
        </div>
        <div><label class="label" :for="`dn-${z.id}`">Display name</label><input :id="`dn-${z.id}`" v-model="z.display_name" class="input" required /></div>
        <div>
          <label class="label" :for="`zip-${z.id}`">ZIP codes (comma separated)</label>
          <textarea :id="`zip-${z.id}`" v-model="z.zip_text" class="input font-mono text-sm" rows="2" />
        </div>
        <p class="text-sm text-gray-500">{{ instructorCounts[z.id] ?? 0 }} active instructor(s) serve this zone.</p>
        <div class="flex items-center gap-3"><button class="btn-primary px-5 py-2" :disabled="busy === z.id">{{ busy === z.id ? 'Saving…' : 'Save' }}</button><span v-if="ok === z.id" class="text-sm text-green-700">Saved</span></div>
      </form>
    </div>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'

interface Row { id: string; city: string; display_name: string; zip_text: string; is_active: boolean }
const rows = ref<Row[]>([])
const instructorCounts = ref<Record<string, number>>({})
const loading = ref(true)
const busy = ref('')
const ok = ref('')
const error = ref('')

async function load() {
  const [{ data: zones, error: zErr }, { data: inst }] = await Promise.all([
    supabase.from('zones').select('id, city, display_name, zip_codes, is_active').order('city'),
    supabase.from('instructor_profiles').select('service_zones').eq('is_active', true),
  ])
  if (zErr) { error.value = zErr.message; loading.value = false; return }
  rows.value = (zones ?? []).map((z: any) => ({ id: z.id, city: z.city, display_name: z.display_name, zip_text: (z.zip_codes ?? []).join(', '), is_active: z.is_active }))
  const counts: Record<string, number> = {}
  for (const i of inst ?? []) for (const zone of (i as any).service_zones ?? []) counts[zone] = (counts[zone] ?? 0) + 1
  instructorCounts.value = counts
  loading.value = false
}

async function save(z: Row) {
  error.value = ''; ok.value = ''
  const zips = z.zip_text.split(/[,\s]+/).map((s) => s.trim()).filter(Boolean)
  const bad = zips.find((s) => !/^\d{5}$/.test(s))
  if (bad) { error.value = `“${bad}” is not a 5-digit ZIP code.`; return }
  busy.value = z.id
  const { error: err } = await supabase.from('zones').update({ display_name: z.display_name.trim(), zip_codes: [...new Set(zips)], is_active: z.is_active }).eq('id', z.id)
  busy.value = ''
  if (err) { error.value = err.message; return }
  ok.value = z.id
  setTimeout(() => { if (ok.value === z.id) ok.value = '' }, 3000)
}

onMounted(load)
</script>

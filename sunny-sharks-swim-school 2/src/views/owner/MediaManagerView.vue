<template>
  <div>
    <h1 class="text-3xl font-bold mb-2">Media</h1>
    <p class="text-gray-600 mb-8">Photos shown on the public site. Uploading replaces the current image for that spot. Images only, up to 10 MB.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-6">
      <div v-for="s in slots" :key="s.slot" class="card">
        <div class="aspect-video bg-gray-100 flex items-center justify-center">
          <img v-if="rows[s.slot]?.url" :src="rows[s.slot].url" :alt="rows[s.slot].alt_text ?? s.label" class="w-full h-full object-cover" :class="rows[s.slot].is_active ? '' : 'opacity-40'" />
          <span v-else class="text-sm text-gray-400">No image yet</span>
        </div>
        <div class="p-5 space-y-3">
          <div>
            <h2 class="font-semibold">{{ s.label }}</h2>
            <p class="text-sm text-gray-500">{{ s.hint }}</p>
          </div>
          <div>
            <label class="label" :for="`alt-${s.slot}`">Description for screen readers</label>
            <input :id="`alt-${s.slot}`" v-model="alts[s.slot]" class="input" placeholder="e.g. Instructor helping a child float" />
          </div>
          <div class="flex flex-wrap gap-2">
            <label class="btn-primary px-4 py-2 cursor-pointer" :class="busy === s.slot ? 'opacity-50 pointer-events-none' : ''">
              {{ busy === s.slot ? 'Uploading…' : rows[s.slot] ? 'Replace' : 'Upload' }}
              <input type="file" accept="image/*" class="sr-only" @change="onFile($event, s.slot)" />
            </label>
            <button v-if="rows[s.slot]" type="button" class="btn-ghost px-4 py-2" :disabled="busy === s.slot" @click="toggle(s.slot)">{{ rows[s.slot].is_active ? 'Hide' : 'Show' }}</button>
            <button v-if="rows[s.slot]" type="button" class="btn-ghost px-4 py-2 text-red-600" :disabled="busy === s.slot" @click="remove(s.slot)">Remove</button>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { supabase, uploadMedia } from '@/utils/supabase'

// Slots must match the upload-media Edge Function's allow-list
const slots = [
  { slot: 'hero_banner', label: 'Home hero banner', hint: 'Wide photo behind the home page headline.' },
  { slot: 'about_photo', label: 'About page photo', hint: 'Shown beside the story on the About page.' },
  { slot: 'instructor_spotlight', label: 'Instructor spotlight', hint: 'Featured instructor photo.' },
  { slot: 'gallery_1', label: 'Gallery 1', hint: 'Gallery image.' },
  { slot: 'gallery_2', label: 'Gallery 2', hint: 'Gallery image.' },
  { slot: 'gallery_3', label: 'Gallery 3', hint: 'Gallery image.' },
]

interface Row { id: string; slot: string; storage_path: string; alt_text: string | null; is_active: boolean; url: string }
const rows = reactive<Record<string, Row>>({})
const alts = reactive<Record<string, string>>({})
const loading = ref(true)
const busy = ref('')
const error = ref('')

async function load() {
  // Owners can read inactive rows too (owner_write policy covers SELECT)
  const { data, error: err } = await supabase.from('site_media').select('id, slot, storage_path, alt_text, is_active')
  if (err) { error.value = err.message; loading.value = false; return }
  Object.keys(rows).forEach((k) => delete rows[k])
  for (const r of data ?? []) {
    rows[r.slot] = { ...r, url: supabase.storage.from('site-media').getPublicUrl(r.storage_path).data.publicUrl }
    alts[r.slot] = r.alt_text ?? ''
  }
  loading.value = false
}

async function onFile(e: Event, slot: string) {
  const input = e.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (!file) return
  error.value = ''
  if (!file.type.startsWith('image/')) { error.value = 'Please choose an image file.'; return }
  if (file.size > 10 * 1024 * 1024) { error.value = 'That image is over 10 MB. Please choose a smaller one.'; return }
  busy.value = slot
  try {
    await uploadMedia(file, slot, alts[slot] || undefined)
    await load()
  } catch (err) {
    error.value = err instanceof Error ? err.message : 'Upload failed'
  } finally {
    busy.value = ''
  }
}

async function toggle(slot: string) {
  busy.value = slot; error.value = ''
  const { error: err } = await supabase.from('site_media').update({ is_active: !rows[slot].is_active, alt_text: alts[slot] || null }).eq('slot', slot)
  if (err) error.value = err.message
  await load(); busy.value = ''
}

async function remove(slot: string) {
  if (!window.confirm('Remove this image from the site?')) return
  busy.value = slot; error.value = ''
  const path = rows[slot].storage_path
  const { error: dErr } = await supabase.from('site_media').delete().eq('slot', slot)
  if (dErr) error.value = dErr.message
  else await supabase.storage.from('site-media').remove([path])
  await load(); busy.value = ''
}

onMounted(load)
</script>

<template>
  <div>
    <h1 class="text-3xl font-bold mb-2">Media</h1>
    <p class="text-gray-600 mb-2">Photos and logos shown on the public site. Uploading replaces the current image for that spot, and it goes live straight away.</p>
    <p class="text-gray-500 text-sm mb-8">JPG, PNG, WebP or GIF. Large photos are resized automatically. iPhone “HEIC” photos can’t be read by browsers — send them as JPG.</p>
    <p v-if="error" class="text-red-700 bg-red-50 border border-red-200 rounded-lg p-3 mb-4" role="alert">{{ error }}</p>
    <div class="mb-6">
      <button type="button" class="btn-outline px-4 py-2" :disabled="checking" @click="runCheck">{{ checking ? 'Checking…' : 'Check upload setup' }}</button>
      <ul v-if="steps.length" class="mt-3 space-y-2" aria-live="polite">
        <li v-for="st in steps" :key="st.label" class="flex gap-2 text-sm rounded-lg border p-3" :class="st.ok ? 'border-green-200 bg-green-50 text-green-900' : 'border-red-200 bg-red-50 text-red-900'">
          <span aria-hidden="true">{{ st.ok ? '✓' : '✗' }}</span>
          <span><strong>{{ st.label }}:</strong> {{ st.detail }}</span>
        </li>
      </ul>
    </div>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-6">
      <div v-for="s in slots" :key="s.slot" class="card">
        <div class="aspect-video bg-[repeating-conic-gradient(#f3f4f6_0%_25%,#fff_0%_50%)] bg-[length:20px_20px] flex items-center justify-center">
          <img v-if="rows[s.slot]?.url" :src="rows[s.slot].url" :alt="rows[s.slot].alt_text ?? s.label" class="max-w-full max-h-full" :class="[s.contain ? 'object-contain p-4' : 'w-full h-full object-cover', rows[s.slot].is_active ? '' : 'opacity-40']" />
          <span v-else class="text-sm text-gray-400 bg-white/80 px-2 py-1 rounded">No image yet</span>
        </div>
        <div class="p-5 space-y-3">
          <div>
            <h2 class="font-semibold">{{ s.label }}</h2>
            <p class="text-sm text-gray-500">{{ s.hint }}</p>
          </div>
          <div v-if="!s.noAlt">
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
    <p class="text-sm text-gray-500 mt-8">Photos for extra sections and custom pages are uploaded where you build them, under <router-link to="/owner/content" class="text-primary hover:underline">Site content</router-link>.</p>
  </div>
</template>

<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { uploadSiteImage, removeSiteImage, siteImageUrl, diagnoseUploads, type CheckStep } from '@/utils/media'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'

const auth = useAuthStore()
const store = useSiteConfigStore()

const slots = [
  { slot: 'logo', label: 'Logo', hint: 'Replaces the icon next to your business name in the header. A PNG with a transparent background works best.', contain: true, noAlt: true },
  { slot: 'favicon', label: 'Browser tab icon', hint: 'Small square image (PNG) shown on the browser tab.', contain: true, noAlt: true },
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
const steps = ref<CheckStep[]>([])
const checking = ref(false)

async function runCheck() {
  checking.value = true
  try { steps.value = await diagnoseUploads(auth.userRole, auth.user?.id) }
  finally { checking.value = false }
}

async function load() {
  // Owners can read inactive rows too (owner_write policy covers SELECT)
  const { data, error: err } = await supabase.from('site_media').select('id, slot, storage_path, alt_text, is_active')
  if (err) { error.value = err.message; loading.value = false; return }
  Object.keys(rows).forEach((k) => delete rows[k])
  for (const r of data ?? []) {
    rows[r.slot] = { ...r, url: siteImageUrl(r.storage_path) }
    alts[r.slot] = r.alt_text ?? ''
  }
  loading.value = false
  store.fetchMedia().catch(() => {})
}

async function onFile(e: Event, slot: string) {
  const input = e.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (!file) return
  error.value = ''; busy.value = slot
  try {
    const previous = rows[slot]?.storage_path
    const path = await uploadSiteImage(file, slot)
    const { error: err } = await supabase.from('site_media').upsert(
      { slot, storage_path: path, alt_text: alts[slot]?.trim() || null, uploaded_by: auth.user?.id, is_active: true },
      { onConflict: 'slot' },
    )
    if (err) { await removeSiteImage(path); throw new Error(/row-level security/i.test(err.message) ? 'The media table rejected the save — this account’s role must be “owner”. Click “Check upload setup”.' : err.message) }
    if (previous && previous !== path) await removeSiteImage(previous)
    await load()
  } catch (err) {
    error.value = err instanceof Error ? err.message : 'Upload failed'
  } finally {
    busy.value = ''
  }
}

async function toggle(slot: string) {
  busy.value = slot; error.value = ''
  const { error: err } = await supabase.from('site_media').update({ is_active: !rows[slot].is_active, alt_text: alts[slot]?.trim() || null }).eq('slot', slot)
  if (err) error.value = err.message
  await load(); busy.value = ''
}

async function remove(slot: string) {
  if (!window.confirm('Remove this image from the site?')) return
  busy.value = slot; error.value = ''
  const path = rows[slot].storage_path
  const { error: dErr } = await supabase.from('site_media').delete().eq('slot', slot)
  if (dErr) error.value = dErr.message
  else await removeSiteImage(path)
  await load(); busy.value = ''
}

onMounted(load)
</script>

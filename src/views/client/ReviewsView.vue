<template>
  <div class="max-w-2xl">
    <h1 class="text-3xl font-bold">Share a photo</h1>
    <p class="text-gray-600 mt-1">Share a photo from your swimmer’s lessons and rate your experience. It counts as your review. We look at every photo before it goes on our website.</p>

    <form class="card p-6 mt-6 space-y-5" @submit.prevent="submit">
      <div>
        <p class="label" id="rv-photo-l">Photo</p>
        <div class="flex flex-wrap items-center gap-4">
          <div v-if="previewUrl" class="w-32 h-32 rounded-xl overflow-hidden bg-gray-100"><img :src="previewUrl" alt="Your chosen photo" class="w-full h-full object-cover" /></div>
          <label class="btn-outline px-4 py-2 cursor-pointer inline-block">
            {{ previewUrl ? 'Choose a different photo' : 'Choose a photo' }}
            <input type="file" accept="image/*" class="sr-only" aria-labelledby="rv-photo-l" @change="pick" />
          </label>
        </div>
      </div>

      <fieldset>
        <legend class="label">Your rating</legend>
        <div class="flex gap-1" role="radiogroup" aria-label="Rating out of 5 stars">
          <button v-for="n in 5" :key="n" type="button" role="radio" :aria-checked="rating === n" :aria-label="`${n} star${n === 1 ? '' : 's'}`"
            class="text-3xl leading-none px-0.5" :class="n <= rating ? 'text-yellow-500' : 'text-gray-300'" @click="rating = n">★</button>
        </div>
      </fieldset>

      <div>
        <label class="label" for="rv-cap">What did you like? (optional)</label>
        <textarea id="rv-cap" v-model="caption" class="input" rows="4" maxlength="600" placeholder="A few words about your lessons" />
      </div>

      <label class="flex items-start gap-3 text-sm">
        <input v-model="consent" type="checkbox" class="w-4 h-4 mt-0.5" />
        <span>I’m the parent or guardian of everyone shown, and I give Sunny Sharks Swim School permission to show this photo, my first name and last initial, and my comments on its website.</span>
      </label>

      <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
      <p v-if="done" class="text-green-700" role="status">Thank you! We’ll look at it and, once it’s approved, it will appear on our About page.</p>
      <button class="btn-primary px-6 py-3" :disabled="busy">{{ busy ? 'Sending…' : 'Send photo' }}</button>
    </form>

    <h2 class="text-xl font-semibold mt-10 mb-3">Your photos</h2>
    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!mine.length" class="text-gray-500">You haven’t shared a photo yet.</p>
    <ul v-else class="space-y-3">
      <li v-for="r in mine" :key="r.id" class="card p-3 flex gap-4 items-center">
        <div class="w-20 h-20 rounded-lg overflow-hidden bg-gray-100 shrink-0"><img v-if="urls[r.id]" :src="urls[r.id]" alt="" class="w-full h-full object-cover" /></div>
        <div class="flex-1 min-w-0 text-sm">
          <p class="text-yellow-500">{{ '★'.repeat(r.rating) }}</p>
          <p v-if="r.caption" class="text-gray-700 truncate">{{ r.caption }}</p>
          <p>
            <span v-if="r.status === 'approved'" class="badge bg-green-100 text-green-700">On our website</span>
            <span v-else-if="r.status === 'rejected'" class="badge bg-red-100 text-red-700">Not used</span>
            <span v-else class="badge bg-yellow-100 text-yellow-800">Waiting for approval</span>
          </p>
          <p v-if="r.status === 'rejected' && r.owner_note" class="text-gray-600 mt-1">{{ r.owner_note }}</p>
        </div>
        <button v-if="r.status !== 'approved'" type="button" class="text-sm text-red-700 hover:underline" @click="remove(r)">Delete</button>
        <span v-else class="text-xs text-gray-500 max-w-[8rem]">To take it down, contact us.</span>
      </li>
    </ul>
  </div>
</template>

<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { prepareImage } from '@/utils/media'

const auth = useAuthStore()
const file = ref<{ blob: Blob; type: string } | null>(null)
const previewUrl = ref('')
const rating = ref(5)
const caption = ref('')
const consent = ref(false)
const busy = ref(false)
const error = ref('')
const done = ref(false)
const loading = ref(true)
const mine = ref<any[]>([])
const urls = ref<Record<string, string>>({})

async function pick(e: Event) {
  const input = e.target as HTMLInputElement
  const f = input.files?.[0]
  input.value = ''
  if (!f) return
  error.value = ''; done.value = false
  try {
    const img = await prepareImage(f, 1600)
    file.value = img
    if (previewUrl.value) URL.revokeObjectURL(previewUrl.value)
    previewUrl.value = URL.createObjectURL(img.blob)
  } catch (err: any) { error.value = err?.message ?? 'Could not read that photo' }
}

async function load() {
  const { data } = await supabase.from('photo_reviews').select('*').order('created_at', { ascending: false })
  mine.value = data ?? []
  const map: Record<string, string> = {}
  for (const r of mine.value) {
    const { data: s } = await supabase.storage.from('review-photos').createSignedUrl(r.photo_path, 3600)
    if (s?.signedUrl) map[r.id] = s.signedUrl
  }
  urls.value = map
  loading.value = false
}

async function submit() {
  error.value = ''; done.value = false
  if (!auth.user) return
  if (!file.value) { error.value = 'Choose a photo first.'; return }
  if (!consent.value) { error.value = 'Please confirm you can share this photo.'; return }
  busy.value = true
  const ext = file.value.type === 'image/png' ? 'png' : file.value.type === 'image/webp' ? 'webp' : 'jpg'
  const path = `${auth.user.id}/${crypto.randomUUID()}.${ext}`
  try {
    const { error: upErr } = await supabase.storage.from('review-photos').upload(path, file.value.blob, { contentType: file.value.type })
    if (upErr) throw upErr
    const { error: insErr } = await supabase.from('photo_reviews').insert({ client_id: auth.user.id, photo_path: path, rating: rating.value, caption: caption.value.trim() || null, consent: consent.value })
    if (insErr) { await supabase.storage.from('review-photos').remove([path]); throw insErr }
    done.value = true
    file.value = null; if (previewUrl.value) URL.revokeObjectURL(previewUrl.value); previewUrl.value = ''
    caption.value = ''; consent.value = false; rating.value = 5
    await load()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not send your photo'
  } finally { busy.value = false }
}

async function remove(r: any) {
  const { error: err } = await supabase.from('photo_reviews').delete().eq('id', r.id)
  if (err) { error.value = err.message; return }
  await supabase.storage.from('review-photos').remove([r.photo_path])
  await load()
}

onMounted(load)
onBeforeUnmount(() => { if (previewUrl.value) URL.revokeObjectURL(previewUrl.value) })
</script>

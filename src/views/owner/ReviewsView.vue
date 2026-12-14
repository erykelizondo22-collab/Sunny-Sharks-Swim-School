<template>
  <div>
    <h1 class="text-3xl font-bold">Photo reviews</h1>
    <p class="text-gray-600 max-w-2xl mb-6">Parents send a photo and a star rating. Nothing appears on your About page until you approve it. Look at who is in the photo before you approve.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <h2 class="font-semibold mb-3">Waiting for approval ({{ pending.length }})</h2>
      <p v-if="!pending.length" class="text-gray-500 mb-8">Nothing waiting.</p>
      <div class="grid md:grid-cols-2 gap-4 mb-10">
        <article v-for="r in pending" :key="r.id" class="card p-4">
          <img v-if="urls[r.id]" :src="urls[r.id]" alt="Submitted photo" class="w-full max-h-80 object-contain rounded-lg bg-gray-50" />
          <p class="text-yellow-500 text-lg mt-3">{{ '★'.repeat(r.rating) }}</p>
          <p v-if="r.caption" class="text-sm text-gray-800 whitespace-pre-line">{{ r.caption }}</p>
          <p class="text-xs text-gray-500 mt-1">{{ names[r.client_id] || 'Parent' }} · {{ fmtDate(r.created_at) }} · parent confirmed permission</p>
          <div class="flex flex-wrap items-end gap-2 mt-3">
            <button class="btn-primary px-4 py-2" :disabled="busyId === r.id" @click="approve(r)">{{ busyId === r.id ? 'Working…' : 'Approve and publish' }}</button>
            <input v-model="notes[r.id]" class="input flex-1 min-w-[8rem]" :aria-label="`Note if you decline`" placeholder="Note if you decline (optional)" />
            <button class="rounded-lg border border-gray-300 px-4 py-2 font-medium hover:bg-gray-50" :disabled="busyId === r.id" @click="decline(r)">Decline</button>
          </div>
        </article>
      </div>

      <h2 class="font-semibold mb-3">On your site ({{ approved.length }})</h2>
      <p v-if="!approved.length" class="text-gray-500">Nothing published yet.</p>
      <div class="grid sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <article v-for="r in approved" :key="r.id" class="card p-3">
          <img :src="store.publicMediaUrl(r.public_path)" alt="" class="w-full h-40 object-cover rounded-lg" />
          <p class="text-yellow-500 mt-2">{{ '★'.repeat(r.rating) }}</p>
          <p class="text-xs text-gray-500">{{ names[r.client_id] || 'Parent' }}</p>
          <button class="text-sm text-red-700 hover:underline mt-2" :disabled="busyId === r.id" @click="takeDown(r)">Take down</button>
        </article>
      </div>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { uploadSiteImage, removeSiteImage } from '@/utils/media'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { fmtDate } from '@/utils/format'

const store = useSiteConfigStore()
const rows = ref<any[]>([])
const urls = ref<Record<string, string>>({})
const names = ref<Record<string, string>>({})
const notes = reactive<Record<string, string>>({})
const loading = ref(true)
const busyId = ref('')
const error = ref('')
const pending = computed(() => rows.value.filter((r) => r.status === 'pending'))
const approved = computed(() => rows.value.filter((r) => r.status === 'approved'))

async function load() {
  const { data, error: err } = await supabase.from('photo_reviews').select('*').order('created_at', { ascending: false })
  if (err) { error.value = err.message; loading.value = false; return }
  rows.value = data ?? []
  const ids = [...new Set(rows.value.map((r) => r.client_id))]
  if (ids.length) {
    const { data: ps } = await supabase.from('profiles').select('id, full_name').in('id', ids)
    names.value = Object.fromEntries((ps ?? []).map((p: any) => [p.id, p.full_name]))
  }
  const map: Record<string, string> = {}
  for (const r of pending.value) {
    const { data: s } = await supabase.storage.from('review-photos').createSignedUrl(r.photo_path, 3600)
    if (s?.signedUrl) map[r.id] = s.signedUrl
  }
  urls.value = map
  loading.value = false
}

async function approve(r: any) {
  error.value = ''; busyId.value = r.id
  let published: string | null = null
  try {
    const { data: blob, error: dl } = await supabase.storage.from('review-photos').download(r.photo_path)
    if (dl || !blob) throw dl ?? new Error('Could not read the photo')
    published = await uploadSiteImage(new File([blob], 'photo', { type: blob.type || 'image/jpeg' }), 'reviews')
    const { error: err } = await supabase.rpc('owner_approve_review', { p_id: r.id, p_public_path: published })
    if (err) { await removeSiteImage(published); throw err }
    await supabase.storage.from('review-photos').remove([r.photo_path])
    await load()
  } catch (e: any) { error.value = e?.message ?? 'Could not approve' } finally { busyId.value = '' }
}

async function decline(r: any) {
  error.value = ''; busyId.value = r.id
  const { error: err } = await supabase.rpc('owner_reject_review', { p_id: r.id, p_note: notes[r.id] ?? '' })
  busyId.value = ''
  if (err) { error.value = err.message; return }
  await load()
}

async function takeDown(r: any) {
  if (!window.confirm('Take this photo off your website?')) return
  error.value = ''; busyId.value = r.id
  const old = r.public_path
  const { error: err } = await supabase.rpc('owner_reject_review', { p_id: r.id, p_note: null })
  if (!err) await removeSiteImage(old)
  busyId.value = ''
  if (err) { error.value = err.message; return }
  await load()
}

onMounted(load)
</script>

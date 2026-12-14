<template>
  <div class="max-w-3xl space-y-8">
    <div>
      <h1 class="text-3xl font-bold mb-1">Profile</h1>
      <p class="text-gray-600">Your details, photo and bio. Whether you’re listed on the public site is decided by the owner, and changes to a public profile show up only after the owner approves them.</p>
    </div>
    <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <form class="card p-6 space-y-4" @submit.prevent="save">
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="ip-n">Full name</label><input id="ip-n" v-model="f.full_name" class="input" required /></div>
          <div><label class="label" for="ip-p">Phone</label><input id="ip-p" v-model="f.phone" type="tel" class="input" /></div>
        </div>
        <div class="flex flex-wrap items-center gap-4">
          <div class="w-20 h-20 rounded-full bg-primary-50 overflow-hidden flex items-center justify-center shrink-0">
            <img v-if="photoShown" :src="photoShown" alt="Your photo" class="w-full h-full object-cover" />
            <span v-else class="text-2xl font-bold text-primary">{{ (f.full_name || '?').charAt(0) }}</span>
          </div>
          <div>
            <label class="btn-outline px-4 py-2 cursor-pointer inline-block">
              {{ photoShown ? 'Choose a different photo' : 'Choose a photo' }}
              <input type="file" accept="image/*" class="sr-only" @change="pickPhoto" />
            </label>
            <p class="text-xs text-gray-500 mt-1">A clear photo of your face works best. The owner approves it before it appears on the site.</p>
          </div>
        </div>
        <div v-if="draft?.status === 'pending'" class="rounded-lg bg-yellow-50 border border-yellow-200 px-4 py-3 text-sm text-yellow-900" role="status">Your changes are waiting for the owner’s approval. The public site keeps showing your current profile until then.</div>
        <div v-else-if="draft?.status === 'rejected'" class="rounded-lg bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-800" role="status">The owner didn’t approve your last changes<span v-if="draft.owner_note">: “{{ draft.owner_note }}”</span>. Edit them and save again to resubmit.</div>
        <div><label class="label" for="ip-b">Bio</label><textarea id="ip-b" v-model="f.bio" class="input" rows="5" placeholder="Your experience, teaching style, certifications…" /></div>
        <div><label class="label" for="ip-s">Specialties (comma separated)</label><input id="ip-s" v-model="f.specialties" class="input" placeholder="infant water safety, stroke refinement" /></div>
        <div class="flex items-center gap-3">
          <button class="btn-primary" :disabled="saving">{{ saving ? 'Saving…' : 'Save profile' }}</button>
          <span v-if="saved" class="text-sm text-green-700">{{ savedMsg }}</span>
        </div>
      </form>

      <section class="card p-6">
        <h2 class="font-semibold mb-3">Your assignment</h2>
        <dl class="grid sm:grid-cols-2 gap-4 text-sm">
          <div class="sm:col-span-2">
            <dt class="text-gray-500">Your weekly hours (Eastern time)</dt>
            <dd class="font-medium">
              <ul v-if="hours.length" class="mt-1 space-y-0.5">
                <li v-for="h in hours" :key="h.day"><span class="inline-block w-12">{{ h.day }}</span>{{ h.text }}</li>
              </ul>
              <span v-else>Not set yet. The owner sets these, and you can only be booked inside them.</span>
            </dd>
          </div>
          <div><dt class="text-gray-500">Max lessons per day</dt><dd class="font-medium">{{ info.max_daily_lessons }}</dd></div>
          <div><dt class="text-gray-500">Hourly rate</dt><dd class="font-medium">{{ money(info.hourly_rate_cents) }}</dd></div>
          <div><dt class="text-gray-500">Mileage rate</dt><dd class="font-medium">{{ money(info.mileage_rate_cents_per_mile) }} / mile</dd></div>
          <div><dt class="text-gray-500">Start date</dt><dd class="font-medium">{{ fmtDate(info.hire_date) }}</dd></div>
        </dl>
        <p class="text-xs text-gray-500 mt-4">Hours, rates and limits are set by the owner. Contact them to request changes.</p>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import { onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { prepareImage } from '@/utils/media'
import { fmtDate, money } from '@/utils/format'

const auth = useAuthStore()
const site = useSiteConfigStore()
const draft = ref<any>(null)
const photoShown = ref('')            // what the preview circle shows
const pendingPhoto = ref<{ blob: Blob; type: string } | null>(null)
const savedMsg = ref('Saved')
let previewUrl = ''

function setPreview(url: string, isBlob = false) {
  if (previewUrl) URL.revokeObjectURL(previewUrl)
  previewUrl = isBlob ? url : ''
  photoShown.value = url
}
onBeforeUnmount(() => { if (previewUrl) URL.revokeObjectURL(previewUrl) })

async function pickPhoto(e: Event) {
  const input = e.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (!file) return
  error.value = ''
  try {
    const img = await prepareImage(file, 1200)
    pendingPhoto.value = img
    setPreview(URL.createObjectURL(img.blob), true)
  } catch (err: any) { error.value = err?.message ?? 'Could not read that photo' }
}

async function loadDraft(uid: string) {
  const { data } = await supabase.from('instructor_profile_drafts').select('*').eq('instructor_id', uid).maybeSingle()
  draft.value = data ?? null
}
const f = reactive({ full_name: '', phone: '', bio: '', specialties: '' })
const info = ref<any>({})
const loading = ref(true)
const saving = ref(false)
const saved = ref(false)
const error = ref('')
const hours = ref<{ day: string; text: string }[]>([])
const t12 = (t: string) => { const [h, m] = t.split(':').map(Number); return `${((h + 11) % 12) + 1}${m ? ':' + String(m).padStart(2, '0') : ''} ${h < 12 ? 'AM' : 'PM'}` }

async function save() {
  if (!auth.user) return
  error.value = ''; saved.value = false; saving.value = true
  const uid = auth.user.id
  try {
    await auth.updateProfile({ full_name: f.full_name.trim(), phone: f.phone.trim() || null })
    const bio = f.bio.trim() || null
    const specialties = f.specialties.split(',').map((x) => x.trim()).filter(Boolean)

    // A new photo always waits in the private drafts folder for the owner to approve
    let photoPath: string | null = draft.value?.photo_path ?? null
    if (pendingPhoto.value) {
      const ext = pendingPhoto.value.type === 'image/png' ? 'png' : pendingPhoto.value.type === 'image/webp' ? 'webp' : 'jpg'
      const path = `${uid}/${crypto.randomUUID()}.${ext}`
      const { error: upErr } = await supabase.storage.from('instructor-drafts').upload(path, pendingPhoto.value.blob, { contentType: pendingPhoto.value.type })
      if (upErr) throw upErr
      if (photoPath) await supabase.storage.from('instructor-drafts').remove([photoPath])
      photoPath = path
    }

    const listed = !!info.value.show_on_site
    const same = (info.value.bio ?? null) === bio && (info.value.specialties ?? []).join('|') === specialties.join('|')
    if (listed || photoPath) {
      if (listed && same && !photoPath) {
        if (draft.value) await supabase.from('instructor_profile_drafts').delete().eq('instructor_id', uid)
        savedMsg.value = 'Saved'
      } else {
        if (!listed) {
          // Not on the public site, so bio and specialties save right away; only the photo waits
          const { error: e1 } = await supabase.from('instructor_profiles').update({ bio, specialties }).eq('id', uid)
          if (e1) throw e1
          info.value = { ...info.value, bio, specialties }
        }
        const { error: e2 } = await supabase.from('instructor_profile_drafts').upsert({ instructor_id: uid, bio, specialties, photo_path: photoPath }, { onConflict: 'instructor_id' })
        if (e2) throw e2
        savedMsg.value = listed ? 'Sent to the owner for approval' : 'Saved. Your photo is waiting for the owner’s approval'
      }
    } else {
      const { error: e3 } = await supabase.from('instructor_profiles').update({ bio, specialties }).eq('id', uid)
      if (e3) throw e3
      info.value = { ...info.value, bio, specialties }
      if (draft.value) await supabase.from('instructor_profile_drafts').delete().eq('instructor_id', uid)
      savedMsg.value = 'Saved'
    }
    pendingPhoto.value = null
    await loadDraft(uid)
    saved.value = true
    setTimeout(() => { saved.value = false }, 4000)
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
  await loadDraft(auth.user.id)
  // Show their pending edits if they have any, otherwise what is live
  f.bio = draft.value ? (draft.value.bio ?? '') : (data?.bio ?? '')
  f.specialties = (draft.value ? draft.value.specialties : (data?.specialties ?? [])).join(', ')
  if (draft.value?.photo_path) {
    const { data: signed } = await supabase.storage.from('instructor-drafts').createSignedUrl(draft.value.photo_path, 3600)
    if (signed?.signedUrl) setPreview(signed.signedUrl)
  } else if (data?.photo_path) {
    setPreview(site.publicMediaUrl(data.photo_path))
  }
  const { data: av } = await supabase.from('instructor_availability').select('weekday, start_time, end_time').eq('instructor_id', auth.user.id).order('start_time')
  const names = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
  hours.value = [1, 2, 3, 4, 5, 6, 0].map((d) => ({ day: names[d], blocks: (av ?? []).filter((x: any) => x.weekday === d) }))
    .filter((x) => x.blocks.length)
    .map((x) => ({ day: x.day, text: x.blocks.map((b: any) => `${t12(b.start_time)} – ${t12(b.end_time)}`).join(', ') }))
  loading.value = false
})
</script>

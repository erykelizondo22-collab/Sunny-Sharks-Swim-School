<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Instructors</h1>
        <p class="text-gray-600">Pay rates, service zones, credentials, and what appears on the public site.</p>
      </div>
    </div>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>

    <!-- Add an instructor -->
    <form class="card p-5 mb-8 flex flex-wrap items-end gap-3" @submit.prevent="addInstructor">
      <div class="flex-1 min-w-[16rem]">
        <label class="label" for="new-email">Add an instructor by account email</label>
        <input id="new-email" v-model="newEmail" type="email" class="input" placeholder="They must sign up first at /register" required />
      </div>
      <button class="btn-primary px-5 py-3" :disabled="adding">{{ adding ? 'Adding…' : 'Make instructor' }}</button>
    </form>

    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!rows.length" class="text-gray-600">No instructors yet.</p>

    <div class="space-y-6">
      <section v-for="r in rows" :key="r.id" class="card p-6">
        <div class="flex flex-wrap items-start justify-between gap-3 mb-4">
          <div>
            <h2 class="font-semibold text-lg">{{ r.name || 'Unnamed' }}</h2>
            <p class="text-sm text-gray-500">{{ r.email }}<span v-if="r.phone"> · {{ r.phone }}</span></p>
          </div>
          <div class="flex gap-4 text-sm">
            <label class="flex items-center gap-2"><input v-model="r.is_active" type="checkbox" class="w-4 h-4" /> Active</label>
            <label class="flex items-center gap-2"><input v-model="r.show_on_site" type="checkbox" class="w-4 h-4" /> Show on public site</label>
          </div>
        </div>

        <div class="grid md:grid-cols-2 gap-6">
          <div class="space-y-4">
            <div><label class="label" :for="`t-${r.id}`">Public title</label><input :id="`t-${r.id}`" v-model="r.public_title" class="input" placeholder="e.g. Lead Instructor" /></div>
            <div><label class="label" :for="`b-${r.id}`">Bio (public if shown)</label><textarea :id="`b-${r.id}`" v-model="r.bio" class="input" rows="4" /></div>
            <div><label class="label" :for="`sp-${r.id}`">Specialties (comma separated)</label><input :id="`sp-${r.id}`" v-model="r.specialties_text" class="input" /></div>
            <div class="flex items-center gap-4">
              <div class="w-16 h-16 rounded-full bg-primary-50 overflow-hidden flex items-center justify-center">
                <img v-if="r.photo_path" :src="store.publicMediaUrl(r.photo_path)" alt="" class="w-full h-full object-cover" />
                <span v-else class="font-bold text-primary">{{ (r.name || '?').charAt(0) }}</span>
              </div>
              <label class="btn-outline px-4 py-2 cursor-pointer" :class="photoBusy === r.id ? 'opacity-50 pointer-events-none' : ''">
                {{ photoBusy === r.id ? 'Uploading…' : 'Upload photo' }}
                <input type="file" accept="image/*" class="sr-only" @change="uploadPhoto($event, r)" />
              </label>
            </div>
          </div>

          <div class="space-y-4">
            <div class="grid grid-cols-2 gap-3">
              <div><label class="label" :for="`hr-${r.id}`">Hourly pay ($)</label><input :id="`hr-${r.id}`" v-model.number="r.hourly" type="number" min="0" step="0.5" class="input" /></div>
              <div><label class="label" :for="`mr-${r.id}`">Mileage ($/mile)</label><input :id="`mr-${r.id}`" v-model.number="r.mileage" type="number" min="0" step="0.01" class="input" /></div>
              <div><label class="label" :for="`md-${r.id}`">Max lessons / day</label><input :id="`md-${r.id}`" v-model.number="r.max_daily_lessons" type="number" min="1" class="input" /></div>
              <div><label class="label" :for="`bf-${r.id}`">Buffer (minutes)</label><input :id="`bf-${r.id}`" v-model.number="r.buffer_minutes" type="number" min="0" class="input" /></div>
            </div>
            <fieldset>
              <legend class="label">Service zones</legend>
              <div class="grid grid-cols-2 gap-1">
                <label v-for="z in ZONE_IDS" :key="z" class="flex items-center gap-2 text-sm"><input v-model="r.service_zones" type="checkbox" :value="z" class="w-4 h-4" /> {{ titleCase(z) }}</label>
              </div>
            </fieldset>
          </div>
        </div>

        <!-- Credentials -->
        <div class="mt-6 border-t border-gray-100 pt-4">
          <h3 class="font-medium mb-2">Credentials</h3>
          <p v-if="!(creds[r.id]?.length)" class="text-sm text-gray-500">None uploaded yet.</p>
          <ul class="space-y-2">
            <li v-for="c in creds[r.id] ?? []" :key="c.id" class="flex flex-wrap items-center justify-between gap-2 text-sm">
              <span>
                <span class="font-medium uppercase">{{ label(c.type) }}</span> · {{ c.issuer }}
                <span v-if="c.certificate_number" class="text-gray-500"> · #{{ c.certificate_number }}</span> ·
                <span :class="credClass(c.expiry_date)">{{ credText(c.expiry_date) }}</span>
              </span>
              <button type="button" class="btn-ghost px-3 py-1 text-sm" @click="verify(c)">{{ c.verified_at ? 'Verified ✓ (undo)' : 'Mark verified' }}</button>
            </li>
          </ul>
        </div>

        <div class="mt-6 flex items-center gap-3">
          <button type="button" class="btn-primary px-5 py-2" :disabled="busy === r.id" @click="save(r)">{{ busy === r.id ? 'Saving…' : 'Save instructor' }}</button>
          <span v-if="ok === r.id" class="text-sm text-green-700">Saved</span>
        </div>
      </section>
    </div>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { ZONE_IDS, titleCase, label, daysUntil, fmtDate } from '@/utils/format'

const store = useSiteConfigStore()
const auth = useAuthStore()

interface Row {
  id: string; name: string; email: string; phone: string; bio: string; public_title: string; specialties_text: string
  service_zones: string[]; max_daily_lessons: number; buffer_minutes: number; hourly: number; mileage: number
  is_active: boolean; show_on_site: boolean; photo_path: string | null
}
const rows = ref<Row[]>([])
const creds = ref<Record<string, any[]>>({})
const loading = ref(true)
const busy = ref('')
const ok = ref('')
const error = ref('')
const newEmail = ref('')
const adding = ref(false)
const photoBusy = ref('')

async function load() {
  const [{ data, error: err }, { data: cs }] = await Promise.all([
    supabase.from('instructor_profiles').select('*, profiles(full_name, email, phone)').order('hire_date'),
    supabase.from('instructor_credentials').select('*').order('expiry_date'),
  ])
  if (err) { error.value = err.message; loading.value = false; return }
  rows.value = (data ?? []).map((p: any) => ({
    id: p.id, name: p.profiles?.full_name ?? '', email: p.profiles?.email ?? '', phone: p.profiles?.phone ?? '',
    bio: p.bio ?? '', public_title: p.public_title ?? '', specialties_text: (p.specialties ?? []).join(', '),
    service_zones: [...(p.service_zones ?? [])], max_daily_lessons: p.max_daily_lessons, buffer_minutes: p.buffer_minutes,
    hourly: p.hourly_rate_cents / 100, mileage: (p.mileage_rate_cents_per_mile ?? 0) / 100,
    is_active: p.is_active, show_on_site: !!p.show_on_site, photo_path: p.photo_path ?? null,
  }))
  const grouped: Record<string, any[]> = {}
  for (const c of cs ?? []) (grouped[c.instructor_id] ??= []).push(c)
  creds.value = grouped
  loading.value = false
}

async function save(r: Row) {
  error.value = ''; ok.value = ''; busy.value = r.id
  const { error: err } = await supabase.from('instructor_profiles').update({
    bio: r.bio.trim() || null,
    public_title: r.public_title.trim() || null,
    specialties: r.specialties_text.split(',').map((s) => s.trim()).filter(Boolean),
    service_zones: r.service_zones,
    max_daily_lessons: Math.max(1, Math.round(r.max_daily_lessons || 1)),
    buffer_minutes: Math.max(0, Math.round(r.buffer_minutes || 0)),
    hourly_rate_cents: Math.max(0, Math.round((r.hourly || 0) * 100)),
    mileage_rate_cents_per_mile: Math.max(0, Math.round((r.mileage || 0) * 100)),
    is_active: r.is_active,
    show_on_site: r.show_on_site,
  }).eq('id', r.id)
  busy.value = ''
  if (err) { error.value = err.message; return }
  ok.value = r.id
  setTimeout(() => { if (ok.value === r.id) ok.value = '' }, 3000)
}

async function uploadPhoto(e: Event, r: Row) {
  const input = e.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (!file) return
  error.value = ''
  if (!file.type.startsWith('image/')) { error.value = 'Please choose an image file.'; return }
  if (file.size > 5 * 1024 * 1024) { error.value = 'Photos must be 5 MB or smaller.'; return }
  photoBusy.value = r.id
  try {
    const ext = (file.name.split('.').pop() ?? 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '') || 'jpg'
    const path = `instructors/${r.id}-${Date.now()}.${ext}`
    const up = await supabase.storage.from('site-media').upload(path, file, { contentType: file.type, upsert: false })
    if (up.error) throw up.error
    const old = r.photo_path
    const { error: err } = await supabase.from('instructor_profiles').update({ photo_path: path }).eq('id', r.id)
    if (err) throw err
    r.photo_path = path
    if (old) await supabase.storage.from('site-media').remove([old])
  } catch (err: any) {
    error.value = err?.message ?? 'Upload failed'
  } finally {
    photoBusy.value = ''
  }
}

async function verify(c: any) {
  const verified = !!c.verified_at
  const { error: err } = await supabase.from('instructor_credentials')
    .update(verified ? { verified_by: null, verified_at: null } : { verified_by: auth.user?.id, verified_at: new Date().toISOString() })
    .eq('id', c.id)
  if (err) { error.value = err.message; return }
  await load()
}

async function addInstructor() {
  error.value = ''; adding.value = true
  try {
    const email = newEmail.value.trim()
    const { data: prof, error: pErr } = await supabase.from('profiles').select('id, role').ilike('email', email).maybeSingle()
    if (pErr) throw pErr
    if (!prof) throw new Error('No account with that email yet. Ask them to register first, then add them here.')
    if (prof.role === 'owner') throw new Error('That account is an owner and can’t be made an instructor.')
    const { error: rErr } = await supabase.from('profiles').update({ role: 'instructor' }).eq('id', prof.id)
    if (rErr) throw rErr
    const { error: iErr } = await supabase.from('instructor_profiles').upsert({ id: prof.id, service_zones: ['pembroke_pines'] }, { onConflict: 'id', ignoreDuplicates: true })
    if (iErr) throw iErr
    newEmail.value = ''
    await load()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not add instructor'
  } finally {
    adding.value = false
  }
}

const credText = (d: string) => {
  const n = daysUntil(d)
  return n < 0 ? `expired ${fmtDate(d)}` : n <= 30 ? `expires in ${n} day${n === 1 ? '' : 's'}` : `expires ${fmtDate(d)}`
}
const credClass = (d: string) => (daysUntil(d) < 0 ? 'text-red-600 font-medium' : daysUntil(d) <= 30 ? 'text-yellow-700 font-medium' : 'text-gray-600')

onMounted(load)
</script>

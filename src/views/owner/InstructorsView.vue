<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Instructors</h1>
        <p class="text-gray-600">Weekly hours, pay rates, credentials, and what appears on the public site. Every instructor teaches in every zone; their hours decide when they can be booked.</p>
      </div>
    </div>
    <BufferSetting />

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="removedNote" class="text-green-700 mb-4" role="status">{{ removedNote }}</p>
    <p v-if="pendingCount" class="rounded-lg bg-yellow-50 border border-yellow-200 px-4 py-3 text-yellow-900 mb-4" role="status">{{ pendingCount }} instructor{{ pendingCount === 1 ? ' is' : 's are' }} waiting for you to approve a profile update. Look for the yellow box below.</p>

    <!-- Invite by text message -->
    <section class="card p-5 mb-4 border-primary/30">
      <h2 class="font-semibold">Invite an instructor by text message</h2>
      <p class="text-sm text-gray-600 mb-3">Enter their name and number, make a one-time link, and send it from your phone. They open it, choose their own email and password, and are in. The link works once and expires in 7 days.</p>
      <form class="grid sm:grid-cols-2 lg:grid-cols-4 gap-3 items-end" @submit.prevent="makeInvite">
        <div><label class="label" for="iv-name">Their name</label><input id="iv-name" v-model="invite.name" class="input" required /></div>
        <div><label class="label" for="iv-phone">Mobile number</label><input id="iv-phone" v-model="invite.phone" type="tel" class="input" placeholder="(754) 555-0123" /></div>
        <div>
          <label class="label" for="iv-level">Pay level</label>
          <select id="iv-level" v-model="invite.payLevelId" class="input">
            <option value="">Set it later</option>
            <option v-for="l in levels" :key="l.id" :value="l.id">{{ l.name }} — ${{ (l.hourly_rate_cents / 100).toFixed(2) }}/hr, ${{ (l.travel_rate_cents / 100).toFixed(2) }}/hr driving</option>
          </select>
        </div>
        <div>
          <label class="label" for="iv-type">Worker type</label>
          <select id="iv-type" v-model="invite.workerType" class="input">
            <option value="employee">Employee</option>
            <option value="contractor">Contractor</option>
          </select>
        </div>
        <div class="sm:col-span-2 lg:col-span-4"><button class="btn-primary px-5 py-3" :disabled="inviting">{{ inviting ? 'Making link…' : 'Create invite link' }}</button></div>
      </form>

      <div v-if="madeInvite" class="mt-4 rounded-lg bg-primary-50 p-4" role="status">
        <p class="font-medium">Link ready for {{ madeInvite.name }}</p>
        <div class="flex gap-2 mt-2">
          <input :value="madeInvite.url" readonly class="input flex-1 text-sm" aria-label="Invite link" @focus="($event.target as HTMLInputElement).select()" />
          <button type="button" class="btn-outline px-4" @click="copyInvite">Copy</button>
        </div>
        <div class="flex flex-wrap gap-2 mt-3">
          <a :href="madeInvite.smsHref" class="btn-primary px-4 py-2 text-sm">Text it</a>
          <button v-if="canShare" type="button" class="btn-outline px-4 py-2 text-sm" @click="shareInvite">Share…</button>
        </div>
        <p class="text-xs text-gray-600 mt-2">“Text it” opens your Messages app with the link filled in. You can edit the message before sending. The link is shown only now, so copy it or send it before you leave this page. If you lose it, make a new one.</p>
        <p v-if="inviteNote" class="text-sm text-green-700 mt-1">{{ inviteNote }}</p>
      </div>

      <div v-if="pendingInvites.length" class="mt-5 border-t border-gray-100 pt-4">
        <h3 class="text-sm font-medium mb-2">Waiting to be used</h3>
        <ul class="divide-y divide-gray-100 text-sm">
          <li v-for="i in pendingInvites" :key="i.id" class="flex flex-wrap items-center justify-between gap-2 py-2">
            <span><span class="font-medium">{{ i.full_name }}</span><span v-if="i.phone" class="text-gray-500"> · {{ i.phone }}</span> <span class="text-gray-500">· expires {{ fmtDate(i.expires_at) }}</span></span>
            <button type="button" class="btn-ghost px-3 py-1 text-sm" @click="revokeInvite(i)">Cancel link</button>
          </li>
        </ul>
      </div>
    </section>

    <!-- Add an instructor -->
    <div class="grid lg:grid-cols-2 gap-4 mb-8">
      <form class="card p-5 space-y-3" @submit.prevent="createInstructor">
        <h2 class="font-semibold">Create a new instructor account</h2>
        <p class="text-sm text-gray-600">They get a login right away. Leave the password blank to email them an invite to choose their own.</p>
        <div class="grid sm:grid-cols-2 gap-3">
          <div><label class="label" for="ni-name">Full name</label><input id="ni-name" v-model="fresh.name" class="input" required /></div>
          <div><label class="label" for="ni-email">Email</label><input id="ni-email" v-model="fresh.email" type="email" class="input" required /></div>
          <div><label class="label" for="ni-phone">Phone</label><input id="ni-phone" v-model="fresh.phone" class="input" /></div>
          <div><label class="label" for="ni-pw">Password (optional, 10+ characters)</label><input id="ni-pw" v-model="fresh.password" type="password" autocomplete="new-password" class="input" /></div>
          <div><label class="label" for="ni-rate">Hourly pay ($)</label><input id="ni-rate" v-model.number="fresh.hourly" type="number" min="0" step="0.5" class="input" /></div>
          <div><label class="label" for="ni-mile">Mileage ($/mile)</label><input id="ni-mile" v-model.number="fresh.mileage" type="number" min="0" step="0.01" class="input" /></div>
        </div>
        <button class="btn-primary px-5 py-3" :disabled="adding === 'new'">{{ adding === 'new' ? 'Creating…' : 'Create instructor' }}</button>
        <p v-if="createdNote" class="text-sm text-green-700" role="status">{{ createdNote }}</p>
      </form>

      <form class="card p-5 space-y-3" @submit.prevent="addInstructor">
        <h2 class="font-semibold">Or promote someone who already signed up</h2>
        <div>
          <label class="label" for="new-email">Their account email</label>
          <input id="new-email" v-model="newEmail" type="email" class="input" placeholder="They must have registered first" required />
        </div>
        <button class="btn-outline px-5 py-3" :disabled="adding === 'existing'">{{ adding === 'existing' ? 'Adding…' : 'Make instructor' }}</button>
      </form>
    </div>

    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!rows.length" class="text-gray-600">No instructors yet.</p>

    <div class="space-y-6">
      <section v-for="r in rows" :key="r.id" class="card p-6" :class="r.is_active ? '' : 'opacity-75 border-red-200'">
        <div class="flex flex-wrap items-start justify-between gap-3 mb-4">
          <div>
            <h2 class="font-semibold text-lg">{{ r.name || 'Unnamed' }} <span v-if="!r.is_active" class="badge bg-red-100 text-red-700 align-middle ml-2">Removed</span></h2>
            <p class="text-sm text-gray-500">{{ r.email }}<span v-if="r.phone"> · {{ r.phone }}</span></p>
          </div>
          <div class="flex flex-wrap items-center gap-4 text-sm">
            <label v-if="r.is_active" class="flex items-center gap-2"><input v-model="r.show_on_site" type="checkbox" class="w-4 h-4" /> Show on public site</label>
            <label v-if="r.is_active" class="flex items-center gap-2" title="Nobody can assign them a lesson, and the site shows “Fully booked”"><input v-model="r.fully_booked" type="checkbox" class="w-4 h-4" /> Fully booked (no new lessons)</label>
            <button v-if="r.is_active" type="button" class="rounded-lg border border-red-300 px-4 py-2 font-medium text-red-700 hover:bg-red-50" :disabled="busy === r.id" @click="removeInstructor(r)">Remove instructor…</button>
            <button v-else type="button" class="btn-outline px-4 py-2" :disabled="busy === r.id" @click="reinstate(r)">Reinstate</button>
          </div>
        </div>

        <div v-if="drafts[r.id]?.status === 'pending'" class="rounded-lg bg-yellow-50 border border-yellow-300 p-4 mb-6">
          <h3 class="font-semibold text-yellow-900">Profile update waiting for your approval</h3>
          <p class="text-sm text-yellow-900 mb-3">{{ r.show_on_site ? 'They are on the public site, so nothing changes there until you approve.' : 'They are not on the public site yet.' }}</p>
          <div class="grid sm:grid-cols-2 gap-4 text-sm">
            <div>
              <p class="font-medium mb-1">New bio</p>
              <p class="whitespace-pre-line text-gray-800">{{ drafts[r.id].bio || '(empty)' }}</p>
              <p class="font-medium mt-3 mb-1">New specialties</p>
              <p class="text-gray-800">{{ (drafts[r.id].specialties ?? []).join(', ') || '(none)' }}</p>
            </div>
            <div v-if="draftPhotoUrl[r.id]">
              <p class="font-medium mb-1">New photo</p>
              <img :src="draftPhotoUrl[r.id]" alt="New photo from the instructor" class="w-28 h-28 rounded-full object-cover border border-yellow-300" />
            </div>
          </div>
          <div class="flex flex-wrap items-end gap-3 mt-4">
            <button type="button" class="btn-primary px-4 py-2" :disabled="reviewBusy === r.id" @click="approveDraft(r)">{{ reviewBusy === r.id ? 'Working…' : 'Approve and publish' }}</button>
            <div class="flex-1 min-w-[12rem]"><label class="label" :for="`rn-${r.id}`">Note if you decline (optional)</label><input :id="`rn-${r.id}`" v-model="rejectNote[r.id]" class="input" placeholder="e.g. Please use a photo with just you" /></div>
            <button type="button" class="rounded-lg border border-gray-300 px-4 py-2 font-medium hover:bg-white" :disabled="reviewBusy === r.id" @click="rejectDraft(r)">Decline</button>
          </div>
        </div>
        <p v-else-if="drafts[r.id]?.status === 'rejected'" class="text-sm text-gray-600 mb-4">You declined their last update. They can edit and send it again.</p>

        <fieldset class="grid sm:grid-cols-3 gap-3 mb-6 border border-gray-100 rounded-lg p-4">
          <legend class="px-2 text-sm font-medium">Contact (private)</legend>
          <div><label class="label" :for="`nm-${r.id}`">Full name</label><input :id="`nm-${r.id}`" v-model="r.name" class="input" /></div>
          <div><label class="label" :for="`em-${r.id}`">Login email</label><input :id="`em-${r.id}`" v-model="r.email" type="email" class="input" /></div>
          <div><label class="label" :for="`ph-${r.id}`">Phone</label><input :id="`ph-${r.id}`" v-model="r.phone" class="input" /></div>
          <p v-if="r.email !== r.originalEmail" class="sm:col-span-3 text-xs text-yellow-700">Changing the email also changes what they sign in with.</p>
        </fieldset>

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
              <div v-if="!r.is_owner">
                <label class="label" :for="`pl-${r.id}`">Pay level</label>
                <select :id="`pl-${r.id}`" v-model="r.pay_level_id" class="input" @change="pickLevel(r)">
                  <option value="">Custom rate</option>
                  <option v-for="l in levels" :key="l.id" :value="l.id">{{ l.name }} — ${{ (l.hourly_rate_cents / 100).toFixed(2) }}/hr, driving ${{ (l.travel_rate_cents / 100).toFixed(2) }}</option>
                </select>
              </div>
              <div v-if="!r.is_owner"><label class="label" :for="`hr-${r.id}`">Hourly pay ($) — all working time</label><input :id="`hr-${r.id}`" v-model.number="r.hourly" type="number" min="0" step="0.5" class="input" :readonly="!!r.pay_level_id" /></div>
              <div v-if="!r.is_owner"><label class="label" :for="`tr-${r.id}`">Driving &amp; waiting pay ($/hr)</label><input :id="`tr-${r.id}`" v-model.number="r.travel" type="number" min="0" step="0.5" class="input" :readonly="!!r.pay_level_id" /></div>
              <div v-if="!r.is_owner"><label class="label" :for="`mr-${r.id}`">Mileage ($/mile, optional extra)</label><input :id="`mr-${r.id}`" v-model.number="r.mileage" type="number" min="0" step="0.01" class="input" /></div>
              <div><label class="label" :for="`md-${r.id}`">Max lessons / day</label><input :id="`md-${r.id}`" v-model.number="r.max_daily_lessons" type="number" min="1" class="input" /></div>
              <div>
                <label class="label" :for="`ag-${r.id}`">Age group</label>
                <select :id="`ag-${r.id}`" v-model="r.age_group" class="input"><option v-for="(l, k) in AGE_LABEL" :key="k" :value="k">{{ l }}</option></select>
              </div>
            </div>
            <p v-if="r.age_group !== 'adult'" class="text-xs text-yellow-800 bg-yellow-50 rounded p-2">
              <template v-if="r.age_group === 'under_16'">Under 16: the planner limits them to 3 teaching hours a day, nothing ending after 7 PM, and a 30-minute break after 4 hours (Florida child labor law). Also check weekly hours and school-day rules.</template>
              <template v-else>16–17: up to 8 hours a day; the 30-minute break applies on days of 8+ hours. If they’re in school, set their weekly hours to start after school ends: minors generally can’t work during school hours.</template>
            </p>
            <p v-if="r.is_owner" class="text-sm text-gray-600 bg-gray-50 rounded p-3">You’re paid from the business account, so there’s no pay setup or payroll for you.</p>
            <div v-else class="grid grid-cols-2 gap-3">
              <div>
                <label class="label" :for="`wt-${r.id}`">Paid as</label>
                <select :id="`wt-${r.id}`" v-model="r.worker_type" class="input"><option value="employee">Employee (W-2)</option><option v-if="r.worker_type === 'contractor'" value="contractor">Independent contractor (1099, old)</option></select>
              </div>
              <div><label class="label" :for="`zl-${r.id}`">Zelle email / phone</label><input :id="`zl-${r.id}`" v-model="r.zelle_contact" class="input" placeholder="Where you send their pay" /></div>
              <div class="col-span-2">
                <label class="label" :for="`tx-${r.id}`">Income-tax estimate for this person (%) — optional</label>
                <input :id="`tx-${r.id}`" v-model="r.tax_override" class="input" inputmode="decimal" placeholder="Blank = use the default in Payroll settings" />
              </div>
            </div>
          </div>
        </div>

        <!-- Weekly hours -->
        <fieldset class="mt-6 border border-gray-100 rounded-lg p-4">
          <legend class="px-2 text-sm font-medium">Weekly hours (Eastern time)</legend>
          <p class="text-sm text-gray-600 mb-3">When {{ r.name || 'this instructor' }} can teach. Lessons can only be given to them inside these blocks. {{ hoursTotal(r) }}</p>
          <div class="space-y-2">
            <div v-for="d in DAYS" :key="d.n" class="flex flex-wrap items-center gap-2">
              <span class="w-12 text-sm font-medium">{{ d.short }}</span>
              <template v-if="r.hours[d.n].length">
                <span v-for="(blk, bi) in r.hours[d.n]" :key="bi" class="inline-flex items-center gap-1">
                  <input v-model="blk.start" type="time" step="900" class="input !py-1 !w-32" :aria-label="`${r.name} ${d.short} start`" />
                  <span class="text-gray-400">to</span>
                  <input v-model="blk.end" type="time" step="900" class="input !py-1 !w-32" :aria-label="`${r.name} ${d.short} end`" />
                  <button type="button" class="text-red-600 text-sm px-1" :aria-label="`Remove ${d.short} block`" @click="r.hours[d.n].splice(bi, 1)">✕</button>
                </span>
              </template>
              <span v-else class="text-sm text-gray-400">Off</span>
              <button type="button" class="btn-ghost px-2 py-1 text-sm" @click="addBlock(r, d.n)">+ Add hours</button>
              <button v-if="d.n === 1 && r.hours[1].length" type="button" class="btn-ghost px-2 py-1 text-sm" @click="copyMonday(r)">Copy to Tue–Fri</button>
            </div>
          </div>
          <p v-if="!hasHours(r)" class="mt-3 text-sm text-yellow-700">No hours set yet, so {{ r.name || 'they' }} can’t be assigned any lessons.</p>
        </fieldset>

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
import BufferSetting from '@/components/BufferSetting.vue'
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { uploadSiteImage, removeSiteImage } from '@/utils/media'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { ownerManageUser } from '@/utils/supabase'
import { AGE_LABEL, type AgeGroup } from '@/utils/rules'
import { label, daysUntil, fmtDate } from '@/utils/format'
import { instructorInvite } from '@/utils/supabase'
import { SITE_URL } from '@/utils/pageMeta'

const store = useSiteConfigStore()
const auth = useAuthStore()
const drafts = ref<Record<string, any>>({})
const draftPhotoUrl = ref<Record<string, string>>({})
const rejectNote = reactive<Record<string, string>>({})
const reviewBusy = ref('')
const pendingCount = computed(() => Object.values(drafts.value).filter((d: any) => d.status === 'pending').length)

async function loadDrafts() {
  const { data } = await supabase.from('instructor_profile_drafts').select('*')
  const map: Record<string, any> = {}
  const urls: Record<string, string> = {}
  for (const d of data ?? []) {
    map[d.instructor_id] = d
    if (d.photo_path) {
      const { data: signed } = await supabase.storage.from('instructor-drafts').createSignedUrl(d.photo_path, 3600)
      if (signed?.signedUrl) urls[d.instructor_id] = signed.signedUrl
    }
  }
  drafts.value = map; draftPhotoUrl.value = urls
}

async function approveDraft(r: Row) {
  const d = drafts.value[r.id]
  if (!d) return
  error.value = ''; reviewBusy.value = r.id
  let published: string | null = null
  try {
    if (d.photo_path) {
      // Copy the approved photo into the public image folder
      const { data: blob, error: dlErr } = await supabase.storage.from('instructor-drafts').download(d.photo_path)
      if (dlErr || !blob) throw dlErr ?? new Error('Could not read the photo')
      published = await uploadSiteImage(new File([blob], 'photo', { type: blob.type || 'image/jpeg' }), 'instructors')
    }
    const { error: err } = await supabase.rpc('owner_approve_profile_draft', { p_instructor: r.id, p_photo_path: published })
    if (err) { if (published) await removeSiteImage(published); throw err }
    if (published) await removeSiteImage(r.photo_path)
    if (d.photo_path) await supabase.storage.from('instructor-drafts').remove([d.photo_path])
    await load()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not approve'
  } finally { reviewBusy.value = '' }
}

async function rejectDraft(r: Row) {
  error.value = ''; reviewBusy.value = r.id
  const { error: err } = await supabase.rpc('owner_reject_profile_draft', { p_instructor: r.id, p_note: rejectNote[r.id] ?? '' })
  reviewBusy.value = ''
  if (err) { error.value = err.message; return }
  await loadDrafts()
}

interface Row {
  id: string; name: string; email: string; originalEmail: string; phone: string; worker_type: string; pay_level_id: string; zelle_contact: string; tax_override: string; bio: string; public_title: string; specialties_text: string
  hours: Record<number, { start: string; end: string }[]>; max_daily_lessons: number; age_group: AgeGroup; hourly: number; travel: number; mileage: number; is_owner: boolean; fully_booked: boolean
  is_active: boolean; show_on_site: boolean; photo_path: string | null
}
const rows = ref<Row[]>([])
const levels = ref<{ id: string; name: string; hourly_rate_cents: number; travel_rate_cents: number }[]>([])
function pickLevel(r: Row) {
  const l = levels.value.find((x) => x.id === r.pay_level_id)
  if (l) { r.hourly = l.hourly_rate_cents / 100; r.travel = l.travel_rate_cents / 100 }
}
const creds = ref<Record<string, any[]>>({})
const loading = ref(true)
const busy = ref('')
const ok = ref('')
const error = ref('')
const newEmail = ref('')
const adding = ref<'' | 'new' | 'existing'>('')
const createdNote = ref('')
const fresh = reactive({ name: '', email: '', phone: '', password: '', hourly: 35, mileage: 0.65 })
const photoBusy = ref('')
const removedNote = ref('')

// ---- Text-a-link invites ----
const invite = reactive({ name: '', phone: '', payLevelId: '', workerType: 'employee' })
const inviting = ref(false)
const inviteNote = ref('')
const madeInvite = ref<{ name: string; url: string; smsHref: string; message: string } | null>(null)
const pendingInvites = ref<{ id: string; full_name: string; phone: string | null; expires_at: string }[]>([])
const canShare = typeof navigator !== 'undefined' && typeof navigator.share === 'function'

async function loadInvites() {
  const { data } = await supabase.from('instructor_invites').select('id, full_name, phone, expires_at')
    .is('accepted_at', null).is('revoked_at', null).gt('expires_at', new Date().toISOString()).order('created_at', { ascending: false })
  pendingInvites.value = data ?? []
}

async function makeInvite() {
  error.value = ''; inviteNote.value = ''; madeInvite.value = null
  inviting.value = true
  try {
    const res = await instructorInvite<{ token: string }>({
      action: 'create', fullName: invite.name, phone: invite.phone, payLevelId: invite.payLevelId || undefined, workerType: invite.workerType,
    })
    const url = `${SITE_URL}/join/${res.token}`
    const first = invite.name.trim().split(/\s+/)[0] || 'there'
    const message = `Hi ${first}, it's Sunny Sharks Swim School. Set up your instructor account here: ${url} (the link works once and expires in 7 days)`
    const digits = invite.phone.replace(/[^0-9+]/g, '')
    madeInvite.value = { name: invite.name.trim(), url, message, smsHref: `sms:${digits}?&body=${encodeURIComponent(message)}` }
    Object.assign(invite, { name: '', phone: '', payLevelId: '', workerType: 'employee' })
    await loadInvites()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not make the link'
  } finally {
    inviting.value = false
  }
}

async function copyInvite() {
  if (!madeInvite.value) return
  try { await navigator.clipboard.writeText(madeInvite.value.message); inviteNote.value = 'Message with the link copied.' }
  catch { inviteNote.value = 'Could not copy automatically. Select the link above and copy it.' }
}
async function shareInvite() {
  if (!madeInvite.value) return
  try { await navigator.share({ title: 'Sunny Sharks Swim School', text: madeInvite.value.message }) } catch { /* cancelled */ }
}
async function revokeInvite(i: { id: string }) {
  error.value = ''
  const { error: err } = await supabase.from('instructor_invites').update({ revoked_at: new Date().toISOString() }).eq('id', i.id)
  if (err) { error.value = err.message; return }
  await loadInvites()
}

// ---- Remove / reinstate ----
async function removeInstructor(r: Row) {
  const who = r.name || r.email
  if (!window.confirm(`Remove ${who}?\n\nThey are signed out right away and can no longer log in or see any data. Their upcoming lessons become unassigned so you can give them to someone else, and their packages are released. Pay and past lessons stay on record.\n\nYou can reinstate them later.`)) return
  error.value = ''; removedNote.value = ''; busy.value = r.id
  const { data, error: err } = await supabase.rpc('owner_remove_instructor', { p_id: r.id })
  busy.value = ''
  if (err) { error.value = err.message; return }
  const n = Number((data as any)?.lessons_unassigned ?? 0)
  removedNote.value = `${who} was removed and signed out.` + (n ? ` ${n} upcoming lesson${n === 1 ? ' is' : 's are'} now unassigned. Assign ${n === 1 ? 'it' : 'them'} from Lessons or Routes.` : '')
  await load()
}
async function reinstate(r: Row) {
  error.value = ''; removedNote.value = ''; busy.value = r.id
  const { error: err } = await supabase.rpc('owner_reinstate_instructor', { p_id: r.id })
  busy.value = ''
  if (err) { error.value = err.message; return }
  removedNote.value = `${r.name || r.email} can sign in again with their old password.`
  await load()
}

const DAYS = [
  { n: 1, short: 'Mon' }, { n: 2, short: 'Tue' }, { n: 3, short: 'Wed' }, { n: 4, short: 'Thu' }, { n: 5, short: 'Fri' }, { n: 6, short: 'Sat' }, { n: 0, short: 'Sun' },
]
const hhmm = (t: string) => String(t).slice(0, 5)
function hoursFor(id: string, av: any[]): Record<number, { start: string; end: string }[]> {
  const h: Record<number, { start: string; end: string }[]> = { 0: [], 1: [], 2: [], 3: [], 4: [], 5: [], 6: [] }
  for (const w of av) if (w.instructor_id === id) h[w.weekday].push({ start: hhmm(w.start_time), end: hhmm(w.end_time) })
  return h
}
const toMin = (t: string) => { const [h, m] = t.split(':').map(Number); return h * 60 + (m || 0) }
const hasHours = (r: Row) => Object.values(r.hours).some((l) => l.length)
function hoursTotal(r: Row) {
  let mins = 0
  for (const l of Object.values(r.hours)) for (const b of l) if (b.start && b.end && toMin(b.end) > toMin(b.start)) mins += toMin(b.end) - toMin(b.start)
  return mins ? `That is ${Math.round((mins / 60) * 10) / 10} hours a week.` : ''
}
function addBlock(r: Row, day: number) {
  const list = r.hours[day]
  const last = list[list.length - 1]
  list.push(last ? { start: last.end, end: last.end >= '20:00' ? '21:00' : `${String(Math.min(21, toMin(last.end) / 60 + 3) | 0).padStart(2, '0')}:00` } : { start: '09:00', end: '17:00' })
}
function copyMonday(r: Row) {
  for (const d of [2, 3, 4, 5]) r.hours[d] = r.hours[1].map((b) => ({ ...b }))
}

async function load() {
  const [{ data, error: err }, { data: cs }, { data: av }, { data: lv }] = await Promise.all([
    supabase.from('instructor_profiles').select('*, profiles(full_name, email, phone, role)').order('hire_date'),
    supabase.from('instructor_credentials').select('*').order('expiry_date'),
    supabase.from('instructor_availability').select('instructor_id, weekday, start_time, end_time').order('start_time'),
    supabase.from('pay_levels').select('id, name, hourly_rate_cents, travel_rate_cents').order('sort_order').order('hourly_rate_cents'),
  ])
  levels.value = lv ?? []
  await loadDrafts()
  if (err) { error.value = err.message; loading.value = false; return }
  rows.value = (data ?? []).map((p: any) => ({
    id: p.id, name: p.profiles?.full_name ?? '', email: p.profiles?.email ?? '', originalEmail: p.profiles?.email ?? '', phone: p.profiles?.phone ?? '',
    worker_type: p.worker_type ?? 'employee', pay_level_id: p.pay_level_id ?? '', zelle_contact: p.zelle_contact ?? '', tax_override: p.income_tax_override_pct == null ? '' : String(p.income_tax_override_pct),
    bio: p.bio ?? '', public_title: p.public_title ?? '', specialties_text: (p.specialties ?? []).join(', '),
    hours: hoursFor(p.id, av ?? []), max_daily_lessons: p.max_daily_lessons, age_group: (p.age_group ?? 'adult') as AgeGroup,
    hourly: p.hourly_rate_cents / 100, travel: (p.travel_rate_cents ?? p.hourly_rate_cents) / 100, mileage: (p.mileage_rate_cents_per_mile ?? 0) / 100,
    is_owner: p.profiles?.role === 'owner', fully_booked: p.taking_lessons === false, is_active: p.is_active, show_on_site: !!p.show_on_site, photo_path: p.photo_path ?? null,
  }))
  rows.value.sort((a, b) => Number(b.is_active) - Number(a.is_active))
  const grouped: Record<string, any[]> = {}
  for (const c of cs ?? []) (grouped[c.instructor_id] ??= []).push(c)
  creds.value = grouped
  loading.value = false
}

async function save(r: Row) {
  error.value = ''; ok.value = ''
  const taxText = r.tax_override.trim()
  const tax = taxText === '' ? null : Number(taxText)
  if (tax !== null && !(Number.isFinite(tax) && tax >= 0 && tax <= 60)) { error.value = 'The income-tax estimate must be a number from 0 to 60, or blank.'; return }
  const email = r.email.trim()
  if (!r.name.trim()) { error.value = 'Enter a name.'; return }
  if (email !== r.originalEmail && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) { error.value = 'Enter a valid email address.'; return }
  busy.value = r.id
  try {
    const { error: pErr } = await supabase.from('profiles').update({ full_name: r.name.trim(), phone: r.phone.trim() || null }).eq('id', r.id)
    if (pErr) throw pErr
    if (email !== r.originalEmail) { await ownerManageUser({ action: 'update_email', userId: r.id, email }); r.originalEmail = email.toLowerCase(); r.email = email.toLowerCase() }
  } catch (e: any) { busy.value = ''; error.value = e?.message ?? 'Could not save contact details'; return }
  const windows: { weekday: number; start: string; end: string }[] = []
  for (const [day, list] of Object.entries(r.hours)) {
    for (const b of list) {
      if (!b.start || !b.end || toMin(b.end) <= toMin(b.start)) { busy.value = ''; error.value = `Each block of hours needs an end time after its start (check ${DAYS.find((d) => String(d.n) === day)?.short}).`; return }
      windows.push({ weekday: Number(day), start: b.start, end: b.end })
    }
  }
  const { error: hErr } = await supabase.rpc('set_instructor_hours', { p_instructor: r.id, p_windows: windows })
  if (hErr) { busy.value = ''; error.value = hErr.message; return }
  const { error: err } = await supabase.from('instructor_profiles').update({
    ...(r.is_owner ? {} : { worker_type: r.worker_type, zelle_contact: r.zelle_contact.trim() || null, income_tax_override_pct: tax }),
    taking_lessons: !r.fully_booked,
    bio: r.bio.trim() || null,
    public_title: r.public_title.trim() || null,
    specialties: r.specialties_text.split(',').map((s) => s.trim()).filter(Boolean),
    max_daily_lessons: Math.max(1, Math.round(r.max_daily_lessons || 1)),
    age_group: r.age_group,
    ...(r.is_owner ? {} : {
      pay_level_id: r.pay_level_id || null,
      hourly_rate_cents: Math.max(0, Math.round((r.hourly || 0) * 100)),
      travel_rate_cents: Math.max(0, Math.round((r.travel || 0) * 100)) || null,
      mileage_rate_cents_per_mile: Math.max(0, Math.round((r.mileage || 0) * 100)),
    }),
    show_on_site: r.is_active ? r.show_on_site : false,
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
  photoBusy.value = r.id
  try {
    const old = r.photo_path
    const path = await uploadSiteImage(file, 'instructors')
    const { error: err } = await supabase.from('instructor_profiles').update({ photo_path: path }).eq('id', r.id)
    if (err) { await removeSiteImage(path); throw err }
    r.photo_path = path
    await removeSiteImage(old)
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
  error.value = ''; adding.value = 'existing'
  try {
    const email = newEmail.value.trim()
    const { data: prof, error: pErr } = await supabase.from('profiles').select('id, role').ilike('email', email).maybeSingle()
    if (pErr) throw pErr
    if (!prof) throw new Error('No account with that email yet. Ask them to register first, then add them here.')
    if (prof.role === 'owner') throw new Error('That account is an owner and can’t be made an instructor.')
    const { error: rErr } = await supabase.from('profiles').update({ role: 'instructor' }).eq('id', prof.id)
    if (rErr) throw rErr
    const { error: iErr } = await supabase.from('instructor_profiles').upsert({ id: prof.id }, { onConflict: 'id', ignoreDuplicates: true })
    if (iErr) throw iErr
    newEmail.value = ''
    await load()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not add instructor'
  } finally {
    adding.value = ''
  }
}

async function createInstructor() {
  error.value = ''; createdNote.value = ''; adding.value = 'new'
  try {
    const res = await ownerManageUser({
      action: 'create', role: 'instructor', fullName: fresh.name, email: fresh.email, phone: fresh.phone, password: fresh.password || undefined,
      hourlyRateCents: Math.round((fresh.hourly || 0) * 100), mileageRateCentsPerMile: Math.round((fresh.mileage || 0) * 100),
    })
    createdNote.value = res?.invited ? `Invite emailed to ${fresh.email}. Set their weekly hours below.` : `${fresh.name} can sign in now. Set their weekly hours below.`
    Object.assign(fresh, { name: '', email: '', phone: '', password: '' })
    await load()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not create the account'
  } finally {
    adding.value = ''
  }
}

const credText = (d: string) => {
  const n = daysUntil(d)
  return n < 0 ? `expired ${fmtDate(d)}` : n <= 30 ? `expires in ${n} day${n === 1 ? '' : 's'}` : `expires ${fmtDate(d)}`
}
const credClass = (d: string) => (daysUntil(d) < 0 ? 'text-red-600 font-medium' : daysUntil(d) <= 30 ? 'text-yellow-700 font-medium' : 'text-gray-600')

onMounted(() => { load(); loadInvites() })
</script>

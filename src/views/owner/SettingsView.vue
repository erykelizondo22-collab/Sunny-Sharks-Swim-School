<template>
  <div class="max-w-3xl">
    <h1 class="text-3xl font-bold mb-2">Settings</h1>
    <p class="text-gray-600 mb-8">Business details, booking policies and home page layout. Saved changes appear on the site right away.</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <div v-else class="space-y-8">
      <!-- Branding -->
      <form class="card p-6 space-y-4" @submit.prevent="saveBranding">
        <h2 class="text-xl font-semibold">Business details</h2>
        <div><label class="label" for="s-name">Business name</label><input id="s-name" v-model="branding.brand_name" class="input" required /></div>
        <div><label class="label" for="s-tag">Tagline</label><input id="s-tag" v-model="branding.tagline" class="input" /></div>
        <div><label class="label" for="s-hero">Intro paragraph</label><textarea id="s-hero" v-model="branding.hero_copy" class="input" rows="3" /></div>
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="s-email">Contact email</label><input id="s-email" v-model="branding.contact_email" type="email" class="input" /></div>
          <div><label class="label" for="s-phone">Contact phone</label><input id="s-phone" v-model="branding.contact_phone" class="input" /></div>
        </div>
        <div><label class="label" for="s-area">Service area</label><textarea id="s-area" v-model="branding.service_area" class="input" rows="2" /></div>
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="s-addr">Mailing / business address (optional)</label><textarea id="s-addr" v-model="branding.contact_address" class="input" rows="2" /></div>
          <div><label class="label" for="s-hours">Hours (optional)</label><textarea id="s-hours" v-model="branding.contact_hours" class="input" rows="2" placeholder="Mon–Sat, 8am–7pm" /></div>
          <div><label class="label" for="s-ig">Instagram link (optional)</label><input id="s-ig" v-model="branding.instagram_url" class="input" placeholder="https://instagram.com/yourname" /></div>
          <div><label class="label" for="s-fb">Facebook link (optional)</label><input id="s-fb" v-model="branding.facebook_url" class="input" placeholder="https://facebook.com/yourpage" /></div>
        </div>
        <p class="text-xs text-gray-500">Email, phone and these details appear on the Contact page and the footer of every public page.</p>
        <div class="flex items-center gap-3"><button class="btn-primary px-5 py-2" :disabled="busy === 'branding'">{{ busy === 'branding' ? 'Saving…' : 'Save details' }}</button><span v-if="ok === 'branding'" class="text-sm text-green-700">Saved</span></div>
      </form>

      <!-- Policies -->
      <form class="card p-6 space-y-4" @submit.prevent="savePolicies">
        <h2 class="text-xl font-semibold">Booking policies</h2>
        <div class="grid sm:grid-cols-2 gap-4">
          <div>
            <label class="label" for="p-cut">Reschedule cutoff (hours before lesson)</label>
            <input id="p-cut" v-model.number="policies.reschedule_cutoff_hours" type="number" min="24" step="1" class="input" />
            <p class="text-xs text-gray-500 mt-1">The database enforces a minimum of 24 hours for clients.</p>
          </div>
          <div>
            <label class="label" for="p-fee">Late-cancel fee (dollars)</label>
            <input id="p-fee" v-model.number="lateFeeDollars" type="number" min="0" step="1" class="input" />
          </div>
        </div>
        <label class="flex items-center gap-2"><input v-model="policies.weather_override" type="checkbox" class="w-4 h-4" /> <span>Allow weather holds</span></label>
        <label class="flex items-start gap-2"><input v-model="holdUnpaid" type="checkbox" class="w-4 h-4 mt-1" @change="saveHold" /> <span>Families can book only after a package is paid<span class="block text-xs text-gray-500">Applies to packages you enter yourself (cash, Zelle). Card purchases, free and referral lessons are never held. Saves right away.</span></span></label>
        <div><label class="label" for="p-w">Weather policy (shown on the About page)</label><textarea id="p-w" v-model="policies.weather_policy" class="input" rows="3" /></div>
        <div class="flex items-center gap-3"><button class="btn-primary px-5 py-2" :disabled="busy === 'policies'">{{ busy === 'policies' ? 'Saving…' : 'Save policies' }}</button><span v-if="ok === 'policies'" class="text-sm text-green-700">Saved</span></div>
      </form>

      <!-- Layout -->
      <form class="card p-6 space-y-4" @submit.prevent="saveLayout">
        <h2 class="text-xl font-semibold">Home page layout</h2>
        <p class="text-sm text-gray-600">Turn sections on or off and change their order. Text inside each section is edited under Site content.</p>
        <ul class="space-y-2">
          <li v-for="(key, n) in layout.sections" :key="key" class="flex items-center justify-between border border-gray-200 rounded-lg px-4 py-2">
            <label class="flex items-center gap-3"><input v-model="layout.visibility[key]" type="checkbox" class="w-4 h-4" /> <span class="font-medium">{{ SECTION_LABELS[key] ?? key }}</span></label>
            <span class="flex gap-1">
              <button type="button" class="btn-ghost px-2 py-1" :disabled="n === 0" aria-label="Move up" @click="move(n, -1)">↑</button>
              <button type="button" class="btn-ghost px-2 py-1" :disabled="n === layout.sections.length - 1" aria-label="Move down" @click="move(n, 1)">↓</button>
            </span>
          </li>
        </ul>
        <div class="flex items-center gap-3"><button class="btn-primary px-5 py-2" :disabled="busy === 'layout'">{{ busy === 'layout' ? 'Saving…' : 'Save layout' }}</button><span v-if="ok === 'layout'" class="text-sm text-green-700">Saved</span></div>
      </form>

      <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { supabase } from '@/utils/supabase'

const store = useSiteConfigStore()
const loading = ref(true)
const busy = ref('')
const ok = ref('')
const error = ref('')

const SECTION_LABELS: Record<string, string> = {
  hero: 'Hero & service areas', packages: 'Packages', about: 'About teaser', instructors: 'Instructors', custom: 'Extra sections (built in Site content)',
  testimonials: 'Testimonials', faq: 'FAQ', cta: 'Call to action',
}
const ALL_SECTIONS = Object.keys(SECTION_LABELS)

const branding = ref<any>({ brand_name: '', tagline: '', hero_copy: '', contact_email: '', contact_phone: '', service_area: '', contact_address: '', contact_hours: '', instagram_url: '', facebook_url: '' })
const holdUnpaid = ref(true)
async function saveHold() {
  error.value = ''
  const { error: err } = await supabase.from('app_settings').upsert({ key: 'hold_unpaid_credits', value: holdUnpaid.value }, { onConflict: 'key' })
  if (err) { error.value = err.message; holdUnpaid.value = !holdUnpaid.value }
}
const policies = ref<any>({ reschedule_cutoff_hours: 24, weather_override: true, late_cancel_fee_cents: 0, weather_policy: '' })
const layout = ref<{ sections: string[]; visibility: Record<string, boolean> }>({ sections: [], visibility: {} })

const lateFeeDollars = computed({
  get: () => (policies.value.late_cancel_fee_cents ?? 0) / 100,
  set: (v: number) => { policies.value.late_cancel_fee_cents = Math.round((Number(v) || 0) * 100) },
})

function move(i: number, dir: number) {
  const j = i + dir
  const s = layout.value.sections
  if (j < 0 || j >= s.length) return
  ;[s[i], s[j]] = [s[j], s[i]]
}

async function persist(key: 'branding' | 'policies' | 'layout', value: any) {
  error.value = ''; ok.value = ''; busy.value = key
  try {
    await store.updateConfig(key, value)
    ok.value = key
    setTimeout(() => { if (ok.value === key) ok.value = '' }, 3000)
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not save'
  } finally {
    busy.value = ''
  }
}

const saveBranding = () => {
  for (const [k, name] of [['instagram_url', 'Instagram'], ['facebook_url', 'Facebook']] as const) {
    const v = String(branding.value[k] ?? '').trim()
    if (v && !/^https:\/\//i.test(v)) { error.value = `The ${name} link must start with https://`; return Promise.resolve() }
  }
  const email = String(branding.value.contact_email ?? '').trim()
  if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) { error.value = 'Enter a valid contact email.'; return Promise.resolve() }
  return persist('branding', { ...branding.value })
}
const savePolicies = () => {
  const hours = Math.max(24, Number(policies.value.reschedule_cutoff_hours) || 24)
  policies.value.reschedule_cutoff_hours = hours
  return persist('policies', { ...policies.value })
}
const saveLayout = () => persist('layout', { sections: [...layout.value.sections], visibility: { ...layout.value.visibility } })

onMounted(async () => {
  try {
    const hu = await supabase.from('app_settings').select('value').eq('key', 'hold_unpaid_credits').maybeSingle()
    if (hu.data) holdUnpaid.value = hu.data.value !== false
    const c = await store.fetchConfig(true)
    branding.value = { ...branding.value, ...(c.branding ?? {}) }
    policies.value = { ...policies.value, ...(c.policies ?? {}) }
    const l = c.layout ?? { sections: [], visibility: {} }
    // Make sure every known section is listed so none gets lost from the editor
    const sections = [...(l.sections ?? [])].filter((k) => ALL_SECTIONS.includes(k))
    ALL_SECTIONS.forEach((k) => { if (!sections.includes(k)) sections.push(k) })
    layout.value = { sections, visibility: Object.fromEntries(sections.map((k) => [k, l.visibility?.[k] !== false])) }
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not load settings'
  } finally {
    loading.value = false
  }
})
</script>

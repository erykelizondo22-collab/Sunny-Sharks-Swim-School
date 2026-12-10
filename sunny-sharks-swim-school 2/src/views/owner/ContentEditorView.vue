<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Site content</h1>
        <p class="text-gray-600">Edit the words on your public site. Changes go live for visitors on their next page load.</p>
      </div>
      <div class="flex items-center gap-3">
        <span v-if="saved" class="text-sm text-green-700">Saved — live on the site</span>
        <button type="button" class="btn-ghost px-4 py-2" :disabled="!dirty || saving" @click="discard">Discard changes</button>
        <button type="button" class="btn-primary px-5 py-2" :disabled="!dirty || saving" @click="save">{{ saving ? 'Saving…' : 'Save & publish' }}</button>
      </div>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loadingConfig" class="text-gray-500">Loading…</p>

    <div v-else>
      <div class="flex flex-wrap gap-2 mb-6 border-b border-gray-200" role="tablist">
        <button v-for="t in tabs" :key="t.id" type="button" role="tab" :aria-selected="tab === t.id"
          class="px-4 py-2 -mb-px border-b-2 font-medium text-sm"
          :class="tab === t.id ? 'border-primary text-primary' : 'border-transparent text-gray-600 hover:text-text'"
          @click="tab = t.id">{{ t.label }}<span v-if="t.id === 'promos' && draft.promos.length" class="ml-1 badge-primary">{{ draft.promos.length }}</span></button>
      </div>

      <!-- Banner -->
      <section v-if="tab === 'banner'" class="card p-6 space-y-4 max-w-2xl">
        <p class="text-gray-600 text-sm">A slim bar across the very top of every public page — good for sales, closures or weather notices.</p>
        <label class="flex items-center gap-2"><input v-model="draft.banner.enabled" type="checkbox" class="w-4 h-4" /> <span class="font-medium">Show the banner</span></label>
        <div><label class="label" for="b-text">Message</label><input id="b-text" v-model="draft.banner.text" class="input" maxlength="160" /></div>
        <div class="grid sm:grid-cols-2 gap-4">
          <div><label class="label" for="b-lt">Link text (optional)</label><input id="b-lt" v-model="draft.banner.link_text" class="input" /></div>
          <div><label class="label" for="b-lu">Link to</label><input id="b-lu" v-model="draft.banner.link_url" class="input" placeholder="/packages or https://…" /></div>
        </div>
        <div>
          <label class="label" for="b-tone">Style</label>
          <select id="b-tone" v-model="draft.banner.tone" class="input">
            <option value="promo">Promo (orange)</option><option value="info">Info (brand color)</option><option value="warning">Notice (yellow)</option>
          </select>
        </div>
        <div v-if="draft.banner.text" class="rounded-lg overflow-hidden border border-gray-200">
          <p class="text-xs text-gray-500 px-3 py-1 bg-gray-50">Preview</p>
          <div class="text-center text-sm font-medium px-4 py-2" :class="previewTone">{{ draft.banner.text }}<span v-if="draft.banner.link_text" class="underline ml-2 font-semibold">{{ draft.banner.link_text }}</span></div>
        </div>
      </section>

      <!-- Home -->
      <section v-if="tab === 'home'" class="space-y-6 max-w-3xl">
        <p class="text-gray-600 text-sm">Headings and text on the home page. Which sections appear, and in what order, is set under Settings → Home page layout.</p>
        <div v-for="g in homeGroups" :key="g.title" class="card p-6">
          <h2 class="font-semibold mb-4">{{ g.title }}</h2>
          <div class="space-y-4">
            <div v-for="f in g.fields" :key="f.key">
              <label class="label" :for="`h-${f.key}`">{{ f.label }}</label>
              <textarea v-if="f.long" :id="`h-${f.key}`" v-model="(draft.home as any)[f.key]" class="input" rows="2" />
              <input v-else :id="`h-${f.key}`" v-model="(draft.home as any)[f.key]" class="input" />
            </div>
          </div>
        </div>
        <div class="card p-6 space-y-4">
          <h2 class="font-semibold">Packages page</h2>
          <div><label class="label" for="pp-h">Heading</label><input id="pp-h" v-model="draft.packages_page.heading" class="input" /></div>
          <div><label class="label" for="pp-s">Subheading</label><textarea id="pp-s" v-model="draft.packages_page.subheading" class="input" rows="2" /></div>
        </div>
      </section>

      <!-- About -->
      <section v-if="tab === 'about'" class="space-y-6 max-w-3xl">
        <div class="card p-6 space-y-4">
          <div><label class="label" for="a-h">Page heading</label><input id="a-h" v-model="draft.about.heading" class="input" /></div>
          <div><label class="label" for="a-sh">Story heading</label><input id="a-sh" v-model="draft.about.story_heading" class="input" /></div>
          <div>
            <label class="label" for="a-sb">Story text</label>
            <textarea id="a-sb" v-model="draft.about.story_body" class="input" rows="7" />
            <p class="text-xs text-gray-500 mt-1">Leave a blank line between paragraphs.</p>
          </div>
          <div><label class="label" for="a-cta">Closing heading</label><input id="a-cta" v-model="draft.about.cta_heading" class="input" /></div>
          <p class="text-sm text-gray-500">The photo beside the story is managed in <router-link to="/owner/media" class="text-primary hover:underline">Media</router-link> (slot “about_photo”).</p>
        </div>
        <div class="card p-6 space-y-4">
          <div><label class="label" for="a-vh">Highlights heading</label><input id="a-vh" v-model="draft.about.values_heading" class="input" /></div>
          <div v-for="(v, n) in draft.about.values" :key="n" class="border border-gray-200 rounded-lg p-4 space-y-3">
            <div class="flex gap-2">
              <input v-model="v.title" class="input" placeholder="Title" aria-label="Highlight title" />
              <button type="button" class="btn-ghost px-3" aria-label="Remove highlight" @click="draft.about.values.splice(n, 1)">✕</button>
            </div>
            <textarea v-model="v.body" class="input" rows="2" placeholder="Description" aria-label="Highlight description" />
          </div>
          <button type="button" class="btn-outline px-4 py-2" @click="draft.about.values.push({ title: '', body: '' })">+ Add highlight</button>
        </div>
      </section>

      <!-- Promos -->
      <section v-if="tab === 'promos'" class="space-y-4 max-w-3xl">
        <p class="text-gray-600 text-sm">Promo cards appear in a strip at the top of the home page while they are switched on and today is inside their dates.</p>
        <div v-for="(p, n) in draft.promos" :key="p.id" class="card p-6 space-y-4">
          <div class="flex items-center justify-between">
            <label class="flex items-center gap-2 font-medium"><input v-model="p.active" type="checkbox" class="w-4 h-4" /> Active</label>
            <div class="flex items-center gap-1">
              <span v-if="liveIds.has(p.id)" class="badge-success mr-2">Live now</span>
              <button type="button" class="btn-ghost px-2 py-1" :disabled="n === 0" aria-label="Move up" @click="move(draft.promos, n, -1)">↑</button>
              <button type="button" class="btn-ghost px-2 py-1" :disabled="n === draft.promos.length - 1" aria-label="Move down" @click="move(draft.promos, n, 1)">↓</button>
              <button type="button" class="btn-ghost px-2 py-1 text-red-600" @click="draft.promos.splice(n, 1)">Delete</button>
            </div>
          </div>
          <div class="grid sm:grid-cols-3 gap-4">
            <div class="sm:col-span-2"><label class="label">Title</label><input v-model="p.title" class="input" /></div>
            <div><label class="label">Badge (optional)</label><input v-model="p.badge" class="input" placeholder="e.g. 20% off" /></div>
          </div>
          <div><label class="label">Details</label><textarea v-model="p.body" class="input" rows="2" /></div>
          <div class="grid sm:grid-cols-2 gap-4">
            <div><label class="label">Button text</label><input v-model="p.cta_text" class="input" /></div>
            <div><label class="label">Button link</label><input v-model="p.cta_url" class="input" placeholder="/packages or https://…" /></div>
            <div><label class="label">Starts on (optional)</label><input v-model="p.starts_on" type="date" class="input" /></div>
            <div><label class="label">Ends on (optional)</label><input v-model="p.ends_on" type="date" class="input" /></div>
          </div>
        </div>
        <button type="button" class="btn-outline px-4 py-2" @click="addPromo">+ Add promo</button>
      </section>

      <!-- Testimonials & FAQ -->
      <section v-if="tab === 'social'" class="space-y-6 max-w-3xl">
        <div class="card p-6 space-y-4">
          <h2 class="font-semibold">Testimonials</h2>
          <div v-for="(t, n) in draft.testimonials" :key="t.id" class="border border-gray-200 rounded-lg p-4 space-y-3">
            <textarea v-model="t.quote" class="input" rows="3" placeholder="What the parent said" aria-label="Quote" />
            <div class="grid sm:grid-cols-2 gap-3">
              <input v-model="t.name" class="input" placeholder="Name (e.g. Maria L.)" aria-label="Name" />
              <input v-model="t.detail" class="input" placeholder="Detail (e.g. Pompano Beach • Carlos, 10)" aria-label="Detail" />
            </div>
            <button type="button" class="text-sm text-red-600 hover:underline" @click="draft.testimonials.splice(n, 1)">Remove</button>
          </div>
          <button type="button" class="btn-outline px-4 py-2" @click="draft.testimonials.push({ id: newId(), quote: '', name: '', detail: '' })">+ Add testimonial</button>
        </div>
        <div class="card p-6 space-y-4">
          <h2 class="font-semibold">FAQ</h2>
          <div v-for="(f, n) in draft.faq" :key="f.id" class="border border-gray-200 rounded-lg p-4 space-y-3">
            <input v-model="f.question" class="input" placeholder="Question" aria-label="Question" />
            <textarea v-model="f.answer" class="input" rows="3" placeholder="Answer" aria-label="Answer" />
            <div class="flex gap-3 text-sm">
              <button type="button" class="text-gray-600 hover:underline" :disabled="n === 0" @click="move(draft.faq, n, -1)">Move up</button>
              <button type="button" class="text-gray-600 hover:underline" :disabled="n === draft.faq.length - 1" @click="move(draft.faq, n, 1)">Move down</button>
              <button type="button" class="text-red-600 hover:underline" @click="draft.faq.splice(n, 1)">Remove</button>
            </div>
          </div>
          <button type="button" class="btn-outline px-4 py-2" @click="draft.faq.push({ id: newId(), question: '', answer: '' })">+ Add question</button>
        </div>
      </section>

      <!-- Footer -->
      <section v-if="tab === 'footer'" class="card p-6 space-y-4 max-w-2xl">
        <div>
          <label class="label" for="f-b">Footer note</label>
          <textarea id="f-b" v-model="draft.footer.blurb" class="input" rows="3" placeholder="e.g. Licensed & insured. Florida lic. #…" />
        </div>
        <p class="text-sm text-gray-500">Brand name, tagline and contact details are edited in <router-link to="/owner/settings" class="text-primary hover:underline">Settings</router-link>.</p>
      </section>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { withContentDefaults, newId, isPromoLive, type ContentConfig } from '@/utils/content'
import { todayET } from '@/utils/format'

const store = useSiteConfigStore()
const clone = <T,>(v: T): T => JSON.parse(JSON.stringify(v))

const draft = ref<ContentConfig>(withContentDefaults(null))
const original = ref('')
const loadingConfig = ref(true)
const saving = ref(false)
const saved = ref(false)
const error = ref('')
const tab = ref('banner')

const tabs = [
  { id: 'banner', label: 'Banner' },
  { id: 'home', label: 'Home & headings' },
  { id: 'about', label: 'About' },
  { id: 'promos', label: 'Promos' },
  { id: 'social', label: 'Testimonials & FAQ' },
  { id: 'footer', label: 'Footer' },
]

const homeGroups = [
  { title: 'Hero', fields: [
    { key: 'hero_title', label: 'Headline (first line)' }, { key: 'hero_highlight', label: 'Headline (colored line)' },
    { key: 'hero_subtitle', label: 'Subtitle', long: true }, { key: 'cta_primary_text', label: 'Main button text' }, { key: 'cta_secondary_text', label: 'Second button text' } ] },
  { title: 'Service areas', fields: [ { key: 'zones_heading', label: 'Heading' }, { key: 'zones_subtext', label: 'Subtext', long: true } ] },
  { title: 'Packages section', fields: [ { key: 'packages_heading', label: 'Heading' }, { key: 'packages_subtext', label: 'Subtext', long: true } ] },
  { title: 'About teaser', fields: [ { key: 'about_heading', label: 'Heading' }, { key: 'about_teaser', label: 'Text', long: true } ] },
  { title: 'Instructors section', fields: [ { key: 'instructors_heading', label: 'Heading' }, { key: 'instructors_subtext', label: 'Subtext', long: true } ] },
  { title: 'Testimonials & FAQ headings', fields: [ { key: 'testimonials_heading', label: 'Testimonials heading' }, { key: 'faq_heading', label: 'FAQ heading' } ] },
  { title: 'Closing call to action', fields: [ { key: 'cta_heading', label: 'Heading' }, { key: 'cta_body', label: 'Text', long: true }, { key: 'cta_button_text', label: 'Button text' } ] },
]

const dirty = computed(() => JSON.stringify(draft.value) !== original.value)
const previewTone = computed(() => ({ info: 'bg-primary-600 text-white', promo: 'bg-accent-600 text-white', warning: 'bg-yellow-100 text-yellow-900' }[draft.value.banner.tone]))
const liveIds = computed(() => new Set(draft.value.promos.filter((p) => isPromoLive(p, todayET())).map((p) => p.id)))

function load() {
  draft.value = clone(store.content)
  original.value = JSON.stringify(draft.value)
}
function discard() { load(); saved.value = false }

function move<T>(list: T[], i: number, dir: number) {
  const j = i + dir
  if (j < 0 || j >= list.length) return
  ;[list[i], list[j]] = [list[j], list[i]]
}

function addPromo() {
  draft.value.promos.push({ id: newId(), title: '', body: '', badge: '', cta_text: 'Learn more', cta_url: '/packages', active: true, starts_on: '', ends_on: '' })
}

async function save() {
  error.value = ''; saved.value = false; saving.value = true
  try {
    // Drop empty rows so blank cards never reach the public site
    const out = clone(draft.value)
    out.promos = out.promos.filter((p) => p.title.trim())
    out.testimonials = out.testimonials.filter((t) => t.quote.trim())
    out.faq = out.faq.filter((f) => f.question.trim() && f.answer.trim())
    out.about.values = out.about.values.filter((v) => v.title.trim())
    await store.updateConfig('content', out)
    load()
    saved.value = true
    setTimeout(() => { saved.value = false }, 4000)
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not save'
  } finally {
    saving.value = false
  }
}

onMounted(async () => {
  try { await store.fetchConfig(true) } catch (e) { error.value = e instanceof Error ? e.message : 'Could not load content' }
  load()
  loadingConfig.value = false
})
</script>

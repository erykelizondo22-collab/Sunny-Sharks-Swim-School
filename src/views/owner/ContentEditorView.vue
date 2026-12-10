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

      <!-- Menu & footer -->
      <section v-if="tab === 'nav'" class="space-y-6 max-w-3xl">
        <div v-for="ls in linkSets" :key="ls.title" class="card p-6 space-y-3">
          <h2 class="font-semibold">{{ ls.title }}</h2>
          <div v-for="(l, n) in ls.list" :key="n" class="flex flex-wrap items-center gap-2">
            <input v-model="l.label" class="input flex-1 min-w-[8rem]" placeholder="Label" aria-label="Link label" />
            <input v-model="l.url" class="input flex-1 min-w-[10rem]" placeholder="/about, /p/my-page or https://…" aria-label="Link address" />
            <button type="button" class="btn-ghost px-2 py-2" :disabled="n === 0" aria-label="Move up" @click="move(ls.list, n, -1)">↑</button>
            <button type="button" class="btn-ghost px-2 py-2" :disabled="n === ls.list.length - 1" aria-label="Move down" @click="move(ls.list, n, 1)">↓</button>
            <button type="button" class="btn-ghost px-2 py-2 text-red-600" aria-label="Remove link" @click="ls.list.splice(n, 1)">✕</button>
          </div>
          <button type="button" class="btn-outline px-4 py-2" @click="ls.list.push({ label: '', url: '' })">+ Add link</button>
        </div>
        <div class="card p-6 space-y-4">
          <h2 class="font-semibold">Logo in the header</h2>
          <p class="text-sm text-gray-500">Upload or replace the logo in <router-link to="/owner/media" class="text-primary hover:underline">Media</router-link>. Size and name display are set here.</p>
          <div>
            <label class="label" for="n-lh">Logo height: {{ draft.nav.logo_height }}px</label>
            <input id="n-lh" v-model.number="draft.nav.logo_height" type="range" min="20" max="72" step="2" class="w-full" />
          </div>
          <label class="flex items-center gap-2"><input v-model="draft.nav.show_name_with_logo" type="checkbox" class="w-4 h-4" /> Also show the business name next to the logo</label>
          <div class="flex items-center gap-2 rounded-lg border border-gray-200 p-3 bg-white">
            <img v-if="logoUrl" :src="logoUrl" alt="Logo preview" class="w-auto max-w-[14rem] object-contain" :style="{ height: draft.nav.logo_height + 'px' }" />
            <span v-else class="text-sm text-gray-400">No logo uploaded yet</span>
            <span v-if="!logoUrl || draft.nav.show_name_with_logo" class="font-heading font-bold text-xl">{{ brandPreview }}</span>
          </div>
        </div>
        <div class="card p-6 space-y-4">
          <h2 class="font-semibold">Header buttons</h2>
          <div class="grid sm:grid-cols-2 gap-4">
            <div><label class="label" for="n-cta">Main button text</label><input id="n-cta" v-model="draft.nav.cta_text" class="input" placeholder="Leave empty to hide" /></div>
            <div><label class="label" for="n-login">Login link text</label><input id="n-login" v-model="draft.nav.login_text" class="input" placeholder="Leave empty to hide" /></div>
          </div>
        </div>
        <div class="card p-6 space-y-4">
          <h2 class="font-semibold">Footer</h2>
          <div><label class="label" for="f-b">Footer note</label><textarea id="f-b" v-model="draft.footer.blurb" class="input" rows="3" placeholder="e.g. Licensed & insured. Florida lic. #…" /></div>
          <div><label class="label" for="f-c">Copyright line</label><input id="f-c" v-model="draft.footer.copyright" class="input" placeholder="Leave empty for “© year business name”" /></div>
          <label class="flex items-center gap-2"><input v-model="draft.footer.show_portal_links" type="checkbox" class="w-4 h-4" /> Show the “Portals” login column</label>
          <p class="text-sm text-gray-500">Business name, tagline and contact details are edited in <router-link to="/owner/settings" class="text-primary hover:underline">Settings</router-link>. Your logo is in <router-link to="/owner/media" class="text-primary hover:underline">Media</router-link>.</p>
        </div>
      </section>

      <!-- Contact page -->
      <section v-if="tab === 'contact'" class="card p-6 space-y-4 max-w-2xl">
        <div><label class="label" for="ct-h">Heading</label><input id="ct-h" v-model="draft.contact.heading" class="input" /></div>
        <div><label class="label" for="ct-i">Intro</label><textarea id="ct-i" v-model="draft.contact.intro" class="input" rows="2" /></div>
        <div class="grid sm:grid-cols-3 gap-4">
          <div><label class="label" for="ct-e">Email label</label><input id="ct-e" v-model="draft.contact.email_label" class="input" /></div>
          <div><label class="label" for="ct-p">Phone label</label><input id="ct-p" v-model="draft.contact.phone_label" class="input" /></div>
          <div><label class="label" for="ct-a">Area label</label><input id="ct-a" v-model="draft.contact.area_label" class="input" /></div>
        </div>
        <div><label class="label" for="ct-x">Extra text (hours, directions…)</label><textarea id="ct-x" v-model="draft.contact.extra_body" class="input" rows="4" /></div>
      </section>

      <!-- Extra home sections -->
      <section v-if="tab === 'blocks'" class="max-w-3xl space-y-4">
        <p class="text-gray-600 text-sm">Add your own sections to the home page — text, image + text, cards, calls to action or photo galleries. They appear above the closing call to action; change the position or hide them in Settings → Home page layout.</p>
        <BlockEditor :model-value="draft.home_blocks" />
      </section>

      <!-- Custom pages -->
      <section v-if="tab === 'pages'" class="max-w-3xl space-y-4">
        <p class="text-gray-600 text-sm">Create whole new pages (for example “Pool safety tips” or “Birthday parties”). Each lives at <code>/p/page-name</code>; add it to your menu with one click.</p>
        <div v-for="(p, n) in draft.pages" :key="p.id" class="card p-5 space-y-4">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <button type="button" class="font-semibold text-left hover:text-primary" @click="openPage = openPage === p.id ? '' : p.id">
              {{ openPage === p.id ? '▾' : '▸' }} {{ p.title || 'Untitled page' }}
              <span class="text-sm text-gray-500 font-normal ml-2">/p/{{ p.slug || slugify(p.title) }}</span>
            </button>
            <div class="flex items-center gap-3">
              <span :class="p.published ? 'badge-success' : 'badge-warning'">{{ p.published ? 'Published' : 'Draft' }}</span>
              <button type="button" class="btn-ghost px-2 py-1 text-red-600 text-sm" @click="removePage(n)">Delete</button>
            </div>
          </div>
          <div v-if="openPage === p.id" class="space-y-4 border-t border-gray-100 pt-4">
            <div class="grid sm:grid-cols-2 gap-4">
              <div><label class="label">Page title</label><input v-model="p.title" class="input" @blur="fillSlug(p)" /></div>
              <div><label class="label">Web address (letters, numbers, dashes)</label><input v-model="p.slug" class="input font-mono" placeholder="pool-safety-tips" /></div>
            </div>
            <div><label class="label">Short description (under the title and in search results)</label><input v-model="p.description" class="input" /></div>
            <label class="flex items-center gap-2"><input v-model="p.published" type="checkbox" class="w-4 h-4" /> Published (visible to visitors)</label>
            <BlockEditor :model-value="p.blocks" />
            <button type="button" class="btn-outline px-4 py-2 text-sm" @click="addToMenu(p)">Add to header menu</button>
          </div>
        </div>
        <button type="button" class="btn-primary px-5 py-2" @click="addPage">+ New page</button>
      </section>

      <!-- Site & search -->
      <section v-if="tab === 'site'" class="card p-6 space-y-4 max-w-2xl">
        <div><label class="label" for="si-t">Browser tab title</label><input id="si-t" v-model="draft.site.title" class="input" placeholder="Defaults to your business name" /></div>
        <div>
          <label class="label" for="si-d">Search engine description</label>
          <textarea id="si-d" v-model="draft.site.description" class="input" rows="3" maxlength="300" placeholder="One or two sentences shown under your site name in Google" />
        </div>
        <p class="text-sm text-gray-500">The logo and browser-tab icon are uploaded in <router-link to="/owner/media" class="text-primary hover:underline">Media</router-link>. Colors, fonts and corner style are in <router-link to="/owner/theme" class="text-primary hover:underline">Theme</router-link>.</p>
      </section>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { withContentDefaults, newId, isPromoLive, newBlock, slugify, SLUG_RE, type ContentConfig, type CustomPage } from '@/utils/content'
import BlockEditor from '@/components/BlockEditor.vue'
import { todayET } from '@/utils/format'

const store = useSiteConfigStore()
const logoUrl = computed(() => store.media.logo?.url ?? '')
const brandPreview = computed(() => store.branding?.brand_name || 'Sunny Sharks Swim School')
const clone = <T,>(v: T): T => JSON.parse(JSON.stringify(v))

const draft = ref<ContentConfig>(withContentDefaults(null))
const original = ref('')
const loadingConfig = ref(true)
const saving = ref(false)
const saved = ref(false)
const error = ref('')
const tab = ref('banner')
const openPage = ref('')

const tabs = [
  { id: 'banner', label: 'Banner' },
  { id: 'home', label: 'Home & headings' },
  { id: 'about', label: 'About' },
  { id: 'promos', label: 'Promos' },
  { id: 'social', label: 'Testimonials & FAQ' },
  { id: 'nav', label: 'Menu & footer' },
  { id: 'contact', label: 'Contact page' },
  { id: 'blocks', label: 'Extra home sections' },
  { id: 'pages', label: 'Custom pages' },
  { id: 'site', label: 'Site & search' },
]

const homeGroups = [
  { title: 'Hero', fields: [
    { key: 'hero_title', label: 'Headline (first line)' }, { key: 'hero_highlight', label: 'Headline (colored line)' },
    { key: 'hero_subtitle', label: 'Subtitle', long: true }, { key: 'cta_primary_text', label: 'Main button text' }, { key: 'cta_secondary_text', label: 'Second button text' } ] },
  { title: 'Service areas', fields: [ { key: 'zones_heading', label: 'Heading' }, { key: 'zones_subtext', label: 'Subtext', long: true } ] },
  { title: 'ZIP code checker', fields: [
    { key: 'zip_heading', label: 'Heading' }, { key: 'zip_button', label: 'Button text' },
    { key: 'zip_served', label: 'Message when we serve the ZIP (use {area} for the area name)', long: true },
    { key: 'zip_not_served', label: 'Message when we don’t serve it yet', long: true } ] },
  { title: 'Packages section', fields: [ { key: 'packages_heading', label: 'Heading' }, { key: 'packages_subtext', label: 'Subtext', long: true } ] },
  { title: 'About teaser', fields: [ { key: 'about_heading', label: 'Heading' }, { key: 'about_teaser', label: 'Text', long: true } ] },
  { title: 'Instructors section', fields: [ { key: 'instructors_heading', label: 'Heading' }, { key: 'instructors_subtext', label: 'Subtext', long: true } ] },
  { title: 'Testimonials & FAQ headings', fields: [ { key: 'testimonials_heading', label: 'Testimonials heading' }, { key: 'faq_heading', label: 'FAQ heading' } ] },
  { title: 'Closing call to action', fields: [ { key: 'cta_heading', label: 'Heading' }, { key: 'cta_body', label: 'Text', long: true }, { key: 'cta_button_text', label: 'Button text' } ] },
]

const dirty = computed(() => JSON.stringify(draft.value) !== original.value)
const previewTone = computed(() => ({ info: 'bg-primary-600 text-white', promo: 'bg-accent-600 text-white', warning: 'bg-yellow-100 text-yellow-900' }[draft.value.banner.tone]))
const linkSets = computed(() => [
  { title: 'Header menu', list: draft.value.nav.links },
  { title: 'Footer links', list: draft.value.footer.links },
])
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

function addPage() {
  const p: CustomPage = { id: newId(), slug: '', title: 'New page', description: '', published: false, blocks: [newBlock('text')] }
  draft.value.pages.push(p)
  openPage.value = p.id
}
function fillSlug(p: CustomPage) { if (!p.slug) p.slug = slugify(p.title) }
function removePage(n: number) {
  if (window.confirm('Delete this page? Visitors will no longer be able to open it.')) draft.value.pages.splice(n, 1)
}
function addToMenu(p: CustomPage) {
  const slug = p.slug || slugify(p.title)
  if (!slug) return
  if (!draft.value.nav.links.some((l) => l.url === `/p/${slug}`)) draft.value.nav.links.push({ label: p.title, url: `/p/${slug}` })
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
    out.nav.links = out.nav.links.filter((l) => l.label.trim() && l.url.trim())
    out.footer.links = out.footer.links.filter((l) => l.label.trim() && l.url.trim())
    out.pages = out.pages.filter((p) => p.title.trim())
    const seen = new Set<string>()
    for (const p of out.pages) {
      p.slug = (p.slug || slugify(p.title)).trim()
      if (!SLUG_RE.test(p.slug)) throw new Error(`The web address for “${p.title}” can only use lowercase letters, numbers and dashes.`)
      if (seen.has(p.slug)) throw new Error(`Two pages use the address “${p.slug}”. Give each page its own.`)
      seen.add(p.slug)
    }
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
  store.fetchMedia().catch(() => {})
  load()
  loadingConfig.value = false
})
</script>

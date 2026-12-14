<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Theme</h1>
        <p class="text-gray-600">Colors and fonts for every page. You see changes instantly; visitors get them once you save.</p>
      </div>
      <div class="flex items-center gap-3">
        <span v-if="saved" class="text-sm text-green-700">Saved — live on the site</span>
        <button type="button" class="btn-ghost px-4 py-2" :disabled="!dirty || saving" @click="revert">Revert</button>
        <button type="button" class="btn-primary px-5 py-2" :disabled="!dirty || saving" @click="save">{{ saving ? 'Saving…' : 'Save & publish' }}</button>
      </div>
    </div>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>

    <div class="grid lg:grid-cols-2 gap-8">
      <div class="card p-6 space-y-6">
        <div v-for="c in colors" :key="c.key">
          <label class="label" :for="`c-${c.key}`">{{ c.label }}</label>
          <div class="flex items-center gap-3">
            <input :id="`c-${c.key}`" v-model="draft[c.key]" type="color" class="h-11 w-16 rounded border border-gray-300 cursor-pointer p-1" @input="preview" />
            <input v-model="draft[c.key]" class="input max-w-[9rem] font-mono" maxlength="7" aria-label="Hex value" @input="preview" />
            <span class="text-sm text-gray-500">{{ c.hint }}</span>
          </div>
        </div>
        <div v-for="f in fonts" :key="f.key">
          <label class="label" :for="`f-${f.key}`">{{ f.label }}</label>
          <select :id="`f-${f.key}`" v-model="draft[f.key]" class="input" @change="preview">
            <option v-for="opt in FONT_OPTIONS" :key="opt" :value="opt">{{ opt }}</option>
          </select>
        </div>
        <div>
          <label class="label" for="t-radius">Corner style</label>
          <select id="t-radius" v-model="draft.radius" class="input" @change="preview">
            <option value="none">Square</option><option value="sm">Slightly rounded</option><option value="md">Rounded</option>
            <option value="lg">Very rounded</option><option value="full">Pill</option>
          </select>
        </div>
        <button type="button" class="btn-ghost px-4 py-2" @click="resetDefaults">Reset to Sunny Sharks defaults</button>
      </div>

      <div class="card p-6 space-y-5">
        <p class="text-sm text-gray-500">Live preview</p>
        <h2 class="font-heading text-3xl font-bold">Private swim lessons <span class="text-primary">at your pool</span></h2>
        <p class="text-gray-600">Certified instructors come to you. Flexible scheduling and progress you can see.</p>
        <div class="flex flex-wrap gap-3">
          <button type="button" class="btn-primary">Primary button</button>
          <button type="button" class="btn-accent">Accent button</button>
          <button type="button" class="btn-outline">Outline</button>
        </div>
        <div class="flex flex-wrap gap-2"><span class="badge-primary">Confirmed</span><span class="badge-accent">20% off</span><span class="badge-success">Completed</span></div>
        <div class="rounded-lg p-4 bg-primary text-white">Call-to-action bar in your primary color</div>
        <p v-if="contrastWarning" class="text-sm text-yellow-800 bg-yellow-50 rounded-lg p-3">{{ contrastWarning }}</p>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { applyThemeToDOM, type ThemeConfig } from '@/types'

const store = useSiteConfigStore()

const DEFAULT_THEME: ThemeConfig = { primary: '#008B8B', accent: '#FF6B35', surface: '#FFFFFF', text: '#1A2B3A', font_heading: 'Bricolage Grotesque', font_body: 'Figtree', radius: 'md' }
const FONT_OPTIONS = ['Bricolage Grotesque', 'Figtree', 'Inter', 'Poppins', 'Nunito', 'Montserrat', 'Lato', 'Open Sans', 'Roboto', 'Quicksand', 'Raleway', 'Playfair Display']

const colors: { key: keyof ThemeConfig; label: string; hint: string }[] = [
  { key: 'primary', label: 'Primary color', hint: 'Buttons, links, highlights' },
  { key: 'accent', label: 'Accent color', hint: 'Promos and call-outs' },
  { key: 'surface', label: 'Background', hint: 'Page background' },
  { key: 'text', label: 'Text color', hint: 'Headings and body' },
]
const fonts: { key: keyof ThemeConfig; label: string }[] = [
  { key: 'font_heading', label: 'Heading font' },
  { key: 'font_body', label: 'Body font' },
]

const draft = ref<ThemeConfig>({ ...DEFAULT_THEME })
const original = ref('')
const saving = ref(false)
const saved = ref(false)
const error = ref('')

const dirty = computed(() => JSON.stringify(draft.value) !== original.value)

const HEX = /^#[0-9a-fA-F]{6}$/
function preview() {
  // Only apply complete, valid hex values while typing
  if (HEX.test(draft.value.primary) && HEX.test(draft.value.accent) && HEX.test(draft.value.surface) && HEX.test(draft.value.text)) {
    applyThemeToDOM(draft.value)
  }
}

function luminance(hex: string) {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255).map((v) => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4))
  return 0.2126 * r + 0.7152 * g + 0.0722 * b
}
const ratio = (a: string, b: string) => {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x)
  return (hi + 0.05) / (lo + 0.05)
}
const contrastWarning = computed(() => {
  const d = draft.value
  if (![d.primary, d.surface, d.text].every((v) => HEX.test(v))) return ''
  if (ratio(d.text, d.surface) < 4.5) return 'Text on the background is hard to read — pick a darker text color or a lighter background.'
  if (ratio('#FFFFFF', d.primary) < 3) return 'White text on buttons in this primary color will be hard to read. Try a darker shade.'
  return ''
})

function load() {
  const t = store.theme ?? DEFAULT_THEME
  draft.value = { ...DEFAULT_THEME, ...t }
  original.value = JSON.stringify(draft.value)
}
function revert() { load(); applyThemeToDOM(draft.value) }
function resetDefaults() { draft.value = { ...DEFAULT_THEME }; preview() }

async function save() {
  error.value = ''; saved.value = false
  if (![draft.value.primary, draft.value.accent, draft.value.surface, draft.value.text].every((v) => HEX.test(v))) {
    error.value = 'Colors must be 6-digit hex values like #008B8B.'; return
  }
  saving.value = true
  try {
    await store.updateConfig('theme', { ...draft.value })
    original.value = JSON.stringify(draft.value)
    saved.value = true
    setTimeout(() => { saved.value = false }, 4000)
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not save theme'
  } finally {
    saving.value = false
  }
}

onMounted(async () => {
  try { await store.fetchConfig(true) } catch { /* use defaults */ }
  load()
})
// Unsaved previews must not linger on other pages
onUnmounted(() => { if (store.theme) applyThemeToDOM(store.theme) })
</script>

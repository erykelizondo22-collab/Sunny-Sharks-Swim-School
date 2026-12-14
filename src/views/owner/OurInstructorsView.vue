<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Instructors on the About page</h1>
        <p class="text-gray-600 max-w-2xl">Drag the cards to choose who appears on your About page and in what order. Nothing changes on the site until you press Publish.</p>
      </div>
      <div class="flex items-center gap-3">
        <router-link to="/about" target="_blank" class="btn-outline px-4 py-2">View About page</router-link>
        <button class="btn-primary px-5 py-2" :disabled="!dirty || busy" @click="publish">{{ busy ? 'Publishing…' : dirty ? 'Publish changes' : 'Published' }}</button>
      </div>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <h2 class="font-semibold mb-1">On the About page</h2>
      <p class="text-sm text-gray-500 mb-3">First card appears first. On a phone, use the arrow buttons instead of dragging.</p>
      <div v-if="shown.length" class="grid sm:grid-cols-2 lg:grid-cols-3 gap-4 mb-8" @dragover.prevent>
        <article
          v-for="(c, i) in shown"
          :key="c.id"
          class="card p-4 text-center cursor-grab select-none transition"
          :class="[dragFrom === i ? 'opacity-40' : '', dropOver === i && dragFrom !== null && dragFrom !== i ? 'ring-2 ring-primary' : '']"
          draggable="true"
          @dragstart="onDragStart(i, $event)"
          @dragenter.prevent="dropOver = i"
          @dragend="dragFrom = null; dropOver = null"
          @drop.prevent="onDrop(i)"
        >
          <div class="flex justify-between items-center text-xs text-gray-400 mb-2">
            <span>Position {{ i + 1 }}</span>
            <span aria-hidden="true">⠿ drag</span>
          </div>
          <div class="w-20 h-20 rounded-full overflow-hidden bg-primary-50 mx-auto mb-3 flex items-center justify-center">
            <img v-if="c.photo_path" :src="store.publicMediaUrl(c.photo_path)" alt="" class="w-full h-full object-cover" draggable="false" />
            <span v-else class="text-2xl font-bold text-primary">{{ c.name.charAt(0) }}</span>
          </div>
          <h3 class="font-semibold">{{ c.name }}</h3>
          <p v-if="c.public_title" class="text-sm text-primary">{{ c.public_title }}</p>
          <p v-if="c.bio" class="text-xs text-gray-600 mt-2 line-clamp-3">{{ c.bio }}</p>
          <p v-else class="text-xs text-yellow-700 mt-2">No bio yet</p>
          <div class="flex items-center justify-center gap-2 mt-3">
            <button type="button" class="btn-outline px-3 py-1" :disabled="i === 0" :aria-label="`Move ${c.name} earlier`" @click="move(i, -1)">←</button>
            <button type="button" class="btn-outline px-3 py-1" :disabled="i === shown.length - 1" :aria-label="`Move ${c.name} later`" @click="move(i, 1)">→</button>
            <button type="button" class="rounded-lg border border-gray-300 px-3 py-1 text-sm hover:bg-gray-50" @click="hide(i)">Hide</button>
          </div>
        </article>
      </div>
      <p v-else class="text-gray-500 mb-8">Nobody is on the About page yet. Add an instructor below.</p>

      <h2 class="font-semibold mb-3">Not on the About page</h2>
      <ul v-if="hidden.length" class="space-y-2 max-w-xl">
        <li v-for="c in hidden" :key="c.id" class="card p-3 flex items-center justify-between gap-3">
          <span class="flex items-center gap-3 min-w-0">
            <span class="w-10 h-10 rounded-full overflow-hidden bg-primary-50 flex items-center justify-center shrink-0">
              <img v-if="c.photo_path" :src="store.publicMediaUrl(c.photo_path)" alt="" class="w-full h-full object-cover" />
              <span v-else class="font-bold text-primary">{{ c.name.charAt(0) }}</span>
            </span>
            <span class="truncate">{{ c.name }}</span>
          </span>
          <button type="button" class="btn-outline px-4 py-1.5" @click="show(c)">Add to page</button>
        </li>
      </ul>
      <p v-else class="text-gray-500">Everyone is on the About page.</p>
      <p class="text-xs text-gray-500 mt-6 max-w-xl">Names, titles, bios and photos come from each instructor’s profile. Edit titles and approve their updates on the Instructors page.</p>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useSiteConfigStore } from '@/stores/siteConfig'

interface Card { id: string; name: string; public_title: string | null; bio: string | null; photo_path: string | null }

const store = useSiteConfigStore()
const shown = ref<Card[]>([])
const hidden = ref<Card[]>([])
const original = ref('')
const loading = ref(true)
const busy = ref(false)
const error = ref('')
const notice = ref('')
const dragFrom = ref<number | null>(null)
const dropOver = ref<number | null>(null)

const signature = () => shown.value.map((c) => c.id).join(',')
const dirty = computed(() => signature() !== original.value)

async function load() {
  loading.value = true; error.value = ''
  const { data, error: err } = await supabase
    .from('instructor_profiles')
    .select('id, public_title, bio, photo_path, show_on_site, site_order, profiles(full_name)')
    .eq('is_active', true)
    .order('site_order')
  if (err) { error.value = err.message; loading.value = false; return }
  const all = (data ?? []).map((p: any) => ({ id: p.id, name: p.profiles?.full_name || 'Unnamed', public_title: p.public_title, bio: p.bio, photo_path: p.photo_path, on: !!p.show_on_site }))
  shown.value = all.filter((c) => c.on)
  hidden.value = all.filter((c) => !c.on).sort((a, b) => a.name.localeCompare(b.name))
  original.value = signature()
  loading.value = false
}

function onDragStart(i: number, e: DragEvent) {
  dragFrom.value = i
  if (e.dataTransfer) { e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', String(i)) }
}
function onDrop(to: number) {
  const from = dragFrom.value
  dragFrom.value = null; dropOver.value = null
  if (from === null || from === to) return
  const list = [...shown.value]
  const [item] = list.splice(from, 1)
  list.splice(to, 0, item)
  shown.value = list
}
function move(i: number, d: number) {
  const j = i + d
  if (j < 0 || j >= shown.value.length) return
  const list = [...shown.value]
  ;[list[i], list[j]] = [list[j], list[i]]
  shown.value = list
}
function hide(i: number) {
  const list = [...shown.value]
  const [c] = list.splice(i, 1)
  shown.value = list
  hidden.value = [...hidden.value, c].sort((a, b) => a.name.localeCompare(b.name))
}
function show(c: Card) {
  hidden.value = hidden.value.filter((x) => x.id !== c.id)
  shown.value = [...shown.value, c]
}

async function publish() {
  busy.value = true; error.value = ''; notice.value = ''
  const { error: err } = await supabase.rpc('owner_publish_instructor_layout', { p_shown: shown.value.map((c) => c.id) })
  busy.value = false
  if (err) { error.value = err.message; return }
  original.value = signature()
  notice.value = 'Published. Your About page now shows this order.'
  store.fetchInstructors().catch(() => {})
}

onMounted(load)
</script>

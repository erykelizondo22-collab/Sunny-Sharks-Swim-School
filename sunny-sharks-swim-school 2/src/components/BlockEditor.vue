<template>
  <div class="space-y-4">
    <p v-if="error" class="text-red-700 bg-red-50 border border-red-200 rounded-lg p-3 text-sm" role="alert">{{ error }}</p>

    <div v-for="(b, n) in blocks" :key="b.id" class="border border-gray-200 rounded-xl p-4 space-y-3 bg-white">
      <div class="flex items-center justify-between">
        <span class="badge-primary">{{ BLOCK_LABELS[b.type] }}</span>
        <div class="flex gap-1">
          <button type="button" class="btn-ghost px-2 py-1" :disabled="n === 0" aria-label="Move up" @click="move(n, -1)">↑</button>
          <button type="button" class="btn-ghost px-2 py-1" :disabled="n === blocks.length - 1" aria-label="Move down" @click="move(n, 1)">↓</button>
          <button type="button" class="btn-ghost px-2 py-1 text-red-600" @click="blocks.splice(n, 1)">Delete</button>
        </div>
      </div>

      <div><label class="label">Heading</label><input v-model="b.heading" class="input" /></div>
      <div v-if="b.type !== 'gallery'">
        <label class="label">{{ b.type === 'cards' ? 'Intro text (optional)' : 'Text' }}</label>
        <textarea v-model="b.body" class="input" :rows="b.type === 'cards' || b.type === 'cta' ? 2 : 5" />
        <p v-if="b.type === 'text' || b.type === 'image_text'" class="text-xs text-gray-500 mt-1">Leave a blank line between paragraphs.</p>
      </div>

      <div v-if="b.type === 'text'"><label class="label">Alignment</label>
        <select v-model="b.align" class="input"><option value="left">Left</option><option value="center">Centered</option></select></div>

      <template v-if="b.type === 'image_text'">
        <div class="flex items-center gap-4">
          <div class="w-24 h-16 rounded bg-gray-100 overflow-hidden flex items-center justify-center text-xs text-gray-400">
            <img v-if="b.image" :src="siteImageUrl(b.image)" alt="" class="w-full h-full object-cover" /><span v-else>No image</span>
          </div>
          <label class="btn-outline px-4 py-2 cursor-pointer" :class="busy === b.id ? 'opacity-50 pointer-events-none' : ''">
            {{ busy === b.id ? 'Uploading…' : b.image ? 'Replace image' : 'Upload image' }}
            <input type="file" accept="image/*" class="sr-only" @change="pick($event, b)" />
          </label>
        </div>
        <div class="grid sm:grid-cols-2 gap-3">
          <div><label class="label">Image description</label><input v-model="b.alt" class="input" /></div>
          <div><label class="label">Image side</label><select v-model="b.side" class="input"><option value="right">Right</option><option value="left">Left</option></select></div>
        </div>
      </template>

      <template v-if="b.type === 'cards'">
        <div v-for="(it, i) in b.items" :key="i" class="border border-gray-100 rounded-lg p-3 space-y-2">
          <div class="flex gap-2"><input v-model="it.title" class="input" placeholder="Card title" aria-label="Card title" />
            <button type="button" class="btn-ghost px-3" aria-label="Remove card" @click="b.items.splice(i, 1)">✕</button></div>
          <textarea v-model="it.body" class="input" rows="2" placeholder="Card text" aria-label="Card text" />
        </div>
        <button type="button" class="btn-ghost px-3 py-1 text-sm" @click="b.items.push({ title: '', body: '' })">+ Add card</button>
      </template>

      <template v-if="b.type === 'gallery'">
        <div class="grid grid-cols-3 gap-3">
          <div v-for="(im, i) in b.images" :key="i" class="space-y-1">
            <img :src="siteImageUrl(im.path)" :alt="im.alt" class="w-full aspect-square object-cover rounded" />
            <input v-model="im.alt" class="input text-sm" placeholder="Description" aria-label="Image description" />
            <button type="button" class="text-xs text-red-600" @click="b.images.splice(i, 1)">Remove</button>
          </div>
        </div>
        <label class="btn-outline px-4 py-2 cursor-pointer inline-flex" :class="busy === b.id ? 'opacity-50 pointer-events-none' : ''">
          {{ busy === b.id ? 'Uploading…' : '+ Add photos' }}
          <input type="file" accept="image/*" multiple class="sr-only" @change="pickMany($event, b)" />
        </label>
      </template>

      <div v-if="['text', 'image_text', 'cta'].includes(b.type)" class="grid sm:grid-cols-2 gap-3">
        <div><label class="label">Button text (optional)</label><input v-model="b.button_text" class="input" /></div>
        <div><label class="label">Button link</label><input v-model="b.button_url" class="input" placeholder="/packages or https://…" /></div>
      </div>
      <div v-if="b.type === 'cta'"><label class="label">Style</label>
        <select v-model="b.tone" class="input"><option value="primary">Bold (brand color)</option><option value="light">Light</option></select></div>
    </div>

    <div class="flex flex-wrap gap-2">
      <button v-for="t in types" :key="t" type="button" class="btn-outline px-3 py-2 text-sm" @click="blocks.push(newBlock(t))">+ {{ BLOCK_LABELS[t] }}</button>
    </div>
  </div>
</template>

<script setup lang="ts">
import { ref } from 'vue'
import { BLOCK_LABELS, newBlock, type Block, type BlockType } from '@/utils/content'
import { siteImageUrl, uploadSiteImage } from '@/utils/media'

// The parent owns the array; edits are made in place (the parent keeps a draft copy).
const props = defineProps<{ modelValue: Block[] }>()
const blocks = props.modelValue
const types: BlockType[] = ['text', 'image_text', 'cards', 'cta', 'gallery']
const busy = ref('')
const error = ref('')

function move(i: number, dir: number) {
  const j = i + dir
  if (j < 0 || j >= blocks.length) return
  ;[blocks[i], blocks[j]] = [blocks[j], blocks[i]]
}

async function pick(e: Event, b: Block) {
  const input = e.target as HTMLInputElement
  const file = input.files?.[0]; input.value = ''
  if (!file) return
  error.value = ''; busy.value = b.id
  try { b.image = await uploadSiteImage(file, 'blocks') }
  catch (err) { error.value = err instanceof Error ? err.message : 'Upload failed' }
  finally { busy.value = '' }
}

async function pickMany(e: Event, b: Block) {
  const input = e.target as HTMLInputElement
  const files = [...(input.files ?? [])]; input.value = ''
  if (!files.length) return
  error.value = ''; busy.value = b.id
  for (const f of files) {
    try { b.images.push({ path: await uploadSiteImage(f, 'blocks'), alt: '' }) }
    catch (err) { error.value = err instanceof Error ? err.message : 'Upload failed'; break }
  }
  busy.value = ''
}
</script>

<template>
  <div class="card p-4 mb-6 max-w-3xl">
    <div class="flex flex-wrap items-end gap-3">
      <div>
        <label class="label" for="buffer-min">Buffer between lessons (minutes)</label>
        <input id="buffer-min" v-model.number="value" type="number" min="0" max="60" step="1" class="input !w-28" :disabled="loading" @keyup.enter="save" />
      </div>
      <div>
        <label class="label" for="grid-min">Lessons start every</label>
        <select id="grid-min" v-model.number="grid" class="input !w-32" :disabled="loading">
          <option :value="5">5 minutes</option>
          <option :value="10">10 minutes</option>
        </select>
      </div>
      <button type="button" class="btn-primary px-4 py-2" :disabled="saving || loading || !dirty" @click="save">{{ saving ? 'Saving…' : 'Save' }}</button>
      <span v-if="saved" class="text-sm text-green-700 pb-2" role="status">Saved</span>
      <span v-if="error" class="text-sm text-red-600 pb-2" role="alert">{{ error }}</span>
    </div>
    <p class="text-xs text-gray-500 mt-2">Extra time added to the drive between two lessons at different addresses. Lessons at the same address (like siblings) need none and run back to back. This applies everywhere: the planner, the instructor count and the booking checks. When the planner picks a start time inside a client’s window, it rounds up to the next 5 (or 10) minute mark, so a 12-minute gap becomes 15, not 12.</p>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'

const emit = defineEmits<{ (e: 'saved', minutes: number, grid: number): void }>()
const value = ref(5)
const original = ref(5)
const grid = ref(5)
const originalGrid = ref(5)
const loading = ref(true)
const saving = ref(false)
const saved = ref(false)
const error = ref('')
const dirty = computed(() => Number(value.value) !== original.value || Number(grid.value) !== originalGrid.value)

onMounted(async () => {
  const { data } = await supabase.from('app_settings').select('key, value').in('key', ['buffer_minutes', 'start_grid_minutes'])
  const get = (k: string) => Number(((data ?? []) as any[]).find((r) => r.key === k)?.value)
  const n = get('buffer_minutes'), g = get('start_grid_minutes')
  if (Number.isFinite(n)) { value.value = n; original.value = n }
  if (g === 5 || g === 10) { grid.value = g; originalGrid.value = g }
  loading.value = false
})

async function save() {
  error.value = ''; saved.value = false
  const n = Number(value.value)
  if (!Number.isInteger(n) || n < 0 || n > 60) { error.value = 'Enter a whole number from 0 to 60.'; return }
  saving.value = true
  const g = Number(grid.value)
  const { error: err } = await supabase.from('app_settings').upsert([{ key: 'buffer_minutes', value: n }, { key: 'start_grid_minutes', value: g }], { onConflict: 'key' })
  saving.value = false
  if (err) { error.value = err.message; return }
  original.value = n; originalGrid.value = g; saved.value = true
  emit('saved', n, g)
}
</script>

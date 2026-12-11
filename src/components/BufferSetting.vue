<template>
  <div class="card p-4 mb-6 max-w-3xl">
    <div class="flex flex-wrap items-end gap-3">
      <div>
        <label class="label" for="buffer-min">Buffer between lessons (minutes)</label>
        <input id="buffer-min" v-model.number="value" type="number" min="0" max="60" step="1" class="input !w-28" :disabled="loading" @keyup.enter="save" />
      </div>
      <button type="button" class="btn-primary px-4 py-2" :disabled="saving || loading || !dirty" @click="save">{{ saving ? 'Saving…' : 'Save' }}</button>
      <span v-if="saved" class="text-sm text-green-700 pb-2" role="status">Saved</span>
      <span v-if="error" class="text-sm text-red-600 pb-2" role="alert">{{ error }}</span>
    </div>
    <p class="text-xs text-gray-500 mt-2">Extra time added to the drive between two lessons at different addresses. Lessons at the same address (like siblings) need none and run back to back. This applies everywhere: the planner, the instructor count and the booking checks.</p>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'

const emit = defineEmits<{ (e: 'saved', minutes: number): void }>()
const value = ref(5)
const original = ref(5)
const loading = ref(true)
const saving = ref(false)
const saved = ref(false)
const error = ref('')
const dirty = computed(() => Number(value.value) !== original.value)

onMounted(async () => {
  const { data } = await supabase.from('app_settings').select('value').eq('key', 'buffer_minutes').maybeSingle()
  const n = Number((data as any)?.value)
  if (Number.isFinite(n)) { value.value = n; original.value = n }
  loading.value = false
})

async function save() {
  error.value = ''; saved.value = false
  const n = Number(value.value)
  if (!Number.isInteger(n) || n < 0 || n > 60) { error.value = 'Enter a whole number from 0 to 60.'; return }
  saving.value = true
  const { error: err } = await supabase.from('app_settings').upsert({ key: 'buffer_minutes', value: n }, { onConflict: 'key' })
  saving.value = false
  if (err) { error.value = err.message; return }
  original.value = n; saved.value = true
  emit('saved', n)
}
</script>

<template>
  <div>
    <div class="flex flex-wrap items-center justify-between gap-4 mb-6">
      <h1 class="text-3xl font-bold">Weekly schedule</h1>
      <div class="flex items-center gap-2">
        <button type="button" class="btn-ghost px-3 py-2" aria-label="Previous week" @click="shift(-7)">‹</button>
        <span class="font-medium min-w-[11rem] text-center">{{ rangeLabel }}</span>
        <button type="button" class="btn-ghost px-3 py-2" aria-label="Next week" @click="shift(7)">›</button>
        <button type="button" class="btn-outline px-4 py-2" @click="goToday">This week</button>
      </div>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <div class="space-y-6">
      <section v-for="d in days" :key="d.date">
        <h2 class="font-semibold mb-2" :class="d.date === today ? 'text-primary' : ''">
          {{ d.label }}<span v-if="d.date === today" class="badge-primary ml-2">Today</span>
          <span class="text-sm text-gray-500 font-normal ml-2">{{ d.items.length ? `${d.items.length} lesson${d.items.length === 1 ? '' : 's'}` : '' }}</span>
        </h2>
        <p v-if="!d.items.length" class="text-sm text-gray-400">No lessons</p>
        <ul class="space-y-2">
          <li v-for="b in d.items" :key="b.id" class="card p-4" :class="b.status === 'cancelled' ? 'opacity-50' : ''">
            <div class="flex flex-wrap items-start justify-between gap-2">
              <div>
                <p class="font-medium">{{ fmtTime(b.scheduled_start) }} – {{ fmtTime(b.scheduled_end) }} · {{ b.swimmer?.nickname }}</p>
                <p class="text-sm text-gray-600">{{ b.swimmer?.age_group }} · {{ label(b.swimmer?.skill_level) }}</p>
                <p class="text-sm text-gray-700 mt-1">{{ b.address?.address_line1 }}, {{ b.address?.city }} {{ b.address?.zip_code }}</p>
                <p v-if="b.address?.gate_code || b.address?.parking_notes" class="text-sm text-gray-500">{{ [b.address?.gate_code && `Gate ${b.address.gate_code}`, b.address?.parking_notes].filter(Boolean).join(' · ') }}</p>
              </div>
              <span :class="statusBadge(b.status)">{{ label(b.status) }}</span>
            </div>
          </li>
        </ul>
      </section>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { addDays, dateET, etToIso, fmtTime, label, startOfWeek, statusBadge, todayET } from '@/utils/format'

const auth = useAuthStore()
const today = todayET()
const weekStart = ref(startOfWeek(today))
const bookings = ref<any[]>([])
const loading = ref(true)
const error = ref('')

const fmtDay = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString('en-US', { weekday: 'long', month: 'short', day: 'numeric' })
const rangeLabel = computed(() => `${new Date(`${weekStart.value}T12:00:00`).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })} – ${new Date(`${addDays(weekStart.value, 6)}T12:00:00`).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })}`)
const days = computed(() => Array.from({ length: 7 }, (_, i) => {
  const date = addDays(weekStart.value, i)
  return { date, label: fmtDay(date), items: bookings.value.filter((b) => dateET(b.scheduled_start) === date) }
}))

async function load() {
  if (!auth.user) return
  loading.value = true; error.value = ''
  const { data, error: err } = await supabase.from('bookings')
    .select('id, status, scheduled_start, scheduled_end, swimmer:swimmers(nickname, age_group, skill_level), address:client_addresses(address_line1, city, zip_code, gate_code, parking_notes)')
    .eq('instructor_id', auth.user.id)
    .gte('scheduled_start', etToIso(weekStart.value, '00:00'))
    .lt('scheduled_start', etToIso(addDays(weekStart.value, 7), '00:00'))
    .order('scheduled_start')
  if (err) error.value = err.message
  bookings.value = data ?? []
  loading.value = false
}

function shift(n: number) { weekStart.value = addDays(weekStart.value, n); load() }
function goToday() { weekStart.value = startOfWeek(todayET()); load() }

onMounted(load)
</script>

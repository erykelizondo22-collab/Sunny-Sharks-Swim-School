<template>
  <div>
    <div class="flex flex-wrap items-center justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">My route</h1>
        <p class="text-gray-600">Your lessons in order, with the drive between each one.</p>
      </div>
      <div class="flex items-center gap-2">
        <button type="button" class="btn-ghost px-3 py-2" aria-label="Previous day" @click="shift(-1)">‹</button>
        <input v-model="day" type="date" class="input" aria-label="Day" @change="load" />
        <button type="button" class="btn-ghost px-3 py-2" aria-label="Next day" @click="shift(1)">›</button>
        <button type="button" class="btn-outline px-4 py-2" @click="goToday">Today</button>
      </div>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>
    <template v-else-if="data">
      <p v-if="!plan" class="text-gray-600">No lessons on {{ dayText }}.</p>
      <template v-else>
        <p v-if="plan.stats.problems.length" class="mb-4 p-3 rounded-lg bg-red-50 text-red-700 text-sm" role="alert">
          Heads up: the time between {{ plan.stats.problems.length === 1 ? 'two of your lessons is' : 'some of your lessons is' }} shorter than the estimated drive. Tell the school if you can’t make it.
        </p>
        <DayRoute :plan="plan" :show-money="false" :zone-name="(id: string) => zoneLabel(data!, id)" />
        <p class="text-xs text-gray-500 mt-3">Drive times are estimates from zone to zone. Log your actual miles when you complete each lesson; that is what you’re reimbursed for.</p>
      </template>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import DayRoute from '@/components/DayRoute.vue'
import { useAuthStore } from '@/stores/auth'
import { buildDayPlans, loadPlanData, zoneLabel, type PlanData } from '@/utils/planData'
import { addDays, todayET } from '@/utils/format'

const auth = useAuthStore()
const day = ref(todayET())
const data = ref<PlanData | null>(null)
const loading = ref(true)
const error = ref('')

const dayText = computed(() => new Date(`${day.value}T12:00:00`).toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric' }))
const plan = computed(() => {
  if (!data.value || !auth.user) return null
  const me = auth.user.id
  const mine = data.value.jobs.filter((j) => j.instructorId === me)
  return buildDayPlans(mine, data.value.workers, data.value.zones, () => me)[0] ?? null
})

async function load() {
  loading.value = true; error.value = ''
  try { data.value = await loadPlanData(day.value, day.value, ['pending', 'confirmed', 'completed']) }
  catch (e: any) { error.value = e?.message ?? 'Could not load your route' }
  finally { loading.value = false }
}
const shift = (n: number) => { day.value = addDays(day.value, n); load() }
const goToday = () => { day.value = todayET(); load() }
onMounted(load)
</script>

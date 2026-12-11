<template>
  <div>
    <div class="flex flex-wrap items-center justify-between gap-4 mb-6">
      <h1 class="text-3xl font-bold">My schedule</h1>
      <div class="flex items-center gap-2">
        <button type="button" class="btn-ghost px-3 py-2" @click="store.goToPreviousDay()">‹</button>
        <span class="font-medium min-w-[9rem] text-center">{{ prettyDate }}</span>
        <button type="button" class="btn-ghost px-3 py-2" @click="store.goToNextDay()">›</button>
        <button type="button" class="btn-outline px-4 py-2" @click="store.goToToday()">Today</button>
      </div>
    </div>

    <AvailabilityReminder />

    <p v-if="store.error" class="text-red-600 mb-4" role="alert">{{ store.error }}</p>
    <p v-if="actionError" class="text-red-600 mb-4" role="alert">{{ actionError }}</p>

    <div v-if="store.expiredCredentials.length" class="mb-4 p-4 rounded-lg bg-red-50 text-red-700">
      Expired credentials: {{ store.expiredCredentials.map(c => c.type.replace('_', ' ')).join(', ') }}
    </div>
    <div v-if="store.expiringCredentials.length" class="mb-4 p-4 rounded-lg bg-yellow-50 text-yellow-800">
      Expiring within 30 days: {{ store.expiringCredentials.map(c => `${c.type.replace('_', ' ')} (${c.expiryDate})`).join(', ') }}
    </div>

    <p v-if="store.loading && !store.schedule" class="text-gray-500">Loading…</p>
    <p v-else-if="!store.todayLessons.length" class="text-gray-600">No lessons on this day.</p>

    <ul class="space-y-4">
      <li v-for="l in store.todayLessons" :key="l.id" class="card p-5">
        <div class="flex flex-wrap items-start justify-between gap-3">
          <div>
            <p class="font-semibold">{{ time(l.startTime) }} – {{ time(l.endTime) }} · {{ l.swimmer.nickname }}</p>
            <p class="text-sm text-gray-600">{{ l.swimmer.ageGroup }} · {{ l.swimmer.skillLevel.replace('_', ' ') }}</p>
            <p class="text-sm text-gray-700 mt-2">
              {{ l.address.addressLine1 }}<span v-if="l.address.addressLine2">, {{ l.address.addressLine2 }}</span>, {{ l.address.city }} {{ l.address.zipCode }}
            </p>
            <p v-if="l.address.gateCode" class="text-sm text-gray-600">Gate code: {{ l.address.gateCode }}</p>
            <p v-if="l.address.parkingNotes" class="text-sm text-gray-600">Parking: {{ l.address.parkingNotes }}</p>
            <p v-if="l.notes" class="text-sm text-gray-600 mt-1">Notes: {{ l.notes }}</p>
          </div>
          <span :class="badgeClass(l.status)">{{ l.status.replace('_', ' ') }}</span>
        </div>

        <div v-if="l.status === 'confirmed' || l.status === 'pending'" class="mt-4 flex flex-wrap gap-2">
          <button type="button" class="btn-primary px-4 py-2" :disabled="busyId === l.id" @click="finish(l.id, 'completed')">Mark complete</button>
          <button type="button" class="btn-outline px-4 py-2" :disabled="busyId === l.id" @click="finish(l.id, 'weather_hold')">Weather hold</button>
          <button type="button" class="btn-ghost px-4 py-2" :disabled="busyId === l.id" @click="finish(l.id, 'no_show')">No-show</button>
        </div>
      </li>
    </ul>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useInstructorStore } from '@/stores/instructor'
import AvailabilityReminder from '@/components/AvailabilityReminder.vue'

const store = useInstructorStore()
const busyId = ref<string | null>(null)
const actionError = ref('')

const TZ = 'America/New_York'
const time = (iso: string) =>
  new Date(iso).toLocaleTimeString('en-US', { timeZone: TZ, hour: 'numeric', minute: '2-digit' })
const prettyDate = computed(() =>
  new Date(`${store.selectedDate}T12:00:00`).toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' })
)

function badgeClass(status: string) {
  if (status === 'completed') return 'badge-success'
  if (status === 'confirmed') return 'badge-primary'
  if (status === 'weather_hold' || status === 'pending') return 'badge-warning'
  return 'badge-danger'
}

async function finish(id: string, status: 'completed' | 'weather_hold' | 'no_show') {
  actionError.value = ''
  busyId.value = id
  try {
    await store.markLessonComplete(id, { status, weatherFlag: status === 'weather_hold' })
  } catch (e) {
    actionError.value = e instanceof Error ? e.message : 'Could not update lesson'
  } finally {
    busyId.value = null
  }
}

onMounted(() => {
  store.fetchSchedule().catch(() => {})
})
</script>

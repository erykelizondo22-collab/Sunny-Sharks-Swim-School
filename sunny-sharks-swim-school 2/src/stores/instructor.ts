import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { getInstructorSchedule, completeLesson } from '@/utils/supabase'
import type { InstructorSchedule } from '@/types'

/** Today's date (YYYY-MM-DD) in the school's time zone, not UTC. */
function todayET(): string {
  return new Date().toLocaleDateString('en-CA', { timeZone: 'America/New_York' })
}

export const useInstructorStore = defineStore('instructor', () => {
  const schedule = ref<InstructorSchedule | null>(null)
  const selectedDate = ref(todayET())
  const loading = ref(false)
  const error = ref<string | null>(null)

  const todayLessons = computed(() => schedule.value?.schedule ?? [])
  const expiringCredentials = computed(() => schedule.value?.alerts.expiringCredentials ?? [])
  const expiredCredentials = computed(() => schedule.value?.alerts.expiredCredentials ?? [])
  const instructorInfo = computed(() => schedule.value?.instructor ?? null)

  async function fetchSchedule(date?: string) {
    const targetDate = date ?? selectedDate.value
    loading.value = true
    error.value = null
    try {
      schedule.value = await getInstructorSchedule(targetDate)
      selectedDate.value = targetDate
      return schedule.value
    } catch (err) {
      error.value = err instanceof Error ? err.message : 'Failed to load schedule'
      throw err
    } finally {
      loading.value = false
    }
  }

  async function goToDate(date: string) {
    await fetchSchedule(date)
  }

  async function goToToday() {
    await fetchSchedule(todayET())
  }

  async function goToPreviousDay() {
    const current = new Date(selectedDate.value)
    current.setDate(current.getDate() - 1)
    await fetchSchedule(current.toISOString().split('T')[0])
  }

  async function goToNextDay() {
    const current = new Date(selectedDate.value)
    current.setDate(current.getDate() + 1)
    await fetchSchedule(current.toISOString().split('T')[0])
  }

  async function markLessonComplete(bookingId: string, data: {
    status: 'completed' | 'weather_hold' | 'no_show'
    startedAt?: string
    endedAt?: string
    skillsCovered?: string[]
    progressNotes?: string
    nextFocus?: string
    mileageMiles?: number
    weatherFlag?: boolean
    safetyIncident?: boolean
    incidentNotes?: string
  }) {
    loading.value = true
    error.value = null
    try {
      await completeLesson({ bookingId, ...data })
      await fetchSchedule(selectedDate.value)
    } catch (err) {
      error.value = err instanceof Error ? err.message : 'Failed to complete lesson'
      throw err
    } finally {
      loading.value = false
    }
  }

  return {
    schedule,
    selectedDate,
    loading,
    error,
    todayLessons,
    expiringCredentials,
    expiredCredentials,
    instructorInfo,
    fetchSchedule,
    goToDate,
    goToToday,
    goToPreviousDay,
    goToNextDay,
    markLessonComplete,
  }
})
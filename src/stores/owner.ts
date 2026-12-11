import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { getOwnerPayouts } from '@/utils/supabase'
import type { PayoutSummary } from '@/types'

export const useOwnerStore = defineStore('owner', () => {
  const payouts = ref<PayoutSummary | null>(null)
  const loading = ref(false)
  const error = ref<string | null>(null)

  const totalLessons = computed(() => payouts.value?.totals.totalLessons ?? 0)
  const totalRevenue = computed(() => payouts.value?.totals.grossRevenue ?? 0)
  const totalInstructorPay = computed(() => payouts.value?.totals.totalInstructorPay ?? 0)
  const totalMileagePay = computed(() => payouts.value?.totals.totalMileagePay ?? 0)
  const totalCardFees = computed(() => payouts.value?.totals.cardFees ?? 0)
  const netMargin = computed(() => payouts.value?.totals.netMargin ?? 0)
  const instructorSummaries = computed(() => payouts.value?.instructors ?? [])

  async function fetchPayouts(start?: string, end?: string) {
    loading.value = true
    error.value = null
    try {
      payouts.value = await getOwnerPayouts(start, end)
      return payouts.value
    } catch (err) {
      error.value = err instanceof Error ? err.message : 'Failed to load payouts'
      throw err
    } finally {
      loading.value = false
    }
  }

  async function fetchPayoutsForPeriod(period: 'week' | 'month' | 'quarter' | 'year') {
    const end = new Date()
    const start = new Date()

    switch (period) {
      case 'week':
        start.setDate(start.getDate() - 7)
        break
      case 'month':
        start.setMonth(start.getMonth() - 1)
        break
      case 'quarter':
        start.setMonth(start.getMonth() - 3)
        break
      case 'year':
        start.setFullYear(start.getFullYear() - 1)
        break
    }

    return fetchPayouts(start.toISOString().split('T')[0], end.toISOString().split('T')[0])
  }

  return {
    payouts,
    loading,
    error,
    totalLessons,
    totalRevenue,
    totalInstructorPay,
    totalMileagePay,
    totalCardFees,
    netMargin,
    instructorSummaries,
    fetchPayouts,
    fetchPayoutsForPeriod,
  }
})
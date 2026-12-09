import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { getClientDashboard, createCheckout, rescheduleBooking, getPackages, getZones } from '@/utils/supabase'
import type { ClientDashboard, ClientCredit, Booking, Swimmer, ClientAddress, Package } from '@/types'

export const useClientStore = defineStore('client', () => {
  const dashboard = ref<ClientDashboard | null>(null)
  const packages = ref<Package[]>([])
  const zones = ref<any[]>([])
  const loading = ref(false)
  const error = ref<string | null>(null)

  const activeCredits = computed(() => dashboard.value?.credits.filter(c => c.remainingLessons > 0) ?? [])
  const upcomingBookings = computed(() => dashboard.value?.upcomingBookings ?? [])
  const pastBookings = computed(() => dashboard.value?.upcomingBookings.filter(b => new Date(b.scheduledStart) < new Date()) ?? [])
  const swimmers = computed(() => dashboard.value?.swimmers ?? [])
  const recentLogs = computed(() => dashboard.value?.recentLogs ?? [])

  async function fetchDashboard() {
    loading.value = true
    error.value = null
    try {
      dashboard.value = await getClientDashboard()
      return dashboard.value
    } catch (err) {
      error.value = err instanceof Error ? err.message : 'Failed to load dashboard'
      throw err
    } finally {
      loading.value = false
    }
  }

  async function fetchPackages() {
    try {
      packages.value = await getPackages()
      return packages.value
    } catch (err) {
      error.value = err instanceof Error ? err.message : 'Failed to load packages'
      throw err
    }
  }

  async function fetchZones() {
    try {
      zones.value = await getZones()
      return zones.value
    } catch (err) {
      error.value = err instanceof Error ? err.message : 'Failed to load zones'
      throw err
    }
  }

  async function purchasePackage(packageId: string, successUrl: string, cancelUrl: string) {
    loading.value = true
    error.value = null
    try {
      const result = await createCheckout({ packageId, successUrl, cancelUrl })
      return result
    } catch (err) {
      error.value = err instanceof Error ? err.message : 'Failed to create checkout'
      throw err
    } finally {
      loading.value = false
    }
  }

  async function reschedule(bookingId: string, newStartTime: string, newEndTime: string) {
    loading.value = true
    error.value = null
    try {
      await rescheduleBooking(bookingId, newStartTime, newEndTime)
      await fetchDashboard()
    } catch (err) {
      error.value = err instanceof Error ? err.message : 'Failed to reschedule'
      throw err
    } finally {
      loading.value = false
    }
  }

  async function cancelBooking(bookingId: string) {
    // Would call a cancel endpoint
    // For now, just refresh
    await fetchDashboard()
  }

  return {
    dashboard,
    packages,
    zones,
    loading,
    error,
    activeCredits,
    upcomingBookings,
    pastBookings,
    swimmers,
    recentLogs,
    fetchDashboard,
    fetchPackages,
    fetchZones,
    purchasePackage,
    reschedule,
    cancelBooking,
  }
})
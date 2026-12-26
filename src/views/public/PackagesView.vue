<template>
  <div class="min-h-screen">
    <section class="py-16 bg-gradient-to-b from-primary-50 to-surface">
      <div class="container-app text-center">
        <h1 class="font-heading text-4xl md:text-5xl font-bold text-text mb-4">{{ content.packages_page.heading }}</h1>
        <p class="text-lg text-gray-600 max-w-2xl mx-auto">{{ content.packages_page.subheading }}</p>
        <p class="mt-6 inline-block rounded-2xl bg-white border border-primary-100 px-5 py-3 text-text/80">
          Not ready to pay yet?
          <router-link to="/save-my-spot" class="text-primary font-semibold hover:underline">Save my spot</router-link>
          with no account, and we'll call or text you to pick a time.
        </p>
      </div>
    </section>

    <section class="py-16 bg-surface">
      <div class="container-app">
        <div v-if="loading" class="flex justify-center py-12">
          <div class="animate-spin rounded-full h-12 w-12 border-4 border-primary border-t-transparent"></div>
        </div>

        <div v-else-if="error" class="text-center py-12">
          <svg class="w-16 h-16 mx-auto text-gray-300 mb-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 9v2m0 4h.01m-6.938 4h13.856c1.54 0 2.502-1.667 1.732-3L13.732 4c-.77-1.333-2.694-1.333-3.464 0L3.34 16c-.77 1.333.192 3 1.732 3z"/></svg>
          <p class="text-gray-600 mb-4">Unable to load packages</p>
          <button @click="loadPackages" class="btn-primary">Try Again</button>
        </div>

        <div v-else class="grid md:grid-cols-3 gap-8">
          <PackageCard v-for="pkg in packages" :key="pkg.id" :pkg="pkg" @purchase="handlePurchase" />
        </div>

        <p v-if="checkoutError" class="text-center text-red-600 mt-6" role="alert">{{ checkoutError }}</p>

        <div class="text-center mt-12">
          <p class="text-gray-600 mb-4">Need a custom package? <router-link to="/contact" class="text-primary hover:underline font-medium">Contact us</router-link> for personalized options.</p>
        </div>
      </div>
    </section>

    <section class="py-16 bg-gray-50">
      <div class="container-app">
        <h2 class="font-heading text-3xl font-bold text-text text-center mb-12">What's Included in Every Package</h2>
        <div class="grid md:grid-cols-3 gap-8 text-center">
          <div>
            <div class="w-16 h-16 mx-auto mb-4 rounded-full bg-primary/10 flex items-center justify-center text-primary"><svg class="w-8 h-8" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 8c-1.657 0-3 .895-3 2s1.343 2 3 2 3 .895 3 2-1.343 2-3 2m0-8c1.11 0 2.08.402 2.599 1M12 8V7m0 1v8m0 0v1m0-1c-1.11 0-2.08-.402-2.599-1M21 12a9 9 0 11-18 0 9 9 0 0118 0z"/></svg></div>
            <h3 class="font-heading text-xl font-bold text-text mb-2">Flexible Scheduling</h3>
            <p class="text-gray-600">Book lessons around your schedule. Morning, afternoon, evening, or weekend availability.</p>
          </div>
          <div>
            <div class="w-16 h-16 mx-auto mb-4 rounded-full bg-primary/10 flex items-center justify-center text-primary"><svg class="w-8 h-8" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"/></svg></div>
            <h3 class="font-heading text-xl font-bold text-text mb-2">Certified Instructors</h3>
            <p class="text-gray-600">All instructors are CPR/First Aid/AED certified and background checked.</p>
          </div>
          <div>
            <div class="w-16 h-16 mx-auto mb-4 rounded-full bg-primary/10 flex items-center justify-center text-primary"><svg class="w-8 h-8" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 19v-6a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2a2 2 0 002-2zm0 0V9a2 2 0 012-2h2a2 2 0 012 2v10m-6 0a2 2 0 002 2h2a2 2 0 002-2m-4 0v-5m0 0v-5"/></svg></div>
            <h3 class="font-heading text-xl font-bold text-text mb-2">Progress Tracking</h3>
            <p class="text-gray-600">Detailed lesson logs in your parent portal. Track skills, milestones, and next steps.</p>
          </div>
        </div>
      </div>
    </section>
  </div>
</template>

<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { useRouter } from 'vue-router'
import PackageCard from '@/components/PackageCard.vue'
import { getPackages, createCheckout } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { setPageMeta } from '@/utils/pageMeta'

const packages = ref<any[]>([])
const loading = ref(true)
const error = ref<string | null>(null)
const checkoutError = ref<string | null>(null)

const authStore = useAuthStore()
const siteConfigStore = useSiteConfigStore()
const content = computed(() => siteConfigStore.content)
const router = useRouter()

async function loadPackages() {
  loading.value = true
  error.value = null
  try {
    packages.value = await getPackages()
  } catch (err) {
    error.value = err instanceof Error ? err.message : 'Failed to load packages'
  } finally {
    loading.value = false
  }
}

async function handlePurchase(pkg: { id: string }) {
  checkoutError.value = null
  if (!authStore.isAuthenticated) {
    router.push({ name: 'register', query: { redirect: '/packages' } })
    return
  }
  if (authStore.userRole !== 'client') {
    checkoutError.value = `You are signed in with ${authStore.userRole === 'owner' ? 'the owner' : 'an instructor'} account. Sign out and create or use a client account to buy lessons.`
    return
  }
  if (pkg.id === 'group_8') {
    router.push('/client/groups')
    return
  }
  try {
    const { checkoutUrl } = await createCheckout({
      packageId: pkg.id,
      successUrl: window.location.origin + '/checkout/success',
      cancelUrl: window.location.origin + '/checkout/cancel',
    })
    window.location.href = checkoutUrl
  } catch (err) {
    checkoutError.value = err instanceof Error ? err.message : 'Failed to start checkout. Please try again.'
  }
}

onMounted(() => {
  setPageMeta({ title: 'Swim Lesson Packages and Prices | Sunny Sharks Swim School', description: 'Simple swim lesson prices: single lessons and bundles of private, one-on-one lessons at your own pool in Central and South Florida. No contracts.' })
  loadPackages()
})
</script>

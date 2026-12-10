<template>
  <SiteBanner class="fixed top-0 inset-x-0 z-50" />
  <div class="min-h-screen bg-gray-50 flex items-center justify-center py-12 px-4 sm:px-6 lg:px-8">
    <div class="max-w-md w-full space-y-8">
      <div class="text-center">
        <router-link to="/" class="flex items-center justify-center gap-2">
          <svg class="w-12 h-12 text-primary" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
            <path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm0 18c-4.41 0-8-3.59-8-8s3.59-8 8-8 8 3.59 8 8-3.59 8-8 8zm-1-13h2v6h-2zm0 8h2v2h-2z"/>
          </svg>
          <span class="font-heading font-bold text-2xl text-text">{{ siteConfigStore.branding?.brand_name || 'Sunny Sharks' }}</span>
        </router-link>
        <p class="mt-4 text-gray-600">{{ siteConfigStore.branding?.tagline }}</p>
      </div>
      <div class="bg-white rounded-xl shadow-sm border border-gray-100 p-8">
        <router-view />
      </div>
      <p class="text-center text-sm text-gray-500">
        &copy; {{ new Date().getFullYear() }} {{ siteConfigStore.branding?.brand_name || 'Sunny Sharks Swim School' }}
      </p>
    </div>
  </div>
</template>

<script setup lang="ts">
import SiteBanner from '@/components/SiteBanner.vue'
import { onMounted } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'

const siteConfigStore = useSiteConfigStore()

onMounted(async () => {
  await siteConfigStore.fetchConfig()
})
</script>
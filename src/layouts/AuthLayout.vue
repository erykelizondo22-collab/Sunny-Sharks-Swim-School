<template>
  <SiteBanner class="fixed top-0 inset-x-0 z-50" />
  <div class="min-h-screen bg-gray-50 flex items-center justify-center py-12 px-4 sm:px-6 lg:px-8">
    <div class="max-w-md w-full space-y-8">
      <div class="text-center">
        <router-link to="/" class="flex items-center justify-center gap-2">
              <BrandMark large />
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
import BrandMark from '@/components/BrandMark.vue'
import { onMounted } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'

const siteConfigStore = useSiteConfigStore()

onMounted(async () => {
  await siteConfigStore.fetchConfig()
})
</script>
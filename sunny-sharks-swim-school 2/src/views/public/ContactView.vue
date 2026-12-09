<template>
  <div class="container-app py-16 max-w-2xl text-center">
    <h1 class="text-4xl font-bold mb-4">Contact us</h1>
    <p class="text-gray-600 mb-10">Questions, custom packages, or want to check that we serve your neighborhood? Reach out.</p>
    <div class="card p-8 space-y-4 text-left">
      <p v-if="branding?.contact_email">
        <span class="font-medium">Email:</span>
        <a :href="`mailto:${branding.contact_email}`" class="text-primary hover:underline ml-2">{{ branding.contact_email }}</a>
      </p>
      <p v-if="branding?.contact_phone">
        <span class="font-medium">Phone:</span>
        <a :href="`tel:${branding.contact_phone}`" class="text-primary hover:underline ml-2">{{ branding.contact_phone }}</a>
      </p>
      <p v-if="branding?.service_area"><span class="font-medium">Service area:</span> {{ branding.service_area }}</p>
      <p v-if="!branding" class="text-gray-500">Loading contact details…</p>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'

const siteConfigStore = useSiteConfigStore()
const branding = computed(() => siteConfigStore.branding)

onMounted(() => {
  siteConfigStore.fetchConfig().catch(() => {})
})
</script>

<template>
  <div class="container-app py-16 max-w-2xl text-center">
    <h1 class="text-4xl font-bold mb-4">{{ c.contact.heading }}</h1>
    <p class="text-gray-600 mb-10">{{ c.contact.intro }}</p>
    <div class="card p-8 space-y-4 text-left">
      <p v-if="branding?.contact_email">
        <span class="font-medium">{{ c.contact.email_label }}:</span>
        <a :href="`mailto:${branding.contact_email}`" class="text-primary hover:underline ml-2">{{ branding.contact_email }}</a>
      </p>
      <p v-if="branding?.contact_phone">
        <span class="font-medium">{{ c.contact.phone_label }}:</span>
        <a :href="`tel:${branding.contact_phone}`" class="text-primary hover:underline ml-2">{{ branding.contact_phone }}</a>
      </p>
      <p v-if="branding?.service_area"><span class="font-medium">{{ c.contact.area_label }}:</span> {{ branding.service_area }}</p>
      <p v-for="(para, n) in paragraphs(c.contact.extra_body)" :key="n" class="text-gray-700">{{ para }}</p>
      <p v-if="!branding" class="text-gray-500">Loading contact details…</p>
    </div>
    <div class="mt-10">
      <h2 class="font-heading text-xl font-semibold mb-4">{{ c.home.zip_heading }}</h2>
      <ZipLookup />
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { paragraphs } from '@/utils/content'
import ZipLookup from '@/components/ZipLookup.vue'

const siteConfigStore = useSiteConfigStore()
const branding = computed(() => siteConfigStore.branding)
const c = computed(() => siteConfigStore.content)

onMounted(() => { siteConfigStore.fetchConfig().catch(() => {}) })
</script>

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
      <p v-if="branding?.contact_address" class="whitespace-pre-line"><span class="font-medium">Address:</span> {{ branding.contact_address }}</p>
      <p v-if="branding?.contact_hours" class="whitespace-pre-line"><span class="font-medium">Hours:</span> {{ branding.contact_hours }}</p>
      <p v-if="branding?.instagram_url || branding?.facebook_url" class="flex gap-4">
        <SmartLink v-if="branding?.instagram_url" :to="branding.instagram_url" class="text-primary hover:underline">Instagram</SmartLink>
        <SmartLink v-if="branding?.facebook_url" :to="branding.facebook_url" class="text-primary hover:underline">Facebook</SmartLink>
      </p>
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
import SmartLink from '@/components/SmartLink.vue'
import { setPageMeta } from '@/utils/pageMeta'

const siteConfigStore = useSiteConfigStore()
const branding = computed(() => siteConfigStore.branding)
const c = computed(() => siteConfigStore.content)

onMounted(() => {
  siteConfigStore.fetchConfig().catch(() => {})
  setPageMeta({ title: `Contact | ${branding.value?.brand_name || 'Sunny Sharks Swim School'}`, description: 'Questions about private swim lessons, custom packages or whether we serve your neighborhood? Get in touch with Sunny Sharks Swim School.' })
})
</script>

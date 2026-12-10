<template>
  <div class="min-h-[60vh]">
    <template v-if="page">
      <section class="py-14 bg-gradient-to-b from-primary-50 to-surface">
        <div class="container-app text-center max-w-3xl">
          <h1 class="font-heading text-4xl md:text-5xl font-bold">{{ page.title }}</h1>
          <p v-if="page.description" class="text-lg text-gray-600 mt-3">{{ page.description }}</p>
        </div>
      </section>
      <BlockRenderer :blocks="page.blocks" />
    </template>
    <div v-else-if="ready" class="container-app py-24 text-center">
      <h1 class="text-3xl font-bold mb-3">Page not found</h1>
      <p class="text-gray-600 mb-6">That page doesn’t exist or isn’t published.</p>
      <router-link to="/" class="btn-primary">Back to home</router-link>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watchEffect } from 'vue'
import { useRoute } from 'vue-router'
import { useSiteConfigStore } from '@/stores/siteConfig'
import BlockRenderer from '@/components/BlockRenderer.vue'

const route = useRoute()
const store = useSiteConfigStore()
const ready = ref(false)
const page = computed(() => store.content.pages.find((p) => p.published && p.slug === route.params.slug) ?? null)

watchEffect(() => {
  if (page.value) document.title = `${page.value.title} — ${store.branding?.brand_name ?? ''}`.replace(/ — $/, '')
})

onMounted(async () => {
  await store.fetchConfig().catch(() => {})
  ready.value = true
})
</script>

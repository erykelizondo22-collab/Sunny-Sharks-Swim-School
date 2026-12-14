<template>
  <div>
    <section class="py-16 bg-primary-50/60">
      <div class="container-app max-w-3xl text-center">
        <h1 class="font-heading text-4xl md:text-5xl font-bold tracking-tight text-text text-balance">Our instructors</h1>
        <p class="text-lg text-text/70 mt-4">The people who come to your pool. Every lesson is one-on-one, patient and built around your swimmer.</p>
      </div>
    </section>

    <section class="py-16 bg-surface">
      <div class="container-app">
        <p v-if="loading" class="text-center text-gray-500">Loading…</p>
        <InstructorGrid v-else-if="store.instructors.length" :instructors="store.instructors" />
        <div v-else class="text-center max-w-xl mx-auto">
          <p class="text-text/70">We’re introducing our instructors here soon. In the meantime, you can see how lessons work or reach us any time.</p>
          <div class="flex flex-wrap justify-center gap-3 mt-6">
            <router-link to="/about" class="btn-outline px-5 py-2.5">How lessons work</router-link>
            <router-link to="/contact" class="btn-primary px-5 py-2.5">Contact us</router-link>
          </div>
        </div>
      </div>
    </section>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import InstructorGrid from '@/components/InstructorGrid.vue'
import { setPageMeta } from '@/utils/pageMeta'

const store = useSiteConfigStore()
const loading = ref(true)
const brand = computed(() => store.branding?.brand_name || 'Sunny Sharks Swim School')

onMounted(async () => {
  setPageMeta({ title: `Our Instructors | ${brand.value}`, description: 'Meet the instructors who teach private swim lessons at your pool across Central and South Florida.' })
  store.fetchConfig().catch(() => {})
  await store.fetchInstructors().catch(() => {})
  loading.value = false
})
</script>

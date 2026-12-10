<template>
  <div class="min-h-screen">
    <section class="py-16 bg-gradient-to-b from-primary-50 to-surface">
      <div class="container-app text-center max-w-3xl">
        <h1 class="font-heading text-4xl md:text-5xl font-bold mb-4">{{ c.about.heading }}</h1>
        <p class="text-lg text-gray-600">{{ branding?.tagline }}</p>
      </div>
    </section>

    <section class="py-16 bg-surface">
      <div class="container-app grid md:grid-cols-2 gap-12 items-center">
        <div>
          <h2 class="font-heading text-3xl font-bold mb-4">{{ c.about.story_heading }}</h2>
          <p v-for="(para, n) in paragraphs(c.about.story_body)" :key="n" class="text-gray-700 mb-4">{{ para }}</p>
        </div>
        <div class="rounded-2xl overflow-hidden bg-primary-50 aspect-[4/3] flex items-center justify-center">
          <img v-if="photoUrl" :src="photoUrl" :alt="photoAlt" class="w-full h-full object-cover" />
          <svg v-else class="w-24 h-24 text-primary-300" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
            <path stroke-linecap="round" stroke-linejoin="round" stroke-width="1.5" d="M3 15c2 0 2-1.5 4.5-1.5S10 15 12 15s2.5-1.5 4.5-1.5S19 15 21 15M3 19c2 0 2-1.5 4.5-1.5S10 19 12 19s2.5-1.5 4.5-1.5S19 19 21 19M8 11l3-5 2 3 3-2" />
          </svg>
        </div>
      </div>
    </section>

    <section v-if="c.about.values.length" class="py-16 bg-gray-50">
      <div class="container-app">
        <h2 class="font-heading text-3xl font-bold text-center mb-12">{{ c.about.values_heading }}</h2>
        <div class="grid md:grid-cols-3 gap-8">
          <div v-for="(v, n) in c.about.values" :key="n" class="card p-6">
            <h3 class="font-heading text-xl font-bold mb-2">{{ v.title }}</h3>
            <p class="text-gray-600">{{ v.body }}</p>
          </div>
        </div>
      </div>
    </section>

    <section v-if="siteConfigStore.instructors.length" class="py-16 bg-surface">
      <div class="container-app">
        <h2 class="font-heading text-3xl font-bold text-center mb-12">{{ c.home.instructors_heading }}</h2>
        <InstructorGrid :instructors="siteConfigStore.instructors" />
      </div>
    </section>

    <section class="py-16 bg-gray-50">
      <div class="container-app max-w-3xl">
        <h2 class="font-heading text-3xl font-bold mb-4">Our weather policy</h2>
        <p class="text-gray-700">{{ policies?.weather_policy }}</p>
        <p v-if="policies?.reschedule_cutoff_hours" class="text-gray-700 mt-4">
          You can reschedule a lesson from your portal up to {{ policies.reschedule_cutoff_hours }} hours before it starts.
        </p>
      </div>
    </section>

    <section class="py-16 bg-gradient-to-br from-primary-50 to-accent-50">
      <div class="container-app text-center">
        <h2 class="font-heading text-3xl font-bold mb-4">{{ c.about.cta_heading }}</h2>
        <p v-if="branding?.service_area" class="text-gray-600 mb-8 max-w-2xl mx-auto">Serving {{ branding.service_area }}</p>
        <div class="flex flex-col sm:flex-row gap-4 justify-center">
          <router-link to="/packages" class="btn-primary px-8 py-4">View packages</router-link>
          <router-link to="/contact" class="btn-outline px-8 py-4">Contact us</router-link>
        </div>
      </div>
    </section>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { supabase } from '@/utils/supabase'
import { paragraphs } from '@/utils/content'
import InstructorGrid from '@/components/InstructorGrid.vue'

const siteConfigStore = useSiteConfigStore()
const c = computed(() => siteConfigStore.content)
const branding = computed(() => siteConfigStore.branding)
const policies = computed<any>(() => siteConfigStore.config?.policies)

const photoUrl = ref('')
const photoAlt = ref('Instructor teaching a swim lesson')

onMounted(async () => {
  siteConfigStore.fetchConfig().catch(() => {})
  siteConfigStore.fetchInstructors().catch(() => {})
  const { data } = await supabase
    .from('site_media').select('storage_path, alt_text').eq('slot', 'about_photo').eq('is_active', true).maybeSingle()
  if (data?.storage_path) {
    photoUrl.value = siteConfigStore.publicMediaUrl(data.storage_path)
    if (data.alt_text) photoAlt.value = data.alt_text
  }
})
</script>

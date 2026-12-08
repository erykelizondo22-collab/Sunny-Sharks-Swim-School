<template>
  <div class="min-h-screen">
    <section class="relative min-h-[90vh] flex items-center justify-center overflow-hidden bg-gradient-to-br from-primary-50 via-surface to-accent-50">
      <div class="container-app relative z-10 py-20">
        <div class="max-w-4xl mx-auto text-center">
          <h1 class="font-heading text-5xl md:text-7xl font-bold text-text leading-tight mb-6">
            <span class="block">Private Swim Lessons</span>
            <span class="block text-primary">In Your Own Pool</span>
          </h1>
          <p class="text-lg md:text-xl text-gray-600 mb-10 max-w-2xl mx-auto">Certified instructors come to you. Flexible scheduling. Proven curriculum.</p>
          <div class="flex flex-col sm:flex-row items-center justify-center gap-4">
            <router-link to="/packages" class="btn-primary text-lg px-8 py-4 w-full sm:w-auto">View Packages</router-link>
            <router-link to="/contact" class="btn-secondary text-lg px-8 py-4 w-full sm:w-auto">Contact Us</router-link>
          </div>
        </div>
      </div>
    </section>

    <!-- Service Areas -->
    <section class="py-20 bg-surface">
      <div class="container-app">
        <div class="text-center mb-16">
          <h2 class="font-heading text-3xl md:text-4xl font-bold text-text mb-4">We Service Your Area</h2>
          <p class="text-lg text-gray-600 max-w-2xl mx-auto">Currently serving South Florida with more zones coming soon.</p>
        </div>
        <div class="grid grid-cols-2 md:grid-cols-4 gap-4">
          <span v-for="zone in zones" :key="zone.id" class="bg-white px-4 py-3 rounded-lg shadow-sm border border-gray-100 text-center hover:border-primary hover:shadow-md transition-all font-medium text-text">{{ zone.name }}</span>
        </div>
        <div class="text-center mt-10">
          <router-link to="/contact" class="btn-outline inline-flex items-center gap-2">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M17.657 16.657L13.414 20.9a1.998 1.998 0 01-2.827 0l-4.244-4.243a8 8 0 1111.314 0z"/><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 11a3 3 0 11-6 0 3 3 0 016 0z"/></svg>
            Check if we service your zip code
          </router-link>
        </div>
      </div>
    </section>

    <!-- Testimonials -->
    <section class="py-20 bg-gray-50">
      <div class="container-app">
        <div class="text-center mb-16">
          <h2 class="font-heading text-3xl md:text-4xl font-bold text-text mb-4">What Parents Say</h2>
        </div>
        <div class="grid md:grid-cols-3 gap-8">
          <div class="bg-white rounded-xl p-8 shadow-sm border border-gray-100">
            <div class="flex items-center gap-1 mb-4 text-accent"><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg></div>
            <p class="text-gray-600 mb-6">"Having lessons in our own pool was a game-changer. No more chaotic public pool sessions. Our instructor was professional, punctual, and amazing with both my kids."</p>
            <div><p class="font-semibold text-text">David R.</p><p class="text-sm text-gray-500">Miramar • James (6) & Lily (8)</p></div>
          </div>
          <div class="bg-white rounded-xl p-8 shadow-sm border border-gray-100">
            <div class="flex items-center gap-1 mb-4 text-accent"><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg><svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg></div>
            <p class="text-gray-600 mb-6">"The progress tracking in the parent portal is fantastic. I love seeing exactly what skills were covered and what's next. Worth every penny."</p>
            <div><p class="font-semibold text-text">Maria L.</p><p class="text-sm text-gray-500">Pompano Beach • Carlos, age 10</p></div>
          </div>
        </div>
      </div>
    </section>

    <!-- CTA Section -->
    <section class="py-20 bg-primary text-white">
      <div class="container-app text-center">
        <h2 class="font-heading text-3xl md:text-4xl font-bold mb-4">Ready to Make a Splash?</h2>
        <p class="text-primary-100 mb-8 max-w-2xl mx-auto">Join hundreds of families who trust Sunny Sharks for safe, convenient, and effective swim instruction.</p>
        <router-link to="/packages" class="bg-white text-primary px-8 py-4 rounded-lg font-semibold text-lg hover:bg-primary-50 transition-colors inline-block">Get Started Today</router-link>
      </div>
    </section>
  </div>
</template><script setup lang="ts">
import { onMounted } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { getSiteConfig } from '@/utils/supabase'
import { applyThemeToDOM } from '@/types'

const siteConfigStore = useSiteConfigStore()

const zones = [
  { id: 'pembroke_pines', name: 'Pembroke Pines' },
  { id: 'miramar', name: 'Miramar' },
  { id: 'pompano_beach', name: 'Pompano Beach' },
  { id: 'boca_raton', name: 'Boca Raton' },
  { id: 'fort_lauderdale', name: 'Fort Lauderdale' },
  { id: 'hollywood', name: 'Hollywood' },
  { id: 'davie', name: 'Davie' },
  { id: 'weston', name: 'Weston' }
]

onMounted(async () => {
  try {
    const config = await getSiteConfig()
    if (config.theme) applyThemeToDOM(config.theme)
    siteConfigStore.config = config
  } catch (error) {
    console.warn('Could not load site config:', error)
  }
})
</script>

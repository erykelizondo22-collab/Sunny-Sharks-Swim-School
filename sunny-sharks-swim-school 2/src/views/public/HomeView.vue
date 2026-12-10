<template>
  <div class="min-h-screen">
    <!-- Live promos (owner switches them on/off and can set start/end dates) -->
    <section v-if="promos.length" class="bg-accent-50 border-b border-accent-100">
      <div class="container-app py-4 grid gap-3 md:grid-cols-2 lg:grid-cols-3">
        <div v-for="p in promos" :key="p.id" class="bg-white rounded-xl border border-accent-200 p-4 flex flex-col">
          <div class="flex items-center gap-2 mb-1">
            <span v-if="p.badge" class="badge-accent">{{ p.badge }}</span>
            <h3 class="font-heading font-semibold">{{ p.title }}</h3>
          </div>
          <p v-if="p.body" class="text-sm text-gray-600 flex-1">{{ p.body }}</p>
          <SmartLink v-if="p.cta_text && p.cta_url" :to="p.cta_url" class="text-sm font-semibold text-accent-700 hover:underline mt-2">{{ p.cta_text }} →</SmartLink>
        </div>
      </div>
    </section>

    <template v-for="key in sections" :key="key">
      <!-- Hero + service areas -->
      <template v-if="key === 'hero'">
        <section class="relative min-h-[80vh] flex items-center justify-center overflow-hidden bg-gradient-to-br from-primary-50 via-surface to-accent-50">
          <img v-if="hero" :src="hero.url" :alt="hero.alt" class="absolute inset-0 w-full h-full object-cover opacity-25" />
          <div class="container-app relative z-10 py-20">
            <div class="max-w-4xl mx-auto text-center">
              <h1 class="font-heading text-5xl md:text-7xl font-bold text-text leading-tight mb-6">
                <span class="block">{{ c.home.hero_title }}</span>
                <span class="block text-primary">{{ c.home.hero_highlight }}</span>
              </h1>
              <p class="text-lg md:text-xl text-gray-600 mb-10 max-w-2xl mx-auto">{{ c.home.hero_subtitle || branding?.hero_copy }}</p>
              <div class="flex flex-col sm:flex-row items-center justify-center gap-4">
                <router-link to="/packages" class="btn-primary text-lg px-8 py-4 w-full sm:w-auto">{{ c.home.cta_primary_text }}</router-link>
                <router-link to="/contact" class="btn-outline text-lg px-8 py-4 w-full sm:w-auto">{{ c.home.cta_secondary_text }}</router-link>
              </div>
            </div>
          </div>
        </section>

        <section class="py-20 bg-surface">
          <div class="container-app">
            <div class="text-center mb-12">
              <h2 class="font-heading text-3xl md:text-4xl font-bold text-text mb-4">{{ c.home.zones_heading }}</h2>
              <p class="text-lg text-gray-600 max-w-2xl mx-auto">{{ c.home.zones_subtext }}</p>
            </div>
            <div class="grid grid-cols-2 md:grid-cols-4 gap-4">
              <span v-for="zone in zoneList" :key="zone.id" class="bg-white px-4 py-3 rounded-lg shadow-sm border border-gray-100 text-center font-medium text-text">{{ zone.name }}</span>
            </div>
            <div class="mt-12 text-center">
              <h3 class="font-heading text-xl font-semibold mb-4">{{ c.home.zip_heading }}</h3>
              <ZipLookup />
            </div>
          </div>
        </section>
      </template>

      <!-- Packages teaser (from the packages config the owner edits) -->
      <section v-else-if="key === 'packages' && teaserPackages.length" class="py-20 bg-gray-50">
        <div class="container-app">
          <div class="text-center mb-12">
            <h2 class="font-heading text-3xl md:text-4xl font-bold text-text mb-4">{{ c.home.packages_heading }}</h2>
            <p class="text-lg text-gray-600 max-w-2xl mx-auto">{{ c.home.packages_subtext }}</p>
          </div>
          <div class="grid md:grid-cols-3 gap-6">
            <div v-for="p in teaserPackages" :key="p.id" class="card p-6 text-center">
              <h3 class="font-heading text-xl font-bold">{{ p.name }}</h3>
              <p class="text-3xl font-bold text-primary mt-3">{{ money(p.price_cents) }}</p>
              <p class="text-sm text-gray-500">{{ p.lessons }} lessons · {{ money(Math.round(p.price_cents / p.lessons)) }} each</p>
              <p class="text-gray-600 mt-3">{{ p.description }}</p>
            </div>
          </div>
          <div class="text-center mt-8"><router-link to="/packages" class="btn-primary">See all packages</router-link></div>
        </div>
      </section>

      <!-- About teaser -->
      <section v-else-if="key === 'about'" class="py-20 bg-surface">
        <div class="container-app text-center max-w-3xl">
          <h2 class="font-heading text-3xl md:text-4xl font-bold text-text mb-4">{{ c.home.about_heading }}</h2>
          <p class="text-lg text-gray-600 mb-6">{{ c.home.about_teaser }}</p>
          <router-link to="/about" class="btn-outline">Learn more about us</router-link>
        </div>
      </section>

      <!-- Instructors (opt-in per instructor from the owner portal) -->
      <section v-else-if="key === 'instructors' && instructors.length" class="py-20 bg-gray-50">
        <div class="container-app">
          <div class="text-center mb-12">
            <h2 class="font-heading text-3xl md:text-4xl font-bold text-text mb-4">{{ c.home.instructors_heading }}</h2>
            <p class="text-lg text-gray-600 max-w-2xl mx-auto">{{ c.home.instructors_subtext }}</p>
          </div>
          <InstructorGrid :instructors="instructors" />
        </div>
      </section>

      <!-- Testimonials -->
      <section v-else-if="key === 'testimonials' && c.testimonials.length" class="py-20 bg-surface">
        <div class="container-app">
          <h2 class="font-heading text-3xl md:text-4xl font-bold text-text text-center mb-12">{{ c.home.testimonials_heading }}</h2>
          <div class="grid md:grid-cols-3 gap-8">
            <figure v-for="t in c.testimonials" :key="t.id" class="bg-white rounded-xl p-8 shadow-sm border border-gray-100">
              <div class="flex gap-1 mb-4 text-accent" aria-label="5 out of 5 stars">
                <svg v-for="n in 5" :key="n" class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg>
              </div>
              <blockquote class="text-gray-600 mb-6">“{{ t.quote }}”</blockquote>
              <figcaption><p class="font-semibold text-text">{{ t.name }}</p><p class="text-sm text-gray-500">{{ t.detail }}</p></figcaption>
            </figure>
          </div>
        </div>
      </section>

      <!-- FAQ -->
      <section v-else-if="key === 'faq' && c.faq.length" class="py-20 bg-gray-50">
        <div class="container-app max-w-3xl">
          <h2 class="font-heading text-3xl md:text-4xl font-bold text-text text-center mb-10">{{ c.home.faq_heading }}</h2>
          <div class="space-y-3">
            <details v-for="f in c.faq" :key="f.id" class="card p-5 group">
              <summary class="font-semibold cursor-pointer list-none flex justify-between items-center">{{ f.question }}<span class="text-primary group-open:rotate-45 transition-transform text-xl" aria-hidden="true">+</span></summary>
              <p class="text-gray-600 mt-3 whitespace-pre-line">{{ f.answer }}</p>
            </details>
          </div>
        </div>
      </section>

      <!-- Owner-built extra sections -->
      <BlockRenderer v-else-if="key === 'custom'" :blocks="c.home_blocks" />

      <!-- Call to action -->
      <section v-else-if="key === 'cta'" class="py-20 bg-primary text-white">
        <div class="container-app text-center">
          <h2 class="font-heading text-3xl md:text-4xl font-bold mb-4 !text-white">{{ c.home.cta_heading }}</h2>
          <p class="text-primary-100 mb-8 max-w-2xl mx-auto">{{ c.home.cta_body }}</p>
          <router-link to="/packages" class="bg-white text-primary px-8 py-4 rounded-lg font-semibold text-lg hover:bg-primary-50 transition-colors inline-block">{{ c.home.cta_button_text }}</router-link>
        </div>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { money } from '@/utils/format'
import SmartLink from '@/components/SmartLink.vue'
import InstructorGrid from '@/components/InstructorGrid.vue'
import BlockRenderer from '@/components/BlockRenderer.vue'
import ZipLookup from '@/components/ZipLookup.vue'

const siteConfigStore = useSiteConfigStore()
const c = computed(() => siteConfigStore.content)
const branding = computed(() => siteConfigStore.branding)
const promos = computed(() => siteConfigStore.livePromos)
const instructors = computed(() => siteConfigStore.instructors)
const teaserPackages = computed(() => siteConfigStore.packages.filter((p) => p.id !== 'custom' && p.lessons > 0).slice(0, 3))

const DEFAULT_SECTIONS = ['hero', 'packages', 'about', 'instructors', 'testimonials', 'faq', 'custom', 'cta']
// Section order and visibility come from the owner's layout settings.
const sections = computed(() => {
  const l = siteConfigStore.layout
  const order = [...(l.sections?.length ? l.sections : DEFAULT_SECTIONS)]
  // Extra sections the owner built show up even if the saved layout predates them
  if (!order.includes('custom')) order.splice(Math.max(0, order.indexOf('cta')) || order.length, 0, 'custom')
  return order.filter((k) => l.visibility?.[k] !== false)
})
const hero = computed(() => siteConfigStore.media.hero_banner ?? null)

// Show the zones the owner has switched on; fall back to the defaults until they load
const zoneList = computed(() => (siteConfigStore.zones.length
  ? siteConfigStore.zones.map((z) => ({ id: z.id, name: z.display_name }))
  : zones))
const zones = [
  { id: 'pembroke_pines', name: 'Pembroke Pines' },
  { id: 'miramar', name: 'Miramar' },
  { id: 'pompano_beach', name: 'Pompano Beach' },
  { id: 'boca_raton', name: 'Boca Raton' },
  { id: 'fort_lauderdale', name: 'Fort Lauderdale' },
  { id: 'hollywood', name: 'Hollywood' },
  { id: 'davie', name: 'Davie' },
  { id: 'weston', name: 'Weston' },
]

onMounted(() => {
  siteConfigStore.fetchConfig().catch(() => {})
  siteConfigStore.fetchInstructors().catch(() => {})
  siteConfigStore.fetchZones().catch(() => {})
})
</script>

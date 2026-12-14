<template>
  <div>
    <!-- Live promos (owner switches them on/off and can set start/end dates) -->
    <section v-if="promos.length" class="bg-accent-50 border-b border-accent-100">
      <div class="container-app py-4 grid gap-3 md:grid-cols-2 lg:grid-cols-3">
        <div v-for="p in promos" :key="p.id" class="bg-white rounded-2xl border border-accent-200 p-4 flex flex-col">
          <div class="flex items-center gap-2 mb-1">
            <span v-if="p.badge" class="badge-accent">{{ p.badge }}</span>
            <h3 class="font-heading font-semibold">{{ p.title }}</h3>
          </div>
          <p v-if="p.body" class="text-sm text-text/70 flex-1">{{ p.body }}</p>
          <SmartLink v-if="p.cta_text && p.cta_url" :to="p.cta_url" class="text-sm font-semibold text-accent-700 hover:underline mt-2">{{ p.cta_text }}</SmartLink>
        </div>
      </div>
    </section>

    <template v-for="key in sections" :key="key">
      <!-- Hero, service areas and how it works -->
      <template v-if="key === 'hero'">
        <section class="relative overflow-hidden bg-gradient-to-b from-primary-50 via-primary-50/60 to-white">
          <div class="container-app grid lg:grid-cols-[1.08fr_0.92fr] gap-12 lg:gap-16 items-center pt-12 pb-20 lg:pt-20 lg:pb-28">
            <div>
              <h1 class="font-heading text-[2.6rem] sm:text-6xl lg:text-[4.4rem] font-bold leading-[1.03] tracking-tight text-text text-balance">
                {{ c.home.hero_title }}<span class="block">{{ c.home.hero_highlight }}</span>
              </h1>
              <p class="mt-6 text-lg sm:text-xl text-text/70 max-w-xl leading-relaxed">{{ c.home.hero_subtitle || branding?.hero_copy }}</p>

              <div class="mt-9 max-w-xl">
                <p class="font-heading font-semibold text-text mb-3">{{ c.home.zip_heading }}</p>
                <ZipLookup />
              </div>

              <div class="mt-8 flex flex-wrap items-center gap-x-6 gap-y-3">
                <router-link to="/packages" class="btn-accent btn-pill px-7 py-3.5 text-base">{{ c.home.cta_primary_text }}</router-link>
                <router-link to="/contact" class="font-medium text-text underline decoration-primary-300 decoration-2 underline-offset-4 hover:decoration-primary-600">{{ c.home.cta_secondary_text }}</router-link>
              </div>

              <ul class="mt-9 grid sm:grid-cols-3 gap-x-6 gap-y-3 max-w-xl text-sm text-text/80">
                <li v-for="t in trust" :key="t" class="flex items-start gap-2">
                  <svg class="w-5 h-5 mt-px text-primary-600 shrink-0" fill="none" stroke="currentColor" stroke-width="2.2" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" d="M5 13l4 4L19 7"/></svg>
                  <span>{{ t }}</span>
                </li>
              </ul>
            </div>

            <div class="relative mx-auto w-full max-w-md lg:max-w-none">
              <span class="absolute -top-5 -right-3 sm:-right-6 w-24 h-24 sm:w-32 sm:h-32 rounded-full bg-accent-400" aria-hidden="true"></span>
              <span class="absolute -bottom-4 -left-4 w-full h-full rounded-[2.5rem] bg-primary-200/70" aria-hidden="true"></span>
              <div class="relative aspect-[4/5] sm:aspect-[5/6] rounded-[2.5rem] overflow-hidden bg-primary-100 shadow-xl shadow-primary-900/10">
                <img v-if="hero" :src="hero.url" :alt="hero.alt || 'A swim lesson in a backyard pool'" class="absolute inset-0 w-full h-full object-cover" />
                <svg v-else class="absolute inset-0 w-full h-full" viewBox="0 0 480 576" preserveAspectRatio="xMidYMid slice" role="img" aria-label="Pool water with a shark fin">
                  <rect width="480" height="576" style="fill: rgb(var(--color-primary-400))" />
                  <path d="M0 300 C80 270 160 330 240 300 S400 270 480 300 V576 H0Z" style="fill: rgb(var(--color-primary-500))" />
                  <path d="M0 380 C80 350 160 410 240 380 S400 350 480 380 V576 H0Z" style="fill: rgb(var(--color-primary-600))" />
                  <path d="M0 460 C80 430 160 490 240 460 S400 430 480 460 V576 H0Z" style="fill: rgb(var(--color-primary-700))" />
                  <path d="M170 300 C200 230 240 190 268 160 C272 220 292 262 330 300 Z" style="fill: rgb(var(--color-primary-900))" />
                </svg>
              </div>
            </div>
          </div>

          <svg class="absolute bottom-0 inset-x-0 w-full h-8 sm:h-12 text-white" viewBox="0 0 1440 48" preserveAspectRatio="none" aria-hidden="true">
            <path d="M0 48V22C160 4 320 4 480 22s320 22 480 4 320-18 480-4v26Z" fill="currentColor" />
          </svg>
        </section>

        <section class="bg-white pt-6 pb-4">
          <div class="container-app flex flex-wrap items-center justify-center gap-x-2 gap-y-2">
            <span class="text-sm text-text/60 mr-2">{{ c.home.zones_heading }}</span>
            <router-link v-for="zone in zoneList" :key="zone.id" :to="`/swim-lessons/${zone.id.replace(/_/g, '-')}`" class="rounded-full bg-primary-50 text-primary-800 text-sm font-medium px-3.5 py-1.5 hover:bg-primary-100 transition-colors">{{ zone.name }}</router-link>
          </div>
        </section>

        <section class="py-20 lg:py-28 bg-white">
          <div class="container-app">
            <h2 class="font-heading text-3xl md:text-5xl font-bold tracking-tight text-text max-w-2xl text-balance">How lessons work</h2>
            <ol class="mt-12 grid md:grid-cols-3 gap-10 md:gap-8">
              <li v-for="(s, i) in steps" :key="s.title" class="relative">
                <span class="flex items-center justify-center w-12 h-12 rounded-full bg-primary-600 text-white font-heading font-bold text-lg">{{ i + 1 }}</span>
                <span v-if="i < steps.length - 1" class="hidden md:block absolute top-6 left-16 right-0 border-t-2 border-dashed border-primary-200" aria-hidden="true"></span>
                <h3 class="font-heading text-xl font-semibold mt-5">{{ s.title }}</h3>
                <p class="text-text/70 mt-2 leading-relaxed max-w-xs">{{ s.body }}</p>
              </li>
            </ol>
          </div>
        </section>
      </template>

      <!-- Packages teaser (from the packages config the owner edits) -->
      <section v-else-if="key === 'packages' && teaserPackages.length" class="py-20 lg:py-28 bg-primary-50/60">
        <div class="container-app">
          <div class="flex flex-col md:flex-row md:items-end md:justify-between gap-4 mb-12">
            <div>
              <h2 class="font-heading text-3xl md:text-5xl font-bold tracking-tight text-text text-balance">{{ c.home.packages_heading }}</h2>
              <p class="text-lg text-text/70 mt-3 max-w-xl">{{ c.home.packages_subtext }}</p>
            </div>
            <router-link to="/packages" class="font-medium text-text underline decoration-primary-300 decoration-2 underline-offset-4 hover:decoration-primary-600 shrink-0">See every package</router-link>
          </div>
          <div class="grid md:grid-cols-3 gap-6">
            <article v-for="p in teaserPackages" :key="p.id" class="bg-white rounded-[1.75rem] p-8 flex flex-col border border-primary-100">
              <h3 class="font-heading text-lg font-semibold text-text/80">{{ p.name }}</h3>
              <p class="font-heading text-5xl font-bold tracking-tight text-text mt-4">{{ dollars(p.price_cents) }}</p>
              <p class="text-sm text-text/60 mt-2">
                {{ p.lessons }} {{ p.lessons === 1 ? 'lesson' : 'lessons' }}<template v-if="p.lessons > 1"> · {{ dollars(Math.round(p.price_cents / p.lessons)) }} each</template>
              </p>
              <p v-if="saving(p) > 0" class="mt-4 self-start rounded-full bg-accent-100 text-accent-800 text-sm font-semibold px-3 py-1">Save {{ dollars(saving(p)) }}</p>
              <p v-if="p.description" class="text-text/70 mt-5 leading-relaxed flex-1">{{ p.description }}</p>
            </article>
          </div>
          <div class="mt-10"><router-link to="/packages" class="btn-accent btn-pill px-7 py-3.5">Choose a package</router-link></div>
        </div>
      </section>

      <!-- Why families choose us -->
      <section v-else-if="key === 'about'" class="py-20 lg:py-28 bg-primary-900 text-white">
        <div class="container-app grid lg:grid-cols-[0.9fr_1.1fr] gap-12 lg:gap-20 items-start">
          <div>
            <h2 class="font-heading text-3xl md:text-5xl font-bold tracking-tight !text-white text-balance">{{ c.home.about_heading }}</h2>
            <p class="text-lg text-primary-100 mt-5 leading-relaxed max-w-md">{{ c.home.about_teaser }}</p>
            <router-link to="/about" class="btn-pill mt-8 inline-flex items-center border-2 border-white/40 text-white font-medium px-6 py-3 hover:bg-white/10 transition-colors">Read our story</router-link>
          </div>
          <ul class="space-y-8">
            <li v-for="(v, i) in c.about.values" :key="v.title" class="flex gap-5">
              <span class="shrink-0 w-12 h-12 rounded-2xl bg-white/10 flex items-center justify-center text-accent-300" aria-hidden="true">
                <svg v-if="i % 3 === 0" class="w-6 h-6" fill="none" stroke="currentColor" stroke-width="1.8" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M12 3l7 3v5c0 4.5-3 8-7 10-4-2-7-5.5-7-10V6l7-3z"/><path stroke-linecap="round" stroke-linejoin="round" d="M9 12l2 2 4-4"/></svg>
                <svg v-else-if="i % 3 === 1" class="w-6 h-6" fill="none" stroke="currentColor" stroke-width="1.8" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M4 19V9m6 10V5m6 14v-7m4 7H2"/></svg>
                <svg v-else class="w-6 h-6" fill="none" stroke="currentColor" stroke-width="1.8" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M3 11l9-7 9 7v9a1 1 0 01-1 1h-5v-6H9v6H4a1 1 0 01-1-1v-9z"/></svg>
              </span>
              <div>
                <h3 class="font-heading text-xl font-semibold !text-white">{{ v.title }}</h3>
                <p class="text-primary-100 mt-1.5 leading-relaxed">{{ v.body }}</p>
              </div>
            </li>
          </ul>
        </div>
      </section>

      <!-- Photos from real lessons -->
      <section v-else-if="key === 'gallery'" class="py-20 lg:py-28 bg-white">
        <div class="container-app">
          <h2 class="font-heading text-3xl md:text-5xl font-bold tracking-tight text-text max-w-2xl text-balance">What a lesson looks like</h2>
          <p class="text-lg text-text/70 mt-3 mb-12 max-w-xl">Patient, one-on-one teaching, with plenty of games along the way.</p>
          <PhotoGallery />
        </div>
      </section>

      <!-- Instructors (opt-in per instructor from the owner portal) -->
      <section v-else-if="key === 'instructors' && instructors.length" class="py-20 lg:py-28 bg-white">
        <div class="container-app">
          <div class="mb-12 max-w-2xl">
            <h2 class="font-heading text-3xl md:text-5xl font-bold tracking-tight text-text text-balance">{{ c.home.instructors_heading }}</h2>
            <p class="text-lg text-text/70 mt-3">{{ c.home.instructors_subtext }}</p>
          </div>
          <InstructorGrid :instructors="instructors" />
        </div>
      </section>

      <!-- Testimonials -->
      <section v-else-if="key === 'testimonials' && c.testimonials.length" class="py-20 lg:py-28 bg-primary-50/60">
        <div class="container-app">
          <h2 class="font-heading text-3xl md:text-5xl font-bold tracking-tight text-text max-w-2xl text-balance">{{ c.home.testimonials_heading }}</h2>
          <div class="mt-12 grid md:grid-cols-2 gap-x-14 gap-y-12">
            <figure v-for="t in c.testimonials" :key="t.id">
              <svg class="w-9 h-9 text-accent-400" viewBox="0 0 32 32" fill="currentColor" aria-hidden="true"><path d="M13 6C7.5 8 4 12.5 4 19v7h9v-9H8.6c.4-3 2.2-5.200 5.400-6.400L13 6zm15 0c-5.500 2-9 6.500-9 13v7h9v-9h-4.400c.4-3 2.200-5.200 5.400-6.400L28 6z"/></svg>
              <blockquote class="font-heading text-xl md:text-2xl leading-snug text-text mt-4">{{ t.quote }}</blockquote>
              <figcaption class="mt-5"><span class="font-semibold text-text">{{ t.name }}</span><span v-if="t.detail" class="block text-sm text-text/60 mt-0.5">{{ t.detail }}</span></figcaption>
            </figure>
          </div>
        </div>
      </section>

      <!-- FAQ -->
      <section v-else-if="key === 'faq' && c.faq.length" class="py-20 lg:py-28 bg-white">
        <div class="container-app grid lg:grid-cols-[0.8fr_1.2fr] gap-10 lg:gap-20">
          <h2 class="font-heading text-3xl md:text-5xl font-bold tracking-tight text-text text-balance">{{ c.home.faq_heading }}</h2>
          <div class="divide-y divide-primary-100 border-y border-primary-100">
            <details v-for="f in c.faq" :key="f.id" class="group py-5">
              <summary class="font-heading font-semibold text-lg cursor-pointer list-none flex justify-between items-center gap-4">
                {{ f.question }}
                <span class="shrink-0 w-8 h-8 rounded-full bg-primary-50 text-primary-700 flex items-center justify-center text-xl leading-none group-open:rotate-45 transition-transform" aria-hidden="true">+</span>
              </summary>
              <p class="text-text/70 mt-3 leading-relaxed whitespace-pre-line max-w-prose">{{ f.answer }}</p>
            </details>
          </div>
        </div>
      </section>

      <!-- Owner-built extra sections -->
      <BlockRenderer v-else-if="key === 'custom'" :blocks="c.home_blocks" />

      <!-- Call to action -->
      <section v-else-if="key === 'cta'" class="px-4 sm:px-6 lg:px-8 pb-16 lg:pb-24 bg-white">
        <div class="max-w-7xl mx-auto rounded-[2rem] bg-gradient-to-br from-primary-600 to-primary-800 text-white px-8 py-14 md:px-16 md:py-20 grid md:grid-cols-[1fr_auto] gap-8 items-center">
          <div>
            <h2 class="font-heading text-3xl md:text-5xl font-bold tracking-tight !text-white text-balance">{{ c.home.cta_heading }}</h2>
            <p class="text-primary-100 mt-4 text-lg max-w-xl leading-relaxed">{{ c.home.cta_body }}</p>
          </div>
          <router-link to="/packages" class="btn-accent btn-pill px-8 py-4 text-lg justify-self-start">{{ c.home.cta_button_text }}</router-link>
        </div>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, watchEffect } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { dollars } from '@/utils/format'
import { LESSON_STEPS as steps } from '@/utils/steps'
import { setPageMeta, setJsonLd } from '@/utils/pageMeta'
import SmartLink from '@/components/SmartLink.vue'
import InstructorGrid from '@/components/InstructorGrid.vue'
import BlockRenderer from '@/components/BlockRenderer.vue'
import ZipLookup from '@/components/ZipLookup.vue'
import PhotoGallery from '@/components/PhotoGallery.vue'

const siteConfigStore = useSiteConfigStore()
const c = computed(() => siteConfigStore.content)
const branding = computed(() => siteConfigStore.branding)
const promos = computed(() => siteConfigStore.livePromos)
const instructors = computed(() => siteConfigStore.instructors)
const teaserPackages = computed(() => siteConfigStore.packages.filter((p) => p.id !== 'custom' && p.lessons > 0).slice(0, 3))

// What a package saves compared with buying the same number of single lessons (only when a single lesson is on sale)
const singlePrice = computed(() => siteConfigStore.packages.find((p) => p.lessons === 1 && p.price_cents > 0)?.price_cents ?? 0)
const saving = (p: { lessons: number; price_cents: number }) =>
  p.lessons > 1 && singlePrice.value > 0 ? Math.max(0, singlePrice.value * p.lessons - p.price_cents) : 0

// Plain facts about how the school works; each one is true of the booking system
const trust = ['Private, one-on-one lessons', 'At your pool, on your schedule', 'Lesson notes after every class']

const DEFAULT_SECTIONS = ['hero', 'packages', 'about', 'instructors', 'testimonials', 'faq', 'custom', 'cta']
// Section order and visibility come from the owner's layout settings.
const sections = computed(() => {
  const l = siteConfigStore.layout
  const order = [...(l.sections?.length ? l.sections : DEFAULT_SECTIONS)]
  // Extra sections the owner built show up even if the saved layout predates them
  if (!order.includes('custom')) order.splice(Math.max(0, order.indexOf('cta')) || order.length, 0, 'custom')
  // The photo gallery sits right after the 'why families choose us' band unless the owner has placed it elsewhere
  if (!order.includes('gallery')) order.splice(order.includes('about') ? order.indexOf('about') + 1 : order.length, 0, 'gallery')
  return order.filter((k) => l.visibility?.[k] !== false)
})
const hero = computed(() => siteConfigStore.media.hero_banner ?? null)

// Show the zones the owner has switched on; fall back to the defaults until they load
const zoneList = computed(() => (siteConfigStore.zonesLoaded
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

// Questions and answers as structured data, so search engines can show them
watchEffect(() => {
  const faq = c.value.faq
  if (!faq.length) return
  setJsonLd('faq', { '@context': 'https://schema.org', '@type': 'FAQPage', mainEntity: faq.map((f) => ({ '@type': 'Question', name: f.question, acceptedAnswer: { '@type': 'Answer', text: f.answer } })) })
})

onMounted(() => {
  setPageMeta({ path: '/' })
  siteConfigStore.fetchConfig().catch(() => {})
  siteConfigStore.fetchInstructors().catch(() => {})
  siteConfigStore.fetchZones().catch(() => {})
})
</script>

<template>
  <div v-if="zone">
    <section class="relative overflow-hidden bg-gradient-to-b from-primary-50 to-white pt-14 pb-16 lg:pt-20 lg:pb-24">
      <div class="container-app grid lg:grid-cols-[1.15fr_0.85fr] gap-12 items-center">
       <div>
        <nav class="text-sm text-text/60 mb-6" aria-label="Breadcrumb">
          <router-link to="/" class="hover:text-primary-700">Home</router-link><span class="mx-2" aria-hidden="true">/</span><span>{{ zone.display_name }}</span>
        </nav>
        <h1 class="font-heading text-4xl sm:text-6xl font-bold tracking-tight text-text text-balance">Private swim lessons in {{ zone.display_name }}, Florida</h1>
        <p class="mt-6 text-lg sm:text-xl text-text/70 max-w-2xl leading-relaxed">
          Sunny Sharks instructors come to your pool in {{ zone.display_name }}. Lessons are one-on-one, 30 minutes long and booked online, and your instructor posts notes after every lesson.
        </p>
        <div class="mt-9 max-w-xl"><ZipLookup /></div>
       </div>
       <img src="/photos/lesson-hoop-jump.jpg" width="1080" height="810" alt="A child jumping in from the pool steps toward an instructor holding a hoop" class="hidden lg:block w-full aspect-[4/3] object-cover rounded-[2rem] shadow-xl shadow-primary-900/10" />
      </div>
    </section>

    <section v-if="zone.zip_codes?.length" class="py-14 bg-white">
      <div class="container-app max-w-4xl">
        <h2 class="font-heading text-2xl md:text-3xl font-bold tracking-tight">ZIP codes we serve in {{ zone.display_name }}</h2>
        <ul class="mt-6 flex flex-wrap gap-2">
          <li v-for="z in zone.zip_codes" :key="z" class="rounded-full bg-primary-50 text-primary-800 font-medium px-3.5 py-1.5">{{ z }}</li>
        </ul>
      </div>
    </section>

    <section class="py-16 lg:py-20 bg-white">
      <div class="container-app">
        <h2 class="font-heading text-3xl md:text-4xl font-bold tracking-tight">How lessons work</h2>
        <ol class="mt-10 grid md:grid-cols-3 gap-10 md:gap-8">
          <li v-for="(s, i) in LESSON_STEPS" :key="s.title">
            <span class="flex items-center justify-center w-12 h-12 rounded-full bg-primary-600 text-white font-heading font-bold text-lg">{{ i + 1 }}</span>
            <h3 class="font-heading text-xl font-semibold mt-5">{{ s.title }}</h3>
            <p class="text-text/70 mt-2 leading-relaxed max-w-xs">{{ s.body }}</p>
          </li>
        </ol>
      </div>
    </section>

    <section v-if="pkgs.length" class="py-16 lg:py-20 bg-primary-50/60">
      <div class="container-app">
        <h2 class="font-heading text-3xl md:text-4xl font-bold tracking-tight">Lesson prices</h2>
        <p class="text-lg text-text/70 mt-3 max-w-xl">The same simple prices in {{ zone.display_name }} as everywhere we teach. No contracts.</p>
        <div class="mt-10 grid sm:grid-cols-2 lg:grid-cols-4 gap-5">
          <article v-for="p in pkgs" :key="p.id" class="bg-white rounded-[1.5rem] p-6 border border-primary-100">
            <h3 class="font-heading font-semibold text-text/80">{{ p.name }}</h3>
            <p class="font-heading text-4xl font-bold tracking-tight mt-3">{{ dollars(p.price_cents) }}</p>
            <p class="text-sm text-text/60 mt-1">{{ p.lessons }} {{ p.lessons === 1 ? 'lesson' : 'lessons' }}<template v-if="p.lessons > 1"> · {{ dollars(Math.round(p.price_cents / p.lessons)) }} each</template></p>
          </article>
        </div>
        <div class="mt-8"><router-link to="/packages" class="btn-accent btn-pill px-7 py-3.5">See packages and book</router-link></div>
      </div>
    </section>

    <section v-if="c.faq.length" class="py-16 lg:py-20 bg-white">
      <div class="container-app max-w-3xl">
        <h2 class="font-heading text-3xl md:text-4xl font-bold tracking-tight">Questions from {{ zone.display_name }} families</h2>
        <div class="mt-8 divide-y divide-primary-100 border-y border-primary-100">
          <details v-for="f in c.faq" :key="f.id" class="group py-5">
            <summary class="font-heading font-semibold text-lg cursor-pointer list-none flex justify-between items-center gap-4">{{ f.question }}
              <span class="shrink-0 w-8 h-8 rounded-full bg-primary-50 text-primary-700 flex items-center justify-center text-xl leading-none group-open:rotate-45 transition-transform" aria-hidden="true">+</span>
            </summary>
            <p class="text-text/70 mt-3 leading-relaxed whitespace-pre-line max-w-prose">{{ f.answer }}</p>
          </details>
        </div>
      </div>
    </section>

    <section v-if="others.length" class="py-14 bg-primary-50/60">
      <div class="container-app">
        <h2 class="font-heading text-xl font-semibold">We also teach in</h2>
        <ul class="mt-4 flex flex-wrap gap-2">
          <li v-for="o in others" :key="o.id"><router-link :to="`/swim-lessons/${slug(o.id)}`" class="inline-block rounded-full bg-white border border-primary-100 text-primary-800 font-medium px-3.5 py-1.5 hover:bg-primary-100">{{ o.display_name }}</router-link></li>
        </ul>
      </div>
    </section>
  </div>

  <section v-else class="py-24">
    <div class="container-app max-w-xl text-center">
      <h1 class="font-heading text-3xl font-bold">{{ store.zonesLoaded ? 'We don’t have a page for that area' : 'Loading…' }}</h1>
      <p v-if="store.zonesLoaded" class="text-text/70 mt-3">Check your ZIP code on the home page to see if we teach near you.</p>
      <router-link v-if="store.zonesLoaded" to="/" class="btn-primary btn-pill mt-6 px-7 py-3">Back to home</router-link>
    </div>
  </section>
</template>

<script setup lang="ts">
import { computed, onMounted, watchEffect } from 'vue'
import { useRoute } from 'vue-router'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { dollars } from '@/utils/format'
import { LESSON_STEPS } from '@/utils/steps'
import { setPageMeta } from '@/utils/pageMeta'
import ZipLookup from '@/components/ZipLookup.vue'

const store = useSiteConfigStore()
const route = useRoute()
const c = computed(() => store.content)
const slug = (id: string) => id.replace(/_/g, '-')
const zone = computed(() => store.zones.find((z) => slug(z.id) === route.params.zone) ?? null)
const others = computed(() => store.zones.filter((z) => z.id !== zone.value?.id))
const pkgs = computed(() => store.packages.filter((p) => p.id !== 'custom' && p.lessons > 0))

watchEffect(() => {
  if (!zone.value) return
  const n = zone.value.display_name
  setPageMeta({
    title: `Private Swim Lessons in ${n}, FL | ${store.branding?.brand_name || 'Sunny Sharks Swim School'}`,
    description: `One-on-one swim lessons at your own pool in ${n}, Florida. See prices, the ZIP codes we serve and book online.`,
    path: `/swim-lessons/${route.params.zone}`,
  })
})

onMounted(() => {
  store.fetchConfig().catch(() => {})
  store.fetchZones().catch(() => {})
})
</script>

<template>
  <div class="min-h-screen flex flex-col">
    <SiteBanner />

    <header class="sticky top-0 z-40 bg-surface/90 backdrop-blur-md border-b border-primary-100/70">
      <nav class="container-app" aria-label="Main navigation">
        <div class="flex items-center justify-between h-auto min-h-[4.5rem] py-1.5">
          <router-link to="/" class="flex items-center gap-2" :aria-label="`${brandName} home`">
            <img v-if="logo" :src="logo.url" :alt="logo.alt || ''" class="w-auto max-w-[14rem] object-contain" :style="{ height: logoHeight + 'px' }" />
            <img v-else src="/logo.svg" alt="" class="object-contain" :style="{ width: logoHeight + 'px', height: logoHeight + 'px' }" />
            <span v-if="!logo || content.nav.show_name_with_logo" class="font-heading font-bold text-xl tracking-tight text-text">{{ brandName }}</span>
          </router-link>

          <div class="hidden md:flex items-center gap-9">
            <SmartLink v-for="l in content.nav.links" :key="l.url + l.label" :to="l.url" class="text-text/80 hover:text-primary-700 transition-colors font-medium">{{ l.label }}</SmartLink>
          </div>

          <div class="flex items-center gap-4">
            <a v-if="branding?.contact_phone" :href="`tel:${branding.contact_phone}`" class="hidden lg:inline font-semibold text-primary-700 hover:text-primary-900">{{ branding.contact_phone }}</a>
            <router-link v-if="content.nav.login_text" to="/login" class="hidden sm:inline text-text/80 hover:text-primary-700 font-medium">{{ content.nav.login_text }}</router-link>
            <router-link v-if="content.nav.cta_text" to="/packages" class="btn-accent btn-pill hidden sm:inline-flex !px-5 !py-2.5">{{ content.nav.cta_text }}</router-link>
            <button @click="mobileMenuOpen = !mobileMenuOpen" class="md:hidden p-2 rounded-lg hover:bg-gray-100" aria-label="Toggle menu" :aria-expanded="mobileMenuOpen">
              <svg v-if="!mobileMenuOpen" class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 6h16M4 12h16M4 18h16"/></svg>
              <svg v-else class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12"/></svg>
            </button>
          </div>
        </div>
      </nav>

      <div v-show="mobileMenuOpen" class="md:hidden overflow-hidden bg-surface border-t border-gray-100">
        <div class="container-app py-4 space-y-3" @click="mobileMenuOpen = false">
          <SmartLink v-for="l in content.nav.links" :key="'m' + l.url + l.label" :to="l.url" class="block px-4 py-2 text-text hover:text-primary hover:bg-gray-50 rounded-lg font-medium">{{ l.label }}</SmartLink>
          <router-link v-if="content.nav.login_text" to="/login" class="block px-4 py-2 text-text hover:text-primary hover:bg-gray-50 rounded-lg font-medium">{{ content.nav.login_text }}</router-link>
          <router-link v-if="content.nav.cta_text" to="/packages" class="btn-accent btn-pill w-full text-center mt-2">{{ content.nav.cta_text }}</router-link>
        </div>
      </div>
    </header>

    <main class="flex-1" :class="{ 'pb-20 md:pb-0': branding?.contact_phone }"><router-view /></main>

    <!-- Phones: one tap to call, text or save a spot -->
    <div v-if="branding?.contact_phone" class="md:hidden fixed inset-x-0 bottom-0 z-40 bg-surface/95 backdrop-blur-md border-t border-primary-100 px-3 py-2.5 grid grid-cols-3 gap-2" style="padding-bottom: max(0.625rem, env(safe-area-inset-bottom))">
      <a :href="`tel:${branding.contact_phone}`" class="btn-pill py-2.5 text-center font-semibold border-2 border-primary-600 text-primary-700">Call</a>
      <a :href="`sms:${branding.contact_phone}`" class="btn-pill py-2.5 text-center font-semibold border-2 border-primary-600 text-primary-700">Text</a>
      <router-link to="/save-my-spot" class="btn-accent btn-pill py-2.5 text-center !px-2">Save spot</router-link>
    </div>

    <footer class="bg-primary-950 text-primary-100">
      <div class="container-app py-14">
        <div class="grid grid-cols-1 gap-8" :class="content.footer.show_portal_links ? 'md:grid-cols-4' : 'md:grid-cols-3'">
          <div>
            <h3 class="font-heading font-semibold text-xl mb-4 !text-white">{{ brandName }}</h3>
            <p class="text-primary-100/80 text-sm">{{ branding?.tagline }}</p>
            <p v-if="content.footer.blurb" class="text-primary-100/80 text-sm mt-3 whitespace-pre-line">{{ content.footer.blurb }}</p>
          </div>
          <div>
            <h4 class="font-heading font-semibold mb-4 text-white">Contact</h4>
            <address class="not-italic text-sm text-primary-100/80 space-y-2">
              <p v-if="branding?.contact_email"><a :href="`mailto:${branding.contact_email}`" class="hover:text-white">{{ branding.contact_email }}</a></p>
              <p v-if="branding?.contact_phone"><a :href="`tel:${branding.contact_phone}`" class="hover:text-white">{{ branding.contact_phone }}</a></p>
              <p v-if="branding?.service_area">{{ branding.service_area }}</p>
              <p v-if="branding?.contact_address" class="whitespace-pre-line">{{ branding.contact_address }}</p>
              <p v-if="branding?.contact_hours" class="whitespace-pre-line">{{ branding.contact_hours }}</p>
              <p v-if="branding?.instagram_url || branding?.facebook_url" class="flex gap-3">
                <SmartLink v-if="branding?.instagram_url" :to="branding.instagram_url" class="hover:text-white">Instagram</SmartLink>
                <SmartLink v-if="branding?.facebook_url" :to="branding.facebook_url" class="hover:text-white">Facebook</SmartLink>
              </p>
            </address>
          </div>
          <div>
            <h4 class="font-heading font-semibold mb-4 text-white">Quick Links</h4>
            <nav class="space-y-2 text-sm">
              <SmartLink v-for="l in content.footer.links" :key="'f' + l.url + l.label" :to="l.url" class="block text-primary-100/80 hover:text-white">{{ l.label }}</SmartLink>
            </nav>
          </div>
          <div v-if="content.footer.show_portal_links">
            <h4 class="font-heading font-semibold mb-4 text-white">Portals</h4>
            <nav class="space-y-2 text-sm">
              <router-link to="/login" class="block text-primary-100/80 hover:text-white">Client Login</router-link>
              <router-link to="/login" class="block text-primary-100/80 hover:text-white">Instructor Login</router-link>
              <router-link to="/login" class="block text-primary-100/80 hover:text-white">Owner Login</router-link>
            </nav>
          </div>
        </div>
        <div class="border-t border-white/10 mt-10 pt-8 text-center text-sm text-primary-100/60">
          <p>{{ content.footer.copyright || `© ${new Date().getFullYear()} ${brandName}. All rights reserved.` }}</p>
          <p class="mt-2"><router-link to="/terms" class="hover:text-white">Terms</router-link> · <router-link to="/privacy" class="hover:text-white">Privacy</router-link></p>
        </div>
      </div>
    </footer>
  </div>
</template>

<script setup lang="ts">
import { ref, computed, watch, onMounted } from 'vue'
import { useRouter } from 'vue-router'
import { useSiteConfigStore } from '@/stores/siteConfig'
import SmartLink from '@/components/SmartLink.vue'
import SiteBanner from '@/components/SiteBanner.vue'

const siteConfigStore = useSiteConfigStore()
const mobileMenuOpen = ref(false)

const branding = computed(() => siteConfigStore.branding)
const logoHeight = computed(() => Math.min(72, Math.max(20, Number(content.value.nav.logo_height) || 36)))
const brandName = computed(() => branding.value?.brand_name || 'Sunny Sharks Swim School')
const content = computed(() => siteConfigStore.content)
const logo = computed(() => siteConfigStore.media.logo ?? null)

onMounted(async () => {
  await siteConfigStore.fetchConfig().catch(() => {})
})

// Close mobile menu on route change; also pick up owner edits if this tab has been open a while
const router = useRouter()
watch(() => router.currentRoute.value.path, () => {
  mobileMenuOpen.value = false
  siteConfigStore.refreshIfStale()
})
</script>

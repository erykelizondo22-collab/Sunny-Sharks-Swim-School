<template>
  <div class="min-h-screen flex flex-col">
    <!-- Owner-editable announcement banner -->
    <div v-if="banner.enabled && banner.text" :class="bannerClass" class="text-center text-sm font-medium px-4 py-2" role="region" aria-label="Announcement">
      <span>{{ banner.text }}</span>
      <SmartLink v-if="banner.link_text && banner.link_url" :to="banner.link_url" class="underline ml-2 font-semibold">{{ banner.link_text }}</SmartLink>
    </div>

    <!-- Header -->
    <header class="sticky top-0 z-40 bg-surface/95 backdrop-blur-sm border-b border-gray-100">
      <nav class="container-app" aria-label="Main navigation">
        <div class="flex items-center justify-between h-16">
          <!-- Logo -->
          <router-link to="/" class="flex items-center gap-2" aria-label="Sunny Sharks Swim School Home">
            <svg class="w-8 h-8 text-primary" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
              <path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm0 18c-4.41 0-8-3.59-8-8s3.59-8 8-8 8 3.59 8 8-3.59 8-8 8zm-1-13h2v6h-2zm0 8h2v2h-2z"/>
            </svg>
            <span class="font-heading font-bold text-xl text-text">{{ branding?.brand_name || 'Sunny Sharks Swim School' }}</span>
          </router-link>

          <!-- Desktop Navigation -->
          <div class="hidden md:flex items-center gap-8">
            <router-link to="/packages" class="text-text hover:text-primary transition-colors font-medium">Packages</router-link>
            <router-link to="/about" class="text-text hover:text-primary transition-colors font-medium">About</router-link>
            <router-link to="/contact" class="text-text hover:text-primary transition-colors font-medium">Contact</router-link>
          </div>

          <!-- Actions -->
          <div class="flex items-center gap-4">
            <router-link to="/login" class="hidden sm:inline text-text hover:text-primary font-medium">Log in</router-link>
            <router-link to="/packages" class="btn-primary hidden sm:inline-flex">Get Started</router-link>

            <!-- Mobile menu button -->
            <button @click="mobileMenuOpen = !mobileMenuOpen" class="md:hidden p-2 rounded-lg hover:bg-gray-100" aria-label="Toggle menu" :aria-expanded="mobileMenuOpen">
              <svg v-if="!mobileMenuOpen" class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 6h16M4 12h16M4 18h16"/>
              </svg>
              <svg v-else class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12"/>
              </svg>
            </button>
          </div>
        </div>
      </nav>

      <!-- Mobile Menu -->
      <div v-show="mobileMenuOpen" class="md:hidden overflow-hidden transition-all duration-300 bg-surface border-t border-gray-100">
        <div class="container-app py-4 space-y-3">
          <router-link to="/packages" class="block px-4 py-2 text-text hover:text-primary hover:bg-gray-50 rounded-lg font-medium" @click="mobileMenuOpen = false">Packages</router-link>
          <router-link to="/about" class="block px-4 py-2 text-text hover:text-primary hover:bg-gray-50 rounded-lg font-medium" @click="mobileMenuOpen = false">About</router-link>
          <router-link to="/contact" class="block px-4 py-2 text-text hover:text-primary hover:bg-gray-50 rounded-lg font-medium" @click="mobileMenuOpen = false">Contact</router-link>
          <router-link to="/packages" class="btn-primary w-full text-center mt-2" @click="mobileMenuOpen = false">Get Started</router-link>
        </div>
      </div>
    </header>

    <!-- Main Content -->
    <main class="flex-1">
      <router-view />
    </main>

    <!-- Footer -->
    <footer class="bg-gray-50 border-t border-gray-100">
      <div class="container-app py-12">
        <div class="grid grid-cols-1 md:grid-cols-4 gap-8">
          <div>
            <h3 class="font-heading font-semibold text-lg mb-4">{{ branding?.brand_name || 'Sunny Sharks Swim School' }}</h3>
            <p class="text-gray-600 text-sm">{{ branding?.tagline }}</p>
            <p v-if="content.footer.blurb" class="text-gray-600 text-sm mt-3 whitespace-pre-line">{{ content.footer.blurb }}</p>
          </div>
          <div>
            <h4 class="font-medium mb-4">Contact</h4>
            <address class="not-italic text-sm text-gray-600 space-y-2">
              <p>{{ branding?.contact_email }}</p>
              <p>{{ branding?.contact_phone }}</p>
              <p>{{ branding?.service_area }}</p>
            </address>
          </div>
          <div>
            <h4 class="font-medium mb-4">Quick Links</h4>
            <nav class="space-y-2 text-sm">
              <router-link to="/packages" class="block text-gray-600 hover:text-primary">Packages</router-link>
              <router-link to="/about" class="block text-gray-600 hover:text-primary">About Us</router-link>
              <router-link to="/contact" class="block text-gray-600 hover:text-primary">Contact</router-link>
            </nav>
          </div>
          <div>
            <h4 class="font-medium mb-4">Portals</h4>
            <nav class="space-y-2 text-sm">
              <router-link to="/login" class="block text-gray-600 hover:text-primary">Client Login</router-link>
              <router-link to="/login" class="block text-gray-600 hover:text-primary">Instructor Login</router-link>
              <router-link to="/login" class="block text-gray-600 hover:text-primary">Owner Login</router-link>
            </nav>
          </div>
        </div>
        <div class="border-t border-gray-200 mt-8 pt-8 text-center text-sm text-gray-500">
          <p>&copy; {{ new Date().getFullYear() }} {{ branding?.brand_name || 'Sunny Sharks Swim School' }}. All rights reserved.</p>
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

const siteConfigStore = useSiteConfigStore()
const mobileMenuOpen = ref(false)

const branding = computed(() => siteConfigStore.branding)
const content = computed(() => siteConfigStore.content)
const banner = computed(() => content.value.banner)
const bannerClass = computed(() => ({
  info: 'bg-primary-600 text-white',
  promo: 'bg-accent-600 text-white',
  warning: 'bg-yellow-100 text-yellow-900',
}[banner.value.tone] ?? 'bg-primary-600 text-white'))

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
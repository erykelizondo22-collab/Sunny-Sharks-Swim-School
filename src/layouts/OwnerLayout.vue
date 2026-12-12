<template>
  <div class="min-h-screen bg-gray-50">
    <SiteBanner />
    <header class="sticky top-0 z-40 bg-surface border-b border-gray-100">
      <div class="container-app">
        <div class="flex items-center justify-between h-16">
          <div class="flex items-center gap-3">
            <router-link to="/owner/dashboard" class="flex items-center gap-2">
              <svg class="w-8 h-8 text-primary" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm0 18c-4.41 0-8-3.59-8-8s3.59-8 8-8 8 3.59 8 8-3.59 8-8 8zm-1-13h2v6h-2zm0 8h2v2h-2z"/></svg>
              <span class="font-heading font-bold text-xl text-text">{{ siteConfigStore.branding?.brand_name || 'Sunny Sharks' }}</span>
            </router-link>
            <span class="hidden sm:inline-flex items-center px-2 py-1 text-xs font-medium bg-primary/10 text-primary rounded-full">Owner Portal</span>
          </div>
          <div class="flex items-center gap-4">
            <div class="relative" ref="userMenu">
              <button @click="showUserMenu = !showUserMenu" class="flex items-center gap-2 p-1.5 rounded-lg hover:bg-gray-100" aria-label="User menu" :aria-expanded="showUserMenu">
                <div class="w-8 h-8 rounded-full bg-primary/10 flex items-center justify-center">
                  <span class="text-primary font-medium text-sm">{{ authStore.user?.full_name?.charAt(0) || 'O' }}</span>
                </div>
                <span class="hidden sm:block text-sm font-medium text-text">{{ authStore.user?.full_name || 'Owner' }}</span>
                <svg class="w-4 h-4 text-gray-500" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7"/></svg>
              </button>
              <div v-show="showUserMenu" class="absolute right-0 mt-2 w-56 bg-white rounded-lg shadow-lg border border-gray-100 py-1 z-50 overflow-y-auto overscroll-contain" style="max-height: calc(100vh - 5rem); max-height: calc(100dvh - 5rem)">
                <div class="px-4 py-2 border-b border-gray-100">
                  <p class="text-sm font-medium text-text">{{ authStore.user?.full_name }}</p>
                  <p class="text-xs text-gray-500">{{ authStore.user?.email }}</p>
                </div>
                <router-link to="/owner/dashboard" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Dashboard</router-link>
                <router-link to="/owner/theme" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Theme Editor</router-link>
                <router-link to="/owner/content" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Site Content</router-link>
                <router-link to="/owner/media" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Media Manager</router-link>
                <router-link to="/owner/lessons" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Lessons</router-link>
                <router-link to="/owner/routes?tab=draft" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Draft Routes</router-link>
                <router-link to="/owner/routes?tab=assign" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Routes &amp; Scheduling</router-link>
                <router-link to="/owner/availability" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Instructor Availability</router-link>
                <router-link to="/owner/pools" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Pools &amp; Hiring</router-link>
                <router-link to="/owner/capacity" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Hiring &amp; Capacity</router-link>
                <router-link to="/owner/payroll" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Payroll</router-link>
                <router-link to="/owner/payouts" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Revenue &amp; Margin</router-link>
                <router-link to="/owner/groups" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Groups</router-link>
                <router-link to="/owner/clients" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Clients</router-link>
                <router-link to="/owner/instructors" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Instructors</router-link>
                <router-link to="/owner/packages" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Packages</router-link>
                <router-link to="/owner/zones" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Zones</router-link>
                <router-link to="/owner/settings" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Settings</router-link>
                <hr class="my-1 border-gray-100">
                <button @click="signOut" class="block w-full text-left px-4 py-2 text-sm text-red-600 hover:bg-gray-50">Sign Out</button>
              </div>
            </div>
            <button @click="mobileMenuOpen = !mobileMenuOpen" class="md:hidden p-2 rounded-lg hover:bg-gray-100" aria-label="Toggle menu">
              <svg v-if="!mobileMenuOpen" class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 6h16M4 12h16M4 18h16"/></svg>
              <svg v-else class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12"/></svg>
            </button>
          </div>
        </div>
      </div>
    </header>
    <main class="container-app py-8"><router-view /></main>
  </div>
</template>

<script setup lang="ts">
import SiteBanner from '@/components/SiteBanner.vue'
import { ref, onMounted, watch, onUnmounted } from 'vue'
import { useRouter } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'

const authStore = useAuthStore()
const siteConfigStore = useSiteConfigStore()
const router = useRouter()

const showUserMenu = ref(false)
const mobileMenuOpen = ref(false)
const userMenu = ref<HTMLDivElement>()

onMounted(async () => {
  await siteConfigStore.fetchConfig()
})

watch(() => router.currentRoute.value.path, () => {
  mobileMenuOpen.value = false
  showUserMenu.value = false
})

function signOut() {
  authStore.signOut()
  router.push('/')
}

function handleClickOutside(event: MouseEvent) {
  if (userMenu.value && !userMenu.value.contains(event.target as Node)) {
    showUserMenu.value = false
  }
}

onMounted(() => {
  document.addEventListener('click', handleClickOutside)
})

onUnmounted(() => {
  document.removeEventListener('click', handleClickOutside)
})
</script>
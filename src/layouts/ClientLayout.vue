<template>
  <div class="min-h-screen bg-gray-50">
    <SiteBanner />
    <header class="sticky top-0 z-40 bg-surface border-b border-gray-100">
      <div class="container-app">
        <div class="flex items-center justify-between h-16">
          <div class="flex items-center gap-3">
            <router-link to="/client/dashboard" class="flex items-center gap-2">
              <svg class="w-8 h-8 text-primary" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                <path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm0 18c-4.41 0-8-3.59-8-8s3.59-8 8-8 8 3.59 8 8-3.59 8-8 8zm-1-13h2v6h-2zm0 8h2v2h-2z"/>
              </svg>
              <span class="font-heading font-bold text-xl text-text">{{ siteConfigStore.branding?.brand_name || 'Sunny Sharks' }}</span>
            </router-link>
            <span class="hidden sm:inline-flex items-center px-2 py-1 text-xs font-medium bg-primary/10 text-primary rounded-full">Parent Portal</span>
          </div>
          <div class="flex items-center gap-4">
            <button class="relative p-2 rounded-lg hover:bg-gray-100" aria-label="Notifications">
              <svg class="w-5 h-5 text-gray-600" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 17h5l-1.405-1.405A2.032 2.032 0 0118 14.158V11a6.002 6.002 0 00-4-5.659V5a2 2 0 10-4 0v.341C7.67 6.165 6 8.388 6 11v3.159c0 .538-.214 1.055-.595 1.436L4 17h5m6 0v1a3 3 0 11-6 0v-1m6 0H9"/>
              </svg>
              <span class="absolute top-1 right-1 w-2 h-2 bg-accent rounded-full" aria-hidden="true"></span>
            </button>

            <div class="relative" ref="userMenu">
              <button @click="showUserMenu = !showUserMenu" class="flex items-center gap-2 p-1.5 rounded-lg hover:bg-gray-100" aria-label="User menu" :aria-expanded="showUserMenu">
                <div class="w-8 h-8 rounded-full bg-primary/10 flex items-center justify-center">
                  <span class="text-primary font-medium text-sm">{{ authStore.user?.full_name?.charAt(0) || 'P' }}</span>
                </div>
                <span class="hidden sm:block text-sm font-medium text-text">{{ authStore.user?.full_name || 'Parent' }}</span>
                <svg class="w-4 h-4 text-gray-500" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                  <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7"/>
                </svg>
              </button>
              <div v-show="showUserMenu" class="absolute right-0 mt-2 w-48 bg-white rounded-lg shadow-lg border border-gray-100 py-1 z-50">
                <div class="px-4 py-2 border-b border-gray-100">
                  <p class="text-sm font-medium text-text">{{ authStore.user?.full_name }}</p>
                  <p class="text-xs text-gray-500">{{ authStore.user?.email }}</p>
                </div>
                <router-link to="/client/dashboard" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Dashboard</router-link>
                <router-link to="/client/bookings" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">My Bookings</router-link>
                <router-link to="/client/swimmers" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Swimmers</router-link>
                <router-link to="/client/groups" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Group Lessons</router-link>
                <router-link to="/client/credits" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Lesson Credits</router-link>
                <router-link to="/client/profile" class="block px-4 py-2 text-sm text-text hover:bg-gray-50" @click="showUserMenu = false">Profile</router-link>
                <hr class="my-1 border-gray-100">
                <button @click="signOut" class="block w-full text-left px-4 py-2 text-sm text-red-600 hover:bg-gray-50">Sign Out</button>
              </div>
            </div>

            <button @click="mobileMenuOpen = !mobileMenuOpen" class="md:hidden p-2 rounded-lg hover:bg-gray-100" aria-label="Toggle menu">
              <svg v-if="!mobileMenuOpen" class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 6h16M4 12h16M4 18h16"/>
              </svg>
              <svg v-else class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12"/>
              </svg>
            </button>
          </div>
        </div>
      </div>
      <div v-show="mobileMenuOpen" class="md:hidden bg-surface border-t border-gray-100">
        <nav class="container-app py-4 space-y-2" aria-label="Mobile navigation">
          <router-link to="/client/dashboard" class="flex items-center gap-3 px-3 py-2.5 rounded-lg text-text hover:bg-gray-50" @click="mobileMenuOpen = false">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M3 12l2-2m0 0l7-7 7 7M5 10v10a1 1 0 001 1h3m10-11l2 2m-2-2v10a1 1 0 01-1 1h-3m-6 0a1 1 0 001-1v-4a1 1 0 011-1h2a1 1 0 011 1v4a1 1 0 001 1m-6 0h6"/></svg>
            Dashboard
          </router-link>
          <router-link to="/client/bookings" class="flex items-center gap-3 px-3 py-2.5 rounded-lg text-text hover:bg-gray-50" @click="mobileMenuOpen = false">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z"/></svg>
            Bookings
          </router-link>
          <router-link to="/client/book" class="flex items-center gap-3 px-3 py-2.5 rounded-lg text-text hover:bg-gray-50" @click="mobileMenuOpen = false">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 4v16m8-8H4"/></svg>
            Book Lesson
          </router-link>
          <router-link to="/client/swimmers" class="flex items-center gap-3 px-3 py-2.5 rounded-lg text-text hover:bg-gray-50" @click="mobileMenuOpen = false">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M17 20h5v-2a3 3 0 00-5.356-1.857M17 20H7m10 0v-2c0-.656-.126-1.283-.356-1.857M7 20H2v-2a3 3 0 015.356-1.857M7 20v-2c0-.656.126-1.283.356-1.857m0 0a5.002 5.002 0 019.288 0M15 7a3 3 0 11-6 0 3 3 0 016 0zm6 3a2 2 0 11-4 0 2 2 0 014 0zM7 10a2 2 0 11-4 0 2 2 0 014 0z"/></svg>
            Swimmers
          </router-link>
          <router-link to="/client/groups" class="flex items-center gap-3 px-3 py-2.5 rounded-lg text-text hover:bg-gray-50" @click="mobileMenuOpen = false">
            Groups
          </router-link>
          <router-link to="/client/credits" class="flex items-center gap-3 px-3 py-2.5 rounded-lg text-text hover:bg-gray-50" @click="mobileMenuOpen = false">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 12l2 2 4-4m5.618-4.016A11.955 11.955 0 0112 2.944a11.955 11.955 0 01-8.618 3.04A12.02 12.02 0 003 9c0 5.591 3.824 10.29 9 11.622 5.176-1.332 9-6.03 9-11.622 0-1.042-.133-2.052-.382-3.016z"/></svg>
            Credits
          </router-link>
        </nav>
      </div>
    </header>

    <main class="container-app py-8">
      <router-view />
    </main>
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
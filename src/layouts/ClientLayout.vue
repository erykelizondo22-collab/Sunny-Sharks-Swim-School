<template>
  <div class="min-h-screen bg-gray-50">
    <SiteBanner />
    <header class="sticky top-0 z-40 bg-surface border-b border-gray-100">
      <div class="container-app">
        <div class="flex items-center justify-between h-16">
          <div class="flex items-center gap-3">
            <router-link to="/client/dashboard" class="flex items-center gap-2">
              <BrandMark />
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
          </div>
        </div>
      </div>
    </header>

    <div class="container-app py-6 md:py-8 md:flex md:gap-8 pb-24 md:pb-8">
      <SideNav :nav="CLIENT_NAV" />
      <main ref="container" class="flex-1 min-w-0">
        <div v-if="stale" class="mb-4 flex items-center justify-between gap-3 rounded-lg border border-blue-200 bg-blue-50 px-4 py-2 text-sm text-blue-900" role="status">
          <span>This page has new updates.</span>
          <button type="button" class="font-semibold underline" @click="reloadNow">Refresh</button>
        </div>
        <router-view :key="`${route.fullPath}:${reloadKey}`" />
      </main>
    </div>
    <MobileTabBar :nav="CLIENT_NAV" :user-name="authStore.user?.full_name || 'Parent'" @sign-out="signOut" />
  </div>
</template>
<script setup lang="ts">
import SiteBanner from '@/components/SiteBanner.vue'
import BrandMark from '@/components/BrandMark.vue'
import SideNav from '@/components/SideNav.vue'
import MobileTabBar from '@/components/MobileTabBar.vue'
import { CLIENT_NAV } from '@/utils/nav'
import { ref, onMounted, watch, onUnmounted } from 'vue'
import { useRouter } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'

const authStore = useAuthStore()
const siteConfigStore = useSiteConfigStore()
const router = useRouter()

const showUserMenu = ref(false)
const userMenu = ref<HTMLDivElement>()

onMounted(async () => {
  await siteConfigStore.fetchConfig()
})

watch(() => router.currentRoute.value.path, () => {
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
import { useRoute } from 'vue-router'
import { useLiveRefresh } from '@/composables/useLiveRefresh'

const route = useRoute()
const { container, reloadKey, stale, reloadNow } = useLiveRefresh()
</script>
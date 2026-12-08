<template>
  <div class="min-h-screen flex flex-col">
    <!-- Global loading indicator -->
    <div v-if="isLoading" class="fixed top-0 left-0 right-0 h-1 bg-primary/50 animate-pulse z-50" />

    <router-view v-slot="{ Component }">
      <transition name="page" mode="out-in">
        <component :is="Component" />
      </transition>
    </router-view>
  </div>
</template>

<script setup lang="ts">
import { useAuthStore } from '@/stores/auth'
import { onBeforeRouteUpdate } from 'vue-router'

const authStore = useAuthStore()
const isLoading = ref(false)

// Global navigation guard for loading state
onBeforeRouteUpdate(() => {
  isLoading.value = true
})

watch(() => authStore.isAuthenticated, (val) => {
  if (val) isLoading.value = false
}, { immediate: true })

// Initialize auth on app mount
onMounted(async () => {
  await authStore.initialize()
})
</script>

<style>
.page-enter-active,
.page-leave-active {
  transition: opacity 0.2s ease;
}
.page-enter-from,
.page-leave-to {
  opacity: 0;
}
</style>
<template>
  <router-view />
</template>

<script setup lang="ts">
import { onMounted } from 'vue'
import { useAuthStore } from '@/stores/auth'

const authStore = useAuthStore()

// Initialize auth on app mount (the router guard also awaits this)
onMounted(() => {
  authStore.initialize()
})
</script>

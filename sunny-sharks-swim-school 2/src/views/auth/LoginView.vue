<template>
  <div>
    <h1 class="text-2xl font-bold text-center mb-6">Welcome back</h1>
    <form class="space-y-4" @submit.prevent="submit">
      <div>
        <label class="label" for="email">Email</label>
        <input id="email" v-model="email" type="email" class="input" autocomplete="email" required />
      </div>
      <div>
        <label class="label" for="password">Password</label>
        <input id="password" v-model="password" type="password" class="input" autocomplete="current-password" required />
      </div>
      <p v-if="error" class="text-sm text-red-600" role="alert">{{ error }}</p>
      <button type="submit" class="btn-primary w-full" :disabled="loading">
        {{ loading ? 'Signing in…' : 'Sign in' }}
      </button>
    </form>
    <div class="mt-6 text-center text-sm text-gray-600 space-y-2">
      <p><router-link to="/forgot-password" class="text-primary hover:underline">Forgot your password?</router-link></p>
      <p>New here? <router-link to="/register" class="text-primary hover:underline font-medium">Create an account</router-link></p>
    </div>
  </div>
</template>

<script setup lang="ts">
import { ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { defaultRouteName, safeRedirect } from '@/utils/routes'

const route = useRoute()
const router = useRouter()
const authStore = useAuthStore()

const email = ref('')
const password = ref('')
const loading = ref(false)
const error = ref('')

async function submit() {
  error.value = ''
  loading.value = true
  try {
    await authStore.signIn(email.value.trim(), password.value)
    const redirect = safeRedirect(route.query.redirect)
    await router.push(redirect ?? { name: defaultRouteName(authStore.userRole) })
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Sign in failed'
  } finally {
    loading.value = false
  }
}
</script>

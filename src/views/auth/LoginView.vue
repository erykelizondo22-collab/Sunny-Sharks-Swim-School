<template>
  <div>
    <h1 class="text-2xl font-bold text-center mb-6">Welcome back</h1>
    <form class="space-y-4" @submit.prevent="submit">
      <div>
        <label class="label" for="email">Email</label>
        <input id="email" v-model="email" name="username" type="email" class="input" autocomplete="username" inputmode="email" autocapitalize="none" required />
      </div>
      <div>
        <label class="label" for="password">Password</label>
        <div class="relative">
          <input id="password" v-model="password" name="password" :type="showPassword ? 'text' : 'password'" class="input pr-16" autocomplete="current-password" required />
          <button type="button" class="absolute inset-y-0 right-0 px-3 text-sm text-primary" :aria-pressed="showPassword" @click="showPassword = !showPassword">{{ showPassword ? 'Hide' : 'Show' }}</button>
        </div>
      </div>
      <div class="space-y-2">
        <label class="flex items-center gap-2 text-sm"><input v-model="stay" type="checkbox" class="w-4 h-4" /> Stay signed in on this device</label>
        <label class="flex items-center gap-2 text-sm"><input v-model="rememberEmail" type="checkbox" class="w-4 h-4" /> Remember my email</label>
      </div>
      <p v-if="error" class="text-sm text-red-600" role="alert">{{ error }}</p>
      <button type="submit" class="btn-primary w-full" :disabled="loading">
        {{ loading ? 'Signing in…' : 'Sign in' }}
      </button>
    </form>
    <div class="mt-6 text-center text-sm text-gray-600 space-y-2">
      <InstallApp class="text-left" />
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
import { getStaySignedIn, setStaySignedIn } from '@/utils/supabase'
import InstallApp from '@/components/InstallApp.vue'

const route = useRoute()
const router = useRouter()
const authStore = useAuthStore()

const EMAIL_KEY = 'ss-saved-email'
const savedEmail = (() => { try { return localStorage.getItem(EMAIL_KEY) ?? '' } catch { return '' } })()
const email = ref(savedEmail)
const rememberEmail = ref(true)
const stay = ref(getStaySignedIn())
const showPassword = ref(false)
const password = ref('')
const loading = ref(false)
const error = ref('')

async function submit() {
  error.value = ''
  loading.value = true
  try {
    setStaySignedIn(stay.value)
    await authStore.signIn(email.value.trim(), password.value)
    try { if (rememberEmail.value) localStorage.setItem(EMAIL_KEY, email.value.trim()); else localStorage.removeItem(EMAIL_KEY) } catch { /* storage blocked */ }
    const redirect = safeRedirect(route.query.redirect)
    await router.push(redirect ?? { name: defaultRouteName(authStore.userRole) })
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Sign in failed'
  } finally {
    loading.value = false
  }
}
</script>

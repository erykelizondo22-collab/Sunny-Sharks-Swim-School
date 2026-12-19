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
        <label class="flex items-center gap-2 text-sm"><input v-model="savePassword" type="checkbox" class="w-4 h-4" /> Save password on this device</label>
      </div>
      <p v-if="error" class="text-sm text-red-600" role="alert">{{ error }}</p>
      <button type="submit" class="btn-primary w-full" :disabled="loading">
        {{ loading ? 'Signing in…' : 'Sign in' }}
      </button>
    </form>
    <div class="mt-6 text-center text-sm text-gray-600 space-y-2">
      <InstallApp class="text-left" />
      <p><router-link to="/forgot-password" class="text-primary hover:underline">Forgot your password?</router-link></p>
      <p>New here? <router-link :to="{ name: 'register', query: typeof route.query.redirect === 'string' ? { redirect: route.query.redirect } : {} }" class="text-primary hover:underline font-medium">Create an account</router-link></p>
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

const email = ref('')
const savePassword = ref(true)
try { localStorage.removeItem('ss-saved-email') } catch { /* storage blocked */ }
const stay = ref(getStaySignedIn())
const showPassword = ref(false)
const password = ref('')
const loading = ref(false)
const error = ref('')

/** Hands the login to the phone's or browser's own password manager (never stored by this site). */
async function rememberPassword(id: string, pw: string) {
  try {
    const PC = (window as any).PasswordCredential
    if (PC && navigator.credentials?.store) await navigator.credentials.store(new PC({ id, password: pw, name: id }))
  } catch { /* the form's autofill prompt still offers to save it */ }
}

async function submit() {
  error.value = ''
  loading.value = true
  try {
    setStaySignedIn(stay.value)
    await authStore.signIn(email.value.trim(), password.value)
    if (savePassword.value) await rememberPassword(email.value.trim(), password.value)
    const redirect = safeRedirect(route.query.redirect)
    await router.push(redirect ?? { name: defaultRouteName(authStore.userRole) })
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Sign in failed'
  } finally {
    loading.value = false
  }
}
</script>

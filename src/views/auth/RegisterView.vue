<template>
  <div>
    <h1 class="text-2xl font-bold text-center mb-6">Create your account</h1>

    <div v-if="checkEmail" class="text-center space-y-3">
      <p class="text-gray-700">
        Almost there! We sent a confirmation link to <strong>{{ email }}</strong>.
        Click it, then sign in.
      </p>
      <router-link to="/login" class="btn-primary w-full">Go to sign in</router-link>
    </div>

    <form v-else class="space-y-4" @submit.prevent="submit">
      <div>
        <label class="label" for="full_name">Your name</label>
        <input id="full_name" v-model="fullName" type="text" class="input" autocomplete="name" required />
      </div>
      <div>
        <label class="label" for="phone">Phone (optional)</label>
        <input id="phone" v-model="phone" type="tel" class="input" autocomplete="tel" />
      </div>
      <div>
        <label class="label" for="email">Email</label>
        <input id="email" v-model="email" type="email" class="input" autocomplete="username" required />
      </div>
      <div>
        <label class="label" for="referral">Referral code (optional)</label>
        <input id="referral" v-model="referral" type="text" class="input uppercase" autocomplete="off" autocapitalize="characters" maxlength="12" placeholder="From a friend who uses Sunny Sharks" />
      </div>
      <div>
        <label class="label" for="password">Password</label>
        <input id="password" v-model="password" type="password" class="input" autocomplete="new-password" minlength="8" required />
        <p class="mt-1 text-xs text-gray-500">At least 8 characters.</p>
      </div>
      <p class="text-xs text-gray-500">By creating an account you agree to our <router-link to="/terms" class="underline" target="_blank">Terms</router-link> and <router-link to="/privacy" class="underline" target="_blank">Privacy Policy</router-link>.</p>
      <p v-if="error" class="text-sm text-red-600" role="alert">{{ error }}</p>
      <button type="submit" class="btn-primary w-full" :disabled="loading">
        {{ loading ? 'Creating account…' : 'Create account' }}
      </button>
    </form>

    <p v-if="!checkEmail" class="mt-6 text-center text-sm text-gray-600">
      Already have an account? <router-link :to="{ name: 'login', query: typeof route.query.redirect === 'string' ? { redirect: route.query.redirect } : {} }" class="text-primary hover:underline font-medium">Sign in</router-link>
    </p>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { defaultRouteName, safeRedirect } from '@/utils/routes'

const route = useRoute()
const router = useRouter()
const authStore = useAuthStore()

const fullName = ref('')
const phone = ref('')
const email = ref('')
const password = ref('')
const loading = ref(false)
const error = ref('')
const checkEmail = ref(false)
const referral = ref('')

const cleanCode = (v: string) => v.replace(/[^A-Za-z0-9]/g, '').toUpperCase().slice(0, 12)
onMounted(() => {
  const fromLink = typeof route.query.ref === 'string' ? cleanCode(route.query.ref) : ''
  let saved = ''
  try { saved = localStorage.getItem('ss_ref') ?? '' } catch { /* ignore */ }
  referral.value = fromLink || saved
})

async function submit() {
  error.value = ''
  loading.value = true
  try {
    const result = await authStore.signUp(email.value.trim(), password.value, {
      full_name: fullName.value.trim(),
      phone: phone.value.trim() || undefined,
      referral_code: cleanCode(referral.value) || undefined,
    })
    try { localStorage.removeItem('ss_ref') } catch { /* ignore */ }
    if (result.session) {
      const redirect = safeRedirect(route.query.redirect)
      await router.push(redirect ?? { name: defaultRouteName(authStore.userRole) })
    } else {
      // Email confirmation is enabled in Supabase: no session until they confirm
      checkEmail.value = true
    }
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not create account'
  } finally {
    loading.value = false
  }
}
</script>

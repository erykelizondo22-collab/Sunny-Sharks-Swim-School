<template>
  <div>
    <h1 class="text-2xl font-bold text-center mb-6">Choose a new password</h1>

    <p v-if="!authStore.isAuthenticated" class="text-center text-gray-700">
      This reset link is invalid or has expired.
      <router-link to="/forgot-password" class="text-primary hover:underline">Request a new one</router-link>.
    </p>

    <form v-else class="space-y-4" @submit.prevent="submit">
      <div>
        <label class="label" for="password">New password</label>
        <input id="password" v-model="password" type="password" class="input" autocomplete="new-password" minlength="8" required />
      </div>
      <p v-if="error" class="text-sm text-red-600" role="alert">{{ error }}</p>
      <button type="submit" class="btn-primary w-full" :disabled="loading">
        {{ loading ? 'Saving…' : 'Update password' }}
      </button>
    </form>
  </div>
</template>

<script setup lang="ts">
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { defaultRouteName } from '@/utils/routes'

const router = useRouter()
const authStore = useAuthStore()
const password = ref('')
const loading = ref(false)
const error = ref('')

async function submit() {
  error.value = ''
  loading.value = true
  try {
    const { error: err } = await supabase.auth.updateUser({ password: password.value })
    if (err) throw err
    await router.push({ name: defaultRouteName(authStore.userRole) })
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not update password'
  } finally {
    loading.value = false
  }
}
</script>

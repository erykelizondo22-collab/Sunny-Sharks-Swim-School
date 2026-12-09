<template>
  <div>
    <h1 class="text-2xl font-bold text-center mb-2">Reset your password</h1>
    <p class="text-center text-gray-600 mb-6 text-sm">Enter your email and we'll send you a reset link.</p>

    <p v-if="sent" class="text-center text-gray-700" role="status">
      If an account exists for that email, a reset link is on its way.
    </p>

    <form v-else class="space-y-4" @submit.prevent="submit">
      <div>
        <label class="label" for="email">Email</label>
        <input id="email" v-model="email" type="email" class="input" autocomplete="email" required />
      </div>
      <p v-if="error" class="text-sm text-red-600" role="alert">{{ error }}</p>
      <button type="submit" class="btn-primary w-full" :disabled="loading">
        {{ loading ? 'Sending…' : 'Send reset link' }}
      </button>
    </form>

    <p class="mt-6 text-center text-sm">
      <router-link to="/login" class="text-primary hover:underline">Back to sign in</router-link>
    </p>
  </div>
</template>

<script setup lang="ts">
import { ref } from 'vue'
import { supabase } from '@/utils/supabase'

const email = ref('')
const loading = ref(false)
const sent = ref(false)
const error = ref('')

async function submit() {
  error.value = ''
  loading.value = true
  try {
    const { error: err } = await supabase.auth.resetPasswordForEmail(email.value.trim(), {
      redirectTo: `${window.location.origin}/reset-password`,
    })
    if (err) throw err
    sent.value = true
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not send reset email'
  } finally {
    loading.value = false
  }
}
</script>

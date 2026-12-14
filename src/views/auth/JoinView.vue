<template>
  <div>
    <h1 class="text-2xl font-bold text-center mb-6">Join Sunny Sharks</h1>

    <p v-if="state === 'loading'" class="text-center text-gray-500">Checking your invite…</p>

    <div v-else-if="state === 'invalid'" class="text-center space-y-3">
      <p class="text-gray-700">This invite link is no longer valid. It may have been used already or expired.</p>
      <p class="text-gray-600 text-sm">Ask for a new link, or sign in if you already set up your account.</p>
      <router-link to="/login" class="btn-primary w-full">Go to sign in</router-link>
    </div>

    <form v-else class="space-y-4" @submit.prevent="submit">
      <p class="text-gray-700 text-center">Hi {{ firstName }}, set up your instructor account.</p>
      <div>
        <label class="label" for="j-name">Your name</label>
        <input id="j-name" v-model="fullName" type="text" class="input" autocomplete="name" required />
      </div>
      <div>
        <label class="label" for="j-phone">Mobile number</label>
        <input id="j-phone" v-model="phone" type="tel" class="input" autocomplete="tel" />
      </div>
      <div>
        <label class="label" for="j-email">Email (you will sign in with this)</label>
        <input id="j-email" v-model="email" type="email" class="input" autocomplete="username" required />
      </div>
      <div>
        <label class="label" for="j-pw">Choose a password</label>
        <input id="j-pw" v-model="password" type="password" class="input" autocomplete="new-password" minlength="10" required />
        <p class="mt-1 text-xs text-gray-500">At least 10 characters.</p>
      </div>
      <p v-if="error" class="text-sm text-red-600" role="alert">{{ error }}</p>
      <button type="submit" class="btn-primary w-full" :disabled="busy">{{ busy ? 'Setting up…' : 'Create my account' }}</button>
    </form>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { instructorInvite } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { defaultRouteName } from '@/utils/routes'

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const token = String(route.params.token ?? '')

const state = ref<'loading' | 'ready' | 'invalid'>('loading')
const fullName = ref('')
const phone = ref('')
const email = ref('')
const password = ref('')
const busy = ref(false)
const error = ref('')
const firstName = computed(() => fullName.value.trim().split(/\s+/)[0] || 'there')

onMounted(async () => {
  try {
    const res = await instructorInvite<{ valid: boolean; fullName?: string; phone?: string }>({ action: 'lookup', token })
    if (!res.valid) { state.value = 'invalid'; return }
    fullName.value = res.fullName ?? ''
    phone.value = res.phone ?? ''
    state.value = 'ready'
  } catch {
    state.value = 'invalid'
  }
})

async function submit() {
  error.value = ''
  busy.value = true
  try {
    await instructorInvite({ action: 'accept', token, fullName: fullName.value, phone: phone.value, email: email.value.trim(), password: password.value })
    // Sign out anyone already signed in on this device (for example the owner testing the link), then sign in as the new instructor
    await auth.signOut().catch(() => {})
    await auth.signIn(email.value.trim().toLowerCase(), password.value)
    await router.push({ name: defaultRouteName(auth.userRole) })
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not set up your account'
  } finally {
    busy.value = false
  }
}
</script>

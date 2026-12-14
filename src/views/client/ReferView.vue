<template>
  <div class="max-w-2xl">
    <h1 class="text-3xl font-bold">Refer a friend</h1>
    <p class="text-gray-600 mt-1">
      <template v-if="paused">Referral rewards are paused right now. Your code will still work when they come back.</template>
      <template v-else>Share your code. When a family you refer buys their first lesson, you get <strong>{{ lessonsText }}</strong> added to your account.</template>
    </p>

    <p v-if="error" class="text-red-600 mt-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500 mt-6">Loading…</p>

    <div v-else-if="info" class="space-y-6 mt-6">
      <div class="card p-6">
        <p class="text-sm text-gray-500">Your referral code</p>
        <p class="text-4xl font-bold tracking-widest text-primary mt-1" aria-label="Your referral code">{{ info.code }}</p>

        <label class="label mt-5" for="ref-link">Your link</label>
        <div class="flex gap-2">
          <input id="ref-link" :value="link" readonly class="input flex-1" @focus="($event.target as HTMLInputElement).select()" />
          <button type="button" class="btn-primary px-4" @click="copy(link, 'Link copied')">Copy</button>
        </div>

        <div class="flex flex-wrap gap-2 mt-4">
          <button type="button" class="btn-outline px-4 py-2 text-sm" @click="copy(message, 'Message copied')">Copy a message to send</button>
          <button v-if="canShare" type="button" class="btn-outline px-4 py-2 text-sm" @click="share">Share…</button>
        </div>
        <p v-if="notice" class="text-sm text-green-700 mt-3" role="status">{{ notice }}</p>
      </div>

      <div class="grid grid-cols-2 gap-4">
        <div class="card p-5">
          <p class="text-sm text-gray-500">Free lessons earned</p>
          <p class="text-3xl font-bold text-primary">{{ info.rewarded * info.reward_lessons }}</p>
          <p class="text-xs text-gray-500 mt-1">{{ info.rewarded }} {{ info.rewarded === 1 ? 'family' : 'families' }} signed up and booked</p>
        </div>
        <div class="card p-5">
          <p class="text-sm text-gray-500">Waiting on a first lesson</p>
          <p class="text-3xl font-bold">{{ info.pending }}</p>
          <p class="text-xs text-gray-500 mt-1">Signed up with your code</p>
        </div>
      </div>

      <div class="text-sm text-gray-600 space-y-1">
        <p><strong>How it works:</strong> your friend enters your code when they create their account. After they buy their first lesson or package, your free lesson shows up under <router-link to="/client/credits" class="text-primary hover:underline">Lesson Credits</router-link>.</p>
        <p>Each new family can be referred once, and referring someone in your own household doesn't count.</p>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { SITE_URL } from '@/utils/pageMeta'

interface ReferralInfo { code: string; reward_lessons: number; rewarded: number; pending: number }

const info = ref<ReferralInfo | null>(null)
const loading = ref(true)
const error = ref('')
const notice = ref('')

const paused = computed(() => !!info.value && info.value.reward_lessons <= 0)
const lessonsText = computed(() => {
  const n = info.value?.reward_lessons ?? 1
  return `${n} free ${n === 1 ? 'lesson' : 'lessons'}`
})
const link = computed(() => (info.value ? `${SITE_URL}/register?ref=${info.value.code}` : ''))
const message = computed(() => `I take private swim lessons with Sunny Sharks Swim School. They come to your pool and teach one-on-one. Sign up with my code ${info.value?.code} here: ${link.value}`)
const canShare = typeof navigator !== 'undefined' && typeof navigator.share === 'function'

async function copy(text: string, done: string) {
  notice.value = ''
  try {
    await navigator.clipboard.writeText(text)
    notice.value = done
  } catch {
    notice.value = 'Could not copy automatically. Press and hold the text to copy it.'
  }
}

async function share() {
  try { await navigator.share({ title: 'Sunny Sharks Swim School', text: message.value }) } catch { /* cancelled */ }
}

onMounted(async () => {
  const { data, error: err } = await supabase.rpc('get_my_referral')
  if (err) error.value = err.message
  else info.value = data as ReferralInfo
  loading.value = false
})
</script>

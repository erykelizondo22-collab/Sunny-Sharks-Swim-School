<template>
  <div>
    <form class="flex items-center gap-2 bg-white rounded-full p-1.5 pl-5 shadow-md shadow-primary-900/10 border border-primary-100 focus-within:ring-2 focus-within:ring-primary-500" novalidate @submit.prevent="check">
      <label for="zip-input" class="sr-only">{{ content.home.zip_heading }}</label>
      <input id="zip-input" v-model="zip" class="flex-1 min-w-0 bg-transparent border-0 outline-none text-text placeholder-gray-400 py-2.5" inputmode="numeric" autocomplete="postal-code"
        maxlength="5" placeholder="Your 5-digit ZIP code" aria-describedby="zip-result" @input="onInput" />
      <button class="btn-primary btn-pill px-6 py-2.5 shrink-0" :disabled="checking">{{ checking ? 'Checking…' : content.home.zip_button }}</button>
    </form>

    <div id="zip-result" class="mt-3" aria-live="polite">
      <p v-if="state === 'invalid'" class="text-yellow-800">Please enter a 5-digit ZIP code.</p>
      <p v-else-if="state === 'error'" class="text-red-700">We couldn’t check that right now. Please try again in a moment, or contact us.</p>

      <div v-else-if="state === 'served'" class="rounded-2xl border border-green-200 bg-green-50 p-4 text-left">
        <p class="font-semibold text-green-900">{{ servedMessage }}</p>
        <div class="mt-2 flex flex-wrap gap-x-5 gap-y-1">
          <router-link :to="{ path: '/save-my-spot', query: { zip } }" class="text-primary font-medium hover:underline">Save my spot, no payment</router-link>
          <router-link to="/packages" class="text-primary font-medium hover:underline">See lesson packages</router-link>
        </div>
      </div>

      <div v-else-if="state === 'not_served'" class="rounded-2xl border border-yellow-200 bg-yellow-50 p-4 text-left">
        <p class="text-yellow-900">{{ content.home.zip_not_served }}</p>
        <router-link :to="{ path: '/save-my-spot', query: { zip } }" class="inline-block mt-2 text-primary font-medium hover:underline">Ask us to let you know</router-link>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'

const store = useSiteConfigStore()
const content = computed(() => store.content)

const zip = ref('')
const state = ref<'idle' | 'invalid' | 'served' | 'not_served' | 'error'>('idle')
const matches = ref<string[]>([])
const checking = ref(false)

const servedMessage = computed(() => {
  const list = matches.value
  const area = list.length <= 1 ? list[0] ?? '' : `${list.slice(0, -1).join(', ')} and ${list[list.length - 1]}`
  return content.value.home.zip_served.replace('{area}', area)
})

// Keep digits only, and check automatically once five are typed
function onInput() {
  zip.value = zip.value.replace(/\D/g, '').slice(0, 5)
  if (zip.value.length === 5) check()
  else state.value = 'idle'
}

async function check() {
  const value = zip.value.trim()
  if (!/^\d{5}$/.test(value)) { state.value = 'invalid'; return }
  checking.value = true
  try {
    // Zones load once and are matched here, so repeat checks are instant
    const zones = store.zonesLoaded ? store.zones : await store.fetchZones()
    if (!store.zonesLoaded) { state.value = 'error'; return }
    matches.value = zones.filter((z) => z.zip_codes?.includes(value)).map((z) => z.display_name)
    state.value = matches.value.length ? 'served' : 'not_served'
  } catch {
    state.value = 'error'
  } finally {
    checking.value = false
  }
}

onMounted(() => { if (!store.zonesLoaded) store.fetchZones().catch(() => {}) })
</script>

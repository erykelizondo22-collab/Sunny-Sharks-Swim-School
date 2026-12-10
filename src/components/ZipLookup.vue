<template>
  <div class="max-w-xl mx-auto">
    <form class="flex flex-col sm:flex-row gap-3" novalidate @submit.prevent="check">
      <div class="flex-1">
        <label for="zip-input" class="sr-only">{{ content.home.zip_heading }}</label>
        <input id="zip-input" v-model="zip" class="input text-center sm:text-left" inputmode="numeric" autocomplete="postal-code"
          maxlength="5" placeholder="Enter your 5-digit ZIP code" aria-describedby="zip-result" @input="onInput" />
      </div>
      <button class="btn-primary px-8 py-3" :disabled="checking">{{ checking ? 'Checking…' : content.home.zip_button }}</button>
    </form>

    <div id="zip-result" class="mt-4 min-h-[1.5rem]" aria-live="polite">
      <p v-if="state === 'invalid'" class="text-yellow-800">Please enter a 5-digit ZIP code.</p>
      <p v-else-if="state === 'error'" class="text-red-700">We couldn’t check that right now. Please try again in a moment, or contact us.</p>

      <div v-else-if="state === 'served'" class="rounded-xl border border-green-200 bg-green-50 p-4 text-left">
        <p class="font-semibold text-green-900">{{ servedMessage }}</p>
        <router-link to="/packages" class="inline-block mt-2 text-primary font-medium hover:underline">See lesson packages →</router-link>
      </div>

      <div v-else-if="state === 'not_served'" class="rounded-xl border border-yellow-200 bg-yellow-50 p-4 text-left">
        <p class="text-yellow-900">{{ content.home.zip_not_served }}</p>
        <router-link to="/contact" class="inline-block mt-2 text-primary font-medium hover:underline">Contact us →</router-link>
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

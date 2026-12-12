<template>
  <!-- Phone layout: bottom tabs like an app -->
  <nav class="md:hidden fixed bottom-0 inset-x-0 z-40 bg-surface border-t border-gray-200" style="padding-bottom: env(safe-area-inset-bottom)" aria-label="Main">
    <ul class="grid grid-cols-5">
      <li v-for="it in nav.primary" :key="it.to">
        <router-link :to="it.to" class="flex flex-col items-center justify-center gap-0.5 py-2 text-[11px] font-medium" :class="isActive(it) ? 'text-primary' : 'text-gray-500'" :aria-current="isActive(it) ? 'page' : undefined">
          <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" :d="it.icon" /></svg>
          {{ it.label }}
        </router-link>
      </li>
      <li>
        <button type="button" class="w-full flex flex-col items-center justify-center gap-0.5 py-2 text-[11px] font-medium" :class="moreActive || open ? 'text-primary' : 'text-gray-500'" :aria-expanded="open" @click="open = !open">
          <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" :d="dots" /></svg>
          More
        </button>
      </li>
    </ul>
  </nav>
  <div v-if="open" class="md:hidden fixed inset-0 z-50" role="dialog" aria-modal="true" aria-label="More">
    <div class="absolute inset-0 bg-black/40" @click="open = false"></div>
    <div class="absolute bottom-0 inset-x-0 bg-surface rounded-t-2xl shadow-xl max-h-[80dvh] overflow-y-auto overscroll-contain" style="padding-bottom: calc(env(safe-area-inset-bottom) + 1rem)">
      <div class="flex items-center justify-between px-4 pt-4 pb-2">
        <p class="font-semibold">{{ userName }}</p>
        <button type="button" class="p-2 -mr-2 text-gray-500" aria-label="Close" @click="open = false">✕</button>
      </div>
      <ul class="px-2">
        <li v-for="it in nav.more" :key="it.to">
          <router-link :to="it.to" class="flex items-center gap-3 px-3 py-3 rounded-lg hover:bg-gray-50" :class="isActive(it) ? 'text-primary font-medium' : 'text-text'" @click="open = false">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" :d="it.icon" /></svg>
            {{ it.label }}
          </router-link>
        </li>
      </ul>
      <div class="px-4 pt-3 border-t border-gray-100 mt-2 space-y-3">
        <InstallApp />
        <button type="button" class="w-full text-left text-red-600 font-medium py-2" @click="$emit('sign-out')">Sign out</button>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import InstallApp from '@/components/InstallApp.vue'
import { NAV_ICONS, type NavItem, type NavSet } from '@/utils/nav'

const props = defineProps<{ nav: NavSet; userName?: string }>()
defineEmits<{ (e: 'sign-out'): void }>()
const route = useRoute()
const open = ref(false)
const dots = NAV_ICONS.dots
watch(() => route.fullPath, () => { open.value = false })

function isActive(it: NavItem): boolean {
  const [path, q] = it.to.split('?')
  if (route.path !== path) return false
  const tab = new URLSearchParams(q ?? '').get('tab')
  return tab ? (route.query.tab ?? 'draft') === tab : true
}
const moreActive = computed(() => props.nav.more.some(isActive))
</script>

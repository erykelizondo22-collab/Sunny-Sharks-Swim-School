<template>
  <!-- Computer layout: menu down the left side -->
  <aside class="hidden md:block w-60 shrink-0">
    <nav class="sticky top-20 max-h-[calc(100dvh-6rem)] overflow-y-auto overscroll-contain pr-2" aria-label="Main">
      <ul class="space-y-1">
        <li v-for="it in all" :key="it.to">
          <router-link :to="it.to" class="flex items-center gap-3 px-3 py-2 rounded-lg text-sm" :class="isActive(it) ? 'bg-primary/10 text-primary font-medium' : 'text-text hover:bg-gray-100'" :aria-current="isActive(it) ? 'page' : undefined">
            <svg class="w-5 h-5 shrink-0" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" :d="it.icon" /></svg>
            {{ it.label }}
          </router-link>
        </li>
      </ul>
      <div class="mt-4 pt-4 border-t border-gray-200 px-1"><InstallApp /></div>
    </nav>
  </aside>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { useRoute } from 'vue-router'
import InstallApp from '@/components/InstallApp.vue'
import type { NavItem, NavSet } from '@/utils/nav'

const props = defineProps<{ nav: NavSet }>()
const route = useRoute()
const all = computed(() => [...props.nav.primary.map((p) => (p.label === 'Home' ? { ...p, label: 'Dashboard' } : p)), ...props.nav.more])
function isActive(it: NavItem): boolean {
  const [path, q] = it.to.split('?')
  if (route.path !== path) return false
  const tab = new URLSearchParams(q ?? '').get('tab')
  return tab ? (route.query.tab ?? 'draft') === tab : true
}
</script>

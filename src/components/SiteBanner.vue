<template>
  <div v-if="banner.enabled && banner.text" :class="[toneClass, props.class]" class="text-center text-sm font-medium px-4 py-2" role="region" aria-label="Announcement">
    <span>{{ banner.text }}</span>
    <SmartLink v-if="banner.link_text && banner.link_url" :to="banner.link_url" class="underline ml-2 font-semibold">{{ banner.link_text }}</SmartLink>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import SmartLink from '@/components/SmartLink.vue'

// Owner-editable announcement banner, shown in every portal (public, client, instructor, owner, sign-in).
const props = defineProps<{ class?: string }>()
const store = useSiteConfigStore()
const banner = computed(() => store.content.banner)
const toneClass = computed(() => ({
  info: 'bg-primary-600 text-white',
  promo: 'bg-accent-600 text-white',
  warning: 'bg-yellow-100 text-yellow-900',
}[banner.value.tone] ?? 'bg-primary-600 text-white'))

onMounted(() => { store.fetchConfig().catch(() => {}) })
</script>

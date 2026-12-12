<template>
  <!-- Your uploaded logo (Owner > Media), or the default icon until you upload one. Used in every portal header and the sign-in page. -->
  <span class="inline-flex items-center gap-2">
    <img v-if="logo" :src="logo.url" :alt="logo.alt || ''" class="w-auto max-w-[12rem] object-contain" :style="{ height: size + 'px' }" />
    <svg v-else class="text-primary" :style="{ width: size + 'px', height: size + 'px' }" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
      <path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm0 18c-4.41 0-8-3.59-8-8s3.59-8 8-8 8 3.59 8 8-3.59 8-8 8zm-1-13h2v6h-2zm0 8h2v2h-2z"/>
    </svg>
    <span v-if="!logo || showName" class="font-heading font-bold text-text" :class="large ? 'text-2xl' : 'text-xl'">{{ name }}</span>
  </span>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'

const props = defineProps<{ large?: boolean }>()
const store = useSiteConfigStore()
const logo = computed(() => store.media.logo ?? null)
const name = computed(() => store.branding?.brand_name || 'Sunny Sharks')
const showName = computed(() => store.content?.nav?.show_name_with_logo !== false)
const size = computed(() => (props.large ? 48 : 32))
</script>

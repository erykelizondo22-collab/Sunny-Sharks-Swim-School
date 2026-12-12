<template>
  <!-- Your uploaded logo (Owner > Media), or the built-in Sunny Sharks mark (public/logo.svg) until you upload one. Used in every portal header and the sign-in page. -->
  <span class="inline-flex items-center gap-2">
    <img v-if="logo" :src="logo.url" :alt="logo.alt || ''" class="w-auto max-w-[12rem] object-contain" :style="{ height: size + 'px' }" />
    <img v-else src="/logo.svg" alt="" class="object-contain" :style="{ width: size + 'px', height: size + 'px' }" />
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
const size = computed(() => (props.large ? 56 : 36))
</script>

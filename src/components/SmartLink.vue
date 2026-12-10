<template>
  <a v-if="external" :href="href" :class="$attrs.class" :target="isHttp ? '_blank' : undefined" :rel="isHttp ? 'noopener noreferrer' : undefined"><slot /></a>
  <router-link v-else :to="href" :class="$attrs.class"><slot /></router-link>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { safeLink, isExternal } from '@/utils/content'

defineOptions({ inheritAttrs: false })
const props = defineProps<{ to: string }>()

// Owner-entered URLs are validated: only site paths, https, mailto and tel links pass.
const href = computed(() => safeLink(props.to) || '/')
const external = computed(() => isExternal(href.value))
const isHttp = computed(() => /^https:/i.test(href.value))
</script>

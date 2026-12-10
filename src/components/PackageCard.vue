<template>
  <div class="card flex flex-col p-8 relative" :class="pkg.id === 'pack_8' ? 'ring-2 ring-primary' : ''">
    <span v-if="pkg.id === 'pack_8'" class="badge-accent absolute top-4 right-4">Most popular</span>
    <h3 class="font-heading text-2xl font-bold text-text">{{ pkg.name }}</h3>
    <p class="mt-2 text-gray-600 min-h-[3rem]">{{ pkg.description }}</p>

    <div class="mt-6">
      <template v-if="isCustom">
        <p class="text-3xl font-bold text-text">Custom</p>
      </template>
      <template v-else>
        <p class="text-4xl font-bold text-text">{{ pkg.priceDisplay }}</p>
        <p class="text-sm text-gray-500">{{ perLesson }} per lesson · {{ pkg.lessonCount }} lessons<span v-if="pkg.id === 'group_8'"> · per family, up to 4 families</span></p>
      </template>
    </div>

    <ul class="mt-6 space-y-2 flex-1">
      <li v-for="feature in pkg.features" :key="feature" class="flex items-start gap-2 text-gray-700">
        <svg class="w-5 h-5 mt-0.5 text-primary shrink-0" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
          <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M5 13l4 4L19 7" />
        </svg>
        <span>{{ feature }}</span>
      </li>
    </ul>

    <router-link v-if="isCustom" to="/contact" class="btn-outline w-full mt-8">Contact us</router-link>
    <button v-else type="button" class="btn-primary w-full mt-8" @click="$emit('purchase', pkg)">{{ pkg.id === 'group_8' ? 'Start or join a group' : 'Buy now' }}</button>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue'

interface PackageItem {
  id: string
  name: string
  lessonCount: number
  priceCents: number
  priceDisplay: string
  description: string | null
  features: string[]
}

const props = defineProps<{ pkg: PackageItem }>()
defineEmits<{ (e: 'purchase', pkg: PackageItem): void }>()

const isCustom = computed(() => props.pkg.id === 'custom' || props.pkg.lessonCount === 0)
const perLesson = computed(() =>
  props.pkg.lessonCount > 0 ? `$${(props.pkg.priceCents / props.pkg.lessonCount / 100).toFixed(0)}` : ''
)
</script>

<template>
  <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-8">
    <article v-for="i in instructors" :key="i.id" class="card p-6 text-center">
      <div class="w-28 h-28 rounded-full overflow-hidden bg-primary-50 mx-auto mb-4 flex items-center justify-center">
        <img v-if="i.photo_path" :src="store.publicMediaUrl(i.photo_path)" :alt="i.full_name ?? 'Instructor'" class="w-full h-full object-cover" loading="lazy" />
        <span v-else class="text-3xl font-bold text-primary">{{ (i.full_name ?? '?').charAt(0) }}</span>
      </div>
      <h3 class="font-heading text-xl font-bold">{{ i.full_name }}</h3>
      <p v-if="i.public_title" class="text-sm text-primary font-medium">{{ i.public_title }}</p>
      <p v-if="i.fully_booked" class="mt-2"><span class="badge bg-accent-100 text-accent-800">Fully booked</span></p>
      <p v-if="i.bio" class="text-gray-600 mt-3 text-sm whitespace-pre-line">{{ i.bio }}</p>
      <div v-if="i.specialties?.length" class="flex flex-wrap gap-2 justify-center mt-4">
        <span v-for="s in i.specialties" :key="s" class="badge-primary">{{ s }}</span>
      </div>
    </article>
  </div>
</template>

<script setup lang="ts">
import { useSiteConfigStore, type PublicInstructor } from '@/stores/siteConfig'

defineProps<{ instructors: PublicInstructor[] }>()
const store = useSiteConfigStore()
</script>

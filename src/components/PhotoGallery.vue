<template>
  <div class="grid grid-cols-2 md:grid-cols-3 auto-rows-[10rem] sm:auto-rows-[14rem] lg:auto-rows-[17rem] gap-3 sm:gap-4">
    <img v-for="(p, i) in photos" :key="p.src" :src="p.src" :alt="p.alt" :width="p.w" :height="p.h" loading="lazy" decoding="async"
      class="w-full h-full object-cover rounded-2xl bg-primary-50" :class="i === 0 ? 'row-span-2' : ''" />
  </div>
</template>

<script setup lang="ts">
// Lesson photos shipped with the site (public/photos). The first one is the tall photo.
const photos = [
  { src: '/photos/lesson-high-five.jpg', w: 1079, h: 1438, alt: 'A swimmer and instructor high-fiving in the pool during a lesson' },
  { src: '/photos/lesson-home-pool.jpg', w: 1400, h: 1050, alt: 'An instructor helping a young swimmer practice kicking at the edge of a backyard pool' },
  { src: '/photos/lesson-hoop-jump.jpg', w: 1080, h: 810, alt: 'A child jumping in from the pool steps toward an instructor holding a hoop' },
  { src: '/photos/lesson-group.jpg', w: 1080, h: 806, alt: 'Instructors teaching a group of children in the shallow end' },
  { src: '/photos/lesson-splash.jpg', w: 1080, h: 806, alt: 'Two instructors guiding children as they kick and splash across the pool' },
]
</script>

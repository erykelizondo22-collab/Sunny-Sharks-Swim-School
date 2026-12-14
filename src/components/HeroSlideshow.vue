<template>
  <div class="absolute inset-0" role="group" aria-roledescription="carousel" aria-label="Photos from our swim lessons">
    <img
      v-for="(p, i) in photos"
      :key="p.src"
      :src="p.src"
      :alt="i === current ? p.alt : ''"
      :aria-hidden="i === current ? undefined : 'true'"
      :loading="i === 0 ? 'eager' : 'lazy'"
      decoding="async"
      class="absolute inset-0 w-full h-full object-cover transition-opacity duration-[2000ms] ease-in-out slide-img"
      :class="[i === current ? 'opacity-100 slide-active' : 'opacity-0']"
      :style="{ objectPosition: p.pos }"
    />
    <div class="absolute bottom-3 inset-x-0 flex justify-center gap-2" role="tablist" aria-label="Choose a photo">
      <button
        v-for="(p, i) in photos"
        :key="'d' + p.src"
        type="button"
        role="tab"
        :aria-selected="i === current"
        :aria-label="`Show photo ${i + 1} of ${photos.length}`"
        class="h-2 rounded-full transition-all"
        :class="i === current ? 'w-6 bg-white' : 'w-2 bg-white/60 hover:bg-white'"
        @click="go(i)"
      />
    </div>
  </div>
</template>

<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'

// Lesson photos shipped with the site (public/photos), shown one after another, slowly
const photos = [
  { src: '/photos/lesson-class.jpg', pos: '50% 35%', alt: 'Two instructors teaching a group of young swimmers sitting on the pool steps' },
  { src: '/photos/lesson-home-pool.jpg', pos: '50% 50%', alt: 'An instructor helping a young swimmer practice kicking at the edge of a backyard pool' },
  { src: '/photos/lesson-hoop-jump.jpg', pos: '45% 50%', alt: 'A child jumping in from the pool steps toward an instructor holding a hoop' },
  { src: '/photos/lesson-group.jpg', pos: '50% 50%', alt: 'Instructors teaching a group of children in the shallow end' },
  { src: '/photos/lesson-high-five.jpg', pos: '50% 30%', alt: 'A swimmer and instructor high-fiving in the pool during a lesson' },
  { src: '/photos/lesson-splash.jpg', pos: '50% 50%', alt: 'Two instructors guiding children as they kick and splash across the pool' },
]
const SECONDS_PER_PHOTO = 7
const current = ref(0)
let timer: number | undefined

function start() {
  stop()
  if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
  timer = window.setInterval(() => { current.value = (current.value + 1) % photos.length }, SECONDS_PER_PHOTO * 1000)
}
function stop() { if (timer) { window.clearInterval(timer); timer = undefined } }
function go(i: number) { current.value = i; start() }

onMounted(start)
onBeforeUnmount(stop)
</script>

<style scoped>
/* A very slow drift on the photo that is showing */
.slide-active { animation: hero-drift 9s ease-out forwards; }
@keyframes hero-drift { from { transform: scale(1); } to { transform: scale(1.06); } }
@media (prefers-reduced-motion: reduce) { .slide-active { animation: none; } }
</style>

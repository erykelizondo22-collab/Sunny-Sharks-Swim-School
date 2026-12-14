<template>
  <section v-if="reviews.length" class="py-16 bg-surface">
    <div class="container-app">
      <h2 class="font-heading text-3xl font-bold text-center mb-3">Photos from our families</h2>
      <p class="text-gray-600 text-center max-w-xl mx-auto mb-10">Shared by parents, with their permission.</p>
      <div class="columns-1 sm:columns-2 lg:columns-3 gap-6 [&>*]:mb-6">
        <figure v-for="r in reviews" :key="r.id" class="card overflow-hidden break-inside-avoid">
          <img :src="store.publicMediaUrl(r.public_path)" :alt="`Photo shared by ${r.display_name}`" class="w-full object-cover" loading="lazy" />
          <figcaption class="p-4">
            <p class="text-yellow-500 text-lg leading-none" :aria-label="`${r.rating} out of 5 stars`">{{ '★'.repeat(r.rating) }}<span class="text-gray-300">{{ '★'.repeat(5 - r.rating) }}</span></p>
            <p v-if="r.caption" class="text-gray-700 mt-2 text-sm whitespace-pre-line">{{ r.caption }}</p>
            <p class="text-gray-500 text-sm mt-2">{{ r.display_name }}</p>
          </figcaption>
        </figure>
      </div>
    </div>
  </section>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useSiteConfigStore } from '@/stores/siteConfig'

interface PublicReview { id: string; display_name: string; rating: number; caption: string | null; public_path: string }
const store = useSiteConfigStore()
const reviews = ref<PublicReview[]>([])
onMounted(async () => {
  const { data } = await supabase.rpc('get_public_reviews')
  reviews.value = (data ?? []) as PublicReview[]
})
</script>

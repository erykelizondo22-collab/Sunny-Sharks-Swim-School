<template>
  <template v-for="b in blocks" :key="b.id">
    <!-- Heading & text -->
    <section v-if="b.type === 'text'" class="py-16 bg-surface">
      <div class="container-app max-w-3xl" :class="b.align === 'center' ? 'text-center' : ''">
        <h2 v-if="b.heading" class="font-heading text-3xl font-bold mb-4">{{ b.heading }}</h2>
        <p v-for="(p, n) in paragraphs(b.body)" :key="n" class="text-gray-700 mb-4">{{ p }}</p>
        <SmartLink v-if="b.button_text && b.button_url" :to="b.button_url" class="btn-primary mt-2">{{ b.button_text }}</SmartLink>
      </div>
    </section>

    <!-- Image + text -->
    <section v-else-if="b.type === 'image_text'" class="py-16 bg-gray-50">
      <div class="container-app grid md:grid-cols-2 gap-12 items-center">
        <div :class="b.side === 'left' ? 'md:order-2' : ''">
          <h2 v-if="b.heading" class="font-heading text-3xl font-bold mb-4">{{ b.heading }}</h2>
          <p v-for="(p, n) in paragraphs(b.body)" :key="n" class="text-gray-700 mb-4">{{ p }}</p>
          <SmartLink v-if="b.button_text && b.button_url" :to="b.button_url" class="btn-primary mt-2">{{ b.button_text }}</SmartLink>
        </div>
        <div class="rounded-2xl overflow-hidden bg-primary-50 aspect-[4/3] flex items-center justify-center" :class="b.side === 'left' ? 'md:order-1' : ''">
          <img v-if="b.image" :src="siteImageUrl(b.image)" :alt="b.alt" class="w-full h-full object-cover" loading="lazy" />
        </div>
      </div>
    </section>

    <!-- Cards -->
    <section v-else-if="b.type === 'cards'" class="py-16 bg-surface">
      <div class="container-app">
        <div v-if="b.heading || b.body" class="text-center mb-10 max-w-2xl mx-auto">
          <h2 v-if="b.heading" class="font-heading text-3xl font-bold mb-3">{{ b.heading }}</h2>
          <p v-if="b.body" class="text-gray-600">{{ b.body }}</p>
        </div>
        <div class="grid gap-6 sm:grid-cols-2 lg:grid-cols-3">
          <div v-for="(it, n) in b.items" :key="n" class="card p-6">
            <h3 class="font-heading text-xl font-bold mb-2">{{ it.title }}</h3>
            <p class="text-gray-600 whitespace-pre-line">{{ it.body }}</p>
          </div>
        </div>
      </div>
    </section>

    <!-- Call to action -->
    <section v-else-if="b.type === 'cta'" class="py-16" :class="b.tone === 'light' ? 'bg-primary-50' : 'bg-primary text-white'">
      <div class="container-app text-center max-w-3xl">
        <h2 class="font-heading text-3xl font-bold mb-3" :class="b.tone === 'light' ? '' : '!text-white'">{{ b.heading }}</h2>
        <p v-if="b.body" class="mb-6" :class="b.tone === 'light' ? 'text-gray-600' : 'text-primary-100'">{{ b.body }}</p>
        <SmartLink v-if="b.button_text && b.button_url" :to="b.button_url" :class="b.tone === 'light' ? 'btn-primary' : 'bg-white text-primary px-8 py-3 rounded-lg font-semibold inline-block hover:bg-primary-50'">{{ b.button_text }}</SmartLink>
      </div>
    </section>

    <!-- Gallery -->
    <section v-else-if="b.type === 'gallery' && b.images.length" class="py-16 bg-surface">
      <div class="container-app">
        <h2 v-if="b.heading" class="font-heading text-3xl font-bold text-center mb-8">{{ b.heading }}</h2>
        <div class="grid gap-4 grid-cols-2 md:grid-cols-3">
          <img v-for="(im, n) in b.images" :key="n" :src="siteImageUrl(im.path)" :alt="im.alt" class="w-full aspect-square object-cover rounded-xl" loading="lazy" />
        </div>
      </div>
    </section>
  </template>
</template>

<script setup lang="ts">
import { paragraphs, type Block } from '@/utils/content'
import { siteImageUrl } from '@/utils/media'
import SmartLink from '@/components/SmartLink.vue'

defineProps<{ blocks: Block[] }>()
</script>

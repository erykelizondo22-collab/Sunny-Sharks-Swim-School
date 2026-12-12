<template>
  <div v-if="!installed" class="text-sm">
    <button v-if="canPromptInstall" type="button" class="btn-primary w-full" @click="install">Install the app</button>
    <div v-else-if="ios">
      <p class="font-medium text-text">Add this to your home screen</p>
      <p class="text-gray-600">In Safari tap the Share button, then “Add to Home Screen”. It opens like an app.</p>
    </div>
    <p v-else class="text-gray-600">To install: open your browser menu and choose “Install app” or “Add to Home screen”.</p>
  </div>
  <p v-else class="text-sm text-gray-500">App installed ✓</p>
</template>

<script setup lang="ts">
import { canPromptInstall, installed, isIOS, promptInstall } from '@/utils/pwa'
const ios = isIOS()
async function install() { await promptInstall() }
</script>

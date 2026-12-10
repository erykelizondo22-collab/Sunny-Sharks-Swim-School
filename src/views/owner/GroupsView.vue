<template>
  <div>
    <h1 class="text-3xl font-bold mb-1">Group lessons</h1>
    <p class="text-gray-600 mb-6">Self-formed groups and who has paid their share. Schedule sessions from Lessons or Routes once a group is paid.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!groups.length" class="text-gray-600">No groups yet.</p>
    <ul class="space-y-4">
      <li v-for="g in groups" :key="g.id" class="card p-5">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h2 class="font-semibold text-lg">{{ g.name }}</h2>
          <span :class="paidCount(g) === g.groupSize ? 'badge-success' : 'badge-warning'">{{ paidCount(g) }} of {{ g.groupSize }} paid</span>
        </div>
        <p class="text-sm text-gray-500">Code {{ g.inviteCode }} · {{ g.members.length }} of {{ g.groupSize }} spots filled</p>
        <ul class="mt-3 divide-y">
          <li v-for="m in g.members" :key="m.clientId" class="py-2 flex items-center justify-between gap-3">
            <span>{{ m.name }} <span class="text-gray-500 text-sm">{{ m.email }}</span></span>
            <span :class="m.paid ? 'badge-success' : 'badge-warning'">{{ m.paid ? 'Paid' : 'Unpaid' }}</span>
          </li>
        </ul>
      </li>
    </ul>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
const groups = ref<any[]>([])
const loading = ref(true)
const error = ref('')
const paidCount = (g: any) => g.members.filter((m: any) => m.paid).length
onMounted(async () => {
  const { data, error: e } = await supabase.rpc('owner_lesson_groups')
  if (e) error.value = e.message
  groups.value = (data as any[]) ?? []
  loading.value = false
})
</script>

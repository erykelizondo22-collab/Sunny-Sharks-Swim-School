<template>
  <router-link v-if="needed.length" to="/instructor/availability" class="block mb-4 p-4 rounded-lg" :class="late ? 'bg-red-50 text-red-700' : 'bg-yellow-50 text-yellow-800'">
    <strong>Please send your availability for {{ needed.map(monthLabel).join(' and ') }}.</strong>
    <span class="block text-sm">{{ late ? 'It’s past the due date, so please do it today.' : `It’s due ${dayText(dueDate(needed[0]))}.` }} Tap here to fill it in.</span>
  </router-link>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { todayET } from '@/utils/format'
import { dayText, dueDate, monthLabel, nextMonths } from '@/utils/availability'

const sent = ref<string[]>([])
const loaded = ref(false)
// Ask about the next two months (the one that is due soonest first)
const upcoming = nextMonths(2)
const needed = computed(() => (loaded.value ? upcoming.filter((m) => !sent.value.includes(m) && dueDate(m) <= addSoon()) : []))
const late = computed(() => needed.value.length > 0 && dueDate(needed.value[0]) < todayET())
// Start nagging 2 weeks before the due date
const addSoon = () => { const d = new Date(`${todayET()}T12:00:00Z`); d.setUTCDate(d.getUTCDate() + 14); return d.toISOString().slice(0, 10) }

onMounted(async () => {
  try {
    const { data } = await supabase.from('instructor_availability_months').select('month').in('month', upcoming)
    sent.value = (data ?? []).map((x: any) => String(x.month).slice(0, 10))
  } catch { /* the banner is only a reminder */ }
  loaded.value = true
})
</script>

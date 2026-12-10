<template>
  <section class="card p-5">
    <div class="flex flex-wrap items-start justify-between gap-3 mb-4">
      <div>
        <h3 class="font-semibold">{{ plan.workerName }} <span class="text-sm text-gray-500 font-normal">· {{ plan.jobs.length }} lesson{{ plan.jobs.length === 1 ? '' : 's' }}</span></h3>
        <p v-if="showDate" class="text-sm text-gray-500">{{ dayLabel }}</p>
      </div>
      <a v-if="mapsUrl" :href="mapsUrl" target="_blank" rel="noopener noreferrer" class="btn-outline px-3 py-1.5 text-sm">Open route in Google Maps ↗</a>
    </div>

    <ol class="space-y-0">
      <template v-for="(j, n) in plan.jobs" :key="j.id">
        <li v-if="n > 0 && plan.legs[n - 1]" class="ml-3 pl-5 border-l-2 border-dashed py-2 text-sm" :class="plan.legs[n - 1].ok ? 'border-gray-200 text-gray-500' : 'border-red-300 text-red-700'">
          🚗 {{ Math.round(plan.legs[n - 1].minutes) }} min drive · {{ plan.legs[n - 1].miles.toFixed(1) }} mi
          <span v-if="plan.legs[n - 1].ok"> · {{ Math.max(0, Math.round(plan.legs[n - 1].gapMinutes - plan.legs[n - 1].minutes)) }} min to spare</span>
          <strong v-else> · not enough time: needs {{ Math.round(plan.legs[n - 1].neededMinutes) }} min, has {{ Math.round(plan.legs[n - 1].gapMinutes) }}</strong>
        </li>
        <li class="flex gap-3 items-start">
          <span class="mt-1 w-7 h-7 shrink-0 rounded-full bg-primary/10 text-primary text-sm font-semibold flex items-center justify-center">{{ n + 1 }}</span>
          <div class="pb-1">
            <p class="font-medium">{{ fmtTime(new Date(j.start).toISOString()) }} – {{ fmtTime(new Date(j.end).toISOString()) }} · {{ j.swimmer }}</p>
            <p class="text-sm text-gray-600">{{ j.addressText }} <span class="badge-primary ml-1">{{ zoneName(j.zoneId) }}</span></p>
            <p v-if="showMoney" class="text-xs text-gray-400">{{ j.client }}</p>
          </div>
        </li>
      </template>
    </ol>

    <dl class="mt-4 pt-4 border-t border-gray-100 grid grid-cols-2 sm:grid-cols-4 gap-3 text-sm">
      <div><dt class="text-gray-500">Teaching</dt><dd class="font-semibold">{{ hours(plan.stats.teachMinutes) }}</dd></div>
      <div><dt class="text-gray-500">Driving</dt><dd class="font-semibold">{{ Math.round(plan.stats.driveMinutes) }} min · {{ plan.stats.miles.toFixed(1) }} mi</dd></div>
      <div><dt class="text-gray-500">Waiting between</dt><dd class="font-semibold">{{ Math.round(plan.stats.idleMinutes) }} min</dd></div>
      <div><dt class="text-gray-500">Time used teaching</dt><dd class="font-semibold">{{ Math.round(plan.stats.utilization * 100) }}%</dd></div>
      <template v-if="showMoney">
        <div><dt class="text-gray-500">Revenue</dt><dd class="font-semibold">{{ money(plan.stats.revenueCents) }}</dd></div>
        <div><dt class="text-gray-500">Instructor pay</dt><dd class="font-semibold">{{ money(plan.stats.wageCents) }}</dd></div>
        <div><dt class="text-gray-500">Est. mileage</dt><dd class="font-semibold">{{ money(plan.stats.mileageCents) }}</dd></div>
        <div><dt class="text-gray-500">Est. margin</dt><dd class="font-semibold" :class="margin < 0 ? 'text-red-600' : 'text-green-700'">{{ money(margin) }}</dd></div>
      </template>
      <template v-else>
        <div><dt class="text-gray-500">Lesson pay (before taxes)</dt><dd class="font-semibold">{{ money(plan.stats.wageCents) }}</dd></div>
        <div><dt class="text-gray-500">Est. mileage reimbursement</dt><dd class="font-semibold">{{ money(plan.stats.mileageCents) }}</dd></div>
      </template>
    </dl>
  </section>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import type { DayPlan } from '@/utils/planData'
import { mapsRouteUrl } from '@/utils/routing'
import { fmtTime, money } from '@/utils/format'

const props = withDefaults(defineProps<{ plan: DayPlan; showMoney?: boolean; showDate?: boolean; zoneName: (id: string) => string }>(), { showMoney: false, showDate: false })

const mapsUrl = computed(() => mapsRouteUrl(props.plan.jobs.map((j) => j.mapsAddress)))
const margin = computed(() => props.plan.stats.revenueCents - props.plan.stats.wageCents - props.plan.stats.mileageCents)
const dayLabel = computed(() => new Date(`${props.plan.date}T12:00:00`).toLocaleDateString('en-US', { weekday: 'long', month: 'short', day: 'numeric' }))
const hours = (m: number) => `${Math.floor(m / 60)}h ${String(Math.round(m % 60)).padStart(2, '0')}m`
</script>

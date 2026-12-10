<template>
  <div class="grid md:grid-cols-2 gap-6">
    <dl class="space-y-2 text-sm">
      <div class="flex justify-between"><dt class="text-gray-600">Lesson pay</dt><dd>{{ money(wages) }}</dd></div>
      <div v-if="mileage" class="flex justify-between"><dt class="text-gray-600">Mileage reimbursement</dt><dd>{{ money(mileage) }}</dd></div>
      <div v-if="adjustments" class="flex justify-between"><dt class="text-gray-600">Bonuses / adjustments</dt><dd>{{ money(adjustments) }}</dd></div>
      <div class="flex justify-between border-t border-gray-200 pt-2 font-semibold"><dt>Total before taxes</dt><dd>{{ money(est.grossCents) }}</dd></div>
      <template v-if="contractor">
        <div class="flex justify-between"><dt class="text-gray-600">Nothing is withheld, so you’re paid</dt><dd class="font-semibold">{{ money(est.netPaidCents) }}</dd></div>
      </template>
      <template v-else>
        <div v-for="l in est.lines" :key="l.key" class="flex justify-between text-gray-600"><dt>− {{ l.label }}</dt><dd>{{ money(l.cents) }}</dd></div>
        <div class="flex justify-between border-t border-gray-200 pt-2 font-semibold"><dt>You’ll be paid (after taxes)</dt><dd>{{ money(est.netPaidCents) }}</dd></div>
      </template>
    </dl>
    <div v-if="contractor" class="rounded-lg bg-gray-50 p-4 text-sm">
      <p class="font-medium mb-2">Estimated taxes to set aside</p>
      <ul class="space-y-1 text-gray-600">
        <li v-for="l in est.lines" :key="l.key" class="flex justify-between"><span>{{ l.label }}</span><span>{{ money(l.cents) }}</span></li>
      </ul>
      <p class="flex justify-between font-semibold mt-3 pt-2 border-t border-gray-200"><span>Total set aside</span><span>{{ money(est.setAsideCents) }}</span></p>
      <p class="flex justify-between font-semibold mt-1 text-green-700"><span>Left for you after taxes</span><span>{{ money(est.takeHomeCents) }}</span></p>
    </div>
    <div v-else class="rounded-lg bg-gray-50 p-4 text-sm">
      <p class="font-medium mb-1">Take-home</p>
      <p class="text-3xl font-bold text-green-700">{{ money(est.netPaidCents) }}</p>
      <p class="text-gray-600 mt-1">Taxes withheld: {{ money(est.withheldCents) }}</p>
    </div>
  </div>
</template>

<script setup lang="ts">
import { money } from '@/utils/format'
import type { PayEstimate } from '@/utils/payroll'

defineProps<{ est: PayEstimate; wages: number; mileage: number; adjustments: number; contractor: boolean }>()
</script>

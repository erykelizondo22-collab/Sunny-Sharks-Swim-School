<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Revenue &amp; Margin</h1>
        <p class="text-gray-600">Predicted margin for booked lessons, plus what each instructor earned and your actual margin on completed lessons.</p>
      </div>
      <button type="button" class="btn-outline px-4 py-2" :disabled="!store.instructorSummaries.length" @click="exportCsv">Download CSV</button>
    </div>

    <PredictedMargin />

    <h2 class="text-xl font-semibold mb-3">Completed lessons</h2>
    <div class="flex flex-wrap items-end gap-3 mb-6">
      <div class="flex gap-2">
        <button v-for="p in presets" :key="p.id" type="button" class="px-4 py-2 rounded-lg border text-sm font-medium"
          :class="preset === p.id ? 'bg-primary text-white border-primary' : 'bg-white text-text border-gray-300 hover:bg-gray-50'" @click="usePreset(p.id)">{{ p.label }}</button>
      </div>
      <div><label class="label" for="p-from">From</label><input id="p-from" v-model="start" type="date" class="input" /></div>
      <div><label class="label" for="p-to">To</label><input id="p-to" v-model="end" type="date" class="input" /></div>
      <button type="button" class="btn-primary px-5 py-3" @click="custom">Apply</button>
    </div>

    <p v-if="store.error" class="text-red-600 mb-4" role="alert">{{ store.error }}</p>
    <p v-if="store.loading" class="text-gray-500">Loading…</p>

    <template v-if="store.payouts">
      <div class="grid sm:grid-cols-2 lg:grid-cols-5 gap-4 mb-8">
        <div class="card p-5"><p class="text-sm text-gray-500">Lessons completed</p><p class="text-3xl font-bold mt-1">{{ store.totalLessons }}</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Revenue</p><p class="text-3xl font-bold mt-1">{{ money(store.totalRevenue) }}</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Card fees (Stripe)</p><p class="text-3xl font-bold mt-1">{{ money(store.totalCardFees) }}</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Instructor pay + mileage</p><p class="text-3xl font-bold mt-1">{{ money(store.totalInstructorPay + store.totalMileagePay) }}</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Net margin</p><p class="text-3xl font-bold mt-1" :class="store.netMargin < 0 ? 'text-red-600' : 'text-green-700'">{{ money(store.netMargin) }}</p></div>
      </div>

      <p v-if="!store.instructorSummaries.length" class="text-gray-600">No completed, weather-held or no-show lessons in this period.</p>
      <div v-else class="card overflow-x-auto">
        <table class="w-full text-sm">
          <thead class="bg-gray-50 text-left text-gray-600">
            <tr><th class="p-3">Instructor</th><th class="p-3 text-right">Completed</th><th class="p-3 text-right">Weather</th><th class="p-3 text-right">No-shows</th><th class="p-3 text-right">Lesson pay</th><th class="p-3 text-right">Miles</th><th class="p-3 text-right">Mileage pay</th><th class="p-3 text-right">Total owed</th></tr>
          </thead>
          <tbody>
            <tr v-for="i in store.instructorSummaries" :key="i.instructorId" class="border-t border-gray-100">
              <td class="p-3 font-medium">{{ i.instructorName }}</td>
              <td class="p-3 text-right">{{ i.lessonsCompleted }}</td>
              <td class="p-3 text-right">{{ i.weatherHolds }}</td>
              <td class="p-3 text-right">{{ i.noShows }}</td>
              <td class="p-3 text-right">{{ money(i.totalInstructorPay) }}</td>
              <td class="p-3 text-right">{{ i.totalMileageMiles.toFixed(1) }}</td>
              <td class="p-3 text-right">{{ money(i.totalMileagePay) }}</td>
              <td class="p-3 text-right font-semibold">{{ money(i.totalInstructorPay + i.totalMileagePay) }}</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p class="text-xs text-gray-500 mt-3">Revenue per lesson is the package price divided by the number of lessons in it. Card fees are Stripe’s 2.9% + 30¢ on each package paid online, spread across its lessons; packages you add by hand carry no card fee. Free lessons count as $0 revenue but still cost instructor pay. A package marked not paid still counts as revenue, because the lesson was delivered and you are owed the money. Net margin = revenue − card fees − instructor pay − mileage.</p>
    </template>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useOwnerStore } from '@/stores/owner'
import PredictedMargin from '@/components/PredictedMargin.vue'
import { addDays, money, todayET } from '@/utils/format'

const store = useOwnerStore()
const presets = [{ id: 'week', label: '7 days' }, { id: 'month', label: '30 days' }, { id: 'quarter', label: '90 days' }, { id: 'year', label: '1 year' }] as const
const preset = ref<string>('month')
const end = ref(todayET())
const start = ref(addDays(todayET(), -30))

async function run() { await store.fetchPayouts(start.value, end.value).catch(() => {}) }
function usePreset(id: (typeof presets)[number]['id']) {
  preset.value = id
  const days = { week: 7, month: 30, quarter: 90, year: 365 }[id]
  end.value = todayET(); start.value = addDays(end.value, -days)
  run()
}
function custom() {
  if (start.value > end.value) { store.error = 'The start date must be before the end date.'; return }
  preset.value = ''; run()
}

function exportCsv() {
  const rows = [['Instructor', 'Completed', 'Weather holds', 'No-shows', 'Lesson pay', 'Miles', 'Mileage pay', 'Total owed']]
  for (const i of store.instructorSummaries) {
    rows.push([i.instructorName, String(i.lessonsCompleted), String(i.weatherHolds), String(i.noShows),
      (i.totalInstructorPay / 100).toFixed(2), i.totalMileageMiles.toFixed(1), (i.totalMileagePay / 100).toFixed(2), ((i.totalInstructorPay + i.totalMileagePay) / 100).toFixed(2)])
  }
  // Quote every cell and neutralise spreadsheet formulas in names
  const csv = rows.map((r) => r.map((c) => `"${(/^[=+\-@]/.test(c) ? `'${c}` : c).replace(/"/g, '""')}"`).join(',')).join('\n')
  const a = document.createElement('a')
  a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv' }))
  a.download = `payouts-${start.value}-to-${end.value}.csv`
  a.click()
  URL.revokeObjectURL(a.href)
}

onMounted(run)
</script>

<template>
  <div>
    <h1 class="text-3xl font-bold mb-2">Referrals</h1>
    <p class="text-gray-600 max-w-2xl mb-6">
      A family gets a free lesson when someone they refer buys their first lesson or package. The credit is added automatically. Referrals you void never get a reward.
    </p>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>

    <form class="card p-5 mb-6 flex flex-wrap items-end gap-3" @submit.prevent="saveReward">
      <div>
        <label class="label" for="reward">Free lessons per referral</label>
        <input id="reward" v-model.number="reward" type="number" min="0" max="10" step="1" class="input w-32" />
      </div>
      <button class="btn-primary px-5 py-3" :disabled="saving">{{ saving ? 'Saving…' : 'Save' }}</button>
      <p class="text-sm text-gray-500 basis-full">Set to 0 to pause the program. Referrals keep being recorded, and families who already signed up get their reward if you turn it back on before they buy.</p>
    </form>

    <div class="grid grid-cols-3 gap-4 mb-6 max-w-xl">
      <div class="card p-4"><p class="text-sm text-gray-500">Waiting</p><p class="text-2xl font-bold">{{ count('pending') }}</p></div>
      <div class="card p-4"><p class="text-sm text-gray-500">Rewarded</p><p class="text-2xl font-bold text-primary">{{ count('rewarded') }}</p></div>
      <div class="card p-4"><p class="text-sm text-gray-500">Voided</p><p class="text-2xl font-bold">{{ count('void') }}</p></div>
    </div>

    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!rows.length" class="text-gray-600">No referrals yet. Clients find their code under “Refer a Friend” in their portal.</p>

    <div v-else class="card overflow-x-auto">
      <table class="w-full text-sm">
        <thead>
          <tr class="text-left text-gray-500 border-b border-gray-100">
            <th class="px-4 py-3 font-medium">Referred by</th>
            <th class="px-4 py-3 font-medium">New family</th>
            <th class="px-4 py-3 font-medium">Signed up</th>
            <th class="px-4 py-3 font-medium">Status</th>
            <th class="px-4 py-3 font-medium"><span class="sr-only">Actions</span></th>
          </tr>
        </thead>
        <tbody class="divide-y divide-gray-100">
          <tr v-for="r in rows" :key="r.id">
            <td class="px-4 py-3"><p class="font-medium">{{ r.referrer?.full_name || 'No name' }}</p><p class="text-gray-500">{{ r.referrer?.email }}</p></td>
            <td class="px-4 py-3"><p class="font-medium">{{ r.referred?.full_name || 'No name' }}</p><p class="text-gray-500">{{ r.referred?.email }}</p></td>
            <td class="px-4 py-3 whitespace-nowrap">{{ fmtDate(r.created_at) }}</td>
            <td class="px-4 py-3 whitespace-nowrap">
              <span v-if="r.status === 'rewarded'" class="badge-success">Rewarded {{ fmtDate(r.rewarded_at) }}</span>
              <span v-else-if="r.status === 'pending'" class="badge-warning">Waiting for first purchase</span>
              <span v-else class="badge-danger">Voided</span>
            </td>
            <td class="px-4 py-3 text-right">
              <button v-if="r.status === 'pending'" type="button" class="btn-outline px-3 py-1.5 text-sm" :disabled="busy === r.id" @click="voidRef(r)">Void</button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { fmtDate } from '@/utils/format'

const rows = ref<any[]>([])
const loading = ref(true)
const error = ref('')
const notice = ref('')
const reward = ref(1)
const saving = ref(false)
const busy = ref('')

const count = (status: string) => rows.value.filter((r) => r.status === status).length

async function load() {
  const [list, setting] = await Promise.all([
    supabase
      .from('referrals')
      .select('id, status, created_at, rewarded_at, referrer:profiles!referrals_referrer_id_fkey(full_name, email), referred:profiles!referrals_referred_id_fkey(full_name, email)')
      .order('created_at', { ascending: false }),
    supabase.from('app_settings').select('value').eq('key', 'referral_reward_lessons').maybeSingle(),
  ])
  if (list.error) error.value = list.error.message
  rows.value = list.data ?? []
  const n = Number(setting.data?.value)
  reward.value = Number.isInteger(n) ? n : 1
  loading.value = false
}

async function saveReward() {
  error.value = ''
  notice.value = ''
  const n = Math.round(Number(reward.value))
  if (!Number.isFinite(n) || n < 0 || n > 10) { error.value = 'Enter a whole number from 0 to 10.'; return }
  saving.value = true
  const { error: err } = await supabase.from('app_settings').upsert({ key: 'referral_reward_lessons', value: n }, { onConflict: 'key' })
  saving.value = false
  if (err) error.value = err.message
  else notice.value = n === 0 ? 'Referral rewards are paused.' : `Saved. A referral now earns ${n} free ${n === 1 ? 'lesson' : 'lessons'}.`
}

async function voidRef(r: any) {
  if (!window.confirm(`Void the referral from ${r.referrer?.full_name || r.referrer?.email} for ${r.referred?.full_name || r.referred?.email}? They will not get a free lesson for it.`)) return
  error.value = ''
  notice.value = ''
  busy.value = r.id
  const { error: err } = await supabase.rpc('owner_void_referral', { p_id: r.id })
  busy.value = ''
  if (err) { error.value = err.message; return }
  notice.value = 'Referral voided.'
  await load()
}

onMounted(load)
</script>

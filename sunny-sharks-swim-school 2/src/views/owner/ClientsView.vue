<template>
  <div>
    <h1 class="text-3xl font-bold mb-2">Clients</h1>
    <p class="text-gray-600 mb-6">Everyone with a parent account, their swimmers and lesson credits.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>

    <div class="grid lg:grid-cols-3 gap-6">
      <div class="lg:col-span-1">
        <label class="label" for="q">Search</label>
        <input id="q" v-model="query" class="input mb-4" placeholder="Name or email" />
        <p v-if="loading" class="text-gray-500">Loading…</p>
        <ul class="card divide-y divide-gray-100 max-h-[70vh] overflow-y-auto">
          <li v-for="c in filtered" :key="c.id">
            <button type="button" class="w-full text-left px-4 py-3 hover:bg-gray-50" :class="selected?.id === c.id ? 'bg-primary-50' : ''" @click="select(c)">
              <p class="font-medium">{{ c.full_name || 'No name' }}</p>
              <p class="text-sm text-gray-500">{{ c.email }}</p>
            </button>
          </li>
          <li v-if="!filtered.length && !loading" class="px-4 py-6 text-gray-500 text-sm">No clients found.</li>
        </ul>
      </div>

      <div class="lg:col-span-2">
        <div v-if="!selected" class="card p-8 text-gray-500">Select a client to see details.</div>
        <div v-else class="space-y-6">
          <div class="card p-6">
            <h2 class="text-xl font-semibold">{{ selected.full_name || 'No name' }}</h2>
            <p class="text-sm text-gray-600">{{ selected.email }}<span v-if="selected.phone"> · {{ selected.phone }}</span></p>
            <p class="text-sm text-gray-500 mt-1">Joined {{ fmtDate(selected.created_at) }}</p>
          </div>

          <div class="card p-6">
            <h3 class="font-semibold mb-3">Swimmers</h3>
            <p v-if="!detail.swimmers.length" class="text-gray-500 text-sm">None added.</p>
            <ul class="space-y-1 text-sm">
              <li v-for="s in detail.swimmers" :key="s.id">{{ s.nickname }} · {{ s.age_group }} · {{ label(s.skill_level) }}<span v-if="!s.is_active" class="text-gray-400"> (archived)</span></li>
            </ul>
          </div>

          <div class="card p-6">
            <h3 class="font-semibold mb-3">Lesson credits</h3>
            <p v-if="!detail.credits.length" class="text-gray-500 text-sm">No credits.</p>
            <ul class="space-y-1 text-sm mb-4">
              <li v-for="c in detail.credits" :key="c.id">
                {{ c.package_id }} · <strong>{{ c.remaining_lessons }}</strong> / {{ c.total_lessons }} left · bought {{ fmtDate(c.purchased_at) }}
                <span v-if="c.metadata?.granted_by_owner" class="badge-accent ml-1">complimentary</span>
                <span v-if="!c.is_active" class="text-gray-400"> (inactive)</span>
              </li>
            </ul>
            <form class="flex flex-wrap items-end gap-3 border-t border-gray-100 pt-4" @submit.prevent="grant">
              <div>
                <label class="label" for="g-pkg">Give complimentary lessons</label>
                <select id="g-pkg" v-model="grantPkg" class="input">
                  <option v-for="p in packages" :key="p.id" :value="p.id">{{ p.name }}</option>
                </select>
              </div>
              <div class="w-28"><label class="label" for="g-n">Lessons</label><input id="g-n" v-model.number="grantCount" type="number" min="1" max="50" class="input" /></div>
              <button class="btn-primary px-5 py-3" :disabled="granting">{{ granting ? 'Adding…' : 'Add credit' }}</button>
            </form>
          </div>

          <div class="card p-6">
            <h3 class="font-semibold mb-3">Recent bookings</h3>
            <p v-if="!detail.bookings.length" class="text-gray-500 text-sm">No bookings.</p>
            <ul class="space-y-1 text-sm">
              <li v-for="b in detail.bookings" :key="b.id" class="flex justify-between gap-3">
                <span>{{ fmtDateTime(b.scheduled_start) }} · {{ b.swimmer?.nickname }}</span>
                <span :class="statusBadge(b.status)">{{ label(b.status) }}</span>
              </li>
            </ul>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { fmtDate, fmtDateTime, label, statusBadge } from '@/utils/format'

const clients = ref<any[]>([])
const packages = ref<any[]>([])
const selected = ref<any | null>(null)
const detail = reactive<{ swimmers: any[]; credits: any[]; bookings: any[] }>({ swimmers: [], credits: [], bookings: [] })
const query = ref('')
const loading = ref(true)
const error = ref('')
const grantPkg = ref('')
const grantCount = ref(1)
const granting = ref(false)

const filtered = computed(() => {
  const q = query.value.trim().toLowerCase()
  return q ? clients.value.filter((c) => `${c.full_name ?? ''} ${c.email ?? ''}`.toLowerCase().includes(q)) : clients.value
})

async function select(c: any) {
  selected.value = c; error.value = ''
  const [s, cr, b] = await Promise.all([
    supabase.from('swimmers').select('id, nickname, age_group, skill_level, is_active').eq('client_id', c.id).order('created_at'),
    supabase.from('client_credits').select('*').eq('client_id', c.id).order('purchased_at', { ascending: false }),
    supabase.from('bookings').select('id, status, scheduled_start, swimmer:swimmers(nickname)').eq('client_id', c.id).order('scheduled_start', { ascending: false }).limit(10),
  ])
  const err = s.error ?? cr.error ?? b.error
  if (err) error.value = err.message
  detail.swimmers = s.data ?? []; detail.credits = cr.data ?? []; detail.bookings = b.data ?? []
}

async function grant() {
  if (!selected.value) return
  const n = Math.round(grantCount.value)
  if (!(n >= 1 && n <= 50)) { error.value = 'Enter between 1 and 50 lessons.'; return }
  error.value = ''; granting.value = true
  const { error: err } = await supabase.from('client_credits').insert({
    client_id: selected.value.id, package_id: grantPkg.value, total_lessons: n, remaining_lessons: n,
    is_active: true, metadata: { granted_by_owner: true },
  })
  granting.value = false
  if (err) { error.value = err.message; return }
  await select(selected.value)
}

onMounted(async () => {
  const [c, p] = await Promise.all([
    supabase.from('profiles').select('id, full_name, email, phone, created_at').eq('role', 'client').order('created_at', { ascending: false }),
    supabase.from('packages').select('id, name').order('display_order'),
  ])
  if (c.error) error.value = c.error.message
  clients.value = c.data ?? []
  packages.value = p.data ?? []
  grantPkg.value = packages.value[0]?.id ?? ''
  loading.value = false
})
</script>

<template>
  <div>
    <div class="mb-6">
      <h1 class="text-3xl font-bold">Group lessons</h1>
      <p class="text-gray-600">Team up with up to 4 families. Each family pays its own share — {{ price }} for 8 lessons.</p>
    </div>

    <p class="text-sm text-gray-500 mb-4">A small convenience fee (about 3%) is added at checkout to cover card processing. You will see the exact amount before you pay.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>

    <div class="grid gap-6 md:grid-cols-2 mb-8">
      <form class="card p-5 space-y-3" @submit.prevent="create">
        <h2 class="font-semibold">Start a group</h2>
        <label class="block text-sm" for="gname">Group name</label>
        <input id="gname" v-model="newName" class="input" maxlength="60" placeholder="e.g. Maple Street swimmers" required />
        <button class="btn-primary" :disabled="busy">Create group</button>
      </form>
      <form class="card p-5 space-y-3" @submit.prevent="join">
        <h2 class="font-semibold">Join with a code</h2>
        <label class="block text-sm" for="gcode">Invite code</label>
        <input id="gcode" v-model="code" class="input uppercase" maxlength="6" placeholder="ABC123" required />
        <button class="btn-outline" :disabled="busy">Join group</button>
      </form>
    </div>

    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!groups.length" class="text-gray-600">You're not in a group yet.</p>

    <ul class="space-y-4">
      <li v-for="g in groups" :key="g.id" class="card p-5">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h3 class="font-semibold text-lg">{{ g.name }}</h3>
          <span class="badge-warning">{{ g.members.length }} of {{ g.groupSize }} families</span>
        </div>
        <p class="text-sm text-gray-600 mt-1">Invite code: <strong class="font-mono tracking-widest">{{ g.inviteCode }}</strong> — share it with the other families.</p>
        <ul class="mt-3 divide-y">
          <li v-for="(m, i) in g.members" :key="i" class="py-2 flex items-center justify-between">
            <span>{{ m.name }}<span v-if="m.isMe" class="text-gray-500"> (you)</span></span>
            <span :class="m.paid ? 'badge-success' : 'badge-warning'">{{ m.paid ? 'Paid' : 'Not paid yet' }}</span>
          </li>
        </ul>
        <div class="mt-4 flex flex-wrap gap-3">
          <button v-if="!me(g)?.paid" class="btn-primary" :disabled="busy" @click="pay(g)">Pay my share ({{ price }})</button>
          <button v-if="!me(g)?.paid" class="btn-outline" :disabled="busy" @click="leave(g)">Leave group</button>
          <p v-else class="text-sm text-green-700">Your 8 lessons are in your credits. We'll schedule the group sessions with you.</p>
        </div>
      </li>
    </ul>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import { supabase, createCheckout } from '@/utils/supabase'

const groups = ref<any[]>([])
const loading = ref(true)
const busy = ref(false)
const error = ref('')
const notice = ref('')
const newName = ref('')
const code = ref('')
const priceCents = ref(28000)
const price = computed(() => `$${(priceCents.value / 100).toFixed(0)}`)
const route = useRoute()

const me = (g: any) => g.members.find((m: any) => m.isMe)

async function load() {
  const [g, p] = await Promise.all([
    supabase.rpc('my_lesson_groups'),
    supabase.from('packages').select('price_cents').eq('id', 'group_8').maybeSingle(),
  ])
  if (g.error) error.value = g.error.message
  groups.value = (g.data as any[]) ?? []
  if (p.data?.price_cents) priceCents.value = p.data.price_cents
  loading.value = false
}

async function run(fn: () => Promise<any>) {
  busy.value = true; error.value = ''; notice.value = ''
  try { await fn() } catch (e: any) { error.value = e?.message ?? 'Something went wrong' } finally { busy.value = false }
}

const create = () => run(async () => {
  const { error: e } = await supabase.rpc('create_lesson_group', { p_name: newName.value })
  if (e) throw e
  newName.value = ''; notice.value = 'Group created. Share the invite code with the other families.'
  await load()
})
const join = () => run(async () => {
  const { error: e } = await supabase.rpc('join_lesson_group', { p_code: code.value })
  if (e) throw e
  code.value = ''; notice.value = 'You joined the group.'
  await load()
})
const leave = (g: any) => run(async () => {
  const { error: e } = await supabase.rpc('leave_lesson_group', { p_group: g.id })
  if (e) throw e
  await load()
})
const pay = (g: any) => run(async () => {
  const { checkoutUrl } = await createCheckout({
    packageId: g.packageId,
    groupId: g.id,
    successUrl: window.location.origin + '/checkout/success',
    cancelUrl: window.location.origin + '/client/groups',
  })
  window.location.href = checkoutUrl
})

onMounted(async () => {
  const c = String(route.query.code ?? '').trim()
  if (c) code.value = c.toUpperCase()
  await load()
})
</script>

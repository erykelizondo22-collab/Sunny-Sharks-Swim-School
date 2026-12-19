<template>
  <section>
    <p class="text-gray-600 max-w-2xl">
      A group lesson is 4 kids together for 30 minutes at one family's pool. Toddlers (3 and under) swim with toddlers.
      Kids 4 and up swim with kids at the same skill level, and they can come from different families.
    </p>
    <ol class="text-sm text-gray-700 mt-3 max-w-2xl list-decimal pl-5 space-y-1">
      <li>The host starts a group and adds their kids. Joining is free.</li>
      <li>Other families join with the group code and add their kids.</li>
      <li>Once all 4 spots are filled, each family pays for its own kids ({{ price }} per child for 8 lessons).</li>
      <li>When all 4 have paid, the host picks a time.</li>
    </ol>

    <p v-if="error" class="text-red-600 mt-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mt-4" role="status">{{ notice }}</p>

    <div class="grid gap-6 md:grid-cols-2 mt-6">
      <form class="card p-5 space-y-3" @submit.prevent="create">
        <h3 class="font-semibold">Host a group at your pool</h3>
        <div>
          <label class="label" for="crew-addr">Pool address</label>
          <select id="crew-addr" v-model="newAddress" class="input" required>
            <option value="" disabled>Choose a pool</option>
            <option v-for="a in addresses" :key="a.id" :value="a.id">{{ a.label }} · {{ a.city }}</option>
          </select>
        </div>
        <p v-if="!addresses.length" class="text-sm text-gray-600">Add a pool address in your profile first.</p>
        <button class="btn-primary" :disabled="busy || !newAddress">Start a group</button>
      </form>

      <form class="card p-5 space-y-3" @submit.prevent="joinWithCode">
        <h3 class="font-semibold">Join a group with a code</h3>
        <div>
          <label class="label" for="crew-code">Group code</label>
          <input id="crew-code" v-model="joinCode" class="input uppercase" maxlength="6" required />
        </div>
        <div>
          <label class="label" for="crew-sw">Child</label>
          <select id="crew-sw" v-model="joinSwimmer" class="input" required>
            <option value="" disabled>Choose a child</option>
            <option v-for="s in freeSwimmers" :key="s.id" :value="s.id">{{ s.nickname }}</option>
          </select>
        </div>
        <p v-if="!freeSwimmers.length" class="text-sm text-gray-600">Add a swimmer on the Swimmers page first (and sign their waiver).</p>
        <button class="btn-outline" :disabled="busy || !joinSwimmer">Join group</button>
      </form>
    </div>

    <p v-if="loading" class="text-gray-500 mt-6">Loading…</p>
    <p v-else-if="!crews.length" class="text-gray-600 mt-6">You are not in a group lesson yet.</p>

    <ul class="space-y-5 mt-6">
      <li v-for="c in crews" :key="c.id" class="card p-5">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h3 class="font-semibold text-lg">{{ c.is_host ? 'Your group' : `${c.host_name}'s group` }} · {{ c.city }}</h3>
          <span :class="c.members.length < 4 ? 'badge-warning' : paidCount(c) === 4 ? 'badge-success' : 'badge-warning'">
            {{ c.members.length < 4 ? `${c.members.length} of 4 kids` : paidCount(c) === 4 ? 'All paid' : `${paidCount(c)} of 4 paid` }}
          </span>
        </div>
        <p class="text-sm text-gray-600 mt-1">
          Group code: <strong class="font-mono tracking-widest">{{ c.code }}</strong>. Share it with other families so their kids can join.
        </p>
        <p v-if="c.members.length" class="text-sm text-gray-600">Level: {{ c.members[0].level }}</p>

        <ul class="mt-3 divide-y">
          <li v-for="m in c.members" :key="m.id" class="py-2 flex items-center justify-between gap-3">
            <span>{{ m.nickname }}<span v-if="m.mine" class="text-gray-500"> (yours)</span></span>
            <span class="flex flex-wrap items-center gap-2">
              <template v-if="c.members.length === 4">
                <span v-if="m.paid" class="badge-success">Paid</span>
                <span v-else class="badge-warning">{{ m.mine ? 'Ready to pay' : 'Not paid yet' }}</span>
              </template>
              <button v-if="(m.mine || c.is_host) && !m.paid" type="button" class="btn-ghost px-3 py-1 text-sm text-red-600" :disabled="busy" @click="removeMember(c, m)">
                {{ m.mine ? 'Leave' : 'Remove' }}
              </button>
            </span>
          </li>
        </ul>

        <p v-if="c.members.length < 4" class="text-sm text-gray-600 mt-3">Waiting for {{ 4 - c.members.length }} more kid{{ 4 - c.members.length === 1 ? '' : 's' }}. Nobody pays until all 4 spots are filled.</p>
        <p v-else-if="paidCount(c) < 4" class="text-sm text-gray-600 mt-3">All 4 spots are filled. Each family pays for its own kids. The lesson can be booked once all 4 have paid.</p>

        <div v-if="c.members.length === 4 && owed(c).length" class="mt-4 rounded border border-primary/30 bg-primary/5 p-4">
          <p class="font-medium">
            {{ owed(c).length === 1 ? `Pay for ${owed(c)[0].nickname}` : `Pay for all ${owed(c).length} of your kids` }}: {{ money(owedTotal(c)) }}
          </p>
          <p class="text-sm text-gray-600 mt-1">
            {{ owed(c).map((m: any) => m.nickname).join(', ') }}: 8 lessons each at {{ price }} per child. One payment covers everyone.
          </p>
          <button type="button" class="btn-primary mt-3" :disabled="busy" @click="pay(c)">Pay {{ money(owedTotal(c)) }}</button>
        </div>

        <div v-if="c.members.length < 4 && freeSwimmers.length" class="mt-4 flex flex-wrap items-end gap-3 border-t border-gray-100 pt-4">
          <div>
            <label class="label" :for="`add-sw-${c.id}`">Add one of your kids</label>
            <select :id="`add-sw-${c.id}`" v-model="addSwimmer[c.id]" class="input">
              <option value="">Choose a child</option>
              <option v-for="s in freeSwimmers" :key="s.id" :value="s.id">{{ s.nickname }}</option>
            </select>
          </div>
          <button type="button" class="btn-outline px-4 py-3" :disabled="busy || !addSwimmer[c.id]" @click="addMine(c)">Add to group</button>
        </div>

        <div v-if="c.sessions.length" class="mt-4 border-t border-gray-100 pt-4">
          <p class="font-medium mb-1">Booked group lessons</p>
          <ul class="text-sm text-gray-700 space-y-1">
            <li v-for="s in c.sessions" :key="s.group_lesson_id">{{ fmt(s.start) }} · {{ s.kids }} kids</li>
          </ul>
          <p class="text-xs text-gray-500 mt-1">To move a group lesson, contact us. If one family cancels, the other kids still swim.</p>
        </div>

        <div v-if="c.is_host && paidCount(c) === 4" class="mt-4 border-t border-gray-100 pt-4">
          <p class="font-medium mb-2">Pick a time for the next group lesson</p>
          <div class="flex flex-wrap items-end gap-3">
            <div>
              <label class="label" :for="`gd-${c.id}`">Date</label>
              <input :id="`gd-${c.id}`" v-model="pick[c.id].date" type="date" class="input" :min="today" @change="loadSlots(c)" />
            </div>
            <div>
              <label class="label" :for="`gt-${c.id}`">Time</label>
              <p v-if="pick[c.id].loading" class="text-sm text-gray-500 py-3">Finding times…</p>
              <select v-else-if="pick[c.id].slots.length" :id="`gt-${c.id}`" v-model="pick[c.id].time" class="input">
                <option v-for="t in pick[c.id].slots" :key="t.iso" :value="t.iso">{{ t.label }}</option>
              </select>
              <p v-else-if="pick[c.id].date" class="text-sm text-yellow-800 py-3">No times open that day. Try another date.</p>
            </div>
            <button type="button" class="btn-primary px-5 py-3" :disabled="busy || !pick[c.id].time" @click="book(c)">Book group lesson</button>
          </div>
        </div>
        <p v-else-if="!c.is_host && paidCount(c) === 4" class="text-sm text-gray-600 mt-4">Everyone has paid. {{ c.host_name }} will pick the time.</p>

        <button v-if="c.is_host" type="button" class="btn-ghost px-3 py-1 text-sm text-red-600 mt-4" :disabled="busy" @click="closeCrew(c)">Close this group</button>
      </li>
    </ul>
  </section>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase, createCheckout } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'

const auth = useAuthStore()
const crews = ref<any[]>([])
const addresses = ref<any[]>([])
const swimmers = ref<any[]>([])
const price = ref('$280')
const usedSwimmerIds = ref<Set<string>>(new Set())
const loading = ref(true)
const busy = ref(false)
const error = ref('')
const notice = ref('')
const newAddress = ref('')
const joinCode = ref('')
const joinSwimmer = ref('')
const addSwimmer = reactive<Record<string, string>>({})
const pick = reactive<Record<string, { date: string; time: string; slots: { iso: string; label: string }[]; loading: boolean }>>({})

const today = new Date().toISOString().slice(0, 10)
const freeSwimmers = computed(() => swimmers.value.filter((s) => !usedSwimmerIds.value.has(s.id)))
const paidCount = (c: any) => c.members.filter((m: any) => m.paid).length
const owed = (c: any) => c.members.filter((m: any) => m.mine && !m.paid && m.credit_id)
const owedTotal = (c: any) => owed(c).reduce((t: number, m: any) => t + (m.amount_cents ?? 28000), 0)
const money = (cents: number | null) => `$${((cents ?? 28000) / 100).toFixed(0)}`
const fmt = (iso: string) => new Date(iso).toLocaleString('en-US', { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit', timeZone: 'America/New_York' })

async function load() {
  const uid = auth.user?.id
  const [c, a, s, mem, pk] = await Promise.all([
    supabase.rpc('my_crews'),
    supabase.from('client_addresses').select('id, label, city').eq('is_active', true).order('created_at'),
    supabase.from('swimmers').select('id, nickname').eq('is_active', true).order('created_at'),
    supabase.from('group_crew_members').select('swimmer_id').eq('client_id', uid ?? ''),
    supabase.from('packages').select('price_cents').eq('id', 'group_8').maybeSingle(),
  ])
  if (c.error) error.value = c.error.message
  crews.value = (c.data as any[]) ?? []
  addresses.value = a.data ?? []
  swimmers.value = s.data ?? []
  if (pk.data?.price_cents) price.value = `$${(pk.data.price_cents / 100).toFixed(0)}`
  usedSwimmerIds.value = new Set((mem.data ?? []).map((m: any) => m.swimmer_id))
  for (const x of crews.value) if (!pick[x.id]) pick[x.id] = { date: '', time: '', slots: [], loading: false }
  loading.value = false
}

async function run(fn: () => Promise<void>) {
  busy.value = true; error.value = ''; notice.value = ''
  try { await fn() } catch (e: any) { error.value = e?.message ?? 'Something went wrong' } finally { busy.value = false }
}

const create = () => run(async () => {
  const { error: e } = await supabase.rpc('create_group_crew', { p_address: newAddress.value })
  if (e) throw e
  newAddress.value = ''
  notice.value = 'Group started. Add your kids below, then share the code with other families. Nobody pays until all 4 spots are filled.'
  await load()
})

async function addToCode(code: string, swimmer: string) {
  const { error: e } = await supabase.rpc('crew_add_swimmer', { p_code: code, p_swimmer: swimmer })
  if (e) throw e
}

const joinWithCode = () => run(async () => {
  await addToCode(joinCode.value, joinSwimmer.value)
  joinCode.value = ''; joinSwimmer.value = ''
  notice.value = 'You joined the group. You will be asked to pay once all 4 spots are filled.'
  await load()
})

const addMine = (c: any) => run(async () => {
  await addToCode(c.code, addSwimmer[c.id])
  addSwimmer[c.id] = ''
  notice.value = 'Added to the group. Payment opens once all 4 spots are filled.'
  await load()
})

const removeMember = (c: any, m: any) => run(async () => {
  if (!window.confirm(m.mine ? `Take ${m.nickname} out of this group? Their package is kept.` : `Remove ${m.nickname} from your group?`)) return
  const { error: e } = await supabase.rpc('crew_remove_member', { p_member: m.id })
  if (e) throw e
  await load()
})

const closeCrew = (c: any) => run(async () => {
  if (!window.confirm('Close this group? Every child is taken out of it. Lessons already booked stay on the calendar.')) return
  const { error: e } = await supabase.rpc('crew_close', { p_crew: c.id })
  if (e) throw e
  await load()
})

async function loadSlots(c: any) {
  const p = pick[c.id]
  p.time = ''; p.slots = []
  if (!p.date) return
  const { data: crewRow } = await supabase.from('group_crews').select('host_address_id').eq('id', c.id).maybeSingle()
  if (!crewRow) return
  p.loading = true
  const { data, error: e } = await supabase.rpc('get_open_slots', { p_address: crewRow.host_address_id, p_from: p.date, p_to: p.date, p_minutes: 30 })
  p.loading = false
  if (e) { error.value = e.message; return }
  p.slots = ((data ?? []) as any[]).map((r) => ({ iso: new Date(r.slot_start).toISOString(), label: new Date(r.slot_start).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit', timeZone: 'America/New_York' }) }))
  p.time = p.slots[0]?.iso ?? ''
}

const pay = (c: any) => run(async () => {
  const ids = owed(c).map((m: any) => m.credit_id)
  if (!ids.length) throw new Error('Nothing to pay for in this group')
  const { checkoutUrl } = await createCheckout({
    ...(ids.length === 1 ? { creditId: ids[0] } : { creditIds: ids }),
    successUrl: window.location.origin + '/checkout/success',
    cancelUrl: window.location.origin + '/client/groups',
  })
  window.location.href = checkoutUrl
})

const book = (c: any) => run(async () => {
  const { error: e } = await supabase.rpc('book_group_lesson', { p_crew: c.id, p_start: pick[c.id].time })
  if (e) throw e
  pick[c.id].time = ''; pick[c.id].slots = []; pick[c.id].date = ''
  notice.value = 'Group lesson booked for all 4 kids.'
  await load()
})

onMounted(load)
</script>

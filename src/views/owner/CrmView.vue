<template>
  <div>
    <div class="flex flex-wrap items-center justify-between gap-3 mb-2">
      <h1 class="text-3xl font-bold">CRM</h1>
      <button type="button" class="btn-primary px-5 py-3" @click="startNew">Add contact</button>
    </div>
    <p class="text-gray-600 max-w-2xl mb-6">Everyone you are trying to win or keep: outreach prospects, leads, families and partners. Log what happened and set the next step so nobody falls through.</p>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>

    <section v-if="due.length" class="card p-4 mb-6" aria-labelledby="due-h">
      <h2 id="due-h" class="font-bold mb-2">Follow up now ({{ due.length }})</h2>
      <ul class="divide-y divide-gray-100">
        <li v-for="c in due" :key="c.id" class="py-2 flex flex-wrap items-center justify-between gap-2">
          <button type="button" class="text-left" @click="open(c)">
            <span class="font-medium">{{ c.name }}</span>
            <span v-if="c.org" class="text-gray-500"> · {{ c.org }}</span>
            <span class="block text-sm text-gray-600">{{ c.next_action || 'Follow up' }} · {{ fmtDate(c.next_action_date) }}</span>
          </button>
          <button type="button" class="btn-outline px-3 py-1.5 text-sm" @click="markContacted(c)">Mark contacted</button>
        </li>
      </ul>
    </section>

    <div class="grid grid-cols-2 md:grid-cols-4 gap-3 mb-6">
      <button v-for="k in KINDS" :key="k.v" type="button" class="card p-4 text-left" :class="kind === k.v ? 'ring-2 ring-primary' : ''" @click="kind = kind === k.v ? '' : k.v">
        <p class="text-sm text-gray-500">{{ k.l }}</p>
        <p class="text-2xl font-bold">{{ countKind(k.v) }}</p>
      </button>
    </div>

    <div class="flex flex-wrap gap-3 mb-4">
      <div class="grow min-w-48"><label class="label" for="q">Search</label><input id="q" v-model="q" class="input" placeholder="Name, organization, email or city" /></div>
      <div><label class="label" for="fs">Stage</label>
        <select id="fs" v-model="stageFilter" class="input"><option value="">All stages</option><option v-for="s in allStages" :key="s.v" :value="s.v">{{ s.l }}</option></select>
      </div>
    </div>

    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!rows.length" class="text-gray-600">Nothing here yet. Use Add contact to start. New outreach replies and interested families are the ones worth adding first.</p>

    <div v-else class="card overflow-x-auto">
      <table class="w-full text-sm">
        <thead><tr class="text-left text-gray-500 border-b border-gray-100">
          <th class="px-4 py-3 font-medium">Name</th><th class="px-4 py-3 font-medium">Type</th><th class="px-4 py-3 font-medium">Stage</th><th class="px-4 py-3 font-medium">Next step</th><th class="px-4 py-3 font-medium">Last contact</th>
        </tr></thead>
        <tbody class="divide-y divide-gray-100">
          <tr v-for="c in rows" :key="c.id" class="cursor-pointer hover:bg-gray-50" @click="open(c)">
            <td class="px-4 py-3"><p class="font-medium">{{ c.name }}</p><p class="text-gray-500">{{ c.org || c.email || c.city }}</p></td>
            <td class="px-4 py-3 whitespace-nowrap">{{ kindLabel(c.kind) }}</td>
            <td class="px-4 py-3 whitespace-nowrap"><span :class="stageBadge(c)">{{ stageLabel(c) }}</span></td>
            <td class="px-4 py-3">{{ c.next_action || '—' }}<span v-if="c.next_action_date" class="block text-gray-500">{{ fmtDate(c.next_action_date) }}</span></td>
            <td class="px-4 py-3 whitespace-nowrap">{{ c.last_contacted_at ? fmtDate(c.last_contacted_at) : '—' }}</td>
          </tr>
        </tbody>
      </table>
    </div>

    <div v-if="editing" class="fixed inset-0 z-40 bg-black/40 flex justify-end" role="dialog" aria-modal="true" aria-labelledby="ed-h" @keydown.esc="close">
      <div class="bg-white w-full max-w-lg h-full overflow-y-auto p-6">
        <div class="flex items-start justify-between mb-4">
          <h2 id="ed-h" class="text-xl font-bold">{{ form.id ? form.name : 'New contact' }}</h2>
          <button type="button" class="btn-outline px-3 py-1.5 text-sm" @click="close">Close</button>
        </div>
        <form class="grid grid-cols-2 gap-3" @submit.prevent="save">
          <div class="col-span-2"><label class="label" for="f-name">Name</label><input id="f-name" v-model="form.name" class="input" required /></div>
          <div><label class="label" for="f-kind">Type</label>
            <select id="f-kind" v-model="form.kind" class="input" @change="form.stage = STAGES[form.kind][0].v"><option v-for="k in KINDS" :key="k.v" :value="k.v">{{ k.l }}</option></select></div>
          <div><label class="label" for="f-stage">Stage</label>
            <select id="f-stage" v-model="form.stage" class="input"><option v-for="s in STAGES[form.kind]" :key="s.v" :value="s.v">{{ s.l }}</option></select></div>
          <div class="col-span-2"><label class="label" for="f-org">Organization</label><input id="f-org" v-model="form.org" class="input" /></div>
          <div><label class="label" for="f-email">Email</label><input id="f-email" v-model="form.email" type="email" class="input" /></div>
          <div><label class="label" for="f-phone">Phone</label><input id="f-phone" v-model="form.phone" type="tel" class="input" /></div>
          <div><label class="label" for="f-city">City</label><input id="f-city" v-model="form.city" class="input" /></div>
          <div><label class="label" for="f-src">Where they came from</label><input id="f-src" v-model="form.source" class="input" placeholder="Email, Facebook, ad, referral" /></div>
          <div class="col-span-2"><label class="label" for="f-ref">Referred by</label>
            <select id="f-ref" v-model="form.referred_by" class="input"><option :value="null">No one</option><option v-for="c in referrers" :key="c.id" :value="c.id">{{ c.name }}</option></select></div>
          <div><label class="label" for="f-na">Next step</label><input id="f-na" v-model="form.next_action" class="input" placeholder="Send follow-up email" /></div>
          <div><label class="label" for="f-nd">Do it by</label><input id="f-nd" v-model="form.next_action_date" type="date" class="input" /></div>
          <div class="col-span-2"><label class="label" for="f-notes">Notes</label><textarea id="f-notes" v-model="form.notes" rows="3" class="input"></textarea></div>
          <div class="col-span-2 flex flex-wrap gap-2">
            <button class="btn-primary px-5 py-3" :disabled="saving">{{ saving ? 'Saving…' : 'Save contact' }}</button>
            <button v-if="form.id" type="button" class="btn-outline px-4 py-3" @click="armDelete">{{ confirmDelete ? 'Confirm: delete for good' : 'Delete' }}</button>
          </div>
        </form>

        <section v-if="form.id" class="mt-8" aria-labelledby="log-h">
          <h3 id="log-h" class="font-bold mb-2">Activity</h3>
          <form class="flex flex-wrap gap-2 mb-4" @submit.prevent="addActivity">
            <select v-model="actType" class="input w-32" aria-label="Activity type"><option value="note">Note</option><option value="email">Email</option><option value="call">Call</option></select>
            <input v-model="actBody" class="input grow min-w-40" aria-label="What happened" placeholder="What happened?" required />
            <button class="btn-outline px-4 py-2">Add</button>
          </form>
          <p v-if="!acts.length" class="text-gray-500 text-sm">No activity yet.</p>
          <ul class="space-y-2">
            <li v-for="a in acts" :key="a.id" class="text-sm"><span class="badge-primary mr-2">{{ a.type }}</span>{{ a.body }}<span class="block text-gray-500">{{ fmtDateTime(a.created_at) }}</span></li>
          </ul>
        </section>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { fmtDate, fmtDateTime } from '@/utils/format'

type Contact = { id?: string; kind: string; name: string; org: string | null; email: string | null; phone: string | null; city: string | null; source: string | null; stage: string; notes: string | null; next_action: string | null; next_action_date: string | null; referred_by: string | null; last_contacted_at?: string | null; updated_at?: string }

const KINDS = [
  { v: 'prospect', l: 'Outreach prospects' },
  { v: 'lead', l: 'Leads' },
  { v: 'family', l: 'Families' },
  { v: 'partner', l: 'Partners' },
]
const STAGES: Record<string, { v: string; l: string; done?: boolean }[]> = {
  prospect: [{ v: 'new', l: 'Not contacted' }, { v: 'contacted', l: 'Emailed' }, { v: 'replied', l: 'Replied' }, { v: 'interested', l: 'Interested' }, { v: 'booked', l: 'Booked', done: true }, { v: 'not_interested', l: 'Not interested', done: true }, { v: 'do_not_contact', l: 'Do not contact', done: true }],
  lead: [{ v: 'new', l: 'New inquiry' }, { v: 'contacted', l: 'Contacted' }, { v: 'quoted', l: 'Sent prices' }, { v: 'booked', l: 'Booked', done: true }, { v: 'lost', l: 'Lost', done: true }],
  family: [{ v: 'active', l: 'Active' }, { v: 'low_credits', l: 'Low on lessons' }, { v: 'paused', l: 'Paused' }, { v: 'former', l: 'Former', done: true }],
  partner: [{ v: 'new', l: 'New' }, { v: 'talking', l: 'Talking' }, { v: 'active', l: 'Working together', done: true }, { v: 'passed', l: 'Passed', done: true }],
}
const allStages = Object.values(STAGES).flat().filter((s, i, a) => a.findIndex((x) => x.v === s.v) === i)

const all = ref<Contact[]>([])
const loading = ref(true)
const error = ref('')
const q = ref('')
const kind = ref('')
const stageFilter = ref('')
const editing = ref(false)
const saving = ref(false)
const confirmDelete = ref(false)
const acts = ref<any[]>([])
const actType = ref('note')
const actBody = ref('')
const blank = (): Contact => ({ kind: 'lead', name: '', org: null, email: null, phone: null, city: null, source: null, stage: 'new', notes: null, next_action: null, next_action_date: null, referred_by: null })
const form = ref<Contact>(blank())

const today = () => new Date().toLocaleDateString('en-CA', { timeZone: 'America/New_York' })
const isDone = (c: Contact) => !!STAGES[c.kind]?.find((s) => s.v === c.stage)?.done
const kindLabel = (k: string) => KINDS.find((x) => x.v === k)?.l ?? k
const stageLabel = (c: Contact) => STAGES[c.kind]?.find((s) => s.v === c.stage)?.l ?? c.stage
const stageBadge = (c: Contact) => (c.stage === 'booked' || c.stage === 'active' ? 'badge-success' : ['not_interested', 'do_not_contact', 'lost', 'former', 'passed'].includes(c.stage) ? 'badge-danger' : ['replied', 'interested', 'low_credits'].includes(c.stage) ? 'badge-warning' : 'badge-primary')
const countKind = (k: string) => all.value.filter((c) => c.kind === k).length

const rows = computed(() => {
  const term = q.value.trim().toLowerCase()
  return all.value.filter((c) =>
    (!kind.value || c.kind === kind.value) && (!stageFilter.value || c.stage === stageFilter.value) &&
    (!term || [c.name, c.org, c.email, c.city].some((v) => v?.toLowerCase().includes(term))))
})
const due = computed(() => all.value.filter((c) => c.next_action_date && c.next_action_date <= today() && !isDone(c)).sort((a, b) => (a.next_action_date! < b.next_action_date! ? -1 : 1)))
const referrers = computed(() => all.value.filter((c) => c.id !== form.value.id).sort((a, b) => a.name.localeCompare(b.name)))

async function load() {
  loading.value = true
  const { data, error: e } = await supabase.from('crm_contacts').select('*').order('updated_at', { ascending: false }).limit(2000)
  if (e) error.value = 'Could not load contacts. Refresh the page and try again.'
  all.value = (data as Contact[]) ?? []
  loading.value = false
}
async function loadActs(id: string) {
  const { data } = await supabase.from('crm_activities').select('*').eq('contact_id', id).order('created_at', { ascending: false })
  acts.value = data ?? []
}
function startNew() { form.value = blank(); acts.value = []; confirmDelete.value = false; editing.value = true }
function open(c: Contact) { form.value = { ...c }; confirmDelete.value = false; editing.value = true; loadActs(c.id!) }
function close() { editing.value = false; confirmDelete.value = false }
async function log(id: string, type: string, body: string) {
  await supabase.from('crm_activities').insert({ contact_id: id, type, body })
}
async function save() {
  error.value = ''
  saving.value = true
  const f = form.value
  const payload = { kind: f.kind, name: f.name.trim(), org: f.org || null, email: f.email || null, phone: f.phone || null, city: f.city || null, source: f.source || null, stage: f.stage, notes: f.notes || null, next_action: f.next_action || null, next_action_date: f.next_action_date || null, referred_by: f.referred_by || null }
  if (f.id) {
    const prev = all.value.find((c) => c.id === f.id)
    const { error: e } = await supabase.from('crm_contacts').update(payload).eq('id', f.id)
    if (e) error.value = 'Could not save. Check the fields and try again.'
    else if (prev && prev.stage !== f.stage) await log(f.id, 'stage', `Stage: ${stageLabel(prev as Contact)} → ${stageLabel(f)}`)
  } else {
    const { error: e } = await supabase.from('crm_contacts').insert(payload)
    if (e) error.value = 'Could not save. Check the fields and try again.'
  }
  saving.value = false
  if (!error.value) { editing.value = false; await load() }
}
async function addActivity() {
  if (!form.value.id || !actBody.value.trim()) return
  await log(form.value.id, actType.value, actBody.value.trim())
  if (actType.value !== 'note') await supabase.from('crm_contacts').update({ last_contacted_at: new Date().toISOString() }).eq('id', form.value.id)
  actBody.value = ''
  await loadActs(form.value.id)
  await load()
}
async function markContacted(c: Contact) {
  await supabase.from('crm_contacts').update({ last_contacted_at: new Date().toISOString(), next_action_date: null, next_action: null }).eq('id', c.id!)
  await log(c.id!, 'note', 'Marked contacted')
  await load()
}
async function armDelete() {
  if (!confirmDelete.value) { confirmDelete.value = true; return }
  await supabase.from('crm_contacts').delete().eq('id', form.value.id!)
  editing.value = false
  await load()
}
onMounted(load)
</script>

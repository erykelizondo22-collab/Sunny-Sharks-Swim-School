<template>
  <div>
    <h1 class="text-3xl font-bold mb-2">Clients</h1>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <p class="text-gray-600 max-w-2xl">Everyone with a parent account, their swimmers, pool addresses, lessons and what they have paid. You can add families yourself, fix their contact details, book lessons for them, and mark a package paid when they pay you in cash or Zelle.</p>
      <button type="button" class="btn-primary px-5 py-3" @click="showNew = !showNew">{{ showNew ? 'Close' : '+ Add a client' }}</button>
    </div>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>

    <form v-if="showNew" class="card p-5 mb-6 space-y-3" @submit.prevent="createClient">
      <h2 class="font-semibold">New client account</h2>
      <p class="text-sm text-gray-600">Leave the password blank to email them an invite so they choose their own.</p>
      <div class="grid sm:grid-cols-2 lg:grid-cols-4 gap-3">
        <div><label class="label" for="nc-name">Full name</label><input id="nc-name" v-model="fresh.name" class="input" required /></div>
        <div><label class="label" for="nc-email">Email</label><input id="nc-email" v-model="fresh.email" type="email" class="input" required /></div>
        <div><label class="label" for="nc-phone">Phone</label><input id="nc-phone" v-model="fresh.phone" class="input" /></div>
        <div><label class="label" for="nc-pw">Password (optional, 10+ characters)</label><input id="nc-pw" v-model="fresh.password" type="password" autocomplete="new-password" class="input" /></div>
      </div>
      <button class="btn-primary px-5 py-3" :disabled="creating">{{ creating ? 'Creating…' : 'Create client' }}</button>
    </form>

    <div class="grid lg:grid-cols-3 gap-6">
      <div class="lg:col-span-1">
        <label class="label" for="q">Search</label>
        <input id="q" v-model="query" class="input mb-3" placeholder="Name or email" />
        <label class="flex items-center gap-2 text-sm mb-4"><input v-model="onlyUnpaid" type="checkbox" /> Only clients who owe me <span v-if="owedClients" class="text-gray-500">({{ owedClients }} · {{ money(owedTotal) }})</span></label>
        <p v-if="loading" class="text-gray-500">Loading…</p>
        <ul class="card divide-y divide-gray-100 max-h-[70vh] overflow-y-auto">
          <li v-for="c in filtered" :key="c.id">
            <button type="button" class="w-full text-left px-4 py-3 hover:bg-gray-50" :class="selected?.id === c.id ? 'bg-primary-50' : ''" @click="select(c)">
              <p class="font-medium">{{ c.full_name || 'No name' }} <span v-if="owed[c.id]" class="badge-warning ml-1">Owes {{ money(owed[c.id]) }}</span></p>
              <p class="text-sm text-gray-500">{{ c.email }}</p>
            </button>
          </li>
          <li v-if="!filtered.length && !loading" class="px-4 py-6 text-gray-500 text-sm">No clients found.</li>
        </ul>
      </div>

      <div class="lg:col-span-2">
        <div v-if="!selected" class="card p-8 text-gray-500">Select a client to see details.</div>
        <div v-else class="space-y-6">
          <form class="card p-6 space-y-4" @submit.prevent="saveContact">
            <div class="flex flex-wrap items-start justify-between gap-3">
              <div>
                <h2 class="text-xl font-semibold">{{ selected.full_name || 'No name' }}</h2>
                <p class="text-sm text-gray-500">Joined {{ fmtDate(selected.created_at) }}</p>
              </div>
              <router-link :to="{ name: 'owner-lessons', query: { client: selected.id } }" class="btn-outline px-4 py-2 text-sm">View / add lessons</router-link>
            </div>
            <div class="grid sm:grid-cols-3 gap-3">
              <div><label class="label" for="c-name">Full name</label><input id="c-name" v-model="contact.name" class="input" required /></div>
              <div><label class="label" for="c-email">Login email</label><input id="c-email" v-model="contact.email" type="email" class="input" required /></div>
              <div><label class="label" for="c-phone">Phone</label><input id="c-phone" v-model="contact.phone" class="input" /></div>
            </div>
            <p v-if="contact.email.trim().toLowerCase() !== (selected.email ?? '').toLowerCase()" class="text-xs text-yellow-700">Changing the email also changes what they sign in with.</p>
            <div class="flex items-center gap-3"><button class="btn-primary px-5 py-2" :disabled="savingContact">{{ savingContact ? 'Saving…' : 'Save contact details' }}</button><span v-if="contactSaved" class="text-sm text-green-700">Saved</span></div>
          </form>

          <div class="card p-6">
            <h3 class="font-semibold mb-3">Swimmers</h3>
            <p v-if="!detail.swimmers.length" class="text-gray-500 text-sm">None added.</p>
            <ul class="space-y-1 text-sm mb-4">
              <li v-for="s in detail.swimmers" :key="s.id">{{ s.nickname }} · {{ s.age_group }} · {{ label(s.skill_level) }}<span v-if="!s.is_active" class="text-gray-400"> (archived)</span></li>
            </ul>
            <form class="grid sm:grid-cols-4 gap-3 items-end border-t border-gray-100 pt-4" @submit.prevent="addSwimmer">
              <div><label class="label" for="sw-n">Swimmer name</label><input id="sw-n" v-model="swimmer.nickname" class="input" required /></div>
              <div><label class="label" for="sw-a">Age group</label><select id="sw-a" v-model="swimmer.age_group" class="input"><option v-for="a in AGE_GROUPS" :key="a" :value="a">{{ a }}</option></select></div>
              <div><label class="label" for="sw-l">Skill level</label><select id="sw-l" v-model="swimmer.skill_level" class="input"><option v-for="l in SKILL_LEVELS" :key="l" :value="l">{{ titleCase(l) }}</option></select></div>
              <button class="btn-outline px-4 py-3" :disabled="addingSwimmer">{{ addingSwimmer ? 'Adding…' : 'Add swimmer' }}</button>
            </form>
          </div>

          <div class="card p-6">
            <h3 class="font-semibold mb-3">Pool addresses</h3>
            <p v-if="!detail.addresses.length" class="text-gray-500 text-sm">None added.</p>
            <ul class="space-y-1 text-sm mb-4">
              <li v-for="a in detail.addresses" :key="a.id">
                <strong>{{ a.label }}</strong> · {{ a.address_line1 }}<span v-if="a.address_line2"> {{ a.address_line2 }}</span>, {{ a.city }} {{ a.zip_code }} · {{ zoneName(a.zone_id) }}
                <span v-if="a.is_primary" class="badge-primary ml-1">main</span>
              </li>
            </ul>
            <form class="grid sm:grid-cols-6 gap-3 items-end border-t border-gray-100 pt-4" @submit.prevent="addAddress">
              <div class="sm:col-span-2"><label class="label" for="ad-l">Label</label><input id="ad-l" v-model="addr.label" class="input" placeholder="Home pool" required /></div>
              <div class="sm:col-span-4"><label class="label" for="ad-1">Street address</label><input id="ad-1" v-model="addr.address_line1" class="input" required /></div>
              <div class="sm:col-span-2"><label class="label" for="ad-2">Apt / unit</label><input id="ad-2" v-model="addr.address_line2" class="input" /></div>
              <div class="sm:col-span-2"><label class="label" for="ad-c">City</label><input id="ad-c" v-model="addr.city" class="input" required /></div>
              <div><label class="label" for="ad-z">ZIP</label><input id="ad-z" v-model="addr.zip_code" class="input" inputmode="numeric" maxlength="5" required @input="guessZone" /></div>
              <div class="sm:col-span-3">
                <label class="label" for="ad-zone">Service zone</label>
                <select id="ad-zone" v-model="addr.zone_id" class="input" required>
                  <option value="" disabled>Choose a zone…</option>
                  <option v-for="z in zones" :key="z.id" :value="z.id">{{ z.display_name }}{{ z.is_active ? '' : ' (off)' }}</option>
                </select>
              </div>
              <div class="sm:col-span-3"><label class="label" for="ad-g">Gate code / parking notes</label><input id="ad-g" v-model="addr.notes" class="input" /></div>
              <button class="btn-outline px-4 py-3 sm:col-span-6 sm:justify-self-start" :disabled="addingAddress">{{ addingAddress ? 'Adding…' : 'Add address' }}</button>
            </form>
          </div>

          <div class="card p-6">
            <h3 class="font-semibold mb-1">Lessons and payments</h3>
            <p class="text-sm text-gray-500 mb-3">Everything here is usable for booking right away, paid or not. Not paid just means they still owe you.</p>
            <p v-if="!detail.credits.length" class="text-gray-500 text-sm">Nothing yet.</p>
            <ul class="divide-y divide-gray-100 text-sm mb-4">
              <li v-for="c in detail.credits" :key="c.id" class="py-3 flex flex-wrap items-center justify-between gap-2" :class="!c.is_active ? 'opacity-60' : ''">
                <div>
                  <p><strong>{{ pkgName(c.package_id) }}</strong> · <strong>{{ c.remaining_lessons }}</strong> of {{ c.total_lessons }} lesson{{ c.total_lessons === 1 ? '' : 's' }} left<span v-if="!c.is_active" class="text-gray-400"> (inactive)</span></p>
                  <p class="text-gray-500">Added {{ fmtDate(c.purchased_at) }}<template v-if="c.payment_status === 'paid' && c.paid_at"> · paid {{ fmtDate(c.paid_at) }}</template></p>
                </div>
                <div class="flex flex-wrap items-center gap-2">
                  <span v-if="c.payment_status === 'free'" class="badge-accent">Free</span>
                  <span v-else-if="c.payment_status === 'paid'" class="badge-success">Paid {{ money(c.amount_cents) }} · {{ methodLabel(c.payment_method) }}</span>
                  <template v-else>
                    <span class="badge-warning">Not paid {{ money(c.amount_cents) }}</span>
                    <button type="button" class="btn-outline px-3 py-1 text-sm" :disabled="payingId === c.id" @click="markPaid(c, 'cash')">Paid cash</button>
                    <button type="button" class="btn-outline px-3 py-1 text-sm" :disabled="payingId === c.id" @click="markPaid(c, 'zelle')">Paid Zelle</button>
                    <button type="button" class="btn-outline px-3 py-1 text-sm" :disabled="payingId === c.id" @click="markPaid(c, 'other')">Paid other</button>
                  </template>
                  <button v-if="c.payment_status === 'paid' && ['cash', 'zelle', 'other'].includes(c.payment_method)" type="button" class="text-sm text-primary hover:underline" :disabled="payingId === c.id" @click="markUnpaid(c)">Undo</button>
                </div>
              </li>
            </ul>

            <form class="border-t border-gray-100 pt-4 space-y-3" @submit.prevent="grant">
              <div class="flex flex-wrap items-center gap-4">
                <span class="label mb-0">Add for this family:</span>
                <label><input v-model="addMode" type="radio" value="package" /> A package</label>
                <label><input v-model="addMode" type="radio" value="free" /> Free lessons</label>
              </div>
              <div v-if="addMode === 'package'" class="flex flex-wrap items-end gap-3">
                <div>
                  <label class="label" for="g-pkg">Package</label>
                  <select id="g-pkg" v-model="grantPkg" class="input">
                    <option v-for="p in sellable" :key="p.id" :value="p.id">{{ p.name }} · {{ p.lesson_count }} lesson{{ p.lesson_count === 1 ? '' : 's' }} · {{ dollars(p.price_cents) }}</option>
                  </select>
                </div>
                <div>
                  <label class="label" for="g-pay">Payment</label>
                  <select id="g-pay" v-model="grantPay" class="input">
                    <option value="unpaid">Not paid yet</option>
                    <option value="cash">Paid in cash</option>
                    <option value="zelle">Paid with Zelle</option>
                    <option value="other">Paid another way</option>
                  </select>
                </div>
                <button class="btn-primary px-5 py-3" :disabled="granting">{{ granting ? 'Adding…' : 'Add package' }}</button>
              </div>
              <div v-else class="flex flex-wrap items-end gap-3">
                <div class="w-32"><label class="label" for="g-n">Free lessons</label><input id="g-n" v-model.number="grantCount" type="number" min="1" max="50" class="input" /></div>
                <button class="btn-primary px-5 py-3" :disabled="granting">{{ granting ? 'Adding…' : 'Give free lessons' }}</button>
                <p class="text-sm text-gray-500 basis-full">Free lessons cost you the instructor's pay but bring in no money, so they count as $0 revenue.</p>
              </div>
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
import { ownerManageUser } from '@/utils/supabase'
import { SKILL_LEVELS, dollars, fmtDate, fmtDateTime, label, money, statusBadge, titleCase } from '@/utils/format'

const clients = ref<any[]>([])
const selected = ref<any | null>(null)
const detail = reactive<{ swimmers: any[]; credits: any[]; bookings: any[]; addresses: any[] }>({ swimmers: [], credits: [], bookings: [], addresses: [] })
const AGE_GROUPS = ['Under 3', '3–5', '6–8', '9–12', 'Teen', 'Adult']
const notice = ref('')
const showNew = ref(false)
const creating = ref(false)
const fresh = reactive({ name: '', email: '', phone: '', password: '' })
const contact = reactive({ name: '', email: '', phone: '' })
const savingContact = ref(false)
const contactSaved = ref(false)
const zones = ref<{ id: string; display_name: string; zip_codes: string[]; is_active: boolean }[]>([])
const zoneName = (id: string) => zones.value.find((z) => z.id === id)?.display_name ?? titleCase(id)
const swimmer = reactive({ nickname: '', age_group: '6–8', skill_level: 'water_acclimation' })
const addingSwimmer = ref(false)
const addr = reactive({ label: 'Home pool', address_line1: '', address_line2: '', city: '', zip_code: '', zone_id: '', notes: '' })
const addingAddress = ref(false)
const query = ref('')
const loading = ref(true)
const error = ref('')
const grantPkg = ref('')
const grantCount = ref(1)
const granting = ref(false)
const addMode = ref<'package' | 'free'>('package')
const grantPay = ref<'unpaid' | 'cash' | 'zelle' | 'other'>('unpaid')
const payingId = ref('')
const onlyUnpaid = ref(false)
const owed = ref<Record<string, number>>({})
const allPackages = ref<any[]>([])
const sellable = computed(() => allPackages.value.filter((p) => p.is_active && p.price_cents > 0 && p.id !== 'group_8'))
const pkgName = (id: string) => (id === 'gift_lessons' ? 'Free lessons' : allPackages.value.find((p) => p.id === id)?.name ?? id)
const methodLabel = (m: string | null) => ({ card: 'card', cash: 'cash', zelle: 'Zelle', other: 'other', referral: 'referral', gift: 'gift' } as Record<string, string>)[m ?? ''] ?? ''
const owedClients = computed(() => Object.keys(owed.value).length)
const owedTotal = computed(() => Object.values(owed.value).reduce((n, v) => n + v, 0))

const filtered = computed(() => {
  const q = query.value.trim().toLowerCase()
  const base = onlyUnpaid.value ? clients.value.filter((c) => owed.value[c.id]) : clients.value
  return q ? base.filter((c) => `${c.full_name ?? ''} ${c.email ?? ''}`.toLowerCase().includes(q)) : base
})

async function loadOwed() {
  const r = await supabase.from('client_credits').select('client_id, amount_cents').eq('payment_status', 'unpaid').eq('is_active', true)
  if (r.error) { error.value = r.error.message; return }
  const m: Record<string, number> = {}
  for (const x of r.data ?? []) m[x.client_id] = (m[x.client_id] ?? 0) + (x.amount_cents ?? 0)
  owed.value = m
}

async function markPaid(c: any, method: 'cash' | 'zelle' | 'other') {
  error.value = ''; payingId.value = c.id
  const { error: err } = await supabase.rpc('owner_mark_credit_paid', { p_credit: c.id, p_method: method })
  payingId.value = ''
  if (err) { error.value = err.message; return }
  notice.value = `Marked paid (${methodLabel(method)}).`
  await Promise.all([select(selected.value), loadOwed()])
}

async function markUnpaid(c: any) {
  error.value = ''; payingId.value = c.id
  const { error: err } = await supabase.rpc('owner_mark_credit_unpaid', { p_credit: c.id })
  payingId.value = ''
  if (err) { error.value = err.message; return }
  notice.value = 'Moved back to not paid.'
  await Promise.all([select(selected.value), loadOwed()])
}

async function select(c: any) {
  selected.value = c; error.value = ''; notice.value = ''
  Object.assign(contact, { name: c.full_name ?? '', email: c.email ?? '', phone: c.phone ?? '' })
  const [s, cr, b, ad] = await Promise.all([
    supabase.from('swimmers').select('id, nickname, age_group, skill_level, is_active').eq('client_id', c.id).order('created_at'),
    supabase.from('client_credits').select('*').eq('client_id', c.id).order('purchased_at', { ascending: false }),
    supabase.from('bookings').select('id, status, scheduled_start, swimmer:swimmers(nickname)').eq('client_id', c.id).order('scheduled_start', { ascending: false }).limit(10),
    supabase.from('client_addresses').select('id, label, address_line1, address_line2, city, zip_code, zone_id, is_primary').eq('client_id', c.id).eq('is_active', true).order('created_at'),
  ])
  const err = s.error ?? cr.error ?? b.error ?? ad.error
  if (err) error.value = err.message
  detail.swimmers = s.data ?? []; detail.credits = cr.data ?? []; detail.bookings = b.data ?? []; detail.addresses = ad.data ?? []
}

async function grant() {
  if (!selected.value) return
  error.value = ''; notice.value = ''
  let row: any
  if (addMode.value === 'package') {
    const pkg = allPackages.value.find((p) => p.id === grantPkg.value)
    if (!pkg) { error.value = 'Choose a package.'; return }
    const paid = grantPay.value !== 'unpaid'
    row = {
      client_id: selected.value.id, package_id: pkg.id, total_lessons: pkg.lesson_count, remaining_lessons: pkg.lesson_count, is_active: true,
      payment_status: paid ? 'paid' : 'unpaid', payment_method: paid ? grantPay.value : null, paid_at: paid ? new Date().toISOString() : null,
      amount_cents: pkg.price_cents, metadata: { added_by_owner: true },
    }
  } else {
    const n = Math.round(grantCount.value)
    if (!(n >= 1 && n <= 50)) { error.value = 'Enter between 1 and 50 lessons.'; return }
    row = {
      client_id: selected.value.id, package_id: 'gift_lessons', total_lessons: n, remaining_lessons: n, is_active: true,
      payment_status: 'free', payment_method: 'gift', amount_cents: 0, metadata: { granted_by_owner: true },
    }
  }
  granting.value = true
  const { error: err } = await supabase.from('client_credits').insert(row)
  granting.value = false
  if (err) { error.value = err.message; return }
  notice.value = addMode.value === 'package' ? 'Package added.' : 'Free lessons added.'
  await Promise.all([select(selected.value), loadOwed()])
}

async function loadClients(keepId?: string) {
  const c = await supabase.from('profiles').select('id, full_name, email, phone, created_at').eq('role', 'client').order('created_at', { ascending: false })
  if (c.error) error.value = c.error.message
  clients.value = c.data ?? []
  if (keepId) { const again = clients.value.find((x) => x.id === keepId); if (again) await select(again) }
}

async function createClient() {
  error.value = ''; notice.value = ''; creating.value = true
  try {
    const res = await ownerManageUser({ action: 'create', role: 'client', fullName: fresh.name, email: fresh.email, phone: fresh.phone, password: fresh.password || undefined })
    notice.value = res?.invited ? `Invite emailed to ${fresh.email}.` : `${fresh.name} can sign in now.`
    Object.assign(fresh, { name: '', email: '', phone: '', password: '' })
    showNew.value = false
    await loadClients(res?.id)
  } catch (e: any) { error.value = e?.message ?? 'Could not create the client' } finally { creating.value = false }
}

async function saveContact() {
  if (!selected.value) return
  error.value = ''; contactSaved.value = false
  const email = contact.email.trim()
  if (!contact.name.trim()) { error.value = 'Enter a name.'; return }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) { error.value = 'Enter a valid email address.'; return }
  savingContact.value = true
  try {
    const { error: pErr } = await supabase.from('profiles').update({ full_name: contact.name.trim(), phone: contact.phone.trim() || null }).eq('id', selected.value.id)
    if (pErr) throw pErr
    if (email.toLowerCase() !== (selected.value.email ?? '').toLowerCase()) await ownerManageUser({ action: 'update_email', userId: selected.value.id, email })
    contactSaved.value = true
    setTimeout(() => { contactSaved.value = false }, 3000)
    await loadClients(selected.value.id)
  } catch (e: any) { error.value = e?.message ?? 'Could not save' } finally { savingContact.value = false }
}

async function addSwimmer() {
  if (!selected.value) return
  error.value = ''; addingSwimmer.value = true
  const { error: err } = await supabase.from('swimmers').insert({ client_id: selected.value.id, nickname: swimmer.nickname.trim(), age_group: swimmer.age_group, skill_level: swimmer.skill_level })
  addingSwimmer.value = false
  if (err) { error.value = err.message; return }
  swimmer.nickname = ''
  await select(selected.value)
}

function guessZone() {
  const zip = addr.zip_code.trim()
  if (zip.length !== 5) return
  const hits = zones.value.filter((z) => z.zip_codes.includes(zip))
  if (hits.length === 1) addr.zone_id = hits[0].id        // ZIPs shared by several zones: let the owner choose
}

async function addAddress() {
  if (!selected.value) return
  error.value = ''
  if (!/^\d{5}$/.test(addr.zip_code.trim())) { error.value = 'Enter a 5-digit ZIP code.'; return }
  if (!addr.zone_id) { error.value = 'Choose a service zone.'; return }
  addingAddress.value = true
  const first = detail.addresses.length === 0
  const { error: err } = await supabase.from('client_addresses').insert({
    client_id: selected.value.id, label: addr.label.trim() || 'Home pool', address_line1: addr.address_line1.trim(), address_line2: addr.address_line2.trim() || null,
    city: addr.city.trim(), zip_code: addr.zip_code.trim(), zone_id: addr.zone_id, parking_notes: addr.notes.trim() || null, is_primary: first,
  })
  addingAddress.value = false
  if (err) { error.value = err.message; return }
  Object.assign(addr, { label: 'Home pool', address_line1: '', address_line2: '', city: '', zip_code: '', zone_id: '', notes: '' })
  await select(selected.value)
}

onMounted(async () => {
  const [c, p, z] = await Promise.all([
    supabase.from('profiles').select('id, full_name, email, phone, created_at').eq('role', 'client').order('created_at', { ascending: false }),
    supabase.from('packages').select('id, name, lesson_count, price_cents, is_active').order('display_order'),
    supabase.from('zones').select('id, display_name, zip_codes, is_active').order('display_name'),
  ])
  zones.value = (z.data ?? []) as any
  if (c.error) error.value = c.error.message
  clients.value = c.data ?? []
  allPackages.value = p.data ?? []
  grantPkg.value = sellable.value[0]?.id ?? ''
  await loadOwed()
  loading.value = false
})
</script>

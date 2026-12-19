<template>
  <div class="max-w-2xl">
    <h1 class="text-3xl font-bold mb-1">Book lessons</h1>
    <p class="text-gray-600 mb-8">Pick a swimmer, your pool and a time. Most families choose the same day and time every week, and you can book more than one lesson a week. The times shown are the ones our instructors can actually reach, based on your pool’s address.</p>

    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <!-- Anything missing before booking is possible -->
      <div v-if="blockers.length" class="card p-6 space-y-3">
        <p class="font-semibold">Before you can book:</p>
        <ul class="space-y-2">
          <li v-for="b in blockers" :key="b.to" class="flex items-center justify-between gap-3">
            <span>{{ b.text }}</span><router-link :to="b.to" class="btn-outline px-4 py-2 text-sm">{{ b.action }}</router-link>
          </li>
        </ul>
      </div>

      <form v-else class="card p-6 space-y-5" @submit.prevent="submit">
        <div class="grid grid-cols-2 gap-2" role="radiogroup" aria-label="How often">
          <button type="button" role="radio" :aria-checked="mode === 'weekly'" class="rounded-lg border px-4 py-3 text-sm font-medium"
            :class="mode === 'weekly' ? 'border-primary bg-primary text-white' : 'border-gray-300 hover:border-primary'" @click="setMode('weekly')">Every week</button>
          <button type="button" role="radio" :aria-checked="mode === 'once'" class="rounded-lg border px-4 py-3 text-sm font-medium"
            :class="mode === 'once' ? 'border-primary bg-primary text-white' : 'border-gray-300 hover:border-primary'" @click="setMode('once')">One lesson</button>
        </div>
        <fieldset v-if="swimmers.length > 1">
          <legend class="label">Who is swimming?</legend>
          <div class="flex flex-wrap gap-x-5 gap-y-2">
            <label v-for="s in swimmers" :key="s.id" class="flex items-center gap-2 text-sm"><input v-model="form.swimmerIds" type="checkbox" class="w-4 h-4" :value="s.id" /> {{ s.nickname }}</label>
          </div>
          <p v-if="kids > 1" class="text-xs text-gray-500 mt-1">Lessons are back to back, {{ LESSON_MINUTES }} minutes each, with the same instructor: {{ selected.map((x) => x.nickname).join(', then ') }}.</p>
        </fieldset>
        <p v-else-if="swimmers.length === 1" class="text-sm text-gray-600">Swimmer: <strong>{{ swimmers[0].nickname }}</strong></p>
        <div>
          <label class="label" for="bk-ad">Pool</label>
          <select id="bk-ad" v-model="form.addressId" class="input" required>
            <option v-for="a in addresses" :key="a.id" :value="a.id">{{ a.label }} — {{ a.address_line1 }}, {{ a.city }}</option>
          </select>
        </div>
        <div>
          <label class="label" for="bk-cr">Use credits from</label>
          <select id="bk-cr" v-model="form.creditId" class="input" required>
            <option v-for="c in usableCredits" :key="c.id" :value="c.id">{{ names[c.package_id] ?? (c.package_id === 'referral_1' ? 'Free referral lesson' : c.package_id) }} — {{ c.available }} available</option>
          </select>
        </div>

        <p v-if="loadingSlots" class="text-sm text-gray-500">Finding times near your pool…</p>

        <!-- Nothing open in this area: waitlist -->
        <div v-else-if="noneAtAll" class="rounded-lg border border-yellow-300 bg-yellow-50 p-5 space-y-3" role="status">
          <template v-if="onWaitlist">
            <p class="font-semibold text-yellow-900">You’re on the waitlist for this pool.</p>
            <p class="text-sm text-yellow-900">We’ll email you when a time opens near you. You don’t need to do anything else.</p>
            <button type="button" class="btn-ghost px-3 py-1 text-sm" :disabled="waitBusy" @click="leaveWait">Leave the waitlist</button>
          </template>
          <template v-else>
            <p class="font-semibold text-yellow-900">We don’t have any open times for this pool yet.</p>
            <p class="text-sm text-yellow-900">Join the waitlist and we’ll let you know as soon as a time opens near you.</p>
            <fieldset>
              <legend class="text-sm font-medium mb-1">Days that work for you (optional)</legend>
              <div class="flex flex-wrap gap-3 text-sm">
                <label v-for="d in WEEK" :key="d.n" class="flex items-center gap-1"><input v-model="waitDays" type="checkbox" class="w-4 h-4" :value="d.n" /> {{ d.t }}</label>
              </div>
            </fieldset>
            <div><label class="label" for="bk-wn">Anything we should know? (optional)</label><input id="bk-wn" v-model="waitNote" class="input" maxlength="300" placeholder="e.g. after 4 pm works best" /></div>
            <button type="button" class="btn-primary px-5 py-2" :disabled="waitBusy" @click="joinWait">{{ waitBusy ? 'Joining…' : 'Join the waitlist' }}</button>
          </template>
        </div>

        <template v-else>
          <div v-if="mode === 'once'">
            <label class="label" for="bk-d">Date</label>
            <input id="bk-d" v-model="form.date" type="date" class="input max-w-xs" :min="minDate" :max="maxDate" required />
            <p class="text-xs text-gray-500 mt-1"><template v-if="cfg.openFrom">We are accepting new lessons starting {{ longDate(cfg.openFrom) }}. </template>Pick any day, then choose from the times shown.</p>
          </div>
          <div v-else class="space-y-5">
            <div class="grid sm:grid-cols-2 gap-4">
              <div>
                <label class="label" for="bk-pw">Lessons per week</label>
                <select id="bk-pw" v-model.number="perWeek" class="input">
                  <option v-for="n in maxPerWeek" :key="n" :value="n">{{ n }} {{ n === 1 ? 'lesson' : 'lessons' }} a week</option>
                </select>
              </div>
              <div>
                <label class="label" for="bk-n">How many weeks</label>
                <select id="bk-n" v-model.number="weeks" class="input" required>
                  <option v-for="n in weekOptions" :key="n" :value="n">{{ n }} {{ n === 1 ? 'week' : 'weeks' }}</option>
                </select>
                <p class="text-xs text-gray-500 mt-1">One credit per lesson<template v-if="kids > 1"> (so {{ kids }} per visit)</template>. You have {{ chosenAvailable }} available.</p>
              </div>
            </div>
            <fieldset v-for="(p, idx) in picks" :key="idx" class="rounded-lg border border-gray-200 p-4 space-y-3">
              <legend class="px-1 text-sm font-semibold">Lesson {{ idx + 1 }} each week</legend>
              <div>
                <label class="label" :for="`bk-wd-${idx}`">Day of the week</label>
                <select :id="`bk-wd-${idx}`" :value="p.weekday" class="input" @change="setPickDay(idx, Number(($event.target as HTMLSelectElement).value))">
                  <option v-for="w in openWeekdays" :key="w" :value="w" :disabled="picks.some((x, i) => i !== idx && x.weekday === w)">{{ WEEKDAYS[w] }}s</option>
                </select>
                <p class="text-xs text-gray-500 mt-1">First one on {{ longDate(p.date) }}.</p>
              </div>
              <div>
                <p class="label">Time (Eastern)</p>
                <p v-if="!slotsFor(p).length" class="text-sm text-yellow-800">No times are open on that day. Please pick another day.</p>
                <div v-else class="flex flex-wrap gap-2" role="radiogroup" :aria-label="`Time for lesson ${idx + 1}`">
                  <button v-for="sl in slotsFor(p)" :key="sl.iso" type="button" role="radio" :aria-checked="p.slot === sl.iso"
                    class="rounded-lg border px-4 py-2 text-sm text-left" :class="p.slot === sl.iso ? 'border-primary bg-primary text-white' : 'border-gray-300 hover:border-primary'"
                    @click="p.slot = sl.iso">
                    <span class="font-medium">{{ sl.label }}</span>
                    <span v-if="sl.best" class="block text-xs" :class="p.slot === sl.iso ? 'text-white/90' : 'text-green-700'">Best fit</span>
                  </button>
                </div>
              </div>
            </fieldset>
            <button v-if="hiddenWeekly > 0 || showAll" type="button" class="text-sm underline" @click="showAll = !showAll">{{ showAll ? 'Show fewer times' : 'Show more times' }}</button>
          </div>

          <div v-if="mode === 'once'">
            <p class="label" id="bk-t-label">Time (Eastern)</p>
            <p v-if="!shown.length" class="text-sm text-yellow-800">No times are open on that day. Please pick another {{ mode === 'weekly' ? 'day' : 'date' }}.</p>
            <div v-else class="flex flex-wrap gap-2" role="radiogroup" aria-labelledby="bk-t-label">
              <button v-for="sl in shown" :key="sl.iso" type="button" role="radio" :aria-checked="form.slot === sl.iso"
                class="rounded-lg border px-4 py-2 text-sm text-left" :class="form.slot === sl.iso ? 'border-primary bg-primary text-white' : 'border-gray-300 hover:border-primary'"
                @click="form.slot = sl.iso">
                <span class="font-medium">{{ sl.label }}</span>
                <span v-if="sl.best" class="block text-xs" :class="form.slot === sl.iso ? 'text-white/90' : 'text-green-700'">Best fit</span>
              </button>
            </div>
            <button v-if="hiddenCount > 0 || showAll" type="button" class="text-sm underline mt-2" @click="showAll = !showAll">{{ showAll ? 'Show fewer times' : `Show ${hiddenCount} more times` }}</button>
          </div>

          <div v-if="mode === 'weekly' && plan.length" class="rounded-lg bg-gray-50 border border-gray-200 p-4 text-sm">
            <p class="font-semibold mb-2">Your {{ planOk.length * kids }} lesson{{ planOk.length * kids === 1 ? '' : 's' }}<template v-if="kids > 1"> ({{ planOk.length }} visits, {{ kids }} swimmers each)</template>: {{ pickSummary }}</p>
            <ul class="flex flex-wrap gap-x-4 gap-y-1">
              <li v-for="p in plan" :key="p.iso" :class="p.ok ? '' : 'text-gray-400 line-through'">{{ shortDate(p.date) }} {{ clockOf(p.iso) }}<span v-if="!p.ok"> (not available)</span></li>
            </ul>
          </div>

          <div class="rounded-lg bg-blue-50 border border-blue-200 p-4 text-sm text-blue-900" role="note">
            <p class="font-semibold mb-1">Your time is held for you</p>
            <p>The time you pick is reserved right away. Bookings are not guaranteed until your package is paid in full. If payment has not been received, we may release or reassign the times you reserved.</p>
            <p class="mt-2"> We confirm your instructor before the first lesson. Lessons are {{ LESSON_MINUTES }} minutes; you can change a lesson up to {{ cutoff }} hours before it starts. You’re never charged for a lesson that doesn’t happen.</p>
          </div>

          <p v-if="needsWaiver" class="text-amber-900 bg-amber-50 border border-amber-300 rounded p-3" role="alert">{{ kids > 1 ? 'A selected swimmer needs' : 'This swimmer needs' }} a signed liability waiver before lessons can be booked. <router-link :to="`/client/waiver?swimmer=${missingWaiver}`" class="underline font-medium">Sign the waiver</router-link></p>
          <p v-if="error" class="text-red-600" role="alert">{{ error }}</p>
          <p v-if="success" class="text-green-700" role="status">
            {{ doneCount > 1 ? `${doneCount} lessons booked!` : 'Lesson booked!' }}
            <router-link to="/client/bookings" class="underline font-medium">View my bookings</router-link>
          </p>
          <button class="btn-primary w-full" :disabled="needsWaiver || submitting || !kids || (mode === 'once' ? !form.slot : (!allPicked || !planOk.length))">{{ submitting ? 'Booking…' : mode === 'weekly' ? `Book ${planOk.length * kids || ''} lesson${planOk.length * kids === 1 ? '' : 's'}` : 'Book this time' }}</button>
        </template>
      </form>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { addDays, etToIso, todayET } from '@/utils/format'

const LESSON_MINUTES = 30
const TZ = 'America/New_York'
const WEEKDAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
const WEEK = [{ n: 1, t: 'Mon' }, { n: 2, t: 'Tue' }, { n: 3, t: 'Wed' }, { n: 4, t: 'Thu' }, { n: 5, t: 'Fri' }, { n: 6, t: 'Sat' }, { n: 0, t: 'Sun' }]

interface Slot { iso: string; date: string; label: string; best: boolean; minute: number }
const dateOfIso = (iso: string) => new Date(iso).toLocaleDateString('en-CA', { timeZone: TZ })
const clockOf = (iso: string | null) => iso ? new Date(iso).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit', timeZone: TZ }) : ''
const minuteOf = (iso: string) => Number(new Date(iso).toLocaleTimeString('en-US', { minute: '2-digit', timeZone: TZ, hour12: false }))
const dowOf = (d: string) => new Date(`${d}T12:00:00`).getDay()
const longDate = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric', year: 'numeric' })
const shortDate = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })

const auth = useAuthStore()
const siteConfig = useSiteConfigStore()
const cutoff = computed(() => Number((siteConfig.config?.policies as any)?.reschedule_cutoff_hours ?? 24))

const swimmers = ref<any[]>([])
const signedIds = ref<Set<string>>(new Set())
const addresses = ref<any[]>([])
const credits = ref<any[]>([])
const names = ref<Record<string, string>>({})
const loading = ref(true)
const loadingSlots = ref(false)
const submitting = ref(false)
const error = ref('')
const success = ref(false)
const cfg = reactive({ lead: 30, horizon: 90, openFrom: '' })
const minDate = computed(() => {
  const byLead = addDays(todayET(), cfg.lead)
  return cfg.openFrom && cfg.openFrom > byLead ? cfg.openFrom : byLead
})
// The booking window runs from the later of today and the day lessons start
const maxDate = computed(() => { const t = todayET(); return addDays(cfg.openFrom && cfg.openFrom > t ? cfg.openFrom : t, cfg.horizon) })
const mode = ref<'weekly' | 'once'>('weekly')
interface Pick { weekday: number; date: string; slot: string | null }
const picks = ref<Pick[]>([])
const perWeek = ref(1)
const weeks = ref(4)
const doneCount = ref(0)
const showAll = ref(false)
const form = reactive<{ swimmerIds: string[]; addressId: string; creditId: string; date: string; slot: string | null }>({ swimmerIds: [], addressId: '', creditId: '', date: '', slot: null })
// Everyone selected is booked back to back, in the order they are listed
const selected = computed(() => swimmers.value.filter((x) => form.swimmerIds.includes(x.id)))
const kids = computed(() => selected.value.length)
const blockMinutes = computed(() => LESSON_MINUTES * Math.max(1, kids.value))

// Open times from the next ~month, grouped by date
const byDate = ref<Record<string, Slot[]>>({})
const rangeLoaded = ref(false)
const onWaitlist = ref(false)
const waitBusy = ref(false)
const waitDays = ref<number[]>([])
const waitNote = ref('')

const noneAtAll = computed(() => rangeLoaded.value && !Object.keys(byDate.value).length)
const openWeekdays = computed(() => {
  const set = new Set(Object.keys(byDate.value).map(dowOf))
  return [1, 2, 3, 4, 5, 6, 0].filter((w) => set.has(w))
})
const MAX_PER_WEEK = 5
const MAX_WEEKS = 8
const firstOn = (wd: number) => Object.keys(byDate.value).sort().find((d) => dowOf(d) === wd) ?? minDate.value
const daySlots = computed(() => byDate.value[form.date] ?? [])
// Show the best fits and the quarter hours first; everything else behind "show more"
const isMain = (s: Slot) => s.best || s.minute % 15 === 0
const shown = computed(() => (showAll.value ? daySlots.value : daySlots.value.filter(isMain)))
const hiddenCount = computed(() => daySlots.value.length - daySlots.value.filter(isMain).length)

const maxPerWeek = computed(() => Math.max(1, Math.min(MAX_PER_WEEK, openWeekdays.value.length, blocksAvailable.value)))
const slotsFor = (p: Pick) => { const all = byDate.value[p.date] ?? []; return showAll.value ? all : all.filter(isMain) }
const hiddenWeekly = computed(() => picks.value.reduce((n, p) => n + (byDate.value[p.date] ?? []).filter((x) => !isMain(x)).length, 0))
const allPicked = computed(() => picks.value.length > 0 && picks.value.every((p) => !!p.slot))
const pickSummary = computed(() => picks.value.filter((p) => p.slot).map((p) => `${WEEKDAYS[p.weekday]}s at ${clockOf(p.slot)}`).join(' and '))
const chosenAvailable = computed(() => credits.value.find((c) => c.id === form.creditId)?.available ?? 0)
const blocksAvailable = computed(() => Math.floor(chosenAvailable.value / Math.max(1, kids.value)))
const maxWeeks = computed(() => {
  const first = picks.value.map((p) => p.date).sort()[0] || form.date || minDate.value
  const byHorizon = Math.floor((new Date(`${maxDate.value}T12:00:00`).getTime() - new Date(`${first}T12:00:00`).getTime()) / 86400000 / 7) + 1
  return Math.max(1, Math.min(MAX_WEEKS, Math.floor(blocksAvailable.value / Math.max(1, perWeek.value)), byHorizon))
})
const weekOptions = computed(() => Array.from({ length: maxWeeks.value }, (_, i) => i + 1))

const planChecked = ref<Record<string, boolean>>({})
const plan = computed(() => {
  if (mode.value !== 'weekly') return [] as { date: string; iso: string; ok: boolean }[]
  const out: { date: string; iso: string; ok: boolean }[] = []
  for (const p of picks.value) {
    if (!p.slot) continue
    const hhmm = clockParts(p.slot)
    for (let i = 0; i < Math.max(1, weeks.value || 1); i++) {
      const date = addDays(p.date, 7 * i)
      if (date > maxDate.value) break
      // Same clock time each week (keeps the time of day across daylight saving changes)
      const iso = i === 0 ? new Date(p.slot).toISOString() : etToIso(date, hhmm)
      out.push({ date, iso, ok: i === 0 ? true : planChecked.value[iso] ?? false })
    }
  }
  return out.sort((x, y) => x.iso.localeCompare(y.iso))
})
const planOk = computed(() => plan.value.filter((p) => p.ok).slice(0, blocksAvailable.value))

function clockParts(iso: string) {
  const [h, m] = new Date(iso).toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit', timeZone: TZ, hour12: false }).split(':')
  return `${h}:${m}`
}
async function checkPlan() {
  planChecked.value = {}
  if (mode.value !== 'weekly' || !form.addressId) return
  const isos: string[] = []
  for (const p of picks.value) {
    if (!p.slot) continue
    const hhmm = clockParts(p.slot)
    for (let i = 1; i < Math.max(1, weeks.value || 1); i++) {
      const date = addDays(p.date, 7 * i)
      if (date > maxDate.value) break
      isos.push(etToIso(date, hhmm))
    }
  }
  if (!isos.length) return
  const { data } = await supabase.rpc('slots_ok', { p_address: form.addressId, p_starts: isos, p_minutes: blockMinutes.value })
  const m: Record<string, boolean> = {}
  for (const r of (data ?? []) as any[]) m[new Date(r.slot_start).toISOString()] = !!r.ok
  planChecked.value = m
}
watch(() => [picks.value.map((p) => p.slot).join('|'), weeks.value, form.addressId, mode.value], checkPlan)

function freshPick(taken: number[]): Pick {
  const wd = openWeekdays.value.find((w) => !taken.includes(w)) ?? openWeekdays.value[0] ?? 1
  return { weekday: wd, date: firstOn(wd), slot: null }
}
function resetPicks(n: number) {
  const out: Pick[] = []
  for (let i = 0; i < n; i++) out.push(freshPick(out.map((p) => p.weekday)))
  picks.value = out
}
function setPickDay(idx: number, wd: number) {
  const p = picks.value[idx]
  if (!p) return
  p.weekday = wd; p.date = firstOn(wd); p.slot = null
}
watch(perWeek, (n) => {
  const cur = picks.value.slice(0, n)
  while (cur.length < n) cur.push(freshPick(cur.map((p) => p.weekday)))
  picks.value = cur
})

function setMode(m: 'weekly' | 'once') { mode.value = m; success.value = false; error.value = ''; form.slot = null; if (m === 'once') form.date = form.date || Object.keys(byDate.value).sort()[0] || minDate.value; ensureDate() }
watch(maxWeeks, (m) => { if (weeks.value > m) weeks.value = m })
watch(() => form.date, () => { form.slot = null; showAll.value = false; ensureDate() })

function toSlots(rows: any[]): Slot[] {
  return rows.map((r) => ({ iso: new Date(r.slot_start).toISOString(), date: dateOfIso(r.slot_start), label: clockOf(r.slot_start), best: !!r.best, minute: minuteOf(r.slot_start) }))
}

/** Load the next 31 days of open times for the chosen pool */
async function loadRange() {
  form.slot = null
  rangeLoaded.value = false
  byDate.value = {}
  if (!form.addressId) return
  loadingSlots.value = true
  const from = minDate.value
  const { data, error: err } = await supabase.rpc('get_open_slots', { p_address: form.addressId, p_from: from, p_to: addDays(from, 31), p_minutes: blockMinutes.value })
  if (err) error.value = err.message
  const map: Record<string, Slot[]> = {}
  for (const s of toSlots((data ?? []) as any[])) (map[s.date] ??= []).push(s)
  byDate.value = map
  rangeLoaded.value = true
  loadingSlots.value = false
  const { data: w } = await supabase.from('waitlist').select('id').eq('address_id', form.addressId).eq('status', 'waiting').limit(1)
  onWaitlist.value = !!w?.length
  perWeek.value = Math.min(perWeek.value, maxPerWeek.value)
  resetPicks(perWeek.value)
  weeks.value = Math.max(1, Math.min(4, maxWeeks.value))
  form.date = Object.keys(map).sort()[0] ?? minDate.value
}
/** For a single-lesson date outside the loaded month, fetch just that day */
async function ensureDate() {
  if (!form.date || !form.addressId || byDate.value[form.date] || form.date < minDate.value || form.date > maxDate.value) return
  const { data } = await supabase.rpc('get_open_slots', { p_address: form.addressId, p_from: form.date, p_to: form.date, p_minutes: blockMinutes.value })
  byDate.value = { ...byDate.value, [form.date]: toSlots((data ?? []) as any[]) }
}
watch(() => form.addressId, () => { if (!loading.value) loadRange() })
// More swimmers need a longer open stretch, so the times offered change
watch(kids, () => { if (!loading.value) { perWeek.value = Math.min(perWeek.value, maxPerWeek.value); loadRange() } })

async function joinWait() {
  waitBusy.value = true; error.value = ''
  const { error: err } = await supabase.rpc('join_waitlist', { p_address: form.addressId, p_swimmer: form.swimmerIds[0] || null, p_weekdays: waitDays.value, p_note: waitNote.value })
  waitBusy.value = false
  if (err) { error.value = err.message; return }
  onWaitlist.value = true
}
async function leaveWait() {
  waitBusy.value = true
  await supabase.rpc('leave_waitlist', { p_address: form.addressId })
  waitBusy.value = false
  onWaitlist.value = false
}

const usableCredits = computed(() => credits.value.filter((c) => c.available > 0 && !c.waitingPayment))
const waitingCredits = computed(() => credits.value.filter((c) => c.waitingPayment))
const missingWaiver = computed(() => form.swimmerIds.find((id) => !signedIds.value.has(id)) ?? '')
const needsWaiver = computed(() => !!missingWaiver.value)
const blockers = computed(() => {
  const out: { text: string; to: string; action: string }[] = []
  if (!swimmers.value.length) out.push({ text: 'Add a swimmer.', to: '/client/swimmers', action: 'Add swimmer' })
  if (!addresses.value.length) out.push({ text: 'Add the address of your pool.', to: '/client/profile', action: 'Add address' })
  if (!usableCredits.value.length && waitingCredits.value.length) out.push({ text: 'Your package is waiting for payment. Once we have received it you can book your lessons. ' + 'Bookings are not guaranteed until your package is paid in full. If payment has not been received, we may release or reassign the times you reserved.', to: '/client/credits', action: 'View my credits' })
  else if (!usableCredits.value.length) out.push({ text: 'You have no lesson credits available.', to: '/packages', action: 'Buy lessons' })
  return out
})

const holdUnpaid = ref(true)
async function load() {
  const now = new Date().toISOString()
  // Whether packages you have not paid for yet are held until payment (the owner can switch this off)
  const hu = await supabase.rpc('credit_needs_payment', { p_credit_status: 'unpaid' })
  holdUnpaid.value = hu.data !== false
  const [s, a, c, p, open] = await Promise.all([
    supabase.from('swimmers').select('id, nickname').eq('is_active', true).order('created_at'),
    supabase.from('client_addresses').select('id, label, address_line1, city, is_primary, zone_id').eq('is_active', true).order('is_primary', { ascending: false }),
    supabase.from('client_credits').select('id, package_id, remaining_lessons, expires_at, payment_status').gt('remaining_lessons', 0).order('purchased_at'),
    supabase.from('packages').select('id, name'),
    supabase.from('bookings').select('credit_id').in('status', ['pending', 'confirmed']).gte('scheduled_start', now),
  ])
  swimmers.value = s.data ?? []
  {
    const [sg, cv] = await Promise.all([supabase.from('waiver_signatures').select('swimmer_id, waiver_version'), supabase.from('waiver_versions').select('version, requires_resign')])
    const need = Math.max(1, ...((cv.data ?? []).filter((v: any) => v.requires_resign).map((v: any) => v.version)))
    signedIds.value = (cv.data ?? []).length ? new Set((sg.data ?? []).filter((x: any) => x.waiver_version >= need).map((x: any) => x.swimmer_id)) : new Set((s.data ?? []).map((x: any) => x.id))
  }
  addresses.value = a.data ?? []
  names.value = Object.fromEntries((p.data ?? []).map((x: any) => [x.id, x.name]))
  const held: Record<string, number> = {}
  for (const b of open.data ?? []) held[(b as any).credit_id] = (held[(b as any).credit_id] ?? 0) + 1
  credits.value = (c.data ?? [])
    .filter((x: any) => !x.expires_at || new Date(x.expires_at) > new Date())
    .map((x: any) => ({ ...x, available: x.remaining_lessons - (held[x.id] ?? 0), waitingPayment: holdUnpaid.value && x.payment_status === 'unpaid' }))
  form.swimmerIds = form.swimmerIds.filter((id) => swimmers.value.some((x) => x.id === id))
  if (!form.swimmerIds.length && swimmers.value[0]) form.swimmerIds = [swimmers.value[0].id]
  form.addressId = addresses.value[0]?.id ?? ''
  form.creditId = usableCredits.value[0]?.id ?? ''
  const conf = await supabase.rpc('pool_config')
  const pc: any = conf.data ?? {}
  cfg.lead = Number(pc.min_booking_lead_days ?? 30); cfg.horizon = Number(pc.max_booking_days ?? 90)
  cfg.openFrom = typeof pc.bookings_open_from === 'string' ? pc.bookings_open_from : ''
  loading.value = false
  await loadRange()
}

async function submit() {
  error.value = ''; success.value = false
  if (!auth.user) return
  const credit = credits.value.find((c) => c.id === form.creditId)
  if (!form.addressId || !credit) { error.value = 'Please choose a pool and a credit.'; return }
  if (mode.value === 'once' ? !form.slot : !allPicked.value) { error.value = 'Please pick a time.'; return }
  const starts = mode.value === 'weekly' ? planOk.value.map((p) => p.iso) : [form.slot as string]
  if (!starts.length) { error.value = 'None of those weeks has that time available.'; return }
  submitting.value = true
  let ok = 0
  const failed: string[] = []
  for (const iso of starts) {
    const { error: err } = await supabase.rpc('book_lesson_block', { p_swimmers: selected.value.map((x) => x.id), p_address: form.addressId, p_credit: form.creditId, p_start: iso, p_minutes: LESSON_MINUTES })
    if (err) failed.push(`${shortDate(dateOfIso(iso))}: ${err.message}`)
    else ok += kids.value
  }
  submitting.value = false
  doneCount.value = ok
  success.value = ok > 0
  if (failed.length) error.value = failed.length === starts.length ? failed[0] : `${ok} booked. These could not be booked: ${failed.join('; ')}`
  await load()
}

onMounted(async () => {
  siteConfig.fetchConfig().catch(() => {})
  await load()
})
</script>

<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold mb-2">Seats</h1>
        <p class="text-gray-600 max-w-2xl">
          A seat is one instructor’s schedule. Pick the zones it covers and its weekly hours. Families only see times that fit a seat, and the app works out the drive
          time ({{ cfg.maxDrive }} minutes at most) plus a {{ cfg.buffer }} minute buffer before it offers a time. If you don’t have an instructor yet, make an open seat now and assign
          someone later. Lessons already booked move with the seat.
        </p>
      </div>
      <button type="button" class="btn-primary px-5 py-3" @click="startNew">{{ showNew ? 'Close' : '+ Add a seat' }}</button>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <!-- Waitlist -->
    <section v-if="waitGroups.length" class="card p-6 mb-8 border-l-4 border-l-yellow-500">
      <h2 class="font-semibold text-lg mb-1">Families waiting for a time</h2>
      <p class="text-sm text-gray-600 mb-4">These families have no open time in their zone. Add a seat (or more hours) covering the zone and they can book.</p>
      <div v-for="g in waitGroups" :key="g.zone" class="mb-4 last:mb-0">
        <p class="font-medium">{{ zoneName(g.zone) }} <span class="text-sm text-gray-500">· {{ g.rows.length }} {{ g.rows.length === 1 ? 'family' : 'families' }}</span></p>
        <ul class="divide-y divide-gray-100 mt-1">
          <li v-for="w in g.rows" :key="w.id" class="py-2 flex flex-wrap items-center justify-between gap-2 text-sm">
            <span>
              <span class="font-medium">{{ w.name }}</span> · {{ w.place }}
              <span v-if="w.days" class="text-gray-500"> · prefers {{ w.days }}</span>
              <span v-if="w.note" class="text-gray-500"> · “{{ w.note }}”</span>
            </span>
            <button type="button" class="btn-ghost px-3 py-1 text-sm" @click="removeWait(w)">Remove</button>
          </li>
        </ul>
      </div>
    </section>

    <!-- New seat -->
    <form v-if="showNew" class="card p-6 space-y-4 mb-8 border-primary/30" @submit.prevent="create">
      <h2 class="font-semibold text-lg">New seat</h2>
      <SeatFields :draft="draft" :instructors="instructors" :zones="zones" :wk="WEEKDAYS" :all="seats" />
      <div class="flex items-center gap-3">
        <button class="btn-primary px-5 py-2" :disabled="busy === 'new'">{{ busy === 'new' ? 'Adding…' : 'Add seat' }}</button>
        <button type="button" class="btn-ghost px-4 py-2" @click="showNew = false">Cancel</button>
      </div>
    </form>

    <p v-if="!loading && !seats.length && !showNew" class="card p-6 text-gray-600">No seats yet. Families can’t book until at least one seat covers their zone. Click “+ Add a seat” to start.</p>

    <div class="grid xl:grid-cols-2 gap-6">
      <form v-for="s in seats" :key="s.id" class="card p-6 space-y-4" :class="s.is_active ? '' : 'opacity-70'" @submit.prevent="save(s)">
        <div class="flex items-start justify-between gap-3">
          <div>
            <h2 class="font-semibold text-lg">{{ s.name }}</h2>
            <p class="text-sm text-gray-500">{{ s.instructor_id ? instructorName(s.instructor_id) : 'Open seat, no instructor yet' }} · {{ s.upcoming }} upcoming {{ s.upcoming === 1 ? 'lesson' : 'lessons' }}</p>
          </div>
          <label class="flex items-center gap-2 text-sm"><input v-model="s.is_active" type="checkbox" class="w-4 h-4" /> Active</label>
        </div>
        <SeatFields :draft="s" :instructors="instructors" :zones="zones" :wk="WEEKDAYS" :all="seats" />
        <div class="flex flex-wrap items-center gap-3">
          <button class="btn-primary px-5 py-2" :disabled="busy === s.id">{{ busy === s.id ? 'Saving…' : 'Save seat' }}</button>
          <template v-if="confirmDelete !== s.id">
            <button type="button" class="btn-ghost px-4 py-2 text-red-600" :disabled="s.upcoming > 0" :title="s.upcoming > 0 ? 'Move or cancel its lessons first' : ''" @click="confirmDelete = s.id">Delete</button>
          </template>
          <template v-else>
            <span class="text-sm text-red-700">Delete this seat for good?</span>
            <button type="button" class="btn-outline px-3 py-1 text-sm text-red-700" @click="remove(s)">Yes, delete</button>
            <button type="button" class="btn-ghost px-3 py-1 text-sm" @click="confirmDelete = ''">Keep</button>
          </template>
        </div>
      </form>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, defineComponent, h, onMounted, reactive, ref, type PropType } from 'vue'
import { supabase } from '@/utils/supabase'

const WEEKDAYS = [{ n: 1, t: 'Monday' }, { n: 2, t: 'Tuesday' }, { n: 3, t: 'Wednesday' }, { n: 4, t: 'Thursday' }, { n: 5, t: 'Friday' }, { n: 6, t: 'Saturday' }, { n: 0, t: 'Sunday' }]
const DAYS_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']

type Hours = Record<number, { on: boolean; start: string; end: string }>
const emptyHours = (): Hours => Object.fromEntries([0, 1, 2, 3, 4, 5, 6].map((d) => [d, { on: d >= 1 && d <= 5, start: '14:00', end: '18:30' }])) as Hours

/** The editable fields of one seat, shared by the "new" form and each saved seat */
const SeatFields = defineComponent({
  props: { draft: { type: Object as PropType<any>, required: true }, instructors: { type: Array as PropType<any[]>, required: true }, zones: { type: Array as PropType<any[]>, required: true }, wk: { type: Array as PropType<any[]>, required: true }, all: { type: Array as PropType<any[]>, default: () => [] } },
  setup(p) {
    const uid = Math.random().toString(36).slice(2, 8)
    return () => {
      const d = p.draft
      const field = (label: string, id: string, child: any) => h('div', [h('label', { class: 'label', for: id }, label), child])
      const hasInstr = !!d.instructor_id
      const m = (v: string) => Number(v.slice(0, 2)) * 60 + Number(v.slice(3, 5))
      const weekHours = (hrs: any, lunchStart?: string | null, lunchMin?: number) => [0, 1, 2, 3, 4, 5, 6].reduce((t, x) => {
        const r = hrs?.[x]
        if (!r?.on || !r.start || !r.end || r.end <= r.start) return t
        let mins = m(r.end) - m(r.start)
        if (lunchStart && lunchMin && mins > 240) mins -= Math.max(0, Math.min(m(r.end), m(lunchStart) + lunchMin) - Math.max(m(r.start), m(lunchStart)))
        return t + mins / 60
      }, 0)
      const fmtH = (n: number) => `${Math.round(n * 10) / 10} hours`
      const own = d.hours_source === 'instructor' && hasInstr ? 0 : weekHours(d.hours, d.lunch_start, d.lunch_minutes)
      // Same person on other seats counts toward the same 40
      const others = hasInstr ? p.all.filter((o: any) => o.id !== d.id && o.instructor_id === d.instructor_id && o.hours_source === 'seat').reduce((t: number, o: any) => t + weekHours(o.hours, o.lunch_start, o.lunch_minutes), 0) : 0
      const total = own + others
      const tone = total > 40 ? 'bg-red-50 border-red-300 text-red-800' : total >= 35 ? 'bg-yellow-50 border-yellow-300 text-yellow-900' : 'bg-green-50 border-green-300 text-green-800'
      const hoursBox = d.hours_source === 'instructor' && hasInstr
        ? null
        : h('div', { class: `rounded-lg border px-4 py-3 text-sm ${tone}`, role: 'status' }, [
            h('p', { class: 'font-semibold' }, `${fmtH(own)} per week on this seat`),
            others > 0 ? h('p', null, `This instructor has ${fmtH(others)} on other seats, so ${fmtH(total)} in all.`) : null,
            h('p', null, total > 40 ? `That is ${fmtH(total - 40)} over 40, which is overtime pay. Shorten a day to stay at 40.` : total >= 35 ? `Close to 40. ${fmtH(40 - total)} left before overtime.` : `${fmtH(40 - total)} left before overtime at 40.`),
          ])
      return h('div', { class: 'space-y-4' }, [
        h('div', { class: 'grid sm:grid-cols-2 gap-4' }, [
          field('Seat name', `${uid}-n`, h('input', { id: `${uid}-n`, class: 'input', value: d.name, required: true, placeholder: 'e.g. Broward seat 1', onInput: (e: any) => { d.name = e.target.value } })),
          field('Instructor', `${uid}-i`, h('select', { id: `${uid}-i`, class: 'input', value: d.instructor_id ?? '', onChange: (e: any) => { d.instructor_id = e.target.value || null; if (!d.instructor_id) d.hours_source = 'seat' } }, [
            h('option', { value: '' }, 'No one yet (open seat to fill)'),
            ...p.instructors.map((i: any) => h('option', { value: i.id, selected: d.instructor_id === i.id }, i.name)),
          ])),
        ]),
        hasInstr
          ? h('div', { role: 'radiogroup', 'aria-label': 'Hours for this seat', class: 'flex flex-wrap gap-4 text-sm' }, [
              h('label', { class: 'flex items-center gap-2' }, [h('input', { type: 'radio', name: `${uid}-hs`, checked: d.hours_source === 'instructor', onChange: () => { d.hours_source = 'instructor' } }), 'Use this instructor’s own availability']),
              h('label', { class: 'flex items-center gap-2' }, [h('input', { type: 'radio', name: `${uid}-hs`, checked: d.hours_source === 'seat', onChange: () => { d.hours_source = 'seat' } }), 'Set hours here']),
            ])
          : null,
        h('div', [
          h('p', { class: 'label' }, 'Zones this seat covers'),
          h('div', { class: 'flex flex-wrap gap-x-5 gap-y-2' }, p.zones.map((z: any) =>
            h('label', { class: 'flex items-center gap-2 text-sm' }, [
              h('input', { type: 'checkbox', class: 'w-4 h-4', checked: d.zone_ids.includes(z.id), onChange: (e: any) => { d.zone_ids = e.target.checked ? [...d.zone_ids, z.id] : d.zone_ids.filter((x: string) => x !== z.id) } }),
              z.display_name,
            ]))),
        ]),
        d.hours_source === 'instructor' && hasInstr
          ? h('p', { class: 'text-sm text-gray-600' }, 'Times follow the instructor’s weekly hours or the monthly schedule they send you. Change them on the Instructor Availability page.')
          : h('div', [
              h('p', { class: 'label' }, 'Weekly hours (Eastern time)'),
              h('div', { class: 'space-y-2' }, p.wk.map((w: any) => {
                const r = d.hours[w.n]
                return h('div', { class: 'flex flex-wrap items-center gap-3 text-sm' }, [
                  h('label', { class: 'flex items-center gap-2 w-32' }, [h('input', { type: 'checkbox', class: 'w-4 h-4', checked: r.on, onChange: (e: any) => { r.on = e.target.checked } }), w.t]),
                  h('input', { type: 'time', class: 'input max-w-[9rem]', value: r.start, disabled: !r.on, 'aria-label': `${w.t} start`, onInput: (e: any) => { r.start = e.target.value } }),
                  h('span', 'to'),
                  h('input', { type: 'time', class: 'input max-w-[9rem]', value: r.end, disabled: !r.on, 'aria-label': `${w.t} end`, onInput: (e: any) => { r.end = e.target.value } }),
                ])
              })),
            ]),
        h('div', [
          h('p', { class: 'label' }, 'Unpaid lunch (optional)'),
          h('div', { class: 'flex flex-wrap items-center gap-3 text-sm' }, [
            h('select', { class: 'input max-w-[10rem]', 'aria-label': 'Lunch length', value: String(d.lunch_minutes ?? 0), onChange: (e: any) => { d.lunch_minutes = Number(e.target.value); if (d.lunch_minutes && !d.lunch_start) d.lunch_start = '12:00' } }, [
              h('option', { value: '0' }, 'No lunch'), h('option', { value: '30' }, '30 minutes'), h('option', { value: '45' }, '45 minutes'), h('option', { value: '60' }, '1 hour'),
            ]),
            d.lunch_minutes ? h('span', 'starting at') : null,
            d.lunch_minutes ? h('input', { type: 'time', class: 'input max-w-[9rem]', value: (d.lunch_start ?? '12:00').slice(0, 5), 'aria-label': 'Lunch start', onInput: (e: any) => { d.lunch_start = e.target.value } }) : null,
          ]),
          h('p', { class: 'text-xs text-gray-500 mt-1' }, 'Lunch only applies on days longer than 4 hours. On those days no lessons are offered during it and it is not counted toward the 40 hours. The instructor must be fully off duty, with no driving or calls.'),
        ]),
        hoursBox,
      ])
    }
  },
})

const loading = ref(true)
const error = ref('')
const notice = ref('')
const busy = ref('')
const showNew = ref(false)
const confirmDelete = ref('')
const cfg = reactive({ maxDrive: 15, buffer: 5 })
const zones = ref<any[]>([])
const instructors = ref<any[]>([])
const seats = ref<any[]>([])
const waits = ref<any[]>([])

const zoneName = (id: string) => zones.value.find((z) => z.id === id)?.display_name ?? id ?? 'Unknown zone'
const instructorName = (id: string) => instructors.value.find((i) => i.id === id)?.name ?? 'Instructor'
const t5 = (t: string) => String(t).slice(0, 5)

const draft = reactive<any>({ name: '', instructor_id: null, hours_source: 'seat', zone_ids: [], lunch_start: null, lunch_minutes: 0, hours: emptyHours() })

function startNew() {
  showNew.value = !showNew.value
  if (showNew.value) Object.assign(draft, { name: `Seat ${seats.value.length + 1}`, instructor_id: null, hours_source: 'seat', zone_ids: [], lunch_start: null, lunch_minutes: 0, hours: emptyHours() })
}

const waitGroups = computed(() => {
  const m = new Map<string, any[]>()
  for (const w of waits.value) { const k = w.zone_id ?? 'unknown'; m.set(k, [...(m.get(k) ?? []), w]) }
  return [...m.entries()].map(([zone, rows]) => ({ zone, rows }))
})

function hoursFrom(rows: any[]): Hours {
  const out = emptyHours()
  for (const d of [0, 1, 2, 3, 4, 5, 6]) out[d] = { on: false, start: '14:00', end: '18:30' }
  for (const r of rows) out[r.weekday] = { on: true, start: t5(r.start_time), end: t5(r.end_time) }
  return out
}

async function load() {
  loading.value = true; error.value = ''
  const [z, ip, st, sz, sh, wl, conf, bk] = await Promise.all([
    supabase.from('zones').select('id, display_name, is_active').eq('is_active', true).order('display_name'),
    supabase.from('instructor_profiles').select('id, is_active, taking_lessons').eq('is_active', true),
    supabase.from('seats').select('*').order('created_at'),
    supabase.from('seat_zones').select('seat_id, zone_id'),
    supabase.from('seat_hours').select('seat_id, weekday, start_time, end_time'),
    supabase.from('waitlist').select('id, client_id, address_id, zone_id, weekdays, note, created_at').eq('status', 'waiting').order('created_at'),
    supabase.from('app_settings').select('key, value').in('key', ['max_drive_minutes', 'buffer_minutes']),
    supabase.from('bookings').select('seat_id').in('status', ['pending', 'confirmed']).gte('scheduled_start', new Date().toISOString()).not('seat_id', 'is', null),
  ])
  const firstErr = [z, ip, st, sz, sh, wl, bk].find((r) => r.error)?.error
  if (firstErr) { error.value = firstErr.message; loading.value = false; return }
  zones.value = z.data ?? []
  const ids = (ip.data ?? []).map((r: any) => r.id)
  const { data: prof } = ids.length ? await supabase.from('profiles').select('id, full_name').in('id', ids) : { data: [] as any[] }
  const nm = new Map((prof ?? []).map((p: any) => [p.id, p.full_name]))
  instructors.value = (ip.data ?? []).filter((r: any) => r.taking_lessons !== false).map((r: any) => ({ id: r.id, name: nm.get(r.id) ?? 'Instructor' })).sort((a: any, b: any) => a.name.localeCompare(b.name))
  for (const r of conf.data ?? []) {
    const v = Number(typeof r.value === 'string' ? r.value : r.value)
    if (r.key === 'max_drive_minutes' && v) cfg.maxDrive = v
    if (r.key === 'buffer_minutes' && !Number.isNaN(v)) cfg.buffer = v
  }
  const upcoming = new Map<string, number>()
  for (const b of bk.data ?? []) upcoming.set((b as any).seat_id, (upcoming.get((b as any).seat_id) ?? 0) + 1)
  seats.value = (st.data ?? []).map((s: any) => ({
    ...s,
    zone_ids: (sz.data ?? []).filter((x: any) => x.seat_id === s.id).map((x: any) => x.zone_id),
    hours: hoursFrom((sh.data ?? []).filter((x: any) => x.seat_id === s.id)),
    upcoming: upcoming.get(s.id) ?? 0,
  }))

  // Waitlist: add client names and addresses
  const w = wl.data ?? []
  const [cp, ad] = w.length
    ? await Promise.all([
        supabase.from('profiles').select('id, full_name').in('id', [...new Set(w.map((x: any) => x.client_id))]),
        supabase.from('client_addresses').select('id, city, zip_code').in('id', [...new Set(w.map((x: any) => x.address_id))]),
      ])
    : [{ data: [] as any[] }, { data: [] as any[] }]
  const cn = new Map((cp.data ?? []).map((p: any) => [p.id, p.full_name]))
  const an = new Map((ad.data ?? []).map((a: any) => [a.id, `${a.city} ${a.zip_code}`]))
  waits.value = w.map((x: any) => ({
    ...x, name: cn.get(x.client_id) ?? 'Family', place: an.get(x.address_id) ?? '',
    days: (x.weekdays ?? []).map((d: number) => DAYS_SHORT[d]).join(', '),
  }))
  loading.value = false
}

function check(d: any): string {
  if (!d.name.trim()) return 'Give the seat a name.'
  if (!d.zone_ids.length) return 'Pick at least one zone for this seat.'
  if (d.hours_source === 'seat' || !d.instructor_id) {
    const on = [0, 1, 2, 3, 4, 5, 6].filter((x) => d.hours[x].on)
    if (!on.length) return 'Turn on at least one day with hours.'
    for (const x of on) if (!d.hours[x].start || !d.hours[x].end || d.hours[x].end <= d.hours[x].start) return 'Each day’s end time must be after its start time.'
  }
  return ''
}

async function writeChildren(seatId: string, d: any) {
  const a = await supabase.from('seat_zones').delete().eq('seat_id', seatId)
  if (a.error) throw a.error
  const b = await supabase.from('seat_zones').insert(d.zone_ids.map((zone_id: string) => ({ seat_id: seatId, zone_id })))
  if (b.error) throw b.error
  const c = await supabase.from('seat_hours').delete().eq('seat_id', seatId)
  if (c.error) throw c.error
  const rows = [0, 1, 2, 3, 4, 5, 6].filter((x) => d.hours[x].on).map((x) => ({ seat_id: seatId, weekday: x, start_time: d.hours[x].start, end_time: d.hours[x].end }))
  if (rows.length) { const e = await supabase.from('seat_hours').insert(rows); if (e.error) throw e.error }
}

async function create() {
  error.value = ''; notice.value = ''
  const bad = check(draft); if (bad) { error.value = bad; return }
  busy.value = 'new'
  try {
    const { data, error: err } = await supabase.from('seats').insert({ name: draft.name.trim(), hours_source: draft.instructor_id ? draft.hours_source : 'seat', is_active: true, lunch_minutes: draft.lunch_minutes || 0, lunch_start: draft.lunch_minutes ? draft.lunch_start || '12:00' : null }).select('id').single()
    if (err) throw err
    await writeChildren(data.id, draft)
    if (draft.instructor_id) { const r = await supabase.rpc('assign_seat_instructor', { p_seat: data.id, p_instructor: draft.instructor_id }); if (r.error) throw r.error }
    notice.value = 'Seat added. Families in those zones can now see its times.'
    showNew.value = false
    await load()
  } catch (e: any) { error.value = e?.message ?? 'Could not add the seat' } finally { busy.value = '' }
}

async function save(s: any) {
  error.value = ''; notice.value = ''
  const bad = check(s); if (bad) { error.value = bad; return }
  busy.value = s.id
  try {
    const before = (await supabase.from('seats').select('instructor_id').eq('id', s.id).single()).data?.instructor_id ?? null
    const { error: err } = await supabase.from('seats').update({ name: s.name.trim(), hours_source: s.instructor_id ? s.hours_source : 'seat', is_active: s.is_active, lunch_minutes: s.lunch_minutes || 0, lunch_start: s.lunch_minutes ? s.lunch_start || '12:00' : null }).eq('id', s.id)
    if (err) throw err
    await writeChildren(s.id, s)
    let moved = 0
    if ((s.instructor_id ?? null) !== before) {
      const r = await supabase.rpc('assign_seat_instructor', { p_seat: s.id, p_instructor: s.instructor_id ?? null })
      if (r.error) throw r.error
      moved = Number(r.data ?? 0)
    }
    notice.value = moved ? `Saved. ${moved} booked ${moved === 1 ? 'lesson' : 'lessons'} moved to ${s.instructor_id ? instructorName(s.instructor_id) : 'the open seat'}.` : `Saved ${s.name}.`
    await load()
  } catch (e: any) { error.value = e?.message ?? 'Could not save' } finally { busy.value = '' }
}

async function remove(s: any) {
  error.value = ''; notice.value = ''; busy.value = s.id
  const { error: err } = await supabase.from('seats').delete().eq('id', s.id)
  busy.value = ''; confirmDelete.value = ''
  if (err) { error.value = err.message; return }
  notice.value = `Deleted ${s.name}.`
  await load()
}

async function removeWait(w: any) {
  const { error: err } = await supabase.from('waitlist').update({ status: 'cancelled' }).eq('id', w.id)
  if (err) { error.value = err.message; return }
  waits.value = waits.value.filter((x) => x.id !== w.id)
}

onMounted(load)
</script>

<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Lessons</h1>
        <p class="text-gray-600 max-w-2xl">Add lessons by hand (upcoming ones, or ones that already happened), change times or instructors, log a finished lesson for an instructor, cancel, or delete.</p>
      </div>
      <button type="button" class="btn-primary px-5 py-3" @click="toggleNew">{{ showNew ? 'Close' : '+ Add lesson' }}</button>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>

    <!-- Add lesson -->
    <form v-if="showNew" class="card p-6 mb-8 space-y-5 border-primary/30" @submit.prevent="addLesson">
      <h2 class="font-semibold text-lg">New lesson</h2>
      <div class="flex gap-4 text-sm">
        <label class="flex items-center gap-2"><input v-model="form.mode" type="radio" value="scheduled" /> Upcoming lesson</label>
        <label class="flex items-center gap-2"><input v-model="form.mode" type="radio" value="completed" /> Already taught (log it)</label>
      </div>
      <div class="grid md:grid-cols-3 gap-4">
        <div class="md:col-span-3">
          <label class="label" for="l-client">Client</label>
          <select id="l-client" v-model="form.client_id" class="input" required @change="loadClientData">
            <option value="" disabled>Choose a client…</option>
            <option v-for="c in clients" :key="c.id" :value="c.id">{{ c.full_name || 'No name' }} — {{ c.email }}</option>
          </select>
        </div>
        <div>
          <label class="label" for="l-swimmer">Swimmer</label>
          <select id="l-swimmer" v-model="form.swimmer_id" class="input" required :disabled="!form.client_id">
            <option value="" disabled>{{ swimmers.length || !form.client_id ? 'Choose…' : 'No swimmers yet (add one on the Clients page)' }}</option>
            <option v-for="s in swimmers" :key="s.id" :value="s.id">{{ s.nickname }}</option>
          </select>
        </div>
        <div>
          <label class="label" for="l-addr">Pool address</label>
          <select id="l-addr" v-model="form.address_id" class="input" required :disabled="!form.client_id">
            <option value="" disabled>{{ addresses.length || !form.client_id ? 'Choose…' : 'No addresses yet (add one on the Clients page)' }}</option>
            <option v-for="a in addresses" :key="a.id" :value="a.id">{{ a.label }} — {{ a.address_line1 }}, {{ a.city }}</option>
          </select>
        </div>
        <div>
          <label class="label" for="l-credit">Lesson credit used</label>
          <select id="l-credit" v-model="form.credit_id" class="input" required :disabled="!form.client_id">
            <option value="" disabled>{{ credits.length || !form.client_id ? 'Choose…' : 'No credits left (give some on the Clients page)' }}</option>
            <option v-for="c in credits" :key="c.id" :value="c.id">{{ c.package_id }} — {{ c.remaining_lessons }} left</option>
          </select>
        </div>
        <div>
          <label class="label" for="l-inst">Instructor {{ form.mode === 'completed' ? '' : '(optional)' }}</label>
          <select id="l-inst" v-model="form.instructor_id" class="input" :required="form.mode === 'completed'">
            <option value="">Not assigned yet</option>
            <option v-for="i in instructors" :key="i.id" :value="i.id">{{ i.name }}</option>
          </select>
        </div>
        <div><label class="label" for="l-date">Date</label><input id="l-date" v-model="form.date" type="date" class="input" required /></div>
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label" for="l-time">Start time</label><input id="l-time" v-model="form.time" type="time" class="input" required /></div>
          <div><label class="label" for="l-dur">Minutes</label><input id="l-dur" v-model.number="form.minutes" type="number" min="15" max="240" step="5" class="input" required /></div>
        </div>
      </div>

      <template v-if="form.mode === 'completed'">
        <div class="grid md:grid-cols-3 gap-4 border-t border-gray-100 pt-4">
          <div><label class="label" for="l-status">What happened</label>
            <select id="l-status" v-model="form.final_status" class="input"><option value="completed">Completed</option><option value="weather_hold">Weather hold</option><option value="no_show">No-show</option></select>
          </div>
          <div><label class="label" for="l-miles">Miles driven</label><input id="l-miles" v-model.number="form.miles" type="number" min="0" step="0.1" class="input" /></div>
          <div><label class="label" for="l-skills">Skills covered (comma separated)</label><input id="l-skills" v-model="form.skills" class="input" /></div>
          <div class="md:col-span-2"><label class="label" for="l-notes">Progress notes</label><textarea id="l-notes" v-model="form.progress" class="input" rows="2" /></div>
          <div><label class="label" for="l-next">Next focus</label><input id="l-next" v-model="form.next_focus" class="input" /></div>
        </div>
        <p class="text-sm text-gray-600">This records the lesson as taught, uses one credit, and adds the instructor’s pay to the next payroll run.</p>
      </template>

      <div class="flex items-center gap-3">
        <button class="btn-primary px-5 py-3" :disabled="saving">{{ saving ? 'Saving…' : form.mode === 'completed' ? 'Add and log lesson' : 'Add lesson' }}</button>
      </div>
    </form>

    <!-- Filters -->
    <div class="flex flex-wrap items-end gap-3 mb-4">
      <div><label class="label" for="f-from">From</label><input id="f-from" v-model="filters.from" type="date" class="input" @change="load" /></div>
      <div><label class="label" for="f-to">To</label><input id="f-to" v-model="filters.to" type="date" class="input" @change="load" /></div>
      <div><label class="label" for="f-status">Status</label>
        <select id="f-status" v-model="filters.status" class="input"><option value="">All</option><option v-for="s in STATUSES" :key="s" :value="s">{{ label(s) }}</option></select>
      </div>
      <div class="flex-1 min-w-[12rem]"><label class="label" for="f-q">Search</label><input id="f-q" v-model="filters.q" class="input" placeholder="Swimmer, client or instructor" /></div>
    </div>
    <p v-if="filters.client" class="text-sm mb-3">Showing lessons for one client. <button type="button" class="text-primary underline" @click="clearClient">Show everyone</button></p>

    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!visible.length" class="text-gray-600">No lessons in this range.</p>

    <ul class="space-y-3">
      <li v-for="b in visible" :key="b.id" class="card p-5">
        <div class="flex flex-wrap items-start justify-between gap-3">
          <div>
            <p class="font-medium">{{ fmtDateTime(b.scheduled_start) }} – {{ fmtTime(b.scheduled_end) }}
              <span class="text-sm text-gray-500 font-normal">({{ minutesOf(b) }} min)</span></p>
            <p v-if="b.time_pending" class="text-sm text-yellow-700">Time not set yet: client is free {{ fmtTime(b.window_start) }} – {{ fmtTime(b.window_end) }}. Use Routes &amp; scheduling to pick it.</p>
            <p class="text-sm text-gray-600"><span v-if="b.group_lesson_id" class="badge-success mr-2">Group lesson: paid once</span>{{ b.swimmer?.nickname }} · {{ b.client?.full_name || 'Client' }} · {{ b.address?.city }} ({{ zoneName(b.zone_id) }})</p>
            <p class="text-sm" :class="b.instructor_id ? 'text-gray-600' : 'text-yellow-700'">Instructor: {{ instructorName(b.instructor_id) }}</p>
          </div>
          <span :class="statusBadge(b.status)">{{ label(b.status) }}</span>
        </div>

        <div class="flex flex-wrap gap-2 mt-3">
          <button v-if="canEdit(b)" type="button" class="btn-outline px-3 py-1.5 text-sm" @click="startEdit(b)">Edit</button>
          <button v-if="canEdit(b)" type="button" class="btn-outline px-3 py-1.5 text-sm" @click="startLog(b)">Log lesson</button>
          <button v-if="canEdit(b)" type="button" class="btn-ghost px-3 py-1.5 text-sm" :disabled="busy === b.id" @click="cancel(b)">Cancel lesson</button>
          <button v-if="b.status !== 'completed' && b.status !== 'weather_hold' && b.status !== 'no_show'" type="button" class="text-sm text-red-600 hover:underline ml-auto" :disabled="busy === b.id" @click="remove(b)">Delete</button>
        </div>

        <!-- Edit -->
        <form v-if="editing === b.id" class="mt-4 pt-4 border-t border-gray-100 grid md:grid-cols-5 gap-3 items-end" @submit.prevent="saveEdit(b)">
          <div><label class="label" :for="`e-d-${b.id}`">Date</label><input :id="`e-d-${b.id}`" v-model="edit.date" type="date" class="input" required /></div>
          <div><label class="label" :for="`e-t-${b.id}`">Start</label><input :id="`e-t-${b.id}`" v-model="edit.time" type="time" class="input" required /></div>
          <div><label class="label" :for="`e-m-${b.id}`">Minutes</label><input :id="`e-m-${b.id}`" v-model.number="edit.minutes" type="number" min="15" max="240" step="5" class="input" required /></div>
          <div><label class="label" :for="`e-i-${b.id}`">Instructor</label>
            <select :id="`e-i-${b.id}`" v-model="edit.instructor_id" class="input"><option value="">Not assigned</option><option v-for="i in instructors" :key="i.id" :value="i.id">{{ i.name }}</option></select>
          </div>
          <div><label class="label" :for="`e-s-${b.id}`">Status</label>
            <select :id="`e-s-${b.id}`" v-model="edit.status" class="input"><option value="pending">Pending</option><option value="confirmed">Confirmed</option></select>
          </div>
          <div class="md:col-span-5"><label class="label" :for="`e-n-${b.id}`">Notes</label><input :id="`e-n-${b.id}`" v-model="edit.notes" class="input" /></div>
          <div class="md:col-span-5 flex gap-3"><button class="btn-primary px-5 py-2" :disabled="busy === b.id">{{ busy === b.id ? 'Saving…' : 'Save changes' }}</button><button type="button" class="btn-ghost px-4 py-2" @click="editing = ''">Close</button></div>
        </form>

        <!-- Log -->
        <form v-if="logging === b.id" class="mt-4 pt-4 border-t border-gray-100 grid md:grid-cols-4 gap-3 items-end" @submit.prevent="saveLog(b)">
          <p v-if="!b.instructor_id" class="md:col-span-4 text-sm text-yellow-700">Assign an instructor first (Edit), so the right person is paid.</p>
          <div><label class="label" :for="`g-s-${b.id}`">What happened</label>
            <select :id="`g-s-${b.id}`" v-model="logForm.status" class="input"><option value="completed">Completed</option><option value="weather_hold">Weather hold</option><option value="no_show">No-show</option></select>
          </div>
          <div><label class="label" :for="`g-a-${b.id}`">Started</label><input :id="`g-a-${b.id}`" v-model="logForm.start" type="time" class="input" required /></div>
          <div><label class="label" :for="`g-b-${b.id}`">Ended</label><input :id="`g-b-${b.id}`" v-model="logForm.end" type="time" class="input" required /></div>
          <div><label class="label" :for="`g-m-${b.id}`">Miles driven</label><input :id="`g-m-${b.id}`" v-model.number="logForm.miles" type="number" min="0" step="0.1" class="input" /></div>
          <div class="md:col-span-2"><label class="label" :for="`g-k-${b.id}`">Skills covered (comma separated)</label><input :id="`g-k-${b.id}`" v-model="logForm.skills" class="input" /></div>
          <div class="md:col-span-2"><label class="label" :for="`g-n-${b.id}`">Next focus</label><input :id="`g-n-${b.id}`" v-model="logForm.next_focus" class="input" /></div>
          <div class="md:col-span-4"><label class="label" :for="`g-p-${b.id}`">Progress notes</label><textarea :id="`g-p-${b.id}`" v-model="logForm.progress" class="input" rows="2" /></div>
          <label class="flex items-center gap-2 text-sm"><input v-model="logForm.weather" type="checkbox" class="w-4 h-4" /> Weather affected</label>
          <label class="flex items-center gap-2 text-sm"><input v-model="logForm.safety" type="checkbox" class="w-4 h-4" /> Safety incident</label>
          <div v-if="logForm.safety" class="md:col-span-4"><label class="label" :for="`g-i-${b.id}`">What happened</label><input :id="`g-i-${b.id}`" v-model="logForm.incident" class="input" /></div>
          <div class="md:col-span-4 flex gap-3"><button class="btn-primary px-5 py-2" :disabled="busy === b.id || !b.instructor_id">{{ busy === b.id ? 'Saving…' : 'Save lesson log' }}</button><button type="button" class="btn-ghost px-4 py-2" @click="logging = ''">Close</button></div>
        </form>
      </li>
    </ul>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { supabase } from '@/utils/supabase'
import { addDays, dateET, etToIso, fmtDateTime, fmtTime, hhmmET, label, statusBadge, titleCase, todayET } from '@/utils/format'

const route = useRoute()
const router = useRouter()
const STATUSES = ['pending', 'confirmed', 'completed', 'weather_hold', 'no_show', 'cancelled']

const clients = ref<any[]>([])
const instructors = ref<{ id: string; name: string }[]>([])
const zones = ref<{ id: string; display_name: string }[]>([])
const bookings = ref<any[]>([])
const swimmers = ref<any[]>([])
const addresses = ref<any[]>([])
const credits = ref<any[]>([])
const loading = ref(true)
const saving = ref(false)
const busy = ref('')
const error = ref('')
const notice = ref('')
const showNew = ref(false)
const editing = ref('')
const logging = ref('')

const filters = reactive({ from: addDays(todayET(), -14), to: addDays(todayET(), 30), status: '', q: '', client: '' })
const form = reactive({
  mode: 'scheduled' as 'scheduled' | 'completed', client_id: '', swimmer_id: '', address_id: '', credit_id: '', instructor_id: '',
  date: todayET(), time: '16:00', minutes: 30,
  final_status: 'completed', miles: 0, skills: '', progress: '', next_focus: '',
})
const edit = reactive({ date: '', time: '', minutes: 30, instructor_id: '', status: 'confirmed', notes: '' })
const logForm = reactive({ status: 'completed', start: '', end: '', miles: 0, skills: '', next_focus: '', progress: '', weather: false, safety: false, incident: '' })

const instructorName = (id: string | null) => (id ? instructors.value.find((i) => i.id === id)?.name ?? 'Instructor' : 'Not assigned')
const zoneName = (id: string) => zones.value.find((z) => z.id === id)?.display_name ?? titleCase(id)
const minutesOf = (b: any) => Math.round((new Date(b.scheduled_end).getTime() - new Date(b.scheduled_start).getTime()) / 60000)
const canEdit = (b: any) => b.status === 'pending' || b.status === 'confirmed'
const skillsOf = (t: string) => t.split(',').map((s) => s.trim()).filter(Boolean)

const visible = computed(() => {
  const q = filters.q.trim().toLowerCase()
  return bookings.value.filter((b) => {
    if (filters.client && b.client_id !== filters.client) return false
    if (!q) return true
    return `${b.swimmer?.nickname ?? ''} ${b.client?.full_name ?? ''} ${instructorName(b.instructor_id)}`.toLowerCase().includes(q)
  })
})

async function load() {
  loading.value = true
  let q = supabase.from('bookings')
    .select('id, group_lesson_id, status, zone_id, client_id, instructor_id, scheduled_start, scheduled_end, window_start, window_end, time_pending, notes, swimmer:swimmers(nickname), address:client_addresses(city), client:profiles!bookings_client_id_fkey(full_name)')
    .gte('scheduled_start', etToIso(filters.from, '00:00'))
    .lt('scheduled_start', etToIso(addDays(filters.to, 1), '00:00'))
    .order('scheduled_start')
  if (filters.status) q = q.eq('status', filters.status)
  const { data, error: err } = await q
  if (err) error.value = err.message
  bookings.value = data ?? []
  loading.value = false
}

async function loadClientData() {
  Object.assign(form, { swimmer_id: '', address_id: '', credit_id: '' })
  swimmers.value = []; addresses.value = []; credits.value = []
  if (!form.client_id) return
  const [s, a, c] = await Promise.all([
    supabase.from('swimmers').select('id, nickname').eq('client_id', form.client_id).eq('is_active', true).order('created_at'),
    supabase.from('client_addresses').select('id, label, address_line1, city, is_primary').eq('client_id', form.client_id).eq('is_active', true).order('created_at'),
    supabase.from('client_credits').select('id, package_id, remaining_lessons').eq('client_id', form.client_id).eq('is_active', true).gt('remaining_lessons', 0).order('purchased_at'),
  ])
  swimmers.value = s.data ?? []; addresses.value = a.data ?? []; credits.value = c.data ?? []
  if (swimmers.value.length === 1) form.swimmer_id = swimmers.value[0].id
  const main = addresses.value.find((x) => x.is_primary) ?? addresses.value[0]
  if (main) form.address_id = main.id
  if (credits.value.length) form.credit_id = credits.value[0].id
}

function toggleNew() { showNew.value = !showNew.value; error.value = ''; notice.value = '' }
function clearClient() { filters.client = ''; router.replace({ query: {} }) }

/** Ask the database whether the instructor is free (hours, overlaps, daily cap). */
async function instructorFree(instId: string, startIso: string, endIso: string, excludeId?: string): Promise<boolean> {
  const { data, error: err } = await supabase.rpc('can_instructor_take_booking', { p_instructor_id: instId, p_start: startIso, p_end: endIso, p_exclude_booking_id: excludeId ?? null })
  if (err) throw err
  return Boolean(data)
}

async function addLesson() {
  error.value = ''; notice.value = ''
  if (!(form.minutes >= 15 && form.minutes <= 240)) { error.value = 'Lessons must be 15 to 240 minutes.'; return }
  const start = etToIso(form.date, form.time)
  const end = new Date(new Date(start).getTime() + form.minutes * 60000).toISOString()
  const completed = form.mode === 'completed'
  if (completed && !form.instructor_id) { error.value = 'Choose the instructor who taught this lesson.'; return }
  if (completed && new Date(start).getTime() > Date.now()) { error.value = 'That time is in the future. Choose “Upcoming lesson” instead.'; return }
  if (!completed && new Date(start).getTime() < Date.now() - 5 * 60000) { error.value = 'That time is in the past. Choose “Already taught” to log it.'; return }
  saving.value = true
  try {
    if (form.instructor_id && !completed) {
      const free = await instructorFree(form.instructor_id, start, end)
      if (!free && !window.confirm('This instructor looks busy then (outside their hours, an overlap or the daily limit). Add the lesson anyway?')) { saving.value = false; return }
    }
    const credit = credits.value.find((c) => c.id === form.credit_id)
    const addr = (await supabase.from('client_addresses').select('zone_id').eq('id', form.address_id).single())
    if (addr.error) throw addr.error
    const { data: created, error: bErr } = await supabase.from('bookings').insert({
      client_id: form.client_id, swimmer_id: form.swimmer_id, address_id: form.address_id, credit_id: form.credit_id, package_id: credit?.package_id,
      zone_id: addr.data.zone_id, instructor_id: form.instructor_id || null, status: 'confirmed', scheduled_start: start, scheduled_end: end,
    }).select('id').single()
    if (bErr) throw bErr
    if (completed) {
      const { error: rErr } = await supabase.rpc('owner_complete_lesson', {
        p_booking_id: created.id, p_status: form.final_status, p_started_at: start, p_ended_at: end, p_skills: skillsOf(form.skills),
        p_progress_notes: form.progress.trim() || null, p_next_focus: form.next_focus.trim() || null, p_mileage_miles: Number(form.miles) || 0,
        p_weather_flag: form.final_status === 'weather_hold', p_safety_incident: false, p_incident_notes: null,
      })
      if (rErr) { await supabase.from('bookings').delete().eq('id', created.id); throw rErr }   // don't leave a half-entered lesson behind
    }
    notice.value = completed ? 'Lesson added and logged.' : 'Lesson added.'
    Object.assign(form, { minutes: 30, miles: 0, skills: '', progress: '', next_focus: '' })
    await Promise.all([load(), loadClientData()])
  } catch (e: any) {
    error.value = e?.message ?? 'Could not add the lesson'
  } finally { saving.value = false }
}

function startEdit(b: any) {
  logging.value = ''; editing.value = b.id
  Object.assign(edit, { date: dateET(b.scheduled_start), time: hhmmET(b.scheduled_start), minutes: minutesOf(b), instructor_id: b.instructor_id ?? '', status: b.status, notes: b.notes ?? '' })
}

async function saveEdit(b: any) {
  error.value = ''; notice.value = ''
  if (!(edit.minutes >= 15 && edit.minutes <= 240)) { error.value = 'Lessons must be 15 to 240 minutes.'; return }
  busy.value = b.id
  try {
    const start = etToIso(edit.date, edit.time)
    const end = new Date(new Date(start).getTime() + edit.minutes * 60000).toISOString()
    const changed = start !== b.scheduled_start || end !== b.scheduled_end || edit.instructor_id !== (b.instructor_id ?? '')
    if (edit.instructor_id && changed) {
      const free = await instructorFree(edit.instructor_id, start, end, b.id)
      if (!free && !window.confirm('This instructor looks busy then (outside their hours, an overlap or the daily limit). Save anyway?')) { busy.value = ''; return }
    }
    const { error: err } = await supabase.from('bookings').update({
      scheduled_start: start, scheduled_end: end, instructor_id: edit.instructor_id || null, status: edit.status, notes: edit.notes.trim() || null,
      ...(b.time_pending ? { time_pending: false } : {}),
    }).eq('id', b.id)
    if (err) throw err
    notice.value = 'Lesson updated.'; editing.value = ''
    await load()
  } catch (e: any) { error.value = e?.message ?? 'Could not save' } finally { busy.value = '' }
}

function startLog(b: any) {
  editing.value = ''; logging.value = b.id
  Object.assign(logForm, { status: 'completed', start: hhmmET(b.scheduled_start), end: hhmmET(b.scheduled_end), miles: 0, skills: '', next_focus: '', progress: '', weather: false, safety: false, incident: '' })
}

async function saveLog(b: any) {
  error.value = ''; notice.value = ''
  const day = dateET(b.scheduled_start)
  const start = etToIso(day, logForm.start)
  const end = etToIso(day, logForm.end)
  if (new Date(end) <= new Date(start)) { error.value = 'The end time must be after the start time.'; return }
  busy.value = b.id
  const { error: err } = await supabase.rpc('owner_complete_lesson', {
    p_booking_id: b.id, p_status: logForm.status, p_started_at: start, p_ended_at: end, p_skills: skillsOf(logForm.skills),
    p_progress_notes: logForm.progress.trim() || null, p_next_focus: logForm.next_focus.trim() || null, p_mileage_miles: Number(logForm.miles) || 0,
    p_weather_flag: logForm.weather || logForm.status === 'weather_hold', p_safety_incident: logForm.safety, p_incident_notes: logForm.safety ? logForm.incident.trim() || null : null,
  })
  busy.value = ''
  if (err) { error.value = err.message; return }
  notice.value = 'Lesson logged.'; logging.value = ''
  await load()
}

async function cancel(b: any) {
  if (!window.confirm('Cancel this lesson? The client keeps their lesson credit.')) return
  error.value = ''; notice.value = ''; busy.value = b.id
  const { error: err } = await supabase.from('bookings').update({ status: 'cancelled', cancellation_reason: 'Cancelled by owner', cancelled_at: new Date().toISOString() }).eq('id', b.id)
  busy.value = ''
  if (err) { error.value = err.message; return }
  notice.value = 'Lesson cancelled.'
  await load()
}

async function remove(b: any) {
  if (!window.confirm('Delete this lesson permanently? (Cancel it instead if you want a record.)')) return
  error.value = ''; notice.value = ''; busy.value = b.id
  const { error: err } = await supabase.from('bookings').delete().eq('id', b.id)
  busy.value = ''
  if (err) { error.value = err.message; return }
  notice.value = 'Lesson deleted.'
  await load()
}

onMounted(async () => {
  const presetClient = typeof route.query.client === 'string' ? route.query.client : ''
  const [c, i, z] = await Promise.all([
    supabase.from('profiles').select('id, full_name, email').eq('role', 'client').order('full_name'),
    supabase.from('instructor_profiles').select('id, is_active, profiles(full_name)').order('hire_date'),
    supabase.from('zones').select('id, display_name'),
  ])
  clients.value = c.data ?? []
  instructors.value = (i.data ?? []).map((x: any) => ({ id: x.id, name: (x.profiles?.full_name ?? 'Unnamed') + (x.is_active ? '' : ' (inactive)') }))
  zones.value = (z.data ?? []) as any
  if (presetClient) {
    filters.client = presetClient
    filters.from = addDays(todayET(), -90); filters.to = addDays(todayET(), 120)
    form.client_id = presetClient
    await loadClientData()
  }
  await load()
})
</script>

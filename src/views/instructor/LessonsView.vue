<template>
  <div>
    <h1 class="text-3xl font-bold mb-1">Lessons</h1>
    <p class="text-gray-600 mb-8">Log lessons you’ve taught and review your history.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <section class="mb-10">
        <h2 class="text-xl font-semibold mb-3">Needs a lesson log <span v-if="due.length" class="badge-warning ml-2">{{ due.length }}</span></h2>
        <p v-if="!due.length" class="text-gray-600">You’re all caught up.</p>
        <ul class="space-y-3">
          <li v-for="b in due" :key="b.id" class="card p-5">
            <div class="flex flex-wrap items-center justify-between gap-3">
              <div>
                <p class="font-medium">{{ fmtDateTime(b.scheduled_start) }} · {{ b.swimmer?.nickname }}</p>
                <p class="text-sm text-gray-600">{{ b.address?.city }}</p>
              </div>
              <button type="button" class="btn-primary px-4 py-2" @click="open(b)">{{ form.id === b.id ? 'Editing…' : 'Log lesson' }}</button>
            </div>

            <form v-if="form.id === b.id" class="mt-4 border-t border-gray-100 pt-4 space-y-4" @submit.prevent="submit(b)">
              <div>
                <label class="label" :for="`st-${b.id}`">What happened?</label>
                <select :id="`st-${b.id}`" v-model="form.status" class="input">
                  <option value="completed">Lesson completed</option><option value="weather_hold">Weather hold</option><option value="no_show">Client no-show</option>
                </select>
              </div>
              <template v-if="form.status === 'completed'">
                <div class="grid sm:grid-cols-2 gap-4">
                  <div><label class="label" :for="`s-${b.id}`">Start time</label><input :id="`s-${b.id}`" v-model="form.start" type="time" class="input" /></div>
                  <div><label class="label" :for="`e-${b.id}`">End time</label><input :id="`e-${b.id}`" v-model="form.end" type="time" class="input" /></div>
                </div>
                <div><label class="label" :for="`sk-${b.id}`">Skills covered (comma separated)</label><input :id="`sk-${b.id}`" v-model="form.skills" class="input" placeholder="front float, kicking, breath control" /></div>
                <div><label class="label" :for="`pn-${b.id}`">Progress notes (parents can read this)</label><textarea :id="`pn-${b.id}`" v-model="form.notes" class="input" rows="3" /></div>
                <div><label class="label" :for="`nf-${b.id}`">Next focus</label><input :id="`nf-${b.id}`" v-model="form.next" class="input" /></div>
                <div class="max-w-[12rem]"><label class="label" :for="`mi-${b.id}`">Miles driven</label><input :id="`mi-${b.id}`" v-model.number="form.miles" type="number" min="0" step="0.1" class="input" /></div>
              </template>
              <label class="flex items-center gap-2"><input v-model="form.incident" type="checkbox" class="w-4 h-4" /> A safety incident occurred</label>
              <div v-if="form.incident"><label class="label" :for="`in-${b.id}`">Describe the incident</label><textarea :id="`in-${b.id}`" v-model="form.incidentNotes" class="input" rows="2" required /></div>
              <div class="flex gap-3">
                <button class="btn-primary px-5 py-2" :disabled="saving">{{ saving ? 'Saving…' : 'Submit log' }}</button>
                <button type="button" class="btn-ghost px-4 py-2" @click="form.id = ''">Cancel</button>
              </div>
            </form>
          </li>
        </ul>
      </section>

      <section>
        <div class="flex flex-wrap items-end justify-between gap-3 mb-3">
          <h2 class="text-xl font-semibold">History</h2>
          <p class="text-sm text-gray-600">Last 30 days: <strong>{{ monthCompleted }}</strong> completed · <strong>{{ money(monthPay) }}</strong> earned</p>
        </div>
        <p v-if="!logs.length" class="text-gray-600">No lessons logged yet.</p>
        <ul class="space-y-2">
          <li v-for="l in logs" :key="l.id" class="card p-4">
            <div class="flex flex-wrap items-center justify-between gap-2">
              <p class="font-medium">{{ l.started_at ? fmtDateTime(l.started_at) : fmtDateTime(l.created_at) }} · {{ l.swimmer?.nickname }}</p>
              <span :class="statusBadge(l.status)">{{ label(l.status) }}</span>
            </div>
            <p v-if="l.skills_covered?.length" class="text-sm text-gray-600 mt-1">Skills: {{ l.skills_covered.join(', ') }}</p>
            <p v-if="l.progress_notes" class="text-sm text-gray-700 mt-1">{{ l.progress_notes }}</p>
            <p class="text-sm text-gray-500 mt-1">
              <span v-if="l.duration_minutes">{{ l.duration_minutes }} min · </span>{{ money(l.instructor_pay_cents) }}<span v-if="l.mileage_pay_cents"> + {{ money(l.mileage_pay_cents) }} mileage</span>
            </p>
          </li>
        </ul>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { useInstructorStore } from '@/stores/instructor'
import { addDays, etToIso, fmtDateTime, label, money, statusBadge, todayET } from '@/utils/format'

const auth = useAuthStore()
const store = useInstructorStore()
const due = ref<any[]>([])
const logs = ref<any[]>([])
const loading = ref(true)
const saving = ref(false)
const error = ref('')
const notice = ref('')
const form = reactive({ id: '', status: 'completed', start: '', end: '', skills: '', notes: '', next: '', miles: 0, incident: false, incidentNotes: '' })

const cutoff = etToIso(addDays(todayET(), -30), '00:00')
const monthLogs = computed(() => logs.value.filter((l) => (l.started_at ?? l.created_at) >= cutoff))
const monthCompleted = computed(() => monthLogs.value.filter((l) => l.status === 'completed').length)
const monthPay = computed(() => monthLogs.value.reduce((n, l) => n + (l.instructor_pay_cents ?? 0) + (l.mileage_pay_cents ?? 0), 0))

const hhmm = (iso: string) => new Date(iso).toLocaleTimeString('en-GB', { timeZone: 'America/New_York', hour: '2-digit', minute: '2-digit' })

async function load() {
  if (!auth.user) return
  const [d, l] = await Promise.all([
    supabase.from('bookings').select('id, scheduled_start, scheduled_end, swimmer:swimmers(nickname), address:client_addresses(city)')
      .eq('instructor_id', auth.user.id).in('status', ['pending', 'confirmed']).lt('scheduled_end', new Date().toISOString()).order('scheduled_start'),
    supabase.from('lesson_logs').select('id, status, started_at, created_at, duration_minutes, skills_covered, progress_notes, instructor_pay_cents, mileage_pay_cents, swimmer:swimmers(nickname)')
      .eq('instructor_id', auth.user.id).order('created_at', { ascending: false }).limit(50),
  ])
  const err = d.error ?? l.error
  if (err) error.value = err.message
  due.value = d.data ?? []
  logs.value = l.data ?? []
  loading.value = false
}

function open(b: any) {
  Object.assign(form, { id: b.id, status: 'completed', start: hhmm(b.scheduled_start), end: hhmm(b.scheduled_end), skills: '', notes: '', next: '', miles: 0, incident: false, incidentNotes: '' })
}

async function submit(b: any) {
  error.value = ''; notice.value = ''; saving.value = true
  try {
    const day = (iso: string) => new Date(iso).toLocaleDateString('en-CA', { timeZone: 'America/New_York' })
    const completed = form.status === 'completed'
    if (completed && form.end <= form.start) throw new Error('The end time must be after the start time.')
    await store.markLessonComplete(b.id, {
      status: form.status as 'completed' | 'weather_hold' | 'no_show',
      startedAt: completed ? etToIso(day(b.scheduled_start), form.start) : undefined,
      endedAt: completed ? etToIso(day(b.scheduled_start), form.end) : undefined,
      skillsCovered: completed ? form.skills.split(',').map((s) => s.trim()).filter(Boolean) : undefined,
      progressNotes: completed ? form.notes.trim() || undefined : undefined,
      nextFocus: completed ? form.next.trim() || undefined : undefined,
      mileageMiles: completed ? Math.max(0, Number(form.miles) || 0) : undefined,
      weatherFlag: form.status === 'weather_hold',
      safetyIncident: form.incident,
      incidentNotes: form.incident ? form.incidentNotes.trim() : undefined,
    })
    notice.value = 'Lesson logged.'
    form.id = ''
    await load()
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not save the lesson log'
  } finally { saving.value = false }
}

onMounted(load)
</script>

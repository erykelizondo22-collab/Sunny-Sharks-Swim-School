<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Dispatch board</h1>
        <p class="text-gray-600">Assign instructors to booked lessons. Only instructors who serve the lesson’s zone and are free at that time can be assigned.</p>
      </div>
      <div class="flex flex-wrap items-end gap-3">
        <div><label class="label" for="d-from">From</label><input id="d-from" v-model="from" type="date" class="input" @change="load" /></div>
        <div><label class="label" for="d-to">To</label><input id="d-to" v-model="to" type="date" class="input" @change="load" /></div>
        <button type="button" class="btn-accent px-5 py-3" :disabled="optimizing || !unassigned.length" @click="autoAssign">{{ optimizing ? 'Assigning…' : 'Auto-assign all' }}</button>
      </div>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <section class="mb-10">
        <h2 class="text-xl font-semibold mb-3">Needs an instructor <span class="badge-warning ml-2">{{ unassigned.length }}</span></h2>
        <p v-if="!unassigned.length" class="text-gray-600">Everything in this range is assigned.</p>
        <ul class="space-y-3">
          <li v-for="b in unassigned" :key="b.id" class="card p-5 flex flex-wrap items-center justify-between gap-4">
            <div>
              <p class="font-medium">{{ fmtDateTime(b.scheduled_start) }} – {{ fmtTime(b.scheduled_end) }}</p>
              <p class="text-sm text-gray-600">{{ b.swimmer?.nickname }} · {{ b.client?.full_name || 'Client' }} · {{ b.address?.city }} ({{ titleCase(b.zone_id) }})</p>
            </div>
            <div class="flex items-center gap-2">
              <select v-model="choice[b.id]" class="input min-w-[12rem]" :aria-label="`Instructor for ${b.swimmer?.nickname}`">
                <option value="" disabled>Choose instructor…</option>
                <option v-for="i in eligible(b)" :key="i.id" :value="i.id">{{ i.name }}</option>
              </select>
              <button type="button" class="btn-primary px-4 py-3" :disabled="!choice[b.id] || busy === b.id" @click="assign(b)">Assign</button>
            </div>
            <p v-if="!eligible(b).length" class="w-full text-sm text-yellow-700">No active instructor serves {{ titleCase(b.zone_id) }}. Add the zone to an instructor under Instructors.</p>
          </li>
        </ul>
      </section>

      <section>
        <h2 class="text-xl font-semibold mb-3">Assigned <span class="badge-primary ml-2">{{ assigned.length }}</span></h2>
        <p v-if="!assigned.length" class="text-gray-600">Nothing assigned in this range.</p>
        <div v-for="g in assignedByInstructor" :key="g.id" class="mb-6">
          <h3 class="font-medium mb-2">{{ g.name }} <span class="text-sm text-gray-500">· {{ g.items.length }} lesson{{ g.items.length === 1 ? '' : 's' }}</span></h3>
          <ul class="space-y-2">
            <li v-for="b in g.items" :key="b.id" class="card p-4 flex flex-wrap items-center justify-between gap-3">
              <div>
                <p class="font-medium">{{ fmtDateTime(b.scheduled_start) }} – {{ fmtTime(b.scheduled_end) }}</p>
                <p class="text-sm text-gray-600">{{ b.swimmer?.nickname }} · {{ b.address?.city }}</p>
              </div>
              <div class="flex items-center gap-3">
                <span :class="statusBadge(b.status)">{{ label(b.status) }}</span>
                <button type="button" class="btn-ghost px-3 py-2 text-sm" :disabled="busy === b.id" @click="unassign(b)">Unassign</button>
              </div>
            </li>
          </ul>
        </div>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { supabase, ownerDispatch } from '@/utils/supabase'
import { addDays, etToIso, fmtDateTime, fmtTime, label, statusBadge, titleCase, todayET } from '@/utils/format'

interface Inst { id: string; name: string; zones: string[] }
const from = ref(todayET())
const to = ref(addDays(todayET(), 14))
const bookings = ref<any[]>([])
const instructors = ref<Inst[]>([])
const choice = reactive<Record<string, string>>({})
const loading = ref(true)
const busy = ref('')
const optimizing = ref(false)
const error = ref('')
const notice = ref('')

const unassigned = computed(() => bookings.value.filter((b) => !b.instructor_id))
const assigned = computed(() => bookings.value.filter((b) => b.instructor_id))
const nameOf = (id: string) => instructors.value.find((i) => i.id === id)?.name ?? 'Instructor'
const assignedByInstructor = computed(() => {
  const m = new Map<string, any[]>()
  for (const b of assigned.value) (m.get(b.instructor_id) ?? m.set(b.instructor_id, []).get(b.instructor_id)!).push(b)
  return [...m.entries()].map(([id, items]) => ({ id, name: nameOf(id), items }))
})
const eligible = (b: any) => instructors.value.filter((i) => i.zones.includes(b.zone_id))

async function load() {
  loading.value = true; error.value = ''
  const [{ data: bk, error: bErr }, { data: ins, error: iErr }] = await Promise.all([
    supabase.from('bookings')
      .select('id, status, zone_id, instructor_id, scheduled_start, scheduled_end, swimmer:swimmers(nickname), address:client_addresses(city), client:profiles!bookings_client_id_fkey(full_name)')
      .in('status', ['pending', 'confirmed'])
      .gte('scheduled_start', etToIso(from.value, '00:00'))
      .lt('scheduled_start', etToIso(addDays(to.value, 1), '00:00'))
      .order('scheduled_start'),
    supabase.from('instructor_profiles').select('id, service_zones, profiles(full_name)').eq('is_active', true),
  ])
  if (bErr || iErr) error.value = (bErr ?? iErr)!.message
  bookings.value = bk ?? []
  instructors.value = (ins ?? []).map((i: any) => ({ id: i.id, name: i.profiles?.full_name ?? 'Unnamed', zones: i.service_zones ?? [] }))
  loading.value = false
}

async function assign(b: any) {
  error.value = ''; notice.value = ''; busy.value = b.id
  try {
    await ownerDispatch('assign', { bookingId: b.id, instructorId: choice[b.id] })
    notice.value = 'Instructor assigned.'
    delete choice[b.id]
    await load()
  } catch (e) {
    error.value = e instanceof Error ? e.message : 'Could not assign'
  } finally { busy.value = '' }
}

async function unassign(b: any) {
  error.value = ''; notice.value = ''; busy.value = b.id
  try { await ownerDispatch('unassign', { bookingId: b.id }); await load() }
  catch (e) { error.value = e instanceof Error ? e.message : 'Could not unassign' }
  finally { busy.value = '' }
}

async function autoAssign() {
  error.value = ''; notice.value = ''; optimizing.value = true
  try {
    const r: any = await ownerDispatch('optimize', {})
    notice.value = `Auto-assigned ${r?.assigned ?? 0} lesson${r?.assigned === 1 ? '' : 's'}.`
    await load()
  } catch (e) { error.value = e instanceof Error ? e.message : 'Auto-assign failed' }
  finally { optimizing.value = false }
}

onMounted(load)
</script>

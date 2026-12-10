<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold mb-2">Service zones</h1>
        <p class="text-gray-600 max-w-2xl">Where you teach. Customers can only book in active zones, instructors are assigned by zone, and the drive times between zones power route planning. Add a zone any time, or delete one that was never used.</p>
      </div>
      <button type="button" class="btn-primary px-5 py-3" @click="showNew = !showNew">{{ showNew ? 'Close' : '+ Add a zone' }}</button>
    </div>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>

    <!-- Add a zone -->
    <form v-if="showNew" class="card p-6 space-y-4 mb-8 border-primary/30" @submit.prevent="create">
      <h2 class="font-semibold text-lg">New zone</h2>
      <div class="grid sm:grid-cols-2 gap-4">
        <div><label class="label" for="n-name">Zone name</label><input id="n-name" v-model="draft.display_name" class="input" placeholder="e.g. Coral Springs" required /></div>
        <div><label class="label" for="n-city">City shown on addresses</label><input id="n-city" v-model="draft.city" class="input" :placeholder="draft.display_name || 'Same as the name'" /></div>
      </div>
      <div>
        <label class="label" for="n-zip">ZIP codes (comma separated)</label>
        <textarea id="n-zip" v-model="draft.zip_text" class="input font-mono text-sm" rows="2" placeholder="33065, 33071, 33076" required />
      </div>
      <div class="grid sm:grid-cols-3 gap-4 items-end">
        <div><label class="label" for="n-lat">Latitude (centre of zone)</label><input id="n-lat" v-model="draft.lat" class="input" inputmode="decimal" placeholder="26.27" /></div>
        <div><label class="label" for="n-lng">Longitude</label><input id="n-lng" v-model="draft.lng" class="input" inputmode="decimal" placeholder="-80.27" /></div>
        <button type="button" class="btn-outline px-4 py-3" :disabled="locating" @click="locate(draft)">{{ locating ? 'Looking up…' : 'Fill from first ZIP' }}</button>
      </div>
      <p class="text-xs text-gray-500">Latitude/longitude let the route planner estimate drive times to other zones until you enter exact minutes. You can add drive times after saving.</p>
      <div class="flex items-center gap-3">
        <button class="btn-primary px-5 py-2" :disabled="busy === 'new'">{{ busy === 'new' ? 'Adding…' : 'Add zone' }}</button>
        <label class="flex items-center gap-2 text-sm"><input v-model="draft.is_active" type="checkbox" class="w-4 h-4" /> Active (customers can book here)</label>
      </div>
    </form>

    <p v-if="loading" class="text-gray-500">Loading…</p>

    <div class="grid lg:grid-cols-2 gap-6">
      <form v-for="z in rows" :key="z.id" class="card p-6 space-y-4" @submit.prevent="save(z)">
        <div class="flex items-start justify-between gap-3">
          <div>
            <h2 class="font-semibold text-lg">{{ z.display_name }}</h2>
            <p class="text-xs text-gray-400 font-mono">{{ z.id }}</p>
          </div>
          <label class="flex items-center gap-2 text-sm"><input v-model="z.is_active" type="checkbox" class="w-4 h-4" /> Active</label>
        </div>
        <div class="grid sm:grid-cols-2 gap-3">
          <div><label class="label" :for="`dn-${z.id}`">Display name</label><input :id="`dn-${z.id}`" v-model="z.display_name" class="input" required /></div>
          <div><label class="label" :for="`ct-${z.id}`">City</label><input :id="`ct-${z.id}`" v-model="z.city" class="input" required /></div>
        </div>
        <div>
          <label class="label" :for="`zip-${z.id}`">ZIP codes (comma separated)</label>
          <textarea :id="`zip-${z.id}`" v-model="z.zip_text" class="input font-mono text-sm" rows="2" />
        </div>
        <div class="grid sm:grid-cols-3 gap-3 items-end">
          <div><label class="label" :for="`la-${z.id}`">Latitude</label><input :id="`la-${z.id}`" v-model="z.lat" class="input" inputmode="decimal" /></div>
          <div><label class="label" :for="`lo-${z.id}`">Longitude</label><input :id="`lo-${z.id}`" v-model="z.lng" class="input" inputmode="decimal" /></div>
          <button type="button" class="btn-ghost px-3 py-3 text-sm" :disabled="locating" @click="locate(z)">Fill from ZIP</button>
        </div>

        <details class="border border-gray-100 rounded-lg">
          <summary class="cursor-pointer px-4 py-2 text-sm font-medium">Drive times to other zones (minutes)</summary>
          <div class="p-4 grid sm:grid-cols-2 gap-3">
            <div v-for="o in rows.filter((x) => x.id !== z.id)" :key="o.id">
              <label class="label text-xs" :for="`dt-${z.id}-${o.id}`">{{ o.display_name }}</label>
              <input :id="`dt-${z.id}-${o.id}`" v-model="z.drive[o.id]" class="input" inputmode="numeric" :placeholder="`≈ ${estimate(z, o)} (estimated)`" />
            </div>
            <p v-if="rows.length < 2" class="text-sm text-gray-500 sm:col-span-2">Add another zone to set drive times.</p>
          </div>
          <p class="px-4 pb-3 text-xs text-gray-500">Saved both ways: setting {{ z.display_name }} → Weston also sets Weston → {{ z.display_name }}. Leave blank to use the estimate.</p>
        </details>

        <p class="text-sm text-gray-500">
          {{ usage[z.id]?.instructors ?? 0 }} active instructor(s) serve this zone ·
          {{ usage[z.id]?.addresses ?? 0 }} customer address(es) ·
          {{ usage[z.id]?.bookings ?? 0 }} booking(s)
        </p>
        <div class="flex flex-wrap items-center gap-3">
          <button class="btn-primary px-5 py-2" :disabled="busy === z.id">{{ busy === z.id ? 'Saving…' : 'Save' }}</button>
          <span v-if="ok === z.id" class="text-sm text-green-700">Saved</span>
          <button type="button" class="ml-auto text-sm text-red-600 hover:underline" :disabled="busy === z.id" @click="remove(z)">Delete zone</button>
        </div>
      </form>
    </div>
  </div>
</template>

<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { DEFAULT_ROUTING, zoneMinutes, type ZoneGeo } from '@/utils/routing'

interface Row {
  id: string; city: string; display_name: string; zip_text: string; is_active: boolean
  lat: string; lng: string; drive: Record<string, string>; original: Record<string, number>
}
const rows = ref<Row[]>([])
const usage = ref<Record<string, { instructors: number; addresses: number; bookings: number }>>({})
const loading = ref(true)
const busy = ref('')
const ok = ref('')
const error = ref('')
const notice = ref('')
const showNew = ref(false)
const locating = ref(false)
const draft = reactive({ display_name: '', city: '', zip_text: '', lat: '', lng: '', is_active: true })

const geoMap = (): Map<string, ZoneGeo> =>
  new Map(rows.value.map((r) => [r.id, { id: r.id, lat: r.lat === '' ? null : Number(r.lat), lng: r.lng === '' ? null : Number(r.lng), drive: r.original }]))
const estimate = (a: Row, b: Row) => zoneMinutes(a.id, b.id, geoMap(), DEFAULT_ROUTING)

const parseZips = (text: string) => [...new Set(text.split(/[,\s]+/).map((s) => s.trim()).filter(Boolean))]
const parseCoord = (s: string, min: number, max: number, name: string): number | null => {
  const t = String(s ?? '').trim()
  if (!t) return null
  const n = Number(t)
  if (!Number.isFinite(n) || n < min || n > max) throw new Error(`${name} must be a number between ${min} and ${max}.`)
  return n
}
const slugify = (s: string) => s.toLowerCase().normalize('NFKD').replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '').slice(0, 40)

async function load() {
  const [{ data: zones, error: zErr }, { data: inst }, { data: addr }, { data: books }] = await Promise.all([
    supabase.from('zones').select('id, city, display_name, zip_codes, is_active, lat, lng, drive_time_minutes_to').order('display_name'),
    supabase.from('instructor_profiles').select('service_zones').eq('is_active', true),
    supabase.from('client_addresses').select('zone_id'),
    supabase.from('bookings').select('zone_id'),
  ])
  if (zErr) { error.value = zErr.message; loading.value = false; return }
  rows.value = (zones ?? []).map((z: any) => {
    const original: Record<string, number> = { ...(z.drive_time_minutes_to ?? {}) }
    return {
      id: z.id, city: z.city, display_name: z.display_name, zip_text: (z.zip_codes ?? []).join(', '), is_active: z.is_active,
      lat: z.lat == null ? '' : String(z.lat), lng: z.lng == null ? '' : String(z.lng),
      drive: Object.fromEntries(Object.entries(original).map(([k, v]) => [k, String(v)])), original,
    }
  })
  const u: Record<string, { instructors: number; addresses: number; bookings: number }> = {}
  const bump = (id: string, k: 'instructors' | 'addresses' | 'bookings') => { (u[id] ??= { instructors: 0, addresses: 0, bookings: 0 })[k]++ }
  for (const i of inst ?? []) for (const id of (i as any).service_zones ?? []) bump(id, 'instructors')
  for (const a of addr ?? []) bump((a as any).zone_id, 'addresses')
  for (const b of books ?? []) bump((b as any).zone_id, 'bookings')
  usage.value = u
  loading.value = false
}

/** Free ZIP -> coordinates lookup (needs internet access from the browser; fails quietly if blocked). */
async function locate(target: { zip_text: string; lat: string; lng: string }) {
  error.value = ''
  const zip = parseZips(target.zip_text)[0]
  if (!zip || !/^\d{5}$/.test(zip)) { error.value = 'Enter a 5-digit ZIP code first.'; return }
  locating.value = true
  try {
    const res = await fetch(`https://api.zippopotam.us/us/${zip}`)
    if (!res.ok) throw new Error('not found')
    const place = (await res.json())?.places?.[0]
    if (!place) throw new Error('not found')
    target.lat = String(Number(place.latitude)); target.lng = String(Number(place.longitude))
  } catch {
    error.value = 'Couldn’t look that ZIP up automatically. Enter the latitude and longitude by hand (you can copy them from Google Maps: right-click a spot).'
  } finally { locating.value = false }
}

async function create() {
  error.value = ''; notice.value = ''
  try {
    const name = draft.display_name.trim()
    if (!name) throw new Error('Enter a name for the zone.')
    const zips = parseZips(draft.zip_text)
    if (!zips.length) throw new Error('Add at least one ZIP code.')
    const bad = zips.find((s) => !/^\d{5}$/.test(s))
    if (bad) throw new Error(`“${bad}” is not a 5-digit ZIP code.`)
    const lat = parseCoord(draft.lat, -90, 90, 'Latitude')
    const lng = parseCoord(draft.lng, -180, 180, 'Longitude')
    let id = slugify(name)
    if (id.length < 2) throw new Error('Use a name with at least two letters or numbers.')
    const taken = new Set(rows.value.map((r) => r.id))
    for (let n = 2; taken.has(id); n++) id = `${slugify(name).slice(0, 36)}_${n}`
    busy.value = 'new'
    const { error: err } = await supabase.from('zones').insert({
      id, name: id, display_name: name, city: draft.city.trim() || name, zip_codes: zips, lat, lng, is_active: draft.is_active, drive_time_minutes_to: {},
    })
    if (err) throw err
    Object.assign(draft, { display_name: '', city: '', zip_text: '', lat: '', lng: '', is_active: true })
    showNew.value = false
    notice.value = `${name} added. Add it to an instructor’s service zones (Instructors page) so lessons there can be assigned.`
    await load()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not add the zone'
  } finally { busy.value = '' }
}

async function save(z: Row) {
  error.value = ''; ok.value = ''; notice.value = ''
  try {
    const zips = parseZips(z.zip_text)
    const bad = zips.find((s) => !/^\d{5}$/.test(s))
    if (bad) throw new Error(`“${bad}” is not a 5-digit ZIP code.`)
    const lat = parseCoord(z.lat, -90, 90, 'Latitude')
    const lng = parseCoord(z.lng, -180, 180, 'Longitude')

    // Drive times: blank = remove; otherwise whole minutes 1..300
    const next: Record<string, number> = {}
    for (const o of rows.value) {
      if (o.id === z.id) continue
      const raw = String(z.drive[o.id] ?? '').trim()
      if (!raw) continue
      const n = Number(raw)
      if (!Number.isInteger(n) || n < 1 || n > 300) throw new Error(`Drive time to ${o.display_name} must be a whole number of minutes (1–300).`)
      next[o.id] = n
    }
    busy.value = z.id
    const { error: err } = await supabase.from('zones').update({
      display_name: z.display_name.trim(), city: z.city.trim(), zip_codes: zips, is_active: z.is_active, lat, lng, drive_time_minutes_to: next,
    }).eq('id', z.id)
    if (err) throw err

    // Mirror each changed time onto the other zone so A→B and B→A agree
    for (const o of rows.value) {
      if (o.id === z.id) continue
      const had = z.original[o.id]
      const now = next[o.id]
      if (had === now) continue
      const theirs = { ...o.original }
      if (now === undefined) delete theirs[z.id]; else theirs[z.id] = now
      const { error: e2 } = await supabase.from('zones').update({ drive_time_minutes_to: theirs }).eq('id', o.id)
      if (e2) throw e2
    }
    ok.value = z.id
    setTimeout(() => { if (ok.value === z.id) ok.value = '' }, 3000)
    await load()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not save'
  } finally { busy.value = '' }
}

async function remove(z: Row) {
  error.value = ''; notice.value = ''
  if (!window.confirm(`Delete ${z.display_name}? This can’t be undone. (Zones that already have customer addresses or bookings can’t be deleted; turn them off instead.)`)) return
  busy.value = z.id
  const { error: err } = await supabase.rpc('owner_delete_zone', { p_zone: z.id })
  busy.value = ''
  if (err) { error.value = err.message; return }
  notice.value = `${z.display_name} deleted.`
  await load()
}

onMounted(load)
</script>

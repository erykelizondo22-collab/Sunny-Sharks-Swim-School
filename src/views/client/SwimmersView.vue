<template>
  <div>
    <div class="flex flex-wrap items-center justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Swimmers</h1>
        <p class="text-gray-600">Who’s taking lessons. We only ask for a first name or nickname.</p>
      </div>
      <button v-if="!editing" type="button" class="btn-primary" @click="startNew">+ Add swimmer</button>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>

    <form v-if="editing" class="card p-6 mb-8 space-y-4 max-w-2xl" @submit.prevent="save">
      <h2 class="font-semibold text-lg">{{ form.id ? 'Edit swimmer' : 'New swimmer' }}</h2>
      <div class="grid sm:grid-cols-2 gap-4">
        <div><label class="label" for="sw-n">First name or nickname</label><input id="sw-n" v-model="form.nickname" class="input" required maxlength="40" /></div>
        <div>
          <label class="label" for="sw-a">Age group</label>
          <select id="sw-a" v-model="form.age_group" class="input" required>
            <option v-for="a in AGE_GROUPS" :key="a" :value="a">{{ a }}</option>
          </select>
        </div>
      </div>
      <div>
        <label class="label" for="sw-s">Current skill level</label>
        <select id="sw-s" v-model="form.skill_level" class="input">
          <option v-for="s in SKILL_LEVELS" :key="s" :value="s">{{ titleCase(s) }}</option>
        </select>
      </div>
      <div>
        <label class="label" for="sw-b">Birthday (needed for group lessons)</label>
        <input id="sw-b" v-model="form.date_of_birth" type="date" class="input max-w-xs" :max="todayStr" />
        <p class="text-xs text-gray-500 mt-1">Group lessons keep toddlers (3 and under) together, so we need to know their age.</p>
      </div>
      <div><label class="label" for="sw-c">Comfort notes</label><textarea id="sw-c" v-model="form.comfort_notes" class="input" rows="2" placeholder="e.g. nervous about putting face in water" /></div>
      <div><label class="label" for="sw-m">Medical or safety notes</label><textarea id="sw-m" v-model="form.medical_notes" class="input" rows="2" placeholder="Anything your instructor should know" /></div>
      <div class="flex gap-3">
        <button class="btn-primary" :disabled="saving">{{ saving ? 'Saving…' : 'Save swimmer' }}</button>
        <button type="button" class="btn-ghost" @click="cancel">Cancel</button>
      </div>
    </form>

    <p v-if="loading" class="text-gray-500">Loading…</p>
    <p v-else-if="!swimmers.length && !editing" class="text-gray-600">No swimmers yet. Add one to start booking lessons.</p>

    <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
      <div v-for="s in swimmers" :key="s.id" class="card p-5">
        <p class="font-semibold text-lg">{{ s.nickname }}</p>
        <p class="text-sm text-gray-600">{{ s.age_group }} · {{ titleCase(s.skill_level) }}</p>
        <p v-if="s.comfort_notes" class="text-sm text-gray-700 mt-2">{{ s.comfort_notes }}</p>
        <p v-if="signedIds.has(s.id)" class="text-sm text-green-700 mt-2">✓ Waiver signed · <router-link :to="`/client/waiver?swimmer=${s.id}`" class="underline">view</router-link></p>
        <router-link v-else :to="`/client/waiver?swimmer=${s.id}`" class="inline-block mt-2 text-sm font-medium text-amber-800 bg-amber-50 border border-amber-300 rounded px-2 py-1">Sign waiver to book lessons</router-link>
        <div class="flex gap-3 mt-4 text-sm">
          <button type="button" class="text-primary hover:underline" @click="edit(s)">Edit</button>
          <button type="button" class="text-red-600 hover:underline" @click="archive(s)">Remove</button>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useAuthStore } from '@/stores/auth'
import { SKILL_LEVELS, titleCase } from '@/utils/format'

const auth = useAuthStore()
const AGE_GROUPS = ['Under 3', '3–5', '6–8', '9–12', 'Teen', 'Adult']

const swimmers = ref<any[]>([])
const signedIds = ref<Set<string>>(new Set())
const loading = ref(true)
const saving = ref(false)
const editing = ref(false)
const error = ref('')
const blank = () => ({ id: '', nickname: '', age_group: '6–8', skill_level: 'water_acclimation', date_of_birth: '', comfort_notes: '', medical_notes: '' })
const todayStr = new Date().toISOString().slice(0, 10)
const form = reactive<any>(blank())

async function load() {
  const { data, error: err } = await supabase.from('swimmers').select('*').eq('is_active', true).order('created_at')
  if (err) error.value = err.message
  swimmers.value = data ?? []
  const [sig, cur] = await Promise.all([
    supabase.from('waiver_signatures').select('swimmer_id, waiver_version'),
    supabase.from('waiver_versions').select('version, requires_resign').order('version', { ascending: false }),
  ])
  const need = Math.max(1, ...((cur.data ?? []).filter((v: any) => v.requires_resign).map((v: any) => v.version)))
  signedIds.value = new Set((sig.data ?? []).filter((x: any) => x.waiver_version >= need).map((x: any) => x.swimmer_id))
  loading.value = false
}

function startNew() { Object.assign(form, blank()); editing.value = true }
function edit(s: any) { Object.assign(form, { ...blank(), ...s, date_of_birth: s.date_of_birth ?? '', comfort_notes: s.comfort_notes ?? '', medical_notes: s.medical_notes ?? '' }); editing.value = true }
function cancel() { editing.value = false; error.value = '' }

async function save() {
  error.value = ''
  if (!auth.user) return
  saving.value = true
  const payload = {
    nickname: form.nickname.trim(), age_group: form.age_group, skill_level: form.skill_level, date_of_birth: form.date_of_birth || null,
    comfort_notes: form.comfort_notes.trim() || null, medical_notes: form.medical_notes.trim() || null,
  }
  const { error: err } = form.id
    ? await supabase.from('swimmers').update(payload).eq('id', form.id)
    : await supabase.from('swimmers').insert({ ...payload, client_id: auth.user.id })
  saving.value = false
  if (err) { error.value = err.message; return }
  editing.value = false
  await load()
}

async function archive(s: any) {
  if (!window.confirm(`Remove ${s.nickname}? Past lesson notes are kept.`)) return
  // Archived, not deleted, so booking history and progress logs stay intact
  const { error: err } = await supabase.from('swimmers').update({ is_active: false }).eq('id', s.id)
  if (err) { error.value = err.message; return }
  await load()
}

onMounted(load)
</script>

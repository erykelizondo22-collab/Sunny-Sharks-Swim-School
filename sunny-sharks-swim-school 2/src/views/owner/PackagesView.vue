<template>
  <div>
    <h1 class="text-3xl font-bold mb-2">Packages</h1>
    <p class="text-gray-600 mb-8">Prices, lesson counts and descriptions shown on the Packages page and in checkout. The four package slots are fixed; hide one to stop selling it.</p>
    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <div class="grid lg:grid-cols-2 gap-6">
      <form v-for="p in rows" :key="p.id" class="card p-6 space-y-4" @submit.prevent="save(p)">
        <div class="flex items-center justify-between">
          <h2 class="font-semibold text-lg">{{ p.id }}</h2>
          <label class="flex items-center gap-2 text-sm"><input v-model="p.is_active" type="checkbox" class="w-4 h-4" /> Offered for sale</label>
        </div>
        <div><label class="label" :for="`n-${p.id}`">Name</label><input :id="`n-${p.id}`" v-model="p.name" class="input" required /></div>
        <div class="grid grid-cols-3 gap-3">
          <div><label class="label" :for="`l-${p.id}`">Lessons</label><input :id="`l-${p.id}`" v-model.number="p.lesson_count" type="number" min="0" class="input" /></div>
          <div><label class="label" :for="`pr-${p.id}`">Price ($)</label><input :id="`pr-${p.id}`" v-model.number="p.price_dollars" type="number" min="0" step="0.01" class="input" /></div>
          <div><label class="label" :for="`o-${p.id}`">Order</label><input :id="`o-${p.id}`" v-model.number="p.display_order" type="number" class="input" /></div>
        </div>
        <p v-if="p.lesson_count > 0" class="text-sm text-gray-500 -mt-2">{{ money(Math.round(p.price_dollars * 100 / p.lesson_count)) }} per lesson</p>
        <div><label class="label" :for="`d-${p.id}`">Description</label><textarea :id="`d-${p.id}`" v-model="p.description" class="input" rows="2" /></div>
        <div><label class="label" :for="`f-${p.id}`">Features (one per line)</label><textarea :id="`f-${p.id}`" v-model="p.features_text" class="input" rows="5" /></div>
        <div>
          <label class="label" :for="`s-${p.id}`">Stripe price ID</label>
          <input :id="`s-${p.id}`" v-model="p.stripe_price_id" class="input font-mono text-sm" placeholder="price_…" />
          <p v-if="p.is_active && p.id !== 'custom' && !p.stripe_price_id" class="text-xs text-yellow-700 mt-1">Without a Stripe price ID, customers can’t check out for this package.</p>
        </div>
        <div class="flex items-center gap-3"><button class="btn-primary px-5 py-2" :disabled="busy === p.id">{{ busy === p.id ? 'Saving…' : 'Save' }}</button><span v-if="ok === p.id" class="text-sm text-green-700">Saved</span></div>
      </form>
    </div>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { money } from '@/utils/format'

interface Row { id: string; name: string; lesson_count: number; price_dollars: number; display_order: number; description: string; features_text: string; stripe_price_id: string; is_active: boolean }
const store = useSiteConfigStore()
const rows = ref<Row[]>([])
const loading = ref(true)
const busy = ref('')
const ok = ref('')
const error = ref('')

async function load() {
  const { data, error: err } = await supabase.from('packages').select('*').order('display_order')
  if (err) { error.value = err.message; loading.value = false; return }
  rows.value = (data ?? []).map((p: any) => ({
    id: p.id, name: p.name, lesson_count: p.lesson_count, price_dollars: p.price_cents / 100, display_order: p.display_order,
    description: p.description ?? '', features_text: (Array.isArray(p.features) ? p.features : []).join('\n'),
    stripe_price_id: p.stripe_price_id ?? '', is_active: p.is_active,
  }))
  loading.value = false
}

async function save(p: Row) {
  error.value = ''; ok.value = ''; busy.value = p.id
  try {
    const { error: err } = await supabase.from('packages').update({
      name: p.name.trim(),
      lesson_count: Math.max(0, Math.round(p.lesson_count || 0)),
      price_cents: Math.max(0, Math.round((p.price_dollars || 0) * 100)),
      display_order: p.display_order || 0,
      description: p.description.trim() || null,
      features: p.features_text.split('\n').map((l) => l.trim()).filter(Boolean),
      stripe_price_id: p.stripe_price_id.trim() || null,
      is_active: p.is_active,
    }).eq('id', p.id)
    if (err) throw err

    // Keep the copy in site_config (used by the home page) in step with the packages table
    const synced = rows.value.filter((r) => r.is_active).map((r) => ({
      id: r.id, name: r.name, lessons: r.lesson_count, price_cents: Math.round(r.price_dollars * 100),
      description: r.description, features: r.features_text.split('\n').map((l) => l.trim()).filter(Boolean),
    }))
    await store.updateConfig('packages', synced as any)
    ok.value = p.id
    setTimeout(() => { if (ok.value === p.id) ok.value = '' }, 3000)
  } catch (e) {
    error.value = e instanceof Error ? e.message : (e as any)?.message ?? 'Could not save package'
  } finally {
    busy.value = ''
  }
}

onMounted(load)
</script>

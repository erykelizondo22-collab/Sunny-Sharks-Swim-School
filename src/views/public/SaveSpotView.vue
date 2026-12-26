<template>
  <div class="bg-gradient-to-b from-primary-50 to-surface">
    <div class="container-app py-14 max-w-xl">
      <template v-if="!sent">
        <h1 class="font-heading text-4xl md:text-5xl font-bold tracking-tight text-text text-balance">Save my spot</h1>
        <p class="text-lg text-text/70 mt-4 leading-relaxed">
          No account and no payment yet. Tell us who's swimming and where, and we'll call or text you to pick a time.
          Lessons start February 1.
        </p>

        <form class="card p-6 sm:p-8 mt-8 space-y-5" novalidate @submit.prevent="submit">
          <div>
            <label class="label" for="ss-name">Parent name</label>
            <input id="ss-name" v-model="form.name" type="text" class="input" autocomplete="name" maxlength="80" required />
          </div>
          <div>
            <label class="label" for="ss-phone">Mobile phone</label>
            <input id="ss-phone" v-model="form.phone" type="tel" class="input" autocomplete="tel" inputmode="tel" maxlength="20" required />
          </div>
          <div>
            <label class="label" for="ss-zip">ZIP code of the pool</label>
            <input id="ss-zip" v-model="form.zip" type="text" class="input" autocomplete="postal-code" inputmode="numeric" maxlength="5" required @input="form.zip = form.zip.replace(/\D/g, '').slice(0, 5)" />
          </div>
          <div>
            <label class="label" for="ss-ages">Swimmer ages (optional)</label>
            <input id="ss-ages" v-model="form.ages" type="text" class="input" maxlength="60" placeholder="For example: 3 and 6" />
          </div>
          <div>
            <label class="label" for="ss-email">Email (optional)</label>
            <input id="ss-email" v-model="form.email" type="email" class="input" autocomplete="email" maxlength="120" />
          </div>
          <div>
            <label class="label" for="ss-note">Anything we should know? (optional)</label>
            <textarea id="ss-note" v-model="form.note" class="input" rows="3" maxlength="500" placeholder="Best days or times, your child's comfort in the water"></textarea>
          </div>

          <p v-if="error" class="text-red-700" role="alert">{{ error }}</p>

          <button class="btn-accent btn-pill w-full py-3.5 text-base" :disabled="sending">{{ sending ? 'Sending…' : 'Save my spot' }}</button>
          <p class="text-xs text-text/60 leading-relaxed">
            By sending this, you agree that {{ brandName }} may call or text you about swim lessons. Message and data rates may apply.
            We won't share your details.
          </p>
        </form>

        <p v-if="phone" class="text-center text-text/70 mt-6">
          Rather talk now? <a :href="`tel:${phone}`" class="text-primary font-medium hover:underline">Call</a>
          or <a :href="`sms:${phone}`" class="text-primary font-medium hover:underline">text</a> {{ phone }}.
        </p>
      </template>

      <div v-else class="card p-8 text-center" role="status">
        <h1 class="font-heading text-3xl font-bold text-text">Thanks, {{ firstName }}!</h1>
        <p class="text-lg text-text/70 mt-4 leading-relaxed">
          We have your request<template v-if="served === false">. We don't teach in that ZIP code yet, so we'll let you know as soon as we do</template><template v-else> and will call or text you<template v-if="phone"> from {{ phone }}</template> to pick a time</template>.
        </p>
        <router-link to="/packages" class="inline-block mt-6 text-primary font-medium hover:underline">See lesson prices</router-link>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRoute } from 'vue-router'
import { supabase } from '@/utils/supabase'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { setPageMeta } from '@/utils/pageMeta'

const store = useSiteConfigStore()
const route = useRoute()
const phone = computed(() => store.branding?.contact_phone || '')
const brandName = computed(() => store.branding?.brand_name || 'Sunny Sharks Swim School')

const form = reactive({ name: '', phone: '', zip: '', ages: '', email: '', note: '' })
const sending = ref(false)
const sent = ref(false)
const served = ref<boolean | null>(null)
const error = ref<string | null>(null)
const firstName = computed(() => form.name.trim().split(/\s+/)[0] || 'there')

async function submit() {
  error.value = null
  if (form.name.trim().length < 2) { error.value = 'Please enter your name.'; return }
  if (form.phone.replace(/\D/g, '').replace(/^1(?=\d{10}$)/, '').length !== 10) { error.value = 'Please enter a 10-digit phone number.'; return }
  if (!/^\d{5}$/.test(form.zip)) { error.value = 'Please enter a 5-digit ZIP code.'; return }
  sending.value = true
  try {
    const { data, error: err } = await supabase.rpc('request_spot', {
      p_name: form.name, p_phone: form.phone, p_zip: form.zip,
      p_ages: form.ages || null, p_email: form.email || null, p_note: form.note || null,
    })
    if (err) throw err
    served.value = (data as any)?.served ?? null
    sent.value = true
    window.scrollTo({ top: 0 })
  } catch (e: any) {
    error.value = e?.message && e.message.length < 140 ? e.message : 'We couldn’t send that just now. Please try again, or call or text us.'
  } finally {
    sending.value = false
  }
}

onMounted(() => {
  const z = String(route.query.zip ?? '')
  if (/^\d{5}$/.test(z)) form.zip = z
  store.fetchConfig().catch(() => {})
  setPageMeta({ path: '/save-my-spot', title: 'Save My Spot | Sunny Sharks Swim School', description: 'Save a spot for private swim lessons at your pool starting February 1. No account or payment needed; we call or text you to pick a time.' })
})
</script>

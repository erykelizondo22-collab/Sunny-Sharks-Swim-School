<template>
  <div class="max-w-3xl mx-auto px-4 py-12">
    <p class="text-xs bg-amber-50 border border-amber-300 text-amber-900 rounded p-2 mb-6">DRAFT: written from how this site works and not yet reviewed by a Florida attorney. Have it reviewed before you rely on it.</p>
    <article v-if="kind === 'privacy'" class="prose-legal space-y-4">
      <h1 class="text-3xl font-bold">Privacy Policy</h1>
      <p class="text-sm text-gray-500">Last updated December 12, 2026</p>
      <p>{{ brand }} (“we”) provides in-home and travel swim lessons in Central and South Florida. This policy explains what we collect through this website and app, why, and who sees it.</p>
      <h2>What we collect</h2>
      <ul>
        <li><b>Account details:</b> a parent or adult swimmer’s name, email, phone number and password (stored hashed by our sign-in provider).</li>
        <li><b>Swimmer details:</b> a first name or nickname, age group, skill level and notes you choose to enter. Parents create these records; we do not collect information directly from children.</li>
        <li><b>Signed liability waiver:</b> the swimmer’s full name and date of birth, parent or guardian name, contact and emergency contact, and health information you choose to share (such as good health, learning differences, sensitivities, past water experiences), plus the signed text, time of signing and your browser type.</li>
        <li><b>Addresses:</b> where lessons take place, used to plan instructor routes (addresses are sent to Google Maps to calculate distances).</li>
        <li><b>Payments:</b> handled by Stripe. We never see or store your full card number; we keep what you bought and Stripe’s payment reference.</li>
        <li><b>Lesson records:</b> bookings, attendance, progress notes and safety incident notes.</li>
      </ul>
      <h2>How we use it</h2>
      <p>To schedule and teach lessons, plan routes, take payment, keep swimmers safe (including contacting emergency services and your emergency contact), keep legal records such as the waiver, and contact you about your lessons. We do not sell your information and do not use it for advertising.</p>
      <h2>Who sees it</h2>
      <p>Your assigned instructor sees what they need to teach and travel to your lesson, including health and safety information you gave us. Our service providers process data for us: Supabase (database and sign-in), Vercel (hosting), Stripe (payments) and Google (maps). We may disclose information if required by law or to protect someone’s safety.</p>
      <h2>Keeping it</h2>
      <p>We keep signed waivers and lesson records for as long as needed for safety, insurance and legal purposes, including after an account is closed. Other information is kept while your account is open.</p>
      <h2>Your choices</h2>
      <p>You can view and update your account and swimmer details in the app. To ask for a copy or deletion of your information, or to withdraw permission for texting, contact us at the email below. We may keep records we are legally required or need to keep (such as a signed waiver). If you believe we hold information about a child that a parent did not provide, contact us and we will remove it.</p>
      <h2>Security</h2>
      <p>Data is encrypted in transit and access is limited by role. No system is perfectly secure; tell us right away if you suspect misuse of your account.</p>
      <h2>Contact</h2>
      <p>{{ email ? `Email ${email}.` : 'Use the Contact page.' }}</p>
    </article>
    <article v-else class="prose-legal space-y-4">
      <h1 class="text-3xl font-bold">Terms of Service</h1>
      <p class="text-sm text-gray-500">Last updated December 12, 2026</p>
      <p>By creating an account or booking lessons with {{ brand }} you agree to these terms and to the liability waiver you sign for each swimmer.</p>
      <h2>Accounts</h2>
      <p>You must be 18 or older to create an account. A parent or legal guardian books and pays for swimmers under 18. Keep your password private and your information accurate.</p>
      <h2>Waiver required</h2>
      <p>A swimmer cannot book lessons until a signed liability waiver is on file. We may refuse or end lessons if the waiver or health information is missing or untrue.</p>
      <h2>Packages and payment</h2>
      <p>Lessons are paid for in advance by card through Stripe. Prices are shown at checkout. Credits are used one per lesson and expire on the date shown in your account. Credits are not transferable between families.</p>
      <h2>Scheduling</h2>
      <p>Lesson requests start as “pending”. We confirm each month’s schedule and instructor ahead of time, and we run a time once enough families in an area have booked. If we cannot run your time we will offer another nearby time, or you keep your credit. You are not charged for a lesson that does not happen.</p>
      <h2>Cancellations, rescheduling and no-shows</h2>
      <p>You can change a lesson request until the cutoff shown when you book. Cancelling a confirmed lesson less than {{ cutoffHours }} hours before it starts costs a late-cancellation fee of {{ feeText }} per lesson (your lesson credit is kept), and new bookings may be paused until the fee is paid. Cancelling earlier is free, and lessons we have not yet confirmed are always free to cancel. A lesson missed because no one is available at the address may use up the lesson credit. We may reschedule for weather, lightning or unsafe pool conditions without using a credit.</p>
      <h2>Your pool and safety</h2>
      <p>The lesson location must be a safe pool you have permission to use. A parent or guardian of a minor swimmer must be present at the property for the whole lesson. We may stop a lesson at any time for safety.</p>
      <h2>Photos and media</h2>
      <p>We do not take or share photos or video of swimmers without your written permission.</p>
      <h2>Payment and holding your times</h2>
      <p>Bookings are not guaranteed until your package is paid in full. If payment has not been received, we may release or reassign the times you reserved. Lessons can be booked once your package is paid.</p>
      <h2>Refunds</h2>
      <p>Unused, unexpired credits may be refunded to the original card within 30 days of purchase, less any lessons already taught. After that, credits are not refundable unless we cancel a lesson we cannot reschedule. Contact us to request a refund.</p>
      <h2>Risk and liability</h2>
      <p>Swimming involves risk. The waiver you sign for each swimmer explains the risks and what you agree to. Nothing in these terms limits rights that cannot be limited under Florida law.</p>
      <h2>Changes and contact</h2>
      <p>We may update these terms; the date above shows the latest version. These terms are governed by Florida law. {{ email ? `Questions: ${email}.` : 'Use the Contact page.' }}</p>
    </article>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { useRoute } from 'vue-router'
import { watchEffect } from 'vue'
import { useSiteConfigStore } from '@/stores/siteConfig'
import { setPageMeta } from '@/utils/pageMeta'
const route = useRoute()
const site: any = useSiteConfigStore()
const kind = computed(() => (route.name === 'privacy' ? 'privacy' : 'terms'))
watchEffect(() => setPageMeta({ title: `${kind.value === 'privacy' ? 'Privacy Policy' : 'Terms of Service'} | Sunny Sharks Swim School` }))
const brand = computed(() => site.branding?.brand_name || 'Sunny Sharks Swim School')
const pol = computed<any>(() => site.config?.policies ?? {})
const cutoffHours = computed(() => Math.max(24, Number(pol.value.reschedule_cutoff_hours ?? 24)))
const feeText = computed(() => `$${(Number(pol.value.late_cancel_fee_cents ?? 0) / 100).toFixed(2)}`)
const email = computed(() => site.branding?.contact_email || '')
</script>

<style scoped>
.prose-legal h2 { font-size: 1.125rem; font-weight: 700; margin-top: 1.25rem; }
.prose-legal ul { list-style: disc; padding-left: 1.25rem; }
.prose-legal li { margin: .25rem 0; }
</style>

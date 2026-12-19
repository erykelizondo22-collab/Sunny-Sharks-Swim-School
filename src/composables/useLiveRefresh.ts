import { onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { supabase } from '@/utils/supabase'

// Keeps the page someone is looking at current. When data changes in the database (the owner marks a package
// paid, a family books, a seat changes...) the page reloads itself, so nobody has to press refresh.
//
// How it stays safe:
//  - It only reloads when the person is NOT in the middle of typing or choosing something on the page; if they
//    are, it shows a small "Updated" bar with a Refresh button instead, so nothing they typed is lost.
//  - Changes that come from the person's own click are ignored for a few seconds (the page already reloaded itself).
//  - It also checks again when the browser tab or phone app comes back to the front.
//  - Realtime only delivers rows the signed-in person is allowed to read.
const TABLES = [
  'bookings', 'client_credits', 'swimmers', 'client_addresses', 'profiles', 'seats', 'seat_hours', 'seat_zones',
  'app_settings', 'packages', 'waitlist', 'referrals', 'lesson_groups', 'lesson_group_members', 'waiver_signatures',
  'waiver_versions', 'instructor_availability', 'instructor_availability_dates', 'instructor_availability_months',
  'instructor_profiles', 'lesson_logs', 'photo_reviews', 'zones', 'payroll_payments', 'payroll_adjustments',
  'cancellation_fees', 'crm_contacts', 'crm_activities', 'group_crews', 'group_crew_members',
]
const OWN_ACTION_MS = 4000
const DEBOUNCE_MS = 1200
const AWAY_MS = 30000

export function useLiveRefresh() {
  const route = useRoute()
  const reloadKey = ref(0)
  const stale = ref(false)
  const container = ref<HTMLElement | null>(null)

  let dirty = false
  let lastOwn = 0
  let timer: ReturnType<typeof setTimeout> | undefined
  let hiddenAt = 0
  let channel: ReturnType<typeof supabase.channel> | null = null

  function markOwn(e: Event) {
    lastOwn = Date.now()
    if (e.type === 'input' || e.type === 'change') dirty = true
  }

  function editing(): boolean {
    if (dirty) return true
    const el = document.activeElement as HTMLElement | null
    if (!el || !container.value?.contains(el)) return false
    return ['INPUT', 'TEXTAREA', 'SELECT'].includes(el.tagName) || el.isContentEditable
  }

  function reloadNow() {
    const y = window.scrollY
    dirty = false
    stale.value = false
    reloadKey.value++
    // keep the reader's place after the page rebuilds
    setTimeout(() => window.scrollTo({ top: y }), 350)
  }

  function onChange(force = false) {
    clearTimeout(timer)
    timer = setTimeout(() => {
      if (!force && Date.now() - lastOwn < OWN_ACTION_MS) return
      if (editing()) { stale.value = true; return }
      reloadNow()
    }, DEBOUNCE_MS)
  }

  function onVisible() {
    if (document.visibilityState === 'hidden') { hiddenAt = Date.now(); return }
    if (hiddenAt && Date.now() - hiddenAt > AWAY_MS) onChange(true)
    hiddenAt = 0
  }

  function listen() {
    const el = container.value
    if (!el) return
    for (const t of ['click', 'input', 'change', 'keydown', 'submit']) el.addEventListener(t, markOwn, true)
  }
  function unlisten() {
    const el = container.value
    if (!el) return
    for (const t of ['click', 'input', 'change', 'keydown', 'submit']) el.removeEventListener(t, markOwn, true)
  }

  onMounted(() => {
    listen()
    document.addEventListener('visibilitychange', onVisible)
    let ch = supabase.channel('live-refresh-' + Math.random().toString(36).slice(2))
    for (const table of TABLES) ch = ch.on('postgres_changes', { event: '*', schema: 'public', table }, () => onChange())
    let first = true
    channel = ch.subscribe((status) => {
      // coming back after a dropped connection: catch up on anything we missed
      if (status === 'SUBSCRIBED') { if (!first) onChange(true); first = false }
    })
  })

  onBeforeUnmount(() => {
    clearTimeout(timer)
    unlisten()
    document.removeEventListener('visibilitychange', onVisible)
    if (channel) supabase.removeChannel(channel)
  })

  // a new page starts clean
  watch(() => route.fullPath, () => { dirty = false; stale.value = false })

  return { container, reloadKey, stale, reloadNow }
}

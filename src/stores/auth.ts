import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { supabase } from '@/utils/supabase'
import type { UserRole, Profile } from '@/types'

export const useAuthStore = defineStore('auth', () => {
  const user = ref<Profile | null>(null)
  const session = ref<any>(null)
  const initialized = ref(false)
  const loading = ref(false)

  const isAuthenticated = computed(() => !!session.value)
  const userRole = computed<UserRole>(() => user.value?.role ?? 'client')
  const isClient = computed(() => userRole.value === 'client')
  const isInstructor = computed(() => userRole.value === 'instructor')
  const isOwner = computed(() => userRole.value === 'owner')

  // One shared start-up, so two quick clicks never run it twice, and it can never hang a page forever
  let starting: Promise<void> | null = null
  function initialize() {
    if (initialized.value) return Promise.resolve()
    if (!starting) starting = runInitialize()
    return starting
  }

  async function runInitialize() {
    loading.value = true
    try {
      const { data: { session: currentSession } } = await Promise.race([
        supabase.auth.getSession(),
        new Promise<never>((_, rej) => setTimeout(() => rej(new Error('Sign-in check timed out')), 8000)),
      ])
      session.value = currentSession

      if (currentSession?.user) {
        await fetchProfile(currentSession.user.id)
      }

      // Listen for auth changes.
      // IMPORTANT: do not await Supabase calls inside this callback (supabase-js can
      // deadlock). Defer the profile fetch to the next tick instead.
      supabase.auth.onAuthStateChange((_event, newSession) => {
        session.value = newSession
        setTimeout(() => {
          if (newSession?.user) {
            fetchProfile(newSession.user.id)
          } else {
            user.value = null
          }
        }, 0)
      })
    } catch (error) {
      console.error('Auth initialization failed:', error)
    } finally {
      initialized.value = true
      loading.value = false
    }
  }

  async function fetchProfile(userId: string) {
    // A short network hiccup must not log the role out (that sent owners to the client pages), so retry and keep what we had
    for (let attempt = 0; attempt < 3; attempt++) {
      const { data, error } = await supabase.from('profiles').select('*').eq('id', userId).maybeSingle()
      if (!error) { user.value = data; return }
      console.error('Failed to fetch profile:', error)
      await new Promise((r) => setTimeout(r, 400 * (attempt + 1)))
    }
  }

  async function signUp(email: string, password: string, metadata: { full_name?: string; phone?: string; referral_code?: string }) {
    loading.value = true
    try {
      const { data, error } = await supabase.auth.signUp({
        email,
        password,
        options: { data: metadata },
      })
      if (error) throw error
      if (data.session) {
        session.value = data.session
        if (data.user) await fetchProfile(data.user.id)
      }
      return data
    } finally {
      loading.value = false
    }
  }

  async function signIn(email: string, password: string) {
    loading.value = true
    try {
      const { data, error } = await supabase.auth.signInWithPassword({ email, password })
      if (error) throw error
      // Make auth state + role available immediately so the caller can route by role
      session.value = data.session
      await fetchProfile(data.user.id)
      return data
    } finally {
      loading.value = false
    }
  }

  async function signOut() {
    loading.value = true
    try {
      // scope 'local': signing out here must not end the login on the owner's other phones/computers
      // Even if the server says the session is already gone, clear it here so the person is not stuck "signed in"
      await supabase.auth.signOut({ scope: 'local' }).catch(() => undefined)
      user.value = null
      session.value = null
    } finally {
      loading.value = false
    }
  }

  async function updateProfile(updates: Partial<Profile>) {
    if (!user.value) return

    const { data, error } = await supabase
      .from('profiles')
      .update(updates)
      .eq('id', user.value.id)
      .select()
      .single()

    if (error) throw error
    user.value = data
    return data
  }

  return {
    user,
    session,
    initialized,
    loading,
    isAuthenticated,
    userRole,
    isClient,
    isInstructor,
    isOwner,
    initialize,
    signUp,
    signIn,
    signOut,
    updateProfile,
    fetchProfile,
  }
})
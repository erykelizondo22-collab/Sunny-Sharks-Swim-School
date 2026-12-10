import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { getSiteConfig, getMediaUrl, supabase } from '@/utils/supabase'
import type { SiteConfig, ThemeConfig } from '@/types'
import { applyThemeToDOM } from '@/types'
import { withContentDefaults, isPromoLive } from '@/utils/content'
import { todayET } from '@/utils/format'

export interface PublicInstructor {
  id: string
  full_name: string | null
  public_title: string | null
  bio: string | null
  specialties: string[] | null
  photo_path: string | null
}

export const useSiteConfigStore = defineStore('siteConfig', () => {
  const config = ref<SiteConfig | null>(null)
  const mediaUrls = ref<Record<string, string>>({})
  const loading = ref(false)
  const error = ref<string | null>(null)

  const theme = computed<ThemeConfig | null>(() => config.value?.theme ?? null)
  const branding = computed(() => config.value?.branding ?? null)
  const packages = computed(() => config.value?.packages ?? [])
  const policies = computed(() => config.value?.policies ?? {})
  const layout = computed(() => config.value?.layout ?? { sections: [], visibility: {} })
  const content = computed(() => withContentDefaults(config.value?.content))
  const livePromos = computed(() => content.value.promos.filter((p) => isPromoLive(p, todayET())))

  // Public instructor listing (safe view: name, title, bio, specialties, photo only)
  const instructors = ref<PublicInstructor[]>([])
  const fetchedAt = ref(0)

  async function fetchConfig(force = false) {
    if (config.value && !force) return config.value

    loading.value = true
    error.value = null
    try {
      const data = await getSiteConfig()
      config.value = data as SiteConfig
      fetchedAt.value = Date.now()

      // Apply theme to DOM immediately
      if (config.value?.theme) {
        applyThemeToDOM(config.value.theme)
      }

      return config.value
    } catch (err) {
      error.value = err instanceof Error ? err.message : 'Failed to load site config'
      throw err
    } finally {
      loading.value = false
    }
  }

  /** Re-read the config if it is older than maxAgeMs, so owner edits reach visitors who keep the tab open. */
  async function refreshIfStale(maxAgeMs = 60_000) {
    if (!config.value || Date.now() - fetchedAt.value < maxAgeMs) return
    try { await fetchConfig(true) } catch { /* keep showing what we have */ }
  }

  async function fetchInstructors() {
    const { data, error: err } = await supabase
      .from('public_instructors')
      .select('id, full_name, public_title, bio, specialties, photo_path')
    if (err) { instructors.value = []; return instructors.value }
    instructors.value = (data ?? []) as PublicInstructor[]
    return instructors.value
  }

  /** Public URL of a file in the site-media bucket (marketing images only; never credential documents). */
  function publicMediaUrl(path: string | null | undefined): string {
    return path ? supabase.storage.from('site-media').getPublicUrl(path).data.publicUrl : ''
  }

  async function fetchMediaUrl(slot: string): Promise<string> {
    if (mediaUrls.value[slot]) return mediaUrls.value[slot]

    try {
      const { url } = await getMediaUrl(slot)
      mediaUrls.value[slot] = url
      return url
    } catch {
      return ''
    }
  }

  function getMediaUrlSync(slot: string): string {
    return mediaUrls.value[slot] ?? ''
  }

  function preloadMedia(slots: string[]) {
    slots.forEach(slot => fetchMediaUrl(slot))
  }

  // Owner portal: persist a config key (theme, branding, policies, layout, packages) and update local state.
  // RLS allows site_config writes for owners only.
  async function updateConfig(key: keyof SiteConfig, value: any) {
    const { error: upsertError } = await supabase
      .from('site_config')
      .upsert({ key, value }, { onConflict: 'key' })
    if (upsertError) throw upsertError

    if (config.value) {
      ;(config.value as any)[key] = value
      if (key === 'theme') applyThemeToDOM(value)
    }
  }

  return {
    config,
    mediaUrls,
    loading,
    error,
    theme,
    branding,
    packages,
    policies,
    layout,
    content,
    livePromos,
    instructors,
    refreshIfStale,
    fetchInstructors,
    publicMediaUrl,
    fetchConfig,
    fetchMediaUrl,
    getMediaUrlSync,
    preloadMedia,
    updateConfig,
  }
})
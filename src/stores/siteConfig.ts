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
  fully_booked?: boolean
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

  // Active service zones (public). Used for the ZIP checker and the home page area list.
  const zones = ref<{ id: string; display_name: string; zip_codes: string[] }[]>([])
  const zonesLoaded = ref(false)
  async function fetchZones() {
    const { data, error: err } = await supabase.from('zones').select('id, display_name, zip_codes').eq('is_active', true).order('display_name')
    if (!err) { zones.value = (data ?? []) as any; zonesLoaded.value = true }
    return zones.value
  }

  // Active marketing images by slot (hero_banner, about_photo, logo, favicon, ...)
  const media = ref<Record<string, { url: string; alt: string }>>({})

  async function fetchConfig(force = false) {
    if (config.value && !force) return config.value

    loading.value = true
    error.value = null
    try {
      const data = await getSiteConfig()
      config.value = data as SiteConfig
      fetchedAt.value = Date.now()
      await fetchMedia().catch(() => {})
      applyHead()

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

  async function fetchMedia() {
    const { data } = await supabase.from('site_media').select('slot, storage_path, alt_text').eq('is_active', true)
    media.value = Object.fromEntries((data ?? []).map((r: any) => [r.slot, { url: publicMediaUrl(r.storage_path), alt: r.alt_text ?? '' }]))
    applyHead()
  }

  /** Browser tab title, search description and favicon come from the owner's settings. */
  function applyHead() {
    if (typeof document === 'undefined') return
    const title = content.value.site.title || config.value?.branding?.brand_name
    if (title && !document.documentElement.dataset.pageTitle) document.title = title
    const desc = content.value.site.description
    if (desc && !document.documentElement.dataset.pageDesc) {
      let m = document.querySelector('meta[name="description"]') as HTMLMetaElement | null
      if (!m) { m = document.createElement('meta'); m.name = 'description'; document.head.appendChild(m) }
      m.content = desc
    }
    const fav = media.value.favicon?.url
    if (fav) {
      let l = document.querySelector('link[rel="icon"]') as HTMLLinkElement | null
      if (!l) { l = document.createElement('link'); l.rel = 'icon'; document.head.appendChild(l) }
      l.removeAttribute('type')
      l.href = fav
    }
  }

  /** Re-read the config if it is older than maxAgeMs, so owner edits reach visitors who keep the tab open. */
  async function refreshIfStale(maxAgeMs = 60_000) {
    if (!config.value || Date.now() - fetchedAt.value < maxAgeMs) return
    try { await fetchConfig(true) } catch { /* keep showing what we have */ }
  }

  async function fetchInstructors() {
    const { data, error: err } = await supabase.rpc('get_public_instructors')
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
      applyHead()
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
    zones,
    zonesLoaded,
    fetchZones,
    media,
    fetchMedia,
    applyHead,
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
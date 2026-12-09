import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { getSiteConfig, getMediaUrl } from '@/utils/supabase'
import type { SiteConfig, ThemeConfig } from '@/types'
import { applyThemeToDOM } from '@/types'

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

  async function fetchConfig() {
    if (config.value) return config.value

    loading.value = true
    error.value = null
    try {
      const data = await getSiteConfig()
      config.value = data as SiteConfig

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

  // For owner portal - update config via Edge Function (would need new endpoint)
  async function updateConfig(key: string, value: any) {
    // This would call an owner-only Edge Function
    // For now, just update local state
    if (config.value) {
      config.value[key as keyof SiteConfig] = value
      if (key === 'theme') {
        applyThemeToDOM(value)
      }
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
    fetchConfig,
    fetchMediaUrl,
    getMediaUrlSync,
    preloadMedia,
    updateConfig,
  }
})
// Installing the site as an app: Android/desktop Chrome offers a prompt we can trigger; iPhone/iPad needs "Add to Home Screen" by hand.
import { ref } from 'vue'

interface InstallEvent extends Event { prompt: () => Promise<void>; userChoice: Promise<{ outcome: string }> }
let deferred: InstallEvent | null = null
export const canPromptInstall = ref(false)
export const installed = ref(false)

export const isStandalone = () =>
  (typeof window !== 'undefined' && (window.matchMedia?.('(display-mode: standalone)').matches || (navigator as any).standalone === true)) || false
export const isIOS = () => /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)

export function initPwa() {
  installed.value = isStandalone()
  window.addEventListener('beforeinstallprompt', (e) => { e.preventDefault(); deferred = e as InstallEvent; canPromptInstall.value = true })
  window.addEventListener('appinstalled', () => { installed.value = true; canPromptInstall.value = false; deferred = null })
  if ('serviceWorker' in navigator && import.meta.env.PROD) {
    window.addEventListener('load', () => { navigator.serviceWorker.register('/sw.js').catch(() => { /* app still works without it */ }) })
  }
}

export async function promptInstall(): Promise<boolean> {
  if (!deferred) return false
  await deferred.prompt()
  const { outcome } = await deferred.userChoice
  deferred = null; canPromptInstall.value = false
  return outcome === 'accepted'
}

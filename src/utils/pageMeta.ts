// Per-page browser title, description, canonical link and structured data.
// Public pages call setPageMeta(); the router resets it on every navigation (see router/index.ts).
export const SITE_URL = 'https://www.sunnysharks.com'

function metaTag(attr: 'name' | 'property', key: string): HTMLMetaElement {
  let m = document.querySelector(`meta[${attr}="${key}"]`) as HTMLMetaElement | null
  if (!m) { m = document.createElement('meta'); m.setAttribute(attr, key); document.head.appendChild(m) }
  return m
}

export function setCanonical(path: string) {
  if (typeof document === 'undefined') return
  let l = document.querySelector('link[rel="canonical"]') as HTMLLinkElement | null
  if (!l) { l = document.createElement('link'); l.rel = 'canonical'; document.head.appendChild(l) }
  const clean = path.split('?')[0].replace(/\/+$/, '') || '/'
  l.href = SITE_URL + clean
  metaTag('property', 'og:url').content = l.href
}

export function setPageMeta(opts: { title?: string; description?: string; path?: string }) {
  if (typeof document === 'undefined') return
  const root = document.documentElement
  if (opts.title) {
    document.title = opts.title
    root.dataset.pageTitle = '1'
    metaTag('property', 'og:title').content = opts.title
  }
  if (opts.description) {
    metaTag('name', 'description').content = opts.description
    metaTag('property', 'og:description').content = opts.description
    root.dataset.pageDesc = '1'
  }
  if (opts.path) setCanonical(opts.path)
}

/** Called on every navigation: forget the last page's title/description so the owner's site settings apply again. */
export function resetPageMeta(path: string) {
  if (typeof document === 'undefined') return
  delete document.documentElement.dataset.pageTitle
  delete document.documentElement.dataset.pageDesc
  setCanonical(path)
  document.querySelectorAll('script[data-ld]').forEach((n) => n.remove())
}

/** Adds (or replaces) a JSON-LD block for the current page. */
export function setJsonLd(id: string, data: Record<string, unknown>) {
  if (typeof document === 'undefined') return
  document.querySelectorAll(`script[data-ld="${id}"]`).forEach((n) => n.remove())
  const s = document.createElement('script')
  s.type = 'application/ld+json'
  s.dataset.ld = id
  s.textContent = JSON.stringify(data)
  document.head.appendChild(s)
}

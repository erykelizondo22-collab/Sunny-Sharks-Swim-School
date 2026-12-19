// Sunny Sharks service worker: lets the app install and open fast. It never caches data (Supabase, Stripe, Google) or any sign-in.
const V = 'ss-v2'
self.addEventListener('install', () => self.skipWaiting())
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== V).map((k) => caches.delete(k)))).then(() => self.clients.claim()))
})
self.addEventListener('fetch', (e) => {
  const r = e.request
  if (r.method !== 'GET') return
  const u = new URL(r.url)
  if (u.origin !== self.location.origin) return
  if (r.mode === 'navigate') {
    // Always try the network first so a new release shows up; fall back to the last page shell when offline
    e.respondWith(fetch(r).then((res) => { const c = res.clone(); caches.open(V).then((x) => x.put('/index.html', c)); return res }).catch(() => caches.match('/index.html')))
    return
  }
  if (u.pathname.startsWith('/assets/') || u.pathname.startsWith('/icons/')) {
    // Built files have a hash in their name, so a cached copy is always the right one
    // Only keep a real file: a missing file must never be saved (it would come back as a page and break the app until the cache clears)
    e.respondWith(caches.match(r).then((m) => m || fetch(r).then((res) => { const ct = res.headers.get('content-type') || ''; if (res.ok && !ct.includes('text/html')) { const c = res.clone(); caches.open(V).then((x) => x.put(r, c)) } return res })))
  }
})

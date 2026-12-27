// The newest app is always asked for first. The kept copy is used only when there is no internet.
// Only the app's own files are kept, never records, letters or bills.
const KEEP = 'warroom';
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin || u.pathname.endsWith('version.json')) return;
  const key = u.origin + (e.request.mode === 'navigate' ? new URL(self.registration.scope).pathname : u.pathname);
  e.respondWith((async () => {
    const kept = await caches.open(KEEP);
    try {
      const r = await fetch(e.request);
      if (r.ok && r.type === 'basic') e.waitUntil(kept.put(key, r.clone()));
      return r;
    } catch (x) {
      const old = await kept.match(key);
      if (old) return old;
      throw x;
    }
  })());
});

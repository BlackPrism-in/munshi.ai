// Offline shell: the app opens without network; AI calls still need it.
const CACHE = "munshi-v3";
const SHELL = ["./", "index.html", "style.css", "fonts/fonts.css", "fonts/mukta-latin-400-normal.woff2", "fonts/mukta-latin-600-normal.woff2", "fonts/baloo-2-latin-wght-normal.woff2", "app.js", "benchmark-script.js", "icon.svg", "manifest.webmanifest"];
self.addEventListener("install", (e) => { e.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL))); self.skipWaiting(); });
self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== CACHE).map((k) => caches.delete(k)))));
  self.clients.claim();
});
self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== "GET" || url.pathname.includes("/api/")) return;
  // Network first, cache fallback: deploys show up immediately.
  e.respondWith(fetch(e.request).then((r) => {
    const copy = r.clone(); caches.open(CACHE).then((c) => c.put(e.request, copy)); return r;
  }).catch(() => caches.match(e.request)));
});

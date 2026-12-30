// Offline service worker (plan.md R-13): caches only the offline notice and
// answers failed navigations with it. Nothing else is cached or intercepted.
const OFFLINE_URL = "/offline"
const CACHE_PREFIX = "fm-offline-"
const CACHE_NAME = `${CACHE_PREFIX}v2`

const sw = self as unknown as ServiceWorkerGlobalScope

sw.addEventListener("install", event => {
  event.waitUntil(
    caches.open(CACHE_NAME).then(cache => cache.add(new Request(OFFLINE_URL, {cache: "reload"}))),
  )
  void sw.skipWaiting()
})

// No `clients.claim()`: a new worker takes over at the next full load, never under a running
// practice session (spec 064, FR-013/FR-014).
sw.addEventListener("activate", event => {
  event.waitUntil(
    caches
      .keys()
      .then(names => Promise.all(names.filter(name => name !== CACHE_NAME).map(name => caches.delete(name)))),
  )
})

sw.addEventListener("fetch", event => {
  if (event.request.mode !== "navigate") return

  event.respondWith(
    fetch(event.request).catch(async () => {
      const cached = await caches.match(OFFLINE_URL, {cacheName: CACHE_NAME})
      return cached ?? Response.error()
    }),
  )
})

// The language changed: refresh the cached offline page so it is shown in the new language.
sw.addEventListener("message", event => {
  const data = event.data as {type?: string} | undefined
  if (data?.type !== "language-changed") return

  event.waitUntil(
    caches.open(CACHE_NAME).then(cache => cache.add(new Request(OFFLINE_URL, {cache: "reload"}))).catch(() => {}),
  )
})

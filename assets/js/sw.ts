// Offline service worker (specs 064 R-13 and 065 R-03/R-04): keeps the app shell (`/offline` and
// the bundles and fonts it links) and answers navigations that the network cannot answer with it.
// `/practice` waits five seconds for the network, every other page waits for an error. Which answer
// a request gets is decided by `swRoute` (`sw_route.ts`), a pure table that is tested apart.
import {swRoute} from "./sw_route"
import {openStore, SIGN_OUT_OWED, type PracticeStore} from "./practice/store"

const OFFLINE_URL = "/offline"
const CACHE_NAME = "fm-offline-v3"

const sw = self as unknown as ServiceWorkerGlobalScope

/** The files to keep with the shell: the document, what it links under /assets and its `data-precache`. */
function shellFiles(html: string): string[] {
  const urls = new Set<string>([OFFLINE_URL])
  for (const match of html.matchAll(/(?:href|src)="(\/assets\/[^"]+)"/g)) urls.add(decodeEntities(match[1]!))
  const listed = /data-precache="([^"]*)"/.exec(html)?.[1]
  if (listed) {
    try {
      const files: unknown = JSON.parse(decodeEntities(listed))
      if (Array.isArray(files)) for (const file of files) if (typeof file === "string") urls.add(file)
    } catch {
      /* an unreadable list keeps the document and bundles only */
    }
  }
  return [...urls]
}

function decodeEntities(text: string): string {
  return text.replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
}

/**
 * Fetches the whole shell first and writes it only when every file arrived, so a partial refresh
 * leaves the previous cache as it was (contracts/service-worker-offline.md § Cache).
 */
async function refreshShell(): Promise<void> {
  const document = await fetch(new Request(OFFLINE_URL, {cache: "reload"}))
  if (!document.ok) throw new Error("offline shell unavailable")
  const files = shellFiles(await document.clone().text())
  const answers = await Promise.all(
    files.map(async url => {
      if (url === OFFLINE_URL) return [url, document] as const
      const response = await fetch(new Request(url, {cache: "reload"}))
      if (!response.ok) throw new Error(`shell file unavailable: ${url}`)
      return [url, response] as const
    }),
  )

  const cache = await caches.open(CACHE_NAME)
  await Promise.all(answers.map(([url, response]) => cache.put(url, response)))
  const keep = new Set(files)
  for (const request of await cache.keys()) {
    const url = new URL(request.url)
    if (!keep.has(url.pathname + url.search)) await cache.delete(request)
  }
}

sw.addEventListener("install", event => {
  // A shell that cannot be fetched now must not stop the worker: the next page load refreshes it.
  event.waitUntil(refreshShell().catch(() => {}))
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

async function cachedShell(): Promise<Response | undefined> {
  return caches.match(OFFLINE_URL, {cacheName: CACHE_NAME})
}

async function networkOrShell(request: Request): Promise<Response> {
  try {
    return await fetch(request)
  } catch {
    return (await cachedShell()) ?? Response.error()
  }
}

// The network answer when it comes within `ms`; the cached shell on an error or when it does not.
// A late answer is dropped. With no shell cached there is nothing better than the network's answer.
async function race(request: Request, ms: number): Promise<Response> {
  const network = fetch(request)
  network.catch(() => {})
  let timer: ReturnType<typeof setTimeout> | undefined
  const timeout = new Promise<null>(resolve => {
    timer = setTimeout(() => resolve(null), ms)
  })

  try {
    const answer = await Promise.race([network, timeout])
    if (answer) return answer
  } catch {
    return (await cachedShell()) ?? Response.error()
  } finally {
    clearTimeout(timer)
  }

  const shell = await cachedShell()
  return shell ?? network
}

async function cacheFirst(request: Request): Promise<Response> {
  return (await caches.match(request, {cacheName: CACHE_NAME})) ?? fetch(request)
}

/** Runs `use` on a store opened for this call only, so no connection is left to block an upgrade. */
async function withDeviceStore<T>(use: (store: PracticeStore) => Promise<T>): Promise<T> {
  const {store} = await openStore()
  try {
    return await use(store)
  } finally {
    store.close?.()
  }
}

/** True while this device owes the server a sign-out it made offline (`device.sign_out_owed`). */
async function signOutOwed(): Promise<boolean> {
  try {
    return Boolean(await withDeviceStore(store => store.getDevice(SIGN_OUT_OWED)))
  } catch {
    return false
  }
}

/**
 * Finishes an owed sign-out at the server before the navigation goes on (FR-019): the marker is
 * deleted on `204` or `401` (nothing left to end); any other answer or a network error keeps it
 * and serves the cached shell, which shows the signed-out notice.
 */
async function signOutFirst(request: Request): Promise<Response> {
  try {
    const answer = await fetch("/sign-out/device", {
      method: "POST",
      headers: {"x-fretmonk-sign-out": "owed", accept: "application/json"},
      credentials: "same-origin",
    })
    if (answer.status !== 204 && answer.status !== 401) return (await cachedShell()) ?? Response.error()
    await withDeviceStore(store => store.deleteDevice(SIGN_OUT_OWED))
  } catch {
    return (await cachedShell()) ?? Response.error()
  }
  return networkOrShell(request)
}

sw.addEventListener("fetch", event => {
  const {request} = event
  const descriptor = {method: request.method, mode: request.mode, url: request.url, origin: sw.location.origin}
  // Only a page navigation can owe the server a sign-out; the marker is read for those alone.
  const respond = async (): Promise<Response> => {
    const route = swRoute(descriptor, {signOutOwed: request.mode === "navigate" && (await signOutOwed())})
    switch (route.kind) {
      case "race":
        return race(request, route.ms)
      case "network-or-shell":
        return networkOrShell(request)
      case "sign-out-first":
        return signOutFirst(request)
      case "cache-first":
        return cacheFirst(request)
      case "ignore":
        return fetch(request)
    }
  }

  // Decide synchronously what the worker leaves to the browser, so those requests are untouched.
  const quick = swRoute(descriptor, {signOutOwed: false})
  if (quick.kind === "ignore") return
  event.respondWith(respond())
})

// A new page load or a changed language refreshes the shell so it matches the current release and
// is shown in the current language (064 R-13; 065 R-03).
sw.addEventListener("message", event => {
  const data = event.data as {type?: string} | undefined
  if (data?.type !== "language-changed" && data?.type !== "refresh-shell") return

  event.waitUntil(refreshShell().catch(() => {}))
})

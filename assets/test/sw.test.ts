import {beforeEach, describe, expect, it, vi} from "vitest"

type Handler = (event: any) => void

const handlers: Record<string, Handler> = {}
const store = new Map<string, Map<string, Response>>()

const SHELL = `<html><head>
<link rel="stylesheet" href="/assets/css/app.css?vsn=d">
<script defer src="/assets/js/app.js?vsn=d"></script></head>
<body data-offline-shell data-precache="[&quot;/fonts/inter/inter.woff2&quot;]">offline</body></html>`

const pathOf = (url: string) => {
  const u = new URL(url, "https://x.test")
  return u.pathname + u.search
}

const caches = {
  open: vi.fn(async (name: string) => {
    const bucket = store.get(name) ?? new Map<string, Response>()
    store.set(name, bucket)
    return {
      put: vi.fn(async (req: string | Request, res: Response) => {
        bucket.set(pathOf(typeof req === "string" ? req : req.url), res)
      }),
      keys: vi.fn(async () => [...bucket.keys()].map(key => new Request(`https://x.test${key}`))),
      delete: vi.fn(async (req: Request) => bucket.delete(pathOf(req.url))),
    }
  }),
  keys: vi.fn(async () => [...store.keys()]),
  delete: vi.fn(async (name: string) => store.delete(name)),
  match: vi.fn(async (req: string | Request, opts: {cacheName: string}) => {
    const hit = store.get(opts.cacheName)?.get(pathOf(typeof req === "string" ? req : req.url))
    return hit?.clone()
  }),
}

const self_ = {
  addEventListener: (type: string, handler: Handler) => (handlers[type] = handler),
  skipWaiting: vi.fn(async () => {}),
  clients: {claim: vi.fn(async () => {})},
  location: {origin: "https://x.test"},
}

async function dispatch(type: string, extra: Record<string, unknown> = {}) {
  const waits: Promise<unknown>[] = []
  const responses: Promise<Response>[] = []
  const event = {
    ...extra,
    waitUntil: (p: Promise<unknown>) => waits.push(p),
    respondWith: (p: Promise<Response>) => responses.push(p),
  }
  handlers[type](event)
  await Promise.all(waits)
  return {responses}
}

function shellFetch(failing: string[] = []) {
  return vi.fn(async (input: string | Request) => {
    const path = pathOf(typeof input === "string" ? input : input.url)
    if (failing.includes(path)) return new Response("nope", {status: 500})
    return new Response(path === "/offline" ? SHELL : `file:${path}`)
  })
}

const navigate = (path: string) => ({request: {method: "GET", mode: "navigate", url: `https://x.test${path}`}})

describe("service worker", () => {
  beforeEach(async () => {
    store.clear()
    for (const key of Object.keys(handlers)) delete handlers[key]
    vi.resetModules()
    vi.useRealTimers()
    vi.stubGlobal("self", self_)
    vi.stubGlobal("caches", caches)
    vi.stubGlobal("fetch", shellFetch())
    await import("../js/sw")
  })

  it("install keeps the shell, the bundles it links and its precache list in fm-offline-v3", async () => {
    await dispatch("install")
    expect([...store.keys()]).toEqual(["fm-offline-v3"])
    expect([...store.get("fm-offline-v3")!.keys()].sort()).toEqual(
      ["/assets/css/app.css?vsn=d", "/assets/js/app.js?vsn=d", "/fonts/inter/inter.woff2", "/offline"].sort(),
    )
  })

  it("install does not fail when a file of the shell cannot be fetched, and keeps nothing partial", async () => {
    vi.stubGlobal("fetch", shellFetch(["/fonts/inter/inter.woff2"]))
    await dispatch("install")
    expect(store.get("fm-offline-v3")?.size ?? 0).toBe(0)
  })

  it("a partial refresh leaves the previous cache as it was", async () => {
    await dispatch("install")
    vi.stubGlobal("fetch", shellFetch(["/assets/js/app.js?vsn=d"]))
    await dispatch("message", {data: {type: "refresh-shell"}})
    expect(store.get("fm-offline-v3")!.size).toBe(4)
    expect(await (await caches.match("/offline", {cacheName: "fm-offline-v3"}))!.text()).toBe(SHELL)
  })

  it("a refresh replaces the files and drops the ones the new shell no longer lists", async () => {
    await dispatch("install")
    store.get("fm-offline-v3")!.set("/assets/js/app-old.js", new Response("old"))
    await dispatch("message", {data: {type: "language-changed"}})
    expect(store.get("fm-offline-v3")!.has("/assets/js/app-old.js")).toBe(false)
    expect(store.get("fm-offline-v3")!.size).toBe(4)
  })

  it("activate deletes other caches", async () => {
    await dispatch("install")
    store.set("old-cache", new Map())
    await dispatch("activate")
    expect([...store.keys()]).toEqual(["fm-offline-v3"])
  })

  it("activate removes the older Fretmonk caches and keeps only fm-offline-v3", async () => {
    store.set("gr-offline-v1", new Map())
    store.set("fm-offline-v2", new Map())
    await dispatch("install")
    await dispatch("activate")
    expect([...store.keys()]).toEqual(["fm-offline-v3"])
  })

  it("serves the cached shell when a navigation fails", async () => {
    await dispatch("install")
    vi.stubGlobal("fetch", vi.fn(async () => { throw new TypeError("offline") }))
    for (const path of ["/plan", "/practice"]) {
      const {responses} = await dispatch("fetch", navigate(path))
      expect(responses).toHaveLength(1)
      expect(await (await responses[0]).text()).toBe(SHELL)
    }
  })

  it("passes network responses of navigations through", async () => {
    await dispatch("install")
    vi.stubGlobal("fetch", vi.fn(async () => new Response("live")))
    for (const path of ["/", "/practice"]) {
      const {responses} = await dispatch("fetch", navigate(path))
      expect(await (await responses[0]).text()).toBe("live")
    }
  })

  it("serves the shell for /practice when the network does not answer in five seconds, dropping the late answer", async () => {
    await dispatch("install")
    vi.useFakeTimers()
    let answer: (response: Response) => void = () => {}
    const fetched = vi.fn(() => new Promise<Response>(resolve => (answer = resolve)))
    vi.stubGlobal("fetch", fetched)

    const {responses} = await dispatch("fetch", navigate("/practice"))
    await vi.advanceTimersByTimeAsync(4999)
    let settled = false
    void responses[0].then(() => (settled = true))
    await vi.advanceTimersByTimeAsync(0)
    expect(settled).toBe(false)

    await vi.advanceTimersByTimeAsync(1)
    expect(await (await responses[0]).text()).toBe(SHELL)
    answer(new Response("late"))
  })

  it("waits for other pages as long as the network takes", async () => {
    await dispatch("install")
    vi.useFakeTimers()
    let answer: (response: Response) => void = () => {}
    vi.stubGlobal("fetch", vi.fn(() => new Promise<Response>(resolve => (answer = resolve))))

    const {responses} = await dispatch("fetch", navigate("/plan"))
    await vi.advanceTimersByTimeAsync(60_000)
    answer(new Response("slow but live"))
    expect(await (await responses[0]).text()).toBe("slow but live")
  })

  it("serves cached files cache-first and the network for the rest, without ever caching them", async () => {
    await dispatch("install")
    vi.stubGlobal("fetch", vi.fn(async () => new Response("network")))

    const cached = await dispatch("fetch", {request: {method: "GET", mode: "no-cors", url: "https://x.test/assets/js/app.js?vsn=d"}})
    expect(await (await cached.responses[0]).text()).toBe("file:/assets/js/app.js?vsn=d")

    const other = await dispatch("fetch", {request: {method: "GET", mode: "cors", url: "https://x.test/practice/week"}})
    expect(await (await other.responses[0]).text()).toBe("network")
  })

  it("does not intercept cross-origin or non-GET requests", async () => {
    const cross = await dispatch("fetch", {request: {method: "GET", mode: "cors", url: "https://www.youtube.com/iframe_api"}})
    expect(cross.responses).toHaveLength(0)
    const post = await dispatch("fetch", {request: {method: "POST", mode: "cors", url: "https://x.test/practice/facts"}})
    expect(post.responses).toHaveLength(0)
  })

  it("never caches a public plan page, served live and refused offline (spec 059)", async () => {
    await dispatch("install")
    const planPaths = ["/gallery/plans/week", "/gallery/plans/week/exercises/spider-walk", "/gallery/publications/abc"]

    vi.stubGlobal("fetch", vi.fn(async () => new Response("plan")))
    for (const path of planPaths) {
      const {responses} = await dispatch("fetch", navigate(path))
      expect(await (await responses[0]).text()).toBe("plan")
    }

    // Only the shell files are ever stored, whatever was opened.
    expect([...store.get("fm-offline-v3")!.keys()].sort()).toEqual(
      ["/assets/css/app.css?vsn=d", "/assets/js/app.js?vsn=d", "/fonts/inter/inter.woff2", "/offline"].sort(),
    )
  })

  describe("an owed sign-out", () => {
    const owedMarker = {name: "sign_out_owed", owner_id: "u1", at: "2026-12-30T10:00:00Z"}

    async function withMarker() {
      const {fakeIndexedDB} = await import("./fake_indexeddb")
      vi.stubGlobal("indexedDB", fakeIndexedDB())
      const {openStore} = await import("../js/practice/store")
      const {store} = await openStore()
      await store.putDevice(owedMarker)
      store.close?.()
    }

    const markerLeft = async () => {
      const {openStore} = await import("../js/practice/store")
      const {store} = await openStore()
      const found = await store.getDevice("sign_out_owed")
      store.close?.()
      return found
    }

    it("is finished at the server before the navigation, and the marker goes on 204", async () => {
      await withMarker()
      await dispatch("install")
      const calls: [string, string][] = []
      vi.stubGlobal("fetch", vi.fn(async (input: string | Request, init?: RequestInit) => {
        const url = typeof input === "string" ? input : input.url
        calls.push([init?.method ?? "GET", pathOf(url)])
        return url.endsWith("/sign-out/device") ? new Response(null, {status: 204}) : new Response("sign-in")
      }))

      const {responses} = await dispatch("fetch", navigate("/practice"))

      expect(await (await responses[0]).text()).toBe("sign-in")
      expect(calls).toEqual([["POST", "/sign-out/device"], ["GET", "/practice"]])
      expect(await markerLeft()).toBeUndefined()
    })

    it("sends the owed header and no body", async () => {
      await withMarker()
      await dispatch("install")
      const fetched = vi.fn(async () => new Response(null, {status: 401}))
      vi.stubGlobal("fetch", fetched)

      const {responses} = await dispatch("fetch", navigate("/plan"))
      await responses[0]

      const [, init] = fetched.mock.calls[0] as unknown as [string, RequestInit]
      expect(init.method).toBe("POST")
      expect((init.headers as Record<string, string>)["x-fretmonk-sign-out"]).toBe("owed")
      expect(await markerLeft()).toBeUndefined()
    })

    it("keeps the marker and serves the cached shell when the network fails", async () => {
      await withMarker()
      await dispatch("install")
      vi.stubGlobal("fetch", vi.fn(async () => { throw new TypeError("offline") }))

      const {responses} = await dispatch("fetch", navigate("/practice"))

      expect(await (await responses[0]).text()).toBe(SHELL)
      expect(await markerLeft()).toEqual(owedMarker)
    })
  })
})

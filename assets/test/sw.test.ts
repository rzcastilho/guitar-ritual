import {beforeEach, describe, expect, it, vi} from "vitest"

type Handler = (event: any) => void

const handlers: Record<string, Handler> = {}
const store = new Map<string, Map<string, Response>>()

const caches = {
  open: vi.fn(async (name: string) => {
    const bucket = store.get(name) ?? new Map<string, Response>()
    store.set(name, bucket)
    return {
      add: vi.fn(async (req: Request) => {
        bucket.set(new URL(req.url, "https://x.test").pathname, new Response("offline"))
      }),
    }
  }),
  keys: vi.fn(async () => [...store.keys()]),
  delete: vi.fn(async (name: string) => store.delete(name)),
  match: vi.fn(async (url: string, opts: {cacheName: string}) =>
    store.get(opts.cacheName)?.get(url),
  ),
}

const self_ = {
  addEventListener: (type: string, handler: Handler) => (handlers[type] = handler),
  skipWaiting: vi.fn(async () => {}),
  clients: {claim: vi.fn(async () => {})},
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

describe("service worker", () => {
  beforeEach(async () => {
    store.clear()
    for (const key of Object.keys(handlers)) delete handlers[key]
    vi.resetModules()
    vi.stubGlobal("self", self_)
    vi.stubGlobal("caches", caches)
    await import("../js/sw")
  })

  it("install caches exactly GET /offline in a versioned cache", async () => {
    await dispatch("install")
    expect([...store.keys()]).toHaveLength(1)
    expect([...store.keys()][0]).toMatch(/^fm-offline-v\d+$/)
    expect([...store.values()][0].size).toBe(1)
    expect([...store.values()][0].has("/offline")).toBe(true)
  })

  it("activate deletes other caches", async () => {
    await dispatch("install")
    const current = [...store.keys()][0]
    store.set("old-cache", new Map())
    await dispatch("activate")
    expect([...store.keys()]).toEqual([current])
  })

  it("activate removes the pre-Fretmonk cache and keeps only fm-offline-v1", async () => {
    store.set("gr-offline-v1", new Map())
    await dispatch("install")
    await dispatch("activate")
    expect([...store.keys()]).toEqual(["fm-offline-v1"])
  })

  it("serves the cached notice when a navigation fails", async () => {
    await dispatch("install")
    vi.stubGlobal("fetch", vi.fn(async () => { throw new TypeError("offline") }))
    const {responses} = await dispatch("fetch", {request: {mode: "navigate", url: "https://x.test/plan"}})
    expect(responses).toHaveLength(1)
    expect(await (await responses[0]).text()).toBe("offline")
  })

  it("passes network responses of navigations through", async () => {
    await dispatch("install")
    vi.stubGlobal("fetch", vi.fn(async () => new Response("live")))
    const {responses} = await dispatch("fetch", {request: {mode: "navigate", url: "https://x.test/"}})
    expect(await (await responses[0]).text()).toBe("live")
  })

  it("does not intercept non-navigation requests", async () => {
    const {responses} = await dispatch("fetch", {request: {mode: "cors", url: "https://x.test/assets/app.js"}})
    expect(responses).toHaveLength(0)
  })

  it("never caches a public plan page, served live and refused offline (spec 059)", async () => {
    await dispatch("install")
    const planPaths = ["/gallery/plans/week", "/gallery/plans/week/exercises/spider-walk", "/gallery/publications/abc"]

    vi.stubGlobal("fetch", vi.fn(async () => new Response("plan")))
    for (const path of planPaths) {
      const {responses} = await dispatch("fetch", {request: {mode: "navigate", url: `https://x.test${path}`}})
      expect(await (await responses[0]).text()).toBe("plan")
    }

    // Only the offline notice is ever stored, whatever was opened.
    expect([...store.values()].map(bucket => [...bucket.keys()])).toEqual([["/offline"]])
  })
})

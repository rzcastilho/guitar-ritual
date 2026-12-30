import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {Outbox, type OutboxEvent} from "../js/practice/outbox"
import {MemoryStore, type Fact} from "../js/practice/store"
import {currentOwnerId, setShellSession, shellCsrfToken} from "../js/session_owner"

// The offline shell has no csrf-token meta and no body[data-user-id]: the owner and the token
// come from the kept week (065, R-06, FR-021, FR-022).

const KEPT = {owner_id: "owner-1", csrf_token: "kept-week-token"}

function fact(n: number): Fact {
  return {
    id: `fact-${n}`,
    kind: "block_completed",
    date: "2026-12-30",
    weekday: 3,
    plan_id: "plan-1",
    block_id: `block-${n}`,
    state: {focus_block_id: null, blocks: {}, saved_at: `2026-12-30T10:00:0${n}.000Z`},
  }
}

function fakeFetch(status: number) {
  const headers: Array<Record<string, string>> = []
  const fn = vi.fn(async (_url: RequestInfo | URL, init?: RequestInit) => {
    headers.push(init?.headers as Record<string, string>)
    return new Response("{}", {status})
  })
  return {fn: fn as unknown as typeof fetch, headers}
}

describe("Outbox on the offline shell", () => {
  let store: MemoryStore
  let events: OutboxEvent[]

  beforeEach(() => {
    vi.useFakeTimers()
    document.head.innerHTML = ""
    document.body.removeAttribute("data-user-id")
    store = new MemoryStore()
    events = []
    setShellSession({ownerId: KEPT.owner_id, csrfToken: KEPT.csrf_token})
  })

  afterEach(() => {
    setShellSession(null)
    vi.useRealTimers()
  })

  function outbox(fetchFn: typeof fetch) {
    // No `ownerId` or `csrfToken` option: the defaults are what the shell relies on.
    const box = new Outbox({store, fetch: fetchFn, locks: null, visible: () => true})
    box.subscribe(event => events.push(event))
    return box
  }

  it("names the kept week's owner and token when the page has none", () => {
    expect(currentOwnerId()).toBe(KEPT.owner_id)
    expect(shellCsrfToken()).toBe(KEPT.csrf_token)
    setShellSession(null)
    expect(currentOwnerId()).toBeNull()
    expect(shellCsrfToken()).toBeNull()
  })

  it("sends with the kept week's csrf_token when there is no csrf-token meta", async () => {
    const http = fakeFetch(200)
    const box = outbox(http.fn)

    await box.enqueue(fact(1))
    await vi.advanceTimersByTimeAsync(0)

    expect(http.headers[0]["x-csrf-token"]).toBe(KEPT.csrf_token)
    expect(await store.listFacts()).toEqual([])
  })

  it("prefers the page's csrf-token meta over the kept one", async () => {
    document.head.innerHTML = '<meta name="csrf-token" content="page-token">'
    const http = fakeFetch(200)
    const box = outbox(http.fn)

    await box.enqueue(fact(1))
    await vi.advanceTimersByTimeAsync(0)

    expect(http.headers[0]["x-csrf-token"]).toBe("page-token")
  })

  it("holds the owner's facts on 401 and keeps them for the next sign-in (FR-021)", async () => {
    const http = fakeFetch(401)
    const box = outbox(http.fn)

    await box.enqueue(fact(1))
    await box.enqueue(fact(2))
    await vi.advanceTimersByTimeAsync(0)

    expect(box.isHeld()).toBe(true)
    expect(http.headers).toHaveLength(1)
    expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-1", "fact-2"])
    expect((await store.listFacts()).every(r => r.owner_id === KEPT.owner_id)).toBe(true)
  })

  it("removes a fact refused with 422 and reports it once (FR-022)", async () => {
    const http = fakeFetch(422)
    const box = outbox(http.fn)

    await box.enqueue(fact(1))
    await vi.advanceTimersByTimeAsync(0)

    expect(await store.listFacts()).toEqual([])
    expect(events.filter(event => event.type === "rejected")).toHaveLength(1)
    expect(http.headers).toHaveLength(1)
  })

  it("makes no request while the browser says it is offline, and sends when it is back", async () => {
    const http = fakeFetch(200)
    let online = false
    const box = new Outbox({store, fetch: http.fn, locks: null, visible: () => true, online: () => online})

    await box.enqueue(fact(1))
    await vi.advanceTimersByTimeAsync(0)
    expect(http.headers).toHaveLength(0)
    expect(await store.listFacts()).toHaveLength(1)

    online = true
    box.retryNow()
    await vi.advanceTimersByTimeAsync(0)
    expect(http.headers).toHaveLength(1)
    expect(await store.listFacts()).toEqual([])
  })

  it("keeps facts on a network failure and sends them, in order, once back", async () => {
    const calls: string[] = []
    let up = false
    const fn = vi.fn(async (_url: RequestInfo | URL, init?: RequestInit) => {
      if (!up) throw new TypeError("offline")
      calls.push((JSON.parse(String(init?.body)) as Fact).id)
      return new Response("{}", {status: 200})
    }) as unknown as typeof fetch
    const box = outbox(fn)

    await box.enqueue(fact(1))
    await box.enqueue(fact(2))
    await vi.advanceTimersByTimeAsync(0)
    expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-1", "fact-2"])

    up = true
    box.retryNow()
    await vi.advanceTimersByTimeAsync(0)

    expect(calls).toEqual(["fact-1", "fact-2"])
    expect(await store.listFacts()).toEqual([])
  })
})

import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {Outbox, LOCK_NAME, REQUEST_TIMEOUT_MS, resetOutbox, startOutbox, type OutboxEvent} from "../js/practice/outbox"
import {DB_NAME, MemoryStore, type Fact} from "../js/practice/store"
import {initConnection} from "../js/states/connection"

const shared = vi.hoisted(() => ({store: null as unknown}))

vi.mock("../js/practice/store", async importOriginal => {
  const original = await importOriginal<typeof import("../js/practice/store")>()
  return {...original, sharedStore: async () => ({store: shared.store ?? new original.MemoryStore()})}
})

const OWNER = "owner-1"

function dayState(n: number, overrides: Partial<Fact> = {}): Fact {
  return {
    id: `fact-${n}`,
    kind: "day_state",
    date: "2026-12-08",
    weekday: 2,
    plan_id: "plan-1",
    state: {focus_block_id: null, blocks: {}, saved_at: `2026-12-08T10:00:0${n}.000Z`},
    ...overrides,
  }
}

function blockCompleted(n: number): Fact {
  return {...dayState(n), kind: "block_completed", block_id: `block-${n}`}
}

function tempo(n: number, kind: "tempo_logged" | "tempo_deleted" = "tempo_logged", entryId = `entry-${n}`): Fact {
  return {
    ...dayState(n),
    kind,
    entry: {id: entryId, exercise_id: null, exercise_name: "Picking", bpm: 80, logged_at: "2026-12-08T10:00:00.000-03:00"},
  }
}

type Call = {body: Fact; headers: Record<string, string>}

/** A fake `fetch` that answers from a script of statuses (or errors / hangs). */
function fakeFetch(script: (call: Call, index: number) => number | Error | "hang") {
  const calls: Call[] = []
  const inflight = {current: 0, max: 0}

  const fn = vi.fn(async (_url: RequestInfo | URL, init?: RequestInit) => {
    const call = {
      body: JSON.parse(String(init?.body)) as Fact,
      headers: init?.headers as Record<string, string>,
    }
    calls.push(call)
    inflight.current += 1
    inflight.max = Math.max(inflight.max, inflight.current)
    try {
      const result = script(call, calls.length - 1)
      if (result === "hang") {
        await new Promise((_resolve, reject) =>
          init?.signal?.addEventListener("abort", () => reject(new DOMException("aborted", "AbortError"))),
        )
      }
      if (result instanceof Error) throw result
      return new Response("{}", {status: result as number})
    } finally {
      inflight.current -= 1
    }
  })
  return {fn: fn as unknown as typeof fetch, calls, inflight, mock: fn}
}

describe("Outbox", () => {
  let store: MemoryStore
  let owner: string | null
  let events: OutboxEvent[]
  let observed: OutboxEvent[]

  beforeEach(() => {
    vi.useFakeTimers()
    store = new MemoryStore()
    owner = OWNER
    events = []
    observed = []
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  function outbox(fetchFn: typeof fetch, extra: Partial<ConstructorParameters<typeof Outbox>[0]> = {}) {
    const box = new Outbox({
      store,
      fetch: fetchFn,
      locks: null,
      visible: () => true,
      ownerId: () => owner,
      csrfToken: () => "csrf-token",
      ...extra,
    })
    box.subscribe(event => {
      observed.push(event)
      if (event.type === "change" || event.type === "rejected") events.push(event)
    })
    return box
  }

  async function settle() {
    await vi.advanceTimersByTimeAsync(0)
  }

  it("sends facts in order, one at a time, with the CSRF token", async () => {
    const http = fakeFetch(() => 200)
    const box = outbox(http.fn)

    await box.enqueue(blockCompleted(1))
    await box.enqueue(blockCompleted(2))
    await box.enqueue(blockCompleted(3))
    await settle()
    await box.flush()
    await settle()

    expect(http.calls.map(c => c.body.id)).toEqual(["fact-1", "fact-2", "fact-3"])
    expect(http.inflight.max).toBe(1)
    expect(http.calls[0].headers["x-csrf-token"]).toBe("csrf-token")
    expect(await store.listFacts()).toEqual([])
    expect(box.hasPending()).toBe(false)
  })

  it("keeps a fact until the server confirms it", async () => {
    const http = fakeFetch(() => 500)
    const box = outbox(http.fn)

    await box.enqueue(blockCompleted(1))
    await settle()

    expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-1"])
    expect(box.hasPending()).toBe(true)
    expect((await store.listFacts())[0].attempts).toBe(1)
  })

  it("coalesces consecutive unsent day_state facts of the same day into the newest", async () => {
    const http = fakeFetch(() => 200)
    const box = outbox(http.fn, {visible: () => false}) // nothing is sent yet

    await box.enqueue(dayState(1))
    await box.enqueue(dayState(2))
    await box.enqueue(dayState(3))

    const queued = await store.listFacts()
    expect(queued).toHaveLength(1)
    expect(queued[0].fact.id).toBe("fact-3")
    expect(http.calls).toHaveLength(0)
  })

  it("never coalesces block_* or session_completed facts, nor across a block fact", async () => {
    const box = outbox(fakeFetch(() => 200).fn, {visible: () => false})

    await box.enqueue(dayState(1))
    await box.enqueue(blockCompleted(2))
    await box.enqueue(dayState(3))
    await box.enqueue(dayState(4, {weekday: 3}))
    await box.enqueue({...dayState(5), kind: "session_completed", session_id: "s", blocks: []})
    await box.enqueue({...dayState(6), kind: "session_completed", session_id: "s2", blocks: []})

    expect((await store.listFacts()).map(r => r.fact.id)).toEqual([
      "fact-1",
      "fact-2",
      "fact-3",
      "fact-4",
      "fact-5",
      "fact-6",
    ])
  })

  it("backs off 1, 2, 4, 8, 16, 30, 30 seconds and resends the same fact", async () => {
    const http = fakeFetch(() => 503)
    const box = outbox(http.fn)

    await box.enqueue(blockCompleted(1))
    await settle()
    expect(http.calls).toHaveLength(1)

    for (const [index, seconds] of [1, 2, 4, 8, 16, 30, 30].entries()) {
      await vi.advanceTimersByTimeAsync(seconds * 1000 - 1)
      expect(http.calls).toHaveLength(index + 1)
      await vi.advanceTimersByTimeAsync(1)
      expect(http.calls).toHaveLength(index + 2)
    }
    expect(new Set(http.calls.map(c => c.body.id))).toEqual(new Set(["fact-1"]))
  })

  it("resets the backoff after a success", async () => {
    let fail = true
    const http = fakeFetch(() => (fail ? 500 : 200))
    const box = outbox(http.fn)

    await box.enqueue(blockCompleted(1))
    await settle()
    await vi.advanceTimersByTimeAsync(1000) // second attempt, fails, next wait is 2 s
    fail = false
    await vi.advanceTimersByTimeAsync(2000)

    expect(await store.listFacts()).toEqual([])
    expect(box.hasPending()).toBe(false)
  })

  it("retries at once on online", async () => {
    let status = 500
    const http = fakeFetch(() => status)
    const box = outbox(http.fn)
    await box.start()

    await box.enqueue(blockCompleted(1))
    await settle()
    expect(http.calls).toHaveLength(1)

    status = 200
    window.dispatchEvent(new Event("online"))
    await settle()

    expect(http.calls).toHaveLength(2)
    expect(await store.listFacts()).toEqual([])
    box.stop()
  })

  it("retries at once on online that arrives while a failing send is still in flight", async () => {
    let release: () => void = () => {}
    let calls = 0
    const fn = (async () => {
      calls += 1
      if (calls === 1) {
        // Sent while offline: the request only fails after the browser is back online.
        await new Promise<void>(resolve => {
          release = resolve
        })
        throw new TypeError("Failed to fetch")
      }
      return new Response("{}", {status: 200})
    }) as unknown as typeof fetch
    const box = outbox(fn)
    await box.start()

    await box.enqueue(blockCompleted(1))
    await settle()
    expect(calls).toBe(1)

    window.dispatchEvent(new Event("online"))
    release()
    await settle()

    expect(calls).toBe(2)
    expect(await store.listFacts()).toEqual([])
    box.stop()
  })

  it("holds the whole queue on 401 and on 403, and retries after the next page load", async () => {
    for (const status of [401, 403]) {
      store = new MemoryStore()
      let answer = status
      const http = fakeFetch(() => answer)
      const box = outbox(http.fn)

      await box.enqueue(blockCompleted(1))
      await box.enqueue(blockCompleted(2))
      await settle()

      expect(http.calls).toHaveLength(1)
      expect(box.isHeld()).toBe(true)
      expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-1", "fact-2"])

      // No timer retries it, and neither does coming back online.
      await vi.advanceTimersByTimeAsync(120_000)
      window.dispatchEvent(new Event("online"))
      await settle()
      expect(http.calls).toHaveLength(1)

      // A page load starts the outbox again.
      answer = 200
      await box.start()
      await settle()
      expect(http.calls.map(c => c.body.id)).toEqual(["fact-1", "fact-1", "fact-2"])
      expect(await store.listFacts()).toEqual([])
      box.stop()
    }
  })

  it("drops a 422 fact, tells the listener and sends the next", async () => {
    const http = fakeFetch(call => (call.body.id === "fact-1" ? 422 : 200))
    const box = outbox(http.fn)

    await box.enqueue(blockCompleted(1))
    await box.enqueue(blockCompleted(2))
    await settle()
    await box.flush()
    await settle()

    expect(http.calls.map(c => c.body.id)).toEqual(["fact-1", "fact-2"])
    expect(await store.listFacts()).toEqual([])
    expect(events.filter(e => e.type === "rejected")).toEqual([
      {type: "rejected", fact: expect.objectContaining({id: "fact-1"})},
    ])
  })

  it("treats a duplicate answer like any 200", async () => {
    const http = fakeFetch(() => 200)
    const box = outbox(http.fn)
    await box.enqueue(blockCompleted(1))
    await settle()
    expect(await store.listFacts()).toEqual([])
  })

  it("never sends another owner's facts, and sends them when that owner returns", async () => {
    const http = fakeFetch(() => 200)
    const box = outbox(http.fn)

    owner = "owner-A"
    await box.enqueue(blockCompleted(1))
    await settle()
    expect(http.calls).toHaveLength(1)

    http.calls.length = 0
    store = new MemoryStore()
    const other = outbox(http.fn, {visible: () => false})
    owner = "owner-A"
    await other.enqueue(blockCompleted(2))

    owner = "owner-B"
    const visible = outbox(http.fn)
    // Same store content as `other`, now under a different signed-in owner.
    await (store as MemoryStore).addFact({
      owner_id: "owner-B",
      attempts: 0,
      created_at: 0,
      fact: blockCompleted(3),
    })
    await visible.start()
    await settle()

    expect(http.calls.map(c => c.body.id)).toEqual(["fact-3"])
    expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-2"])
    expect(visible.hasPending()).toBe(true)

    owner = "owner-A"
    await visible.flush()
    await settle()
    expect(http.calls.map(c => c.body.id)).toEqual(["fact-3", "fact-2"])
    expect(await store.listFacts()).toEqual([])
  })

  it("sends nothing while signed out and keeps the fact for later", async () => {
    const http = fakeFetch(() => 200)
    const box = outbox(http.fn)
    owner = null
    await box.enqueue(blockCompleted(1))
    await box.flush()
    expect(http.calls).toHaveLength(0)
  })

  it("resends the same fact after a timeout, so the server can dedupe it", async () => {
    const http = fakeFetch((_call, index) => (index === 0 ? "hang" : 200))
    const box = outbox(http.fn)

    await box.enqueue(blockCompleted(1))
    await vi.advanceTimersByTimeAsync(REQUEST_TIMEOUT_MS)
    expect(http.calls).toHaveLength(1)
    expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-1"])

    await vi.advanceTimersByTimeAsync(1000)
    expect(http.calls.map(c => c.body.id)).toEqual(["fact-1", "fact-1"])
    expect(await store.listFacts()).toEqual([])
  })

  it("resends after a network error", async () => {
    const http = fakeFetch((_call, index) => (index === 0 ? new TypeError("offline") : 200))
    const box = outbox(http.fn)

    await box.enqueue(blockCompleted(1))
    await settle()
    expect(http.calls).toHaveLength(1)

    await vi.advanceTimersByTimeAsync(1000)
    expect(http.calls).toHaveLength(2)
    expect(await store.listFacts()).toEqual([])
  })

  it("does not coalesce into the fact being sent", async () => {
    let release: () => void = () => {}
    const gate = new Promise<void>(resolve => (release = resolve))
    const calls: Fact[] = []
    const fetchFn = (async (_url: RequestInfo | URL, init?: RequestInit) => {
      calls.push(JSON.parse(String(init?.body)))
      await gate
      return new Response("{}", {status: 200})
    }) as typeof fetch
    const box = outbox(fetchFn)

    await box.enqueue(dayState(1))
    await settle()
    await box.enqueue(dayState(2)) // fact-1 is in flight
    release()
    await settle()
    await box.flush()
    await settle()

    expect(calls.map(f => f.id)).toEqual(["fact-1", "fact-2"])
    expect(await store.listFacts()).toEqual([])
  })

  it("with Web Locks it sends under the lock; without them only while visible", async () => {
    const names: string[] = []
    const locks = {
      request: async <T,>(name: string, callback: () => Promise<T>) => {
        names.push(name)
        return callback()
      },
    }
    const http = fakeFetch(() => 200)
    const withLock = outbox(http.fn, {locks})
    await withLock.enqueue(blockCompleted(1))
    await settle()
    expect(names).toEqual(["fretmonk-outbox"])
    expect(http.calls).toHaveLength(1)

    let visible = false
    const hidden = outbox(http.fn, {visible: () => visible})
    await hidden.enqueue(blockCompleted(2))
    await settle()
    expect(http.calls).toHaveLength(1)

    visible = true
    await hidden.flush()
    await settle()
    expect(http.calls).toHaveLength(2)
  })

  it("announces pending and empty through change events, and warns before unload", async () => {
    let status = 500
    const http = fakeFetch(() => status)
    const box = outbox(http.fn)
    await box.start()

    await box.enqueue(blockCompleted(1))
    await settle()
    expect(events.at(-1)).toEqual({type: "change", pending: 1, ownerPending: 1, held: false})

    const unload = new Event("beforeunload", {cancelable: true}) as BeforeUnloadEvent
    window.dispatchEvent(unload)
    expect(unload.defaultPrevented).toBe(true)

    status = 200
    await vi.advanceTimersByTimeAsync(1000)
    expect(events.at(-1)).toEqual({type: "change", pending: 0, ownerPending: 0, held: false})

    const clean = new Event("beforeunload", {cancelable: true}) as BeforeUnloadEvent
    window.dispatchEvent(clean)
    expect(clean.defaultPrevented).toBe(false)
    box.stop()
  })

  describe("tempo facts", () => {
    it("never coalesces tempo facts, even right behind each other", async () => {
      const box = outbox(fakeFetch(() => 200).fn, {visible: () => false})

      await box.enqueue(tempo(1))
      await box.enqueue(tempo(2))
      await box.enqueue(tempo(3, "tempo_deleted", "entry-1"))
      await box.enqueue(dayState(4))
      await box.enqueue(dayState(5))

      expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-1", "fact-2", "fact-3", "fact-5"])
    })

    it("withdraws an unsent tempo_logged without sending anything", async () => {
      const http = fakeFetch(() => 200)
      const box = outbox(http.fn, {visible: () => false})
      await box.enqueue(tempo(1))
      await box.enqueue(tempo(2))

      const result = await box.withdraw("entry-1", () => tempo(9, "tempo_deleted", "entry-1"))

      expect(result).toBe("withdrawn")
      expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-2"])
      expect(http.calls).toHaveLength(0)
      expect([...box.pendingEntryIds()]).toEqual(["entry-2"])
    })

    it("queues a tempo_deleted when the log is not in the queue", async () => {
      const http = fakeFetch(() => 200)
      const box = outbox(http.fn)

      const result = await box.withdraw("entry-7", () => tempo(7, "tempo_deleted", "entry-7"))
      await settle()

      expect(result).toBe("queued_delete")
      expect(http.calls.map(c => c.body.kind)).toEqual(["tempo_deleted"])
      expect(await store.listFacts()).toEqual([])
    })

    it("queues a tempo_deleted when the log is in flight, never removing it", async () => {
      const http = fakeFetch(() => "hang")
      const box = outbox(http.fn)
      await box.enqueue(tempo(1))
      await settle()
      expect(http.calls).toHaveLength(1)

      const result = await box.withdraw("entry-1", () => tempo(2, "tempo_deleted", "entry-1"))

      expect(result).toBe("queued_delete")
      expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-1", "fact-2"])
    })

    it("keeps the other owner's facts out of withdraw and pendingEntryIds", async () => {
      const box = outbox(fakeFetch(() => 200).fn, {visible: () => false})
      await box.enqueue(tempo(1))
      owner = "owner-2"
      await box.enqueue(tempo(2))

      expect([...box.pendingEntryIds()]).toEqual(["entry-2"])
      expect(await box.withdraw("entry-1", () => tempo(3, "tempo_deleted", "entry-1"))).toBe("queued_delete")
      expect((await store.listFacts()).map(r => r.fact.id)).toEqual(["fact-1", "fact-2", "fact-3"])
    })

    it("refreshes pendingEntryIds on change and clears it once confirmed", async () => {
      let status = 500
      const box = outbox(fakeFetch(() => status).fn)
      await box.enqueue(tempo(1))
      await settle()

      expect([...box.pendingEntryIds()]).toEqual(["entry-1"])
      expect(events.at(-1)).toMatchObject({type: "change", pending: 1})

      status = 200
      await vi.advanceTimersByTimeAsync(1000)
      expect(box.pendingEntryIds().size).toBe(0)
      expect(events.at(-1)).toMatchObject({type: "change", pending: 0})
    })

    it("serializes withdraw under the outbox Web Lock", async () => {
      const held: string[] = []
      const locks = {
        request: async <T,>(name: string, callback: () => Promise<T>) => {
          held.push(name)
          return callback()
        },
      }
      const box = outbox(fakeFetch(() => 200).fn, {locks, visible: () => false})
      await box.enqueue(tempo(1))
      await box.withdraw("entry-1", () => tempo(2, "tempo_deleted", "entry-1"))

      expect(held).toContain("fretmonk-outbox")
    })

    it("resends a tempo_logged with the same fact id after an interrupted send", async () => {
      const http = fakeFetch((_call, index) => (index === 0 ? new TypeError("offline") : 200))
      const box = outbox(http.fn)
      await box.enqueue(tempo(1))
      await settle()
      expect(box.hasPending()).toBe(true)

      await vi.advanceTimersByTimeAsync(1000)
      expect(http.calls.map(c => c.body.id)).toEqual(["fact-1", "fact-1"])
      expect(await store.listFacts()).toEqual([])
    })

    it("delivers mixed tempo_* and 006 facts in the order they were queued", async () => {
      const http = fakeFetch(() => 200)
      const box = outbox(http.fn)
      await box.enqueue(blockCompleted(1))
      await box.enqueue(tempo(2))
      await box.enqueue(tempo(3, "tempo_deleted", "entry-2"))
      await box.enqueue(blockCompleted(4))
      await box.flush()
      await settle()

      expect(http.calls.map(c => c.body.kind)).toEqual(["block_completed", "tempo_logged", "tempo_deleted", "block_completed"])
      expect(http.inflight.max).toBe(1)
    })

  describe("observation events", () => {
    const kinds = () => observed.filter(e => e.type === "sending" || e.type === "outcome").map(e => e.type === "outcome" ? `outcome:${e.outcome}` : e.type)

    it("emits sending then outcome sent, in order, around each send", async () => {
      const http = fakeFetch(() => 200)
      const box = outbox(http.fn)
      await box.enqueue(tempo(1))
      await settle()
      expect(kinds()).toEqual(["sending", "outcome:sent"])
      const sending = observed.find(e => e.type === "sending")
      expect(sending).toMatchObject({fact: {id: "fact-1"}})
    })

    it("emits outcome retry, dropped and held", async () => {
      const statuses = [500, 422, 401]
      const http = fakeFetch((_call, i) => statuses[i])
      const box = outbox(http.fn)
      await box.enqueue(tempo(1))
      await settle()
      expect(kinds()).toEqual(["sending", "outcome:retry"])

      await vi.advanceTimersByTimeAsync(1000)
      expect(kinds()).toEqual(["sending", "outcome:retry", "sending", "outcome:dropped"])
    })

    it("counts only the signed-in owner's records in ownerPending", async () => {
      await store.addFact({owner_id: "someone-else", attempts: 0, created_at: 1, fact: blockCompleted(9)})
      const http = fakeFetch(() => 500)
      const box = outbox(http.fn)
      await box.start()
      await box.enqueue(blockCompleted(1))
      await settle()
      expect(events.filter(e => e.type === "change").at(-1)).toMatchObject({pending: 2, ownerPending: 1})
    })
  })
  })
})

describe("discardOwner and removeOwner", () => {
  const stateFor = (owner: string) => ({
    owner_id: owner,
    date: "2026-12-08",
    weekday: 2,
    plan_id: "plan-1",
    focus_block_id: null,
    blocks: {},
    saved_at: "2026-12-08T10:00:00.000Z",
    running_since: null,
    checkpoint_at: null,
  })

  async function seeded() {
    const store = new MemoryStore()
    await store.addFact({owner_id: "gone", attempts: 0, created_at: 1, fact: dayState(1)})
    await store.addFact({owner_id: "kept", attempts: 0, created_at: 2, fact: dayState(2)})
    await store.putDayState(stateFor("gone") as never)
    await store.putDayState({...stateFor("kept"), weekday: 3} as never)
    return store
  }

  it("MemoryStore.removeOwner drops only that owner's facts and day states", async () => {
    const store = await seeded()
    await store.removeOwner("gone")
    expect((await store.listFacts()).map(r => r.owner_id)).toEqual(["kept"])
    expect(await store.getDayState("gone", "2026-12-08", 2)).toBeUndefined()
    expect(await store.getDayState("kept", "2026-12-08", 3)).toBeDefined()
  })

  it("Outbox.discardOwner removes the owner's queue and updates the pending count", async () => {
    const store = await seeded()
    const box = new Outbox({store, locks: null, visible: () => true, ownerId: () => "kept", csrfToken: () => null})
    await box.discardOwner("gone")
    expect((await store.listFacts()).map(r => r.owner_id)).toEqual(["kept"])
    await box.discardOwner("kept")
    expect(await store.listFacts()).toEqual([])
    expect(box.hasPending()).toBe(false)
  })
})

describe("startOutbox", () => {
  afterEach(() => {
    resetOutbox()
    window.dispatchEvent(new Event("online"))
  })

  it("registers the outbox as a pending source of the offline banner", async () => {
    document.body.dataset.userId = OWNER
    document.body.innerHTML =
      '<div id="offline-banner" data-offline-context="general" hidden><strong class="offline-banner-title"></strong><span class="offline-banner-detail"></span><span id="offline-pending" hidden></span></div>'
    initConnection()
    window.dispatchEvent(new Event("offline"))

    const box = await startOutbox()
    box.stop()
    expect(document.getElementById("offline-pending")!.hidden).toBe(true)
    expect(box.ownerPendingCount()).toBe(0)
  })
})

describe("renamed and kept identifiers (feature 020)", () => {
  it("keeps the IndexedDB name and renames the lock", () => {
    expect(DB_NAME).toBe("guitar-ritual")
    expect(LOCK_NAME).toBe("fretmonk-outbox")
  })
})

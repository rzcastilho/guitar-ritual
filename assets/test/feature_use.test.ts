import {afterEach, describe, expect, it, vi} from "vitest"
import {
  FeatureUseQueue,
  MemoryFeatureUseStore,
  outcomeFor,
  type FeatureUseRecord,
  type FeatureUseStore,
} from "../js/feature_use"
import {BACKOFF_SECONDS} from "../js/plan/sync"
import type {LockLike} from "../js/practice/outbox"

const OWNER = "owner-1"

type Harness = {
  queue: FeatureUseQueue
  store: MemoryFeatureUseStore
  fetch: ReturnType<typeof vi.fn>
  clock: {at: Date}
  setOwner: (owner: string | null) => void
  setZone: (zone: string | undefined) => void
}

type HarnessOptions = {
  status?: number
  fetch?: ReturnType<typeof vi.fn>
  store?: FeatureUseStore
  locks?: LockLike | null
  visible?: () => boolean
}

const queues: FeatureUseQueue[] = []
afterEach(() => {
  for (const queue of queues.splice(0)) queue.stop()
  vi.useRealTimers()
})

function harness(options: HarnessOptions = {}): Harness {
  const store = (options.store ?? new MemoryFeatureUseStore()) as MemoryFeatureUseStore
  const fetch = options.fetch ?? vi.fn(async () => new Response(null, {status: options.status ?? 204}))
  const clock = {at: new Date("2026-12-08T15:00:00Z")}
  let owner: string | null = OWNER
  let zone: string | undefined = "UTC"
  const queue = new FeatureUseQueue({
    store,
    fetch: fetch as unknown as typeof globalThis.fetch,
    now: () => clock.at,
    zone: () => zone,
    owner: () => owner,
    csrfToken: () => "token-1",
    locks: options.locks === undefined ? null : options.locks,
    visible: options.visible ?? (() => true),
  })
  queues.push(queue)
  return {queue, store, fetch, clock, setOwner: o => (owner = o), setZone: z => (zone = z)}
}

// The queue works in detached promises: let them settle.
const settle = () => new Promise<void>(resolve => setTimeout(resolve, 0))

describe("recordFeatureUse core queue", () => {
  it("G1: returns synchronously and a throwing store never reaches the caller", async () => {
    const store = new MemoryFeatureUseStore()
    store.get = () => {
      throw new Error("store down")
    }
    const h = harness({store})

    expect(h.queue.record("recorder")).toBeUndefined()
    await settle()
    expect(h.fetch).not.toHaveBeenCalled()
  })

  it("G1: a rejecting store write and a throwing fetch never reach the caller", async () => {
    const store = new MemoryFeatureUseStore()
    store.put = () => Promise.reject(new Error("quota"))
    expect(() => harness({store}).queue.record("recorder")).not.toThrow()

    const fetch = vi.fn(() => {
      throw new Error("offline")
    })
    const h = harness({fetch})
    expect(() => h.queue.record("note_reader")).not.toThrow()
    await settle()
    expect(fetch).toHaveBeenCalledTimes(1)
    expect((await h.store.list())[0].state).toBe("pending")
  })

  it("G2: with no owner nothing is stored or sent", async () => {
    const h = harness()
    h.setOwner(null)

    h.queue.record("speed_trainer")
    await settle()

    expect(await h.store.list()).toEqual([])
    expect(h.fetch).not.toHaveBeenCalled()
  })

  it("G3: a burst of 20 calls gives one record and one request", async () => {
    const h = harness()

    for (let i = 0; i < 20; i++) h.queue.record("speed_trainer")
    await settle()

    expect(await h.store.list()).toHaveLength(1)
    expect(h.fetch).toHaveBeenCalledTimes(1)
  })

  it("G3: a later call the same day does not send again", async () => {
    const h = harness()

    h.queue.record("note_reader")
    await settle()
    h.queue.record("note_reader")
    await settle()

    expect(h.fetch).toHaveBeenCalledTimes(1)
  })

  it("G4: the date is the device's local date at call time and is never rewritten", async () => {
    const h = harness({status: 503})
    h.setZone("America/Sao_Paulo")
    h.clock.at = new Date("2026-12-08T01:30:00Z") // 22:30 on Dec 7 in São Paulo

    h.queue.record("recorder")
    await settle()
    h.clock.at = new Date("2026-12-09T12:00:00Z")
    await h.queue.start()

    const [record] = await h.store.list()
    expect(record.date).toBe("2026-12-07")
    expect(JSON.parse(h.fetch.mock.calls.at(-1)![1].body)).toEqual({feature: "recorder", date: "2026-12-07"})
  })

  it("G4: crossing midnight makes a new record for the same feature", async () => {
    const h = harness()
    h.clock.at = new Date("2026-12-08T23:59:00Z")
    h.queue.record("backing_audio")
    await settle()

    h.clock.at = new Date("2026-12-09T00:01:00Z")
    h.queue.record("backing_audio")
    await settle()

    expect((await h.store.list()).map(r => r.date).sort()).toEqual(["2026-12-08", "2026-12-09"])
    expect(h.fetch).toHaveBeenCalledTimes(2)
  })

  it("G10: the body is exactly feature and date, with the CSRF header", async () => {
    const h = harness()

    h.queue.record("multiple_active_plans")
    await settle()

    const [url, init] = h.fetch.mock.calls[0]
    expect(url).toBe("/metrics/feature-use")
    expect(init.method).toBe("POST")
    expect(init.headers["x-csrf-token"]).toBe("token-1")
    expect(JSON.parse(init.body)).toEqual({feature: "multiple_active_plans", date: "2026-12-08"})
  })

  it("204 marks the record sent; a failed send leaves it pending", async () => {
    const ok = harness()
    ok.queue.record("recorder")
    await settle()
    expect((await ok.store.list())[0]).toMatchObject({owner: OWNER, feature: "recorder", state: "sent"})

    const failing = harness({status: 503})
    failing.queue.record("recorder")
    await settle()
    expect((await failing.store.list())[0].state).toBe("pending")
  })

  it("sends one request at a time, oldest first", async () => {
    const order: string[] = []
    let inflight = 0
    let overlapped = false
    const fetch = vi.fn(async (_url: string, init: RequestInit) => {
      inflight += 1
      overlapped ||= inflight > 1
      order.push(JSON.parse(init.body as string).feature)
      await settle()
      inflight -= 1
      return new Response(null, {status: 204})
    })
    const h = harness({fetch})

    h.queue.record("speed_trainer")
    h.clock.at = new Date(h.clock.at.getTime() + 1000)
    h.queue.record("note_reader")
    h.clock.at = new Date(h.clock.at.getTime() + 1000)
    h.queue.record("recorder")
    await new Promise<void>(resolve => setTimeout(resolve, 30))

    expect(order).toEqual(["speed_trainer", "note_reader", "recorder"])
    expect(overlapped).toBe(false)
  })

  it("start sends what waits for the signed-in owner and deletes another owner's records", async () => {
    const h = harness()
    const base = {date: "2026-12-08", state: "pending" as const, createdAt: 1}
    await h.store.put({...base, key: `${OWNER}|recorder|2026-12-08`, owner: OWNER, feature: "recorder"})
    await h.store.put({...base, key: "other|recorder|2026-12-08", owner: "other", feature: "recorder"})

    await h.queue.start()

    expect(h.fetch).toHaveBeenCalledTimes(1)
    const states = Object.fromEntries((await h.store.list()).map(r => [r.owner, r.state]))
    expect(states).toEqual({[OWNER]: "sent"})
  })
})

const base = {date: "2026-12-08", state: "pending" as const, createdAt: 1}
const seed = (h: Harness, record: Partial<FeatureUseRecord> & Pick<FeatureUseRecord, "feature">) => {
  const full = {...base, owner: OWNER, ...record} as FeatureUseRecord
  return h.store.put({...full, key: record.key ?? `${full.owner}|${full.feature}|${full.date}`})
}
const keys = async (h: Harness) => (await h.store.list()).map(r => r.key).sort()

describe("feature-use queue: failures, retries and ownership (G5-G9)", () => {
  it("G6: signed out, start deletes every record and sends nothing", async () => {
    const h = harness()
    await seed(h, {feature: "recorder"})
    await seed(h, {feature: "note_reader", owner: "other"})
    h.setOwner(null)

    await h.queue.start()

    expect(await h.store.list()).toEqual([])
    expect(h.fetch).not.toHaveBeenCalled()
  })

  it("G6: another owner's records are never sent, even after they are the only ones", async () => {
    const h = harness()
    await seed(h, {feature: "recorder", owner: "other"})

    await h.queue.start()
    h.queue.record("note_reader")
    await settle()

    expect(h.fetch).toHaveBeenCalledTimes(1)
    expect(JSON.parse(h.fetch.mock.calls[0][1].body).feature).toBe("note_reader")
    expect(await keys(h)).toEqual([`${OWNER}|note_reader|2026-12-08`])
  })

  it("prunes pending records older than today minus 31 and sent ones older than today minus 2", async () => {
    const h = harness({status: 503}) // today is 2026-12-08
    await seed(h, {feature: "recorder", date: "2026-11-07"}) // today - 31: kept
    await seed(h, {feature: "note_reader", date: "2026-11-06"}) // today - 32: deleted
    await seed(h, {feature: "backing_audio", date: "2026-12-06", state: "sent"}) // today - 2: kept
    await seed(h, {feature: "speed_control", date: "2026-12-05", state: "sent"}) // deleted

    await h.queue.start()

    expect(await keys(h)).toEqual([`${OWNER}|backing_audio|2026-12-06`, `${OWNER}|recorder|2026-11-07`])
  })

  it("401 and 403 hold: nothing more is sent this page and the record stays pending", async () => {
    for (const status of [401, 403]) {
      const h = harness({status})
      h.queue.record("recorder")
      h.queue.record("note_reader")
      await settle()
      h.queue.record("speed_trainer")
      await settle()

      expect(h.fetch).toHaveBeenCalledTimes(1)
      expect((await h.store.list()).every(r => r.state === "pending")).toBe(true)
    }
  })

  it("413 and other 4xx mark the record sent; 5xx, 408, 429 and network errors keep it pending", async () => {
    expect([413, 400, 404, 422, 204].map(outcomeFor)).toEqual(Array(5).fill("sent"))
    expect([500, 503, 408, 429, 0].map(outcomeFor)).toEqual(Array(5).fill("retry"))
    expect([401, 403].map(outcomeFor)).toEqual(["held", "held"])

    const refused = harness({status: 413})
    refused.queue.record("recorder")
    await settle()
    expect((await refused.store.list())[0].state).toBe("sent")

    const offline = harness({fetch: vi.fn(async () => Promise.reject(new TypeError("offline")))})
    offline.queue.record("recorder")
    await settle()
    expect((await offline.store.list())[0].state).toBe("pending")
  })

  it("retries with the BACKOFF_SECONDS steps until the server answers, then sends once", async () => {
    vi.useFakeTimers()
    let down = true
    const fetch = vi.fn(async () => new Response(null, {status: down ? 503 : 204}))
    const h = harness({fetch})

    h.queue.record("recorder")
    await vi.advanceTimersByTimeAsync(0)
    expect(fetch).toHaveBeenCalledTimes(1)

    await vi.advanceTimersByTimeAsync(BACKOFF_SECONDS[0] * 1000 - 1)
    expect(fetch).toHaveBeenCalledTimes(1)
    await vi.advanceTimersByTimeAsync(1)
    expect(fetch).toHaveBeenCalledTimes(2)

    await vi.advanceTimersByTimeAsync(BACKOFF_SECONDS[1] * 1000)
    expect(fetch).toHaveBeenCalledTimes(3)

    down = false
    await vi.advanceTimersByTimeAsync(BACKOFF_SECONDS[2] * 1000)
    expect(fetch).toHaveBeenCalledTimes(4)
    expect((await h.store.list())[0].state).toBe("sent")

    await vi.advanceTimersByTimeAsync(60_000)
    expect(fetch).toHaveBeenCalledTimes(4)
  })

  it("the wait repeats the last step once the list is used up", async () => {
    vi.useFakeTimers()
    const fetch = vi.fn(async () => new Response(null, {status: 503}))
    const h = harness({fetch})
    h.queue.record("recorder")
    await vi.advanceTimersByTimeAsync(0)

    for (let i = 0; i < BACKOFF_SECONDS.length + 2; i++) {
      const wait = BACKOFF_SECONDS[Math.min(i, BACKOFF_SECONDS.length - 1)] * 1000
      await vi.advanceTimersByTimeAsync(wait)
      expect(fetch).toHaveBeenCalledTimes(i + 2)
    }
  })

  it("online and visibilitychange send at once, ahead of the backoff", async () => {
    vi.useFakeTimers()
    let down = true
    const fetch = vi.fn(async () => new Response(null, {status: down ? 503 : 204}))
    const h = harness({fetch})
    await h.queue.start()

    h.queue.record("note_reader")
    await vi.advanceTimersByTimeAsync(0)
    expect(fetch).toHaveBeenCalledTimes(1)

    down = false
    window.dispatchEvent(new Event("online"))
    await vi.advanceTimersByTimeAsync(0)
    expect(fetch).toHaveBeenCalledTimes(2)
    expect((await h.store.list())[0].state).toBe("sent")

    down = true
    h.queue.record("recorder")
    await vi.advanceTimersByTimeAsync(0)
    expect(fetch).toHaveBeenCalledTimes(3)
    down = false
    document.dispatchEvent(new Event("visibilitychange"))
    await vi.advanceTimersByTimeAsync(0)
    expect(fetch).toHaveBeenCalledTimes(4)
  })

  it("G5: sends while holding the Web Lock, and waits for the tab that holds it", async () => {
    const requested: string[] = []
    let release: () => void = () => undefined
    let held = true
    const locks: LockLike = {
      async request(name, callback) {
        requested.push(name)
        if (held) await new Promise<void>(resolve => (release = resolve))
        return callback()
      },
    }
    const h = harness({locks})

    h.queue.record("recorder")
    await settle()
    expect(requested).toEqual(["fretmonk-feature-use"])
    expect(h.fetch).not.toHaveBeenCalled()

    held = false
    release()
    await settle()
    expect(h.fetch).toHaveBeenCalledTimes(1)
  })

  it("G5: without Web Locks only a visible tab sends", async () => {
    let visible = false
    const h = harness({locks: null, visible: () => visible})

    h.queue.record("recorder")
    await settle()
    expect(h.fetch).not.toHaveBeenCalled()

    visible = true
    document.dispatchEvent(new Event("visibilitychange"))
    await h.queue.start()
    await settle()
    expect(h.fetch).toHaveBeenCalledTimes(1)
  })

  it("a record already marked sent (by this or another tab) is never sent again", async () => {
    const h = harness()
    await seed(h, {feature: "recorder", state: "sent"})

    await h.queue.start()

    expect(h.fetch).not.toHaveBeenCalled()
  })

  it("G8: a failing store write keeps the record in memory for the page and still sends it", async () => {
    const store = new MemoryFeatureUseStore()
    store.put = () => Promise.reject(new DOMException("quota", "QuotaExceededError"))
    const h = harness({store})

    h.queue.record("recorder")
    await settle()

    expect(h.fetch).toHaveBeenCalledTimes(1)
    h.queue.record("recorder")
    await settle()
    expect(h.fetch).toHaveBeenCalledTimes(1)
  })

  it("G8: an unavailable store loses the record without a message or an error", async () => {
    const store = new MemoryFeatureUseStore()
    store.get = () => Promise.reject(new Error("no indexedDB"))
    store.list = () => Promise.reject(new Error("no indexedDB"))
    const h = harness({store})

    expect(() => h.queue.record("recorder")).not.toThrow()
    await expect(h.queue.start()).resolves.toBeUndefined()
    expect(h.fetch).not.toHaveBeenCalled()
  })

  it("G9: nothing is registered as a pending source and nothing is announced", async () => {
    const states = await import("../js/states/connection")
    const register = vi.spyOn(states, "registerPendingSource")
    const h = harness({status: 503})

    h.queue.record("recorder")
    await settle()

    expect(register).not.toHaveBeenCalled()
    expect(document.body.children).toHaveLength(0)
  })

  it("discard removes only the owner's records and forgets the day's marker", async () => {
    const h = harness()
    await seed(h, {feature: "recorder", owner: "other"})
    h.queue.record("note_reader")
    await settle()

    await h.queue.discard(OWNER)

    expect(await keys(h)).toEqual(["other|recorder|2026-12-08"])
  })
})

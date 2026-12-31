import {afterEach, describe, expect, it} from "vitest"
import {
  IdbRecordingStore,
  INDEX,
  MemoryRecordingStore,
  STORE,
  recordingStore,
  setRecordingStore,
  type RecordingRecord,
} from "../js/practice/recorder_store"

const record = (id: string, recordedAt: number, owner = "u1", exercise = "e1"): RecordingRecord => ({
  id,
  owner_id: owner,
  exercise_id: exercise,
  recorded_at: recordedAt,
  duration_ms: 5000,
  mime_type: "audio/webm;codecs=opus",
  audio: new Blob([new Uint8Array(4)]),
})

afterEach(() => setRecordingStore(null))

describe("MemoryRecordingStore", () => {
  it("lists newest first", async () => {
    const store = new MemoryRecordingStore()
    await store.add(record("a", 1))
    await store.add(record("c", 3))
    await store.add(record("b", 2))
    expect((await store.list("u1", "e1")).map(r => r.id)).toEqual(["c", "b", "a"])
  })

  it("scopes by owner and by exercise (FR-014c, FR-016)", async () => {
    const store = new MemoryRecordingStore()
    await store.add(record("mine", 1))
    await store.add(record("other-owner", 2, "u2"))
    await store.add(record("other-exercise", 3, "u1", "e2"))
    expect((await store.list("u1", "e1")).map(r => r.id)).toEqual(["mine"])
    expect(await store.list("u3", "e1")).toEqual([])
  })

  it("removes a recording", async () => {
    const store = new MemoryRecordingStore()
    await store.add(record("a", 1))
    await store.remove("a")
    expect(await store.list("u1", "e1")).toEqual([])
  })

  it("rejects once with the scripted failure", async () => {
    const store = new MemoryRecordingStore()
    store.failNext = "no_space"
    await expect(store.add(record("a", 1))).rejects.toEqual({failure: "no_space"})
    await store.add(record("a", 1))
    expect(await store.list("u1", "e1")).toHaveLength(1)
  })
})

/** A minimal IDBFactory double: one database whose write transaction fails with `writeError`. */
function stubFactory(options: {writeError?: {name: string}; readError?: boolean}): IDBFactory {
  const rows = new Map<string, RecordingRecord>()
  const db = {
    objectStoreNames: {contains: () => true},
    transaction: (_name: string, mode: string) => {
      const tx: Record<string, unknown> = {error: null}
      const store = {
        add: (value: RecordingRecord) => {
          queueMicrotask(() => {
            if (options.writeError) {
              tx.error = options.writeError
              ;(tx.onabort as () => void)()
            } else {
              rows.set(value.id, value)
              ;(tx.oncomplete as () => void)()
            }
          })
          return {}
        },
        delete: (id: string) => {
          rows.delete(id)
          queueMicrotask(() => (tx.oncomplete as () => void)())
          return {}
        },
        index: (name: string) => {
          expect(name).toBe(INDEX)
          return {
            getAll: ([owner, exercise]: string[]) => {
              const req: Record<string, unknown> = {}
              queueMicrotask(() => {
                if (options.readError) {
                  req.error = new Error("read")
                  ;(req.onerror as () => void)()
                } else {
                  req.result = [...rows.values()].filter(r => r.owner_id === owner && r.exercise_id === exercise)
                  ;(req.onsuccess as () => void)()
                }
              })
              return req
            },
          }
        },
      }
      tx.objectStore = (name: string) => {
        expect(name).toBe(STORE)
        expect(mode === "readonly" || mode === "readwrite").toBe(true)
        return store
      }
      return tx
    },
  }
  return {
    open: () => {
      const req: Record<string, unknown> = {result: db}
      queueMicrotask(() => (req.onsuccess as () => void)())
      return req
    },
  } as unknown as IDBFactory
}

describe("kept takes are counted per account and exercise on this device (068)", () => {
  it("list returns only the owner's rows of the exercise, so another account's or exercise's takes never count", async () => {
    const store = new MemoryRecordingStore()
    await store.add(record("a", 1))
    await store.add(record("b", 2))
    await store.add(record("c", 3, "u2"))
    await store.add(record("d", 4, "u1", "e2"))

    expect((await store.list("u1", "e1")).map(row => row.id)).toEqual(["b", "a"])
    expect(await store.list("u2", "e1")).toHaveLength(1)
    expect(await store.list("u1", "e2")).toHaveLength(1)
  })

  it("deleting one takes it out of the count", async () => {
    const store = new MemoryRecordingStore()
    await store.add(record("a", 1))
    await store.add(record("b", 2))
    await store.remove("a")
    expect(await store.list("u1", "e1")).toHaveLength(1)
  })
})

describe("IdbRecordingStore", () => {
  it("adds, lists newest first and removes", async () => {
    const store = await IdbRecordingStore.open(stubFactory({}))
    await store.add(record("a", 1))
    await store.add(record("b", 2))
    expect((await store.list("u1", "e1")).map(r => r.id)).toEqual(["b", "a"])
    await store.remove("a")
    expect((await store.list("u1", "e1")).map(r => r.id)).toEqual(["b"])
  })

  it("maps QuotaExceededError to no_space", async () => {
    const store = await IdbRecordingStore.open(stubFactory({writeError: {name: "QuotaExceededError"}}))
    await expect(store.add(record("a", 1))).rejects.toEqual({failure: "no_space"})
  })

  it("maps any other write failure to save_failed", async () => {
    const store = await IdbRecordingStore.open(stubFactory({writeError: {name: "UnknownError"}}))
    await expect(store.add(record("a", 1))).rejects.toEqual({failure: "save_failed"})
  })

  it("lists [] when the read fails", async () => {
    const store = await IdbRecordingStore.open(stubFactory({readError: true}))
    expect(await store.list("u1", "e1")).toEqual([])
  })
})

describe("recordingStore", () => {
  it("returns the injected store", async () => {
    const store = new MemoryRecordingStore()
    setRecordingStore(store)
    expect(await recordingStore()).toBe(store)
  })

  it("is null when IndexedDB is refused", async () => {
    const original = Object.getOwnPropertyDescriptor(globalThis, "indexedDB")
    Object.defineProperty(globalThis, "indexedDB", {
      configurable: true,
      value: {
        open: () => {
          const req: Record<string, unknown> = {error: new Error("refused")}
          queueMicrotask(() => (req.onerror as () => void)())
          return req
        },
      },
    })
    try {
      expect(await recordingStore()).toBeNull()
    } finally {
      if (original) Object.defineProperty(globalThis, "indexedDB", original)
      else delete (globalThis as {indexedDB?: unknown}).indexedDB
    }
  })
})

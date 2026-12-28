import {describe, expect, it} from "vitest"
import {DB_NAME, DB_VERSION, IdbStore, MemoryStore, type DayStateRecord, type PracticeStore} from "../js/practice/store"
import type {StreakSnapshot} from "../js/practice/streak"

// A just-enough IndexedDB: keyed stores, auto-increment keyPath stores, get/put/add/delete/getAll,
// cursors and transactions, with versioned upgrades. Callbacks fire on later macrotasks.
type FakeStore = {keyPath?: string; auto: boolean; next: number; data: Map<unknown, unknown>}
type FakeDb = {version: number; stores: Map<string, FakeStore>}

function fakeIndexedDB(databases = new Map<string, FakeDb>()) {
  const later = (fn: () => void) => setTimeout(fn, 0)

  function request<T>(txState: {active: number; finish: () => void}, run: () => T) {
    const req: {result?: T; error?: unknown; onsuccess?: () => void; onerror?: () => void} = {}
    txState.active++
    later(() => {
      req.result = run()
      req.onsuccess?.()
      txState.active--
      txState.finish()
    })
    return req
  }

  function transaction(db: FakeDb, names: string | string[]) {
    const list = Array.isArray(names) ? names : [names]
    const state = {
      active: 0,
      finish: () => {
        if (state.active === 0) later(() => state.active === 0 && tx.oncomplete?.())
      },
    }
    const tx: {oncomplete?: () => void; onerror?: () => void; onabort?: () => void; objectStore: (n: string) => unknown} = {
      objectStore(name: string) {
        if (!list.includes(name)) throw new Error("not in transaction")
        const store = db.stores.get(name)!
        return {
          get: (key: unknown) => request(state, () => store.data.get(key)),
          getAll: () => request(state, () => [...store.data.values()]),
          put(value: unknown, key?: unknown) {
            return request(state, () => (store.data.set(store.keyPath ? (value as Record<string, unknown>)[store.keyPath] : key, value), key))
          },
          add(value: Record<string, unknown>) {
            return request(state, () => {
              const key = store.next++
              store.data.set(key, store.keyPath ? {...value, [store.keyPath]: key} : value)
              return key
            })
          },
          delete: (key: unknown) => request(state, () => void store.data.delete(key)),
          openCursor() {
            const keys = [...store.data.keys()]
            let index = 0
            const req: {result: unknown; onsuccess?: () => void} = {result: null}
            const emit = () => {
              state.active++
              later(() => {
                req.result =
                  index < keys.length
                    ? {
                        value: store.data.get(keys[index]),
                        delete: () => store.data.delete(keys[index]),
                        continue: () => (index++, emit()),
                      }
                    : null
                req.onsuccess?.()
                state.active--
                state.finish()
              })
            }
            emit()
            return req
          },
        }
      },
    }
    state.active++
    later(() => (state.active--, state.finish()))
    return tx
  }

  return {
    databases,
    open(name: string, version: number) {
      const req: {result?: unknown; onsuccess?: () => void; onupgradeneeded?: () => void; onerror?: () => void; onblocked?: () => void} = {}
      later(() => {
        let db = databases.get(name)
        const upgrade = !db || db.version < version
        if (!db) databases.set(name, (db = {version: 0, stores: new Map()}))
        const handle = {
          objectStoreNames: {contains: (n: string) => db!.stores.has(n)},
          createObjectStore(n: string, opts?: {keyPath?: string; autoIncrement?: boolean}) {
            db!.stores.set(n, {keyPath: opts?.keyPath, auto: !!opts?.autoIncrement, next: 1, data: new Map()})
          },
          transaction: (names: string | string[]) => transaction(db!, names),
        }
        req.result = handle
        if (upgrade) {
          req.onupgradeneeded?.()
          db.version = version
        }
        req.onsuccess?.()
      })
      return req
    },
  } as unknown as IDBFactory & {databases: Map<string, FakeDb>}
}

const SNAPSHOT: StreakSnapshot = {week: "2026-12-28", practiced: [1, 3], run_before: 4, longest: 9, last_run: 5, ever: true}

function dayState(owner: string): DayStateRecord {
  return {
    owner_id: owner,
    date: "2026-12-28",
    weekday: 1,
    plan_id: null,
    focus_block_id: null,
    blocks: {},
    counted_block_ids: [],
    saved_at: "2026-12-28T10:00:00.000Z",
    running_since: null,
    checkpoint_at: null,
  }
}

function sharedBehavior(make: () => Promise<PracticeStore>) {
  it("returns null without a snapshot", async () => {
    expect(await (await make()).getStreak("owner-1")).toBeNull()
  })

  it("stores and replaces a snapshot per owner", async () => {
    const store = await make()
    await store.putStreak("owner-1", SNAPSHOT)
    await store.putStreak("owner-2", {...SNAPSHOT, longest: 2})
    expect(await store.getStreak("owner-1")).toEqual(SNAPSHOT)
    await store.putStreak("owner-1", {...SNAPSHOT, run_before: 5})
    expect((await store.getStreak("owner-1"))?.run_before).toBe(5)
    expect((await store.getStreak("owner-2"))?.longest).toBe(2)
  })

  it("removeOwner deletes that owner's snapshot and keeps the others", async () => {
    const store = await make()
    await store.putStreak("owner-1", SNAPSHOT)
    await store.putStreak("owner-2", SNAPSHOT)
    await store.putDayState(dayState("owner-1"))
    await store.removeOwner("owner-1")
    expect(await store.getStreak("owner-1")).toBeNull()
    expect(await store.getDayState("owner-1", "2026-12-28", 1)).toBeUndefined()
    expect(await store.getStreak("owner-2")).toEqual(SNAPSHOT)
  })
}

describe("MemoryStore streak", () => {
  sharedBehavior(async () => new MemoryStore())
})

describe("IdbStore streak", () => {
  sharedBehavior(() => IdbStore.open(fakeIndexedDB()))

  it("is database version 2", () => {
    expect(DB_VERSION).toBe(2)
  })

  it("upgrades a version 1 database and keeps its stores and rows", async () => {
    const factory = fakeIndexedDB()
    factory.databases.set(DB_NAME, {
      version: 1,
      stores: new Map([
        ["day_states", {auto: false, next: 1, data: new Map([["owner-1|2026-12-28|1", dayState("owner-1")]])}],
        ["outbox", {keyPath: "seq", auto: true, next: 2, data: new Map([[1, {seq: 1, owner_id: "owner-1", attempts: 0, created_at: 1, fact: {id: "f"}}]])}],
      ]),
    })
    const store = await IdbStore.open(factory)
    expect(factory.databases.get(DB_NAME)!.version).toBe(2)
    expect([...factory.databases.get(DB_NAME)!.stores.keys()].sort()).toEqual(["day_states", "outbox", "streaks"])
    expect((await store.getDayState("owner-1", "2026-12-28", 1))?.owner_id).toBe("owner-1")
    expect(await store.listFacts()).toHaveLength(1)
    await store.putStreak("owner-1", SNAPSHOT)
    expect(await store.getStreak("owner-1")).toEqual(SNAPSHOT)
  })
})

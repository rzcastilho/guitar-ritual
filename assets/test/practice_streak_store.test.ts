import {describe, expect, it} from "vitest"
import {DB_NAME, DB_VERSION, IdbStore, MemoryStore, type DayStateRecord, type PracticeStore} from "../js/practice/store"
import {fakeIndexedDB} from "./fake_indexeddb"
import type {StreakSnapshot} from "../js/practice/streak"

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

  it("is database version 3", () => {
    expect(DB_VERSION).toBe(3)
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
    expect(factory.databases.get(DB_NAME)!.version).toBe(3)
    expect([...factory.databases.get(DB_NAME)!.stores.keys()].sort()).toEqual(["day_states", "device", "kept_weeks", "outbox", "streaks"])
    expect((await store.getDayState("owner-1", "2026-12-28", 1))?.owner_id).toBe("owner-1")
    expect(await store.listFacts()).toHaveLength(1)
    await store.putStreak("owner-1", SNAPSHOT)
    expect(await store.getStreak("owner-1")).toEqual(SNAPSHOT)
  })
})

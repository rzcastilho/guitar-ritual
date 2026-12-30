import {describe, expect, it} from "vitest"
import {fakeIndexedDB} from "./fake_indexeddb"
import {DB_NAME, IdbStore, MemoryStore, type DayStateRecord, type PracticeStore} from "../js/practice/store"
import type {KeptWeek} from "../js/practice/kept_week"

function week(owner: string): KeptWeek {
  return {
    owner_id: owner,
    week_start: "2026-12-28",
    week_end: "2027-01-03",
    confirmed_at: "2026-12-30T13:42:05Z",
    locale: "en",
    time_zone: "America/Sao_Paulo",
    days: [],
    streak: null,
    csrf_token: "tok",
    schema: 1,
  }
}

function dayState(owner: string): DayStateRecord {
  return {
    owner_id: owner,
    date: "2026-12-30",
    weekday: 3,
    plan_id: null,
    focus_block_id: null,
    blocks: {},
    counted_block_ids: [],
    saved_at: "2026-12-30T10:00:00.000Z",
    running_since: null,
    checkpoint_at: null,
  }
}

function behavior(make: () => Promise<PracticeStore>) {
  it("keeps one kept week per owner and replaces it", async () => {
    const store = await make()
    await store.putKeptWeek(week("owner-1"))
    await store.putKeptWeek({...week("owner-1"), confirmed_at: "2026-12-30T15:00:00Z"})
    await store.putKeptWeek(week("owner-2"))
    expect((await store.getKeptWeek("owner-1"))?.confirmed_at).toBe("2026-12-30T15:00:00Z")
    expect(await store.getKeptWeek("owner-2")).toBeDefined()
    expect(await store.getKeptWeek("owner-3")).toBeUndefined()
  })

  it("reads, writes and deletes device records", async () => {
    const store = await make()
    const owed = {name: "sign_out_owed", owner_id: "owner-1", at: "2026-12-30T10:00:00Z"}
    expect(await store.getDevice("sign_out_owed")).toBeUndefined()
    await store.putDevice(owed)
    expect(await store.getDevice("sign_out_owed")).toEqual(owed)
    await store.deleteDevice("sign_out_owed")
    expect(await store.getDevice("sign_out_owed")).toBeUndefined()
  })

  it("deleteOtherKeptWeeks keeps only the given owner", async () => {
    const store = await make()
    await store.putKeptWeek(week("owner-1"))
    await store.putKeptWeek(week("owner-2"))
    await store.deleteOtherKeptWeeks("owner-2")
    expect(await store.getKeptWeek("owner-1")).toBeUndefined()
    expect(await store.getKeptWeek("owner-2")).toBeDefined()
  })

  it("removeOwner deletes that owner's kept week and device records, not the others'", async () => {
    const store = await make()
    await store.putKeptWeek(week("owner-1"))
    await store.putKeptWeek(week("owner-2"))
    await store.putDevice({name: "sign_out_owed", owner_id: "owner-1", at: "t"})
    await store.putDevice({name: "other", owner_id: "owner-2", at: "t"})
    await store.putDayState(dayState("owner-1"))
    await store.removeOwner("owner-1")
    expect(await store.getKeptWeek("owner-1")).toBeUndefined()
    expect(await store.getDevice("sign_out_owed")).toBeUndefined()
    expect(await store.getDayState("owner-1", "2026-12-30", 3)).toBeUndefined()
    expect(await store.getKeptWeek("owner-2")).toBeDefined()
    expect(await store.getDevice("other")).toBeDefined()
  })
}

describe("MemoryStore v3", () => {
  behavior(async () => new MemoryStore())
})

describe("IdbStore v3", () => {
  behavior(() => IdbStore.open(fakeIndexedDB()))

  it("upgrades a version 2 database additively and keeps its rows", async () => {
    const factory = fakeIndexedDB()
    factory.databases.set(DB_NAME, {
      version: 2,
      stores: new Map([
        ["day_states", {auto: false, next: 1, data: new Map([["owner-1|2026-12-30|3", dayState("owner-1")]])}],
        ["outbox", {keyPath: "seq", auto: true, next: 2, data: new Map([[1, {seq: 1, owner_id: "owner-1", attempts: 0, created_at: 1, fact: {id: "f"}}]])}],
        ["streaks", {auto: false, next: 1, data: new Map([["owner-1", {week: "2026-12-28"}]])}],
      ]),
    })
    const store = await IdbStore.open(factory)
    const db = factory.databases.get(DB_NAME)!
    expect(db.version).toBe(3)
    expect([...db.stores.keys()].sort()).toEqual(["day_states", "device", "kept_weeks", "outbox", "streaks"])
    expect((await store.getDayState("owner-1", "2026-12-30", 3))?.owner_id).toBe("owner-1")
    expect(await store.listFacts()).toHaveLength(1)
    expect(await store.getStreak("owner-1")).toBeDefined()
    await store.putKeptWeek(week("owner-1"))
    expect(await store.getKeptWeek("owner-1")).toBeDefined()
  })
})

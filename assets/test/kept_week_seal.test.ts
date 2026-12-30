import {describe, expect, it, vi} from "vitest"
import {MemoryStore} from "../js/practice/store"
import type {KeptWeek} from "../js/practice/kept_week"

const week: KeptWeek = {
  owner_id: "owner-1",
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

// The seal is module state, so each case loads the module afresh.
describe("sealKeptWeek", () => {
  it("writes until a confirmed sign-out seals it, then never again (a refresh in flight)", async () => {
    vi.resetModules()
    const {saveKeptWeek, sealKeptWeek} = await import("../js/practice/kept_week")
    const store = new MemoryStore()

    expect(await saveKeptWeek(week, "owner-1", {store})).toBe(true)
    await store.removeOwner("owner-1")
    sealKeptWeek()

    expect(await saveKeptWeek(week, "owner-1", {store})).toBe(false)
    expect(await store.getKeptWeek("owner-1")).toBeUndefined()
  })
})

import {describe, expect, it} from "vitest"
import {keptWeekHost} from "../js/practice/host"
import type {KeptDay, KeptOpening, KeptWeek} from "../js/practice/kept_week"
import {MemoryStore, type DayStateRecord} from "../js/practice/store"

const block = {id: "b1", name: "Scales"} as unknown as KeptOpening["blocks"][number]

function opening(weekday: number, blocks = [block]): KeptOpening {
  return {
    plan_id: "p1",
    plans: [],
    today_weekday: weekday,
    rest_day: false,
    day_counts: {},
    practiced_weekday: weekday,
    blocks,
    state: null,
    tempo_entries: [],
  }
}

function day(date: string, weekday: number, status: KeptDay["status"], withOpening = status === "ok"): KeptDay {
  return {date, weekday, status, opening: withOpening ? opening(weekday) : null}
}

function week(days: KeptDay[]): KeptWeek {
  return {
    owner_id: "u1",
    week_start: "2026-12-28",
    week_end: "2027-01-03",
    confirmed_at: "2026-12-30T10:00:00Z",
    locale: "en",
    time_zone: "America/Sao_Paulo",
    days,
    streak: null,
    csrf_token: "t",
    schema: 1,
  }
}

const days = [
  day("2026-12-28", 1, "ok"),
  day("2026-12-29", 2, "empty"),
  day("2026-12-30", 3, "ok"),
]

describe("keptWeekHost", () => {
  it("answers load with the kept opening of the date", () => {
    let reply: unknown
    keptWeekHost(week(days)).load("2026-12-30", 3, r => (reply = r))
    expect(reply).toMatchObject({status: "ok", plan_id: "p1", today_weekday: 3, blocks: [block]})
  })

  it("answers an empty day like the server does: an ok rest day with no blocks", () => {
    let reply: unknown
    keptWeekHost(week(days)).load("2026-12-29", 2, r => (reply = r))
    expect(reply).toMatchObject({status: "ok", rest_day: true, blocks: [], practiced_weekday: null})
  })

  it("answers no_plan when the week was kept without an active plan", () => {
    let reply: unknown
    keptWeekHost(week([day("2026-12-30", 3, "no_plan")])).load("2026-12-30", 3, r => (reply = r))
    expect(reply).toEqual({status: "no_plan"})
  })

  it("answers invalid for a date outside the kept week", () => {
    let reply: unknown
    keptWeekHost(week(days)).load("2027-02-01", 1, r => (reply = r))
    expect(reply).toEqual({status: "invalid"})
  })

  it("answers loadDay with the blocks of the weekday asked for, or empty", () => {
    const host = keptWeekHost(week(days))
    let reply: unknown
    host.loadDay("2026-12-30", 1, r => (reply = r))
    expect(reply).toMatchObject({status: "ok", practiced_weekday: 1, blocks: [block]})
    host.loadDay("2026-12-30", 2, r => (reply = r))
    expect(reply).toEqual({status: "empty"})
  })

  it("answers streak from the kept week", () => {
    let reply: unknown
    keptWeekHost(week(days)).streak("2026-12-30", r => (reply = r))
    expect(reply).toEqual({status: "ok", streak: null})
  })

  it("signals the connection coming back through the window online event", () => {
    let calls = 0
    const stop = keptWeekHost(week(days)).onConnection(() => (calls += 1))
    window.dispatchEvent(new Event("online"))
    stop()
    window.dispatchEvent(new Event("online"))
    expect(calls).toBe(1)
  })
})

describe("keptWeekHost offline resume (FR-031, FR-033)", () => {
  const savedAt = (iso: string) => iso
  const kept = week([
    {
      ...day("2026-12-30", 3, "ok"),
      opening: {
        ...opening(3),
        state: {focus_block_id: "b1", blocks: {b1: {remaining_ms: 5000, completed: false}}, counted_block_ids: [], saved_at: savedAt("2026-12-30T10:00:00Z")},
      },
    },
  ])

  function storeWith(record: Partial<DayStateRecord> | null) {
    const store = new MemoryStore()
    if (record) {
      void store.putDayState({
        owner_id: "u1",
        date: "2026-12-30",
        weekday: 3,
        plan_id: "p1",
        focus_block_id: "b1",
        blocks: {b1: {remaining_ms: 1000, completed: false}},
        counted_block_ids: [],
        saved_at: "2026-12-30T11:00:00Z",
        running_since: null,
        checkpoint_at: null,
        ...record,
      })
    }
    return store
  }

  async function loadWith(store: MemoryStore) {
    return new Promise<unknown>(resolve => keptWeekHost(kept, {store}).load("2026-12-30", 3, resolve))
  }

  it("lays the device day state over the kept one when it is newer", async () => {
    const reply = (await loadWith(storeWith({}))) as {state: {blocks: Record<string, {remaining_ms: number}>; saved_at: string}}
    expect(reply.state.saved_at).toBe("2026-12-30T11:00:00Z")
    expect(reply.state.blocks.b1.remaining_ms).toBe(1000)
  })

  it("keeps the kept day state when the device record is older", async () => {
    const reply = (await loadWith(storeWith({saved_at: "2026-12-30T09:00:00Z"}))) as {state: {saved_at: string}}
    expect(reply.state.saved_at).toBe("2026-12-30T10:00:00Z")
  })

  it("keeps the kept day state when the device has none", async () => {
    const reply = (await loadWith(storeWith(null))) as {state: {saved_at: string}}
    expect(reply.state.saved_at).toBe("2026-12-30T10:00:00Z")
  })

  it("hands the last streak of the kept week to the engine", async () => {
    const snapshot = {week: "2026-12-28", practiced: [1], run_before: 2, longest: 4, last_run: 2, ever: true}
    const withStreak = {...kept, streak: snapshot}
    const reply = await new Promise<unknown>(resolve => keptWeekHost(withStreak).load("2026-12-30", 3, resolve))
    expect(reply).toMatchObject({status: "ok", streak: snapshot})
  })
})

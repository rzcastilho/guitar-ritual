import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {keptWeekHost} from "../js/practice/host"
import {mountPracticeEngine} from "../js/practice/engine"
import {registerLocale} from "../js/i18n/catalog"
import {closeExplanation} from "../js/pro_tools"
import en from "../js/i18n/locales/en-US.json"
import ptBR from "../js/i18n/locales/pt-BR.json"
import type {KeptDay, KeptOpening, KeptWeek} from "../js/practice/kept_week"
import {MemoryStore, type DayStateRecord} from "../js/practice/store"

vi.mock("../js/feature_use", () => ({recordFeatureUse: vi.fn()}))

vi.mock("../js/practice/store", async importOriginal => {
  const original = await importOriginal<typeof import("../js/practice/store")>()
  return {...original, sharedStore: async () => ({store: new original.MemoryStore()})}
})

vi.mock("../js/practice/outbox", () => ({
  getOutbox: async () => ({enqueue: async () => undefined, subscribe: () => () => undefined, stop: () => undefined}),
}))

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

describe("keptWeekHost lockedTools (069, FR-018)", () => {
  it("gives the kept week's list as a set", () => {
    const host = keptWeekHost({...week(days), locked_tools: ["speed_trainer", "clip_speed"]})
    expect([...(host.lockedTools?.() ?? [])].sort()).toEqual(["clip_speed", "speed_trainer"])
  })

  it("a kept week without the field means nothing locked", () => {
    expect(keptWeekHost(week(days)).lockedTools?.().size).toBe(0)
  })
})

describe("keptWeekHost lockedTools offline (069, FR-018)", () => {
  const trainerBlock = {id: "b1", position: 0, duration_minutes: 10, notes: null, tools: ["metronome", "note_reader"], exercise_name: "Scales", category: "technique", instructions: null, exercise_id: "ex-1", start_bpm: 80, target_bpm: 100} as unknown as KeptOpening["blocks"][number]
  const trainerDays = [{...day("2026-12-30", 3, "ok"), opening: opening(3, [trainerBlock])}]

  beforeEach(() => {
    vi.useFakeTimers()
    vi.setSystemTime(new Date("2026-12-30T15:00:00Z"))
    vi.stubGlobal("requestAnimationFrame", (callback: FrameRequestCallback) => setTimeout(() => callback(performance.now()), 16))
    registerLocale("en", en as never)
    registerLocale("pt-BR", ptBR as never)
    document.documentElement.lang = "en"
  })

  afterEach(() => {
    closeExplanation()
    vi.unstubAllGlobals()
    vi.useRealTimers()
  })

  async function startOffline(kept: KeptWeek) {
    document.body.innerHTML = `<div id="practice-status"></div><div id="practice-alert"></div><div id="practice-engine"></div>`
    const root = document.getElementById("practice-engine")!
    const mounted = await mountPracticeEngine(root, keptWeekHost(kept))
    await vi.advanceTimersByTimeAsync(0)
    return {root, mounted: mounted!}
  }

  const $ = (selector: string) => document.querySelector(selector) as HTMLElement | null

  it("starts with the kept week's list: tools marked, the trainer refused with its explanation", async () => {
    const {root, mounted} = await startOffline({...week(trainerDays), locked_tools: ["speed_trainer", "note_reader"]})
    expect($("#pro-tag-speed_trainer")?.textContent).toBe("Pro")
    expect($("#pro-tag-note_reader")?.textContent).toBe("Pro")
    $("#metronome-mode-trainer")!.click()
    expect(root.dataset.metronomeMode).toBe("fixed")
    expect($("#pro-explanation")?.dataset.capability).toBe("speed_trainer")
    mounted.destroy()
  })

  it("a kept week without the field renders no Pro tag and no refusal", async () => {
    const {root, mounted} = await startOffline(week(trainerDays))
    expect(document.querySelector("[id^=pro-tag]")).toBeNull()
    expect($("#metronome-mode-trainer")!.hasAttribute("data-pro-locked")).toBe(false)
    const trainer = $("#metronome-mode-trainer") as HTMLInputElement
    trainer.checked = true
    trainer.dispatchEvent(new Event("change", {bubbles: true}))
    expect(root.dataset.metronomeMode).toBe("trainer")
    expect($("#pro-explanation")).toBeNull()
    mounted.destroy()
  })

  it("a list that cannot be read means nothing locked, never a partial lock", async () => {
    for (const unreadable of ["speed_trainer", null, {speed_trainer: true}, 7] as unknown[]) {
      const host = keptWeekHost({...week(days), locked_tools: unreadable as never})
      expect(host.lockedTools?.().size).toBe(0)
    }
    expect([...(keptWeekHost({...week(days), locked_tools: ["speed_trainer", 3, ""] as never}).lockedTools?.() ?? [])]).toEqual(["speed_trainer"])
  })
})

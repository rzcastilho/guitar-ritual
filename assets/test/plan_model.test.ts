import {formatTotal} from "../js/i18n/format"
import {describe, expect, it} from "vitest"
import {
  applySnapshot,
  dayTotal,
  duplicateBlock,
  moveBlock,
  moveUnavailableKey,
  isOverLimit,
  selectBlock,
  selectDay,
  setBlockTool,
  updateField,
  validateField,
  studyDays,
  todayFor,
  weekTotal,
  type Change,
  type ServerBlock,
  type ServerPlan,
} from "../js/plan/model"

function block(id: string, day: number, position: number, duration: number): ServerBlock {
  return {
    id,
    day,
    position,
    exercise_id: `ex-${id}`,
    exercise_name: `Exercise ${id}`,
    category: "technique",
    duration_minutes: duration,
    start_bpm: 60,
    target_bpm: 120,
    tools: [],
    notes: "",
  }
}

const plan = (blocks: ServerBlock[]): ServerPlan => ({id: "plan-1", name: "Meu plano", blocks})

describe("todayFor", () => {
  it("uses the weekday in the browser's time zone", () => {
    // 01:00 UTC on Tuesday 2026-12-08 is still Monday evening in UTC−3.
    const now = new Date("2026-12-08T01:00:00Z")
    expect(todayFor(now, "America/Sao_Paulo")).toBe(1)
    expect(todayFor(now, "UTC")).toBe(2)
    expect(todayFor(new Date("2026-12-13T12:00:00Z"), "UTC")).toBe(7)
  })

  it("falls back to America/Sao_Paulo on an empty or unknown zone", () => {
    const now = new Date("2026-12-08T01:00:00Z")
    expect(todayFor(now, "")).toBe(1)
    expect(todayFor(now, "Not/AZone")).toBe(1)
  })
})

describe("totals", () => {
  const state = applySnapshot(
    plan([block("a", 3, 0, 30), block("b", 3, 1, 15), block("c", 5, 0, 60)]),
    1,
  )

  it("sums per day, per week and counts study days", () => {
    expect(dayTotal(state, 3)).toBe(45)
    expect(dayTotal(state, 2)).toBe(0)
    expect(weekTotal(state)).toBe(105)
    expect(studyDays(state)).toBe(2)
  })

  it("flags only strictly more than 240 minutes", () => {
    expect(isOverLimit(240)).toBe(false)
    expect(isOverLimit(245)).toBe(true)
  })

  it("formats durations below and above an hour", () => {
    expect(formatTotal(0)).toBe("0 min")
    expect(formatTotal(45)).toBe("45 min")
    expect(formatTotal(59)).toBe("59 min")
    expect(formatTotal(60)).toBe("1h 00")
    expect(formatTotal(65)).toBe("1h 05")
    expect(formatTotal(70)).toBe("1h 10")
    expect(formatTotal(120)).toBe("2h 00")
    expect(formatTotal(245)).toBe("4h 05")
  })

  it("counts the days with at least one block", () => {
    expect(studyDays(applySnapshot(plan([]), 1))).toBe(0)
    const blocks = [block("a", 1, 0, 30), block("b", 1, 1, 30), block("c", 3, 0, 15), block("d", 7, 0, 5)]
    expect(studyDays(applySnapshot(plan(blocks), 1))).toBe(3)
  })
})

describe("snapshot and selection", () => {
  const blocks = [block("b", 3, 1, 15), block("a", 3, 0, 30), block("c", 5, 0, 60)]

  it("groups blocks by day in stored order, selects today and no block", () => {
    const state = applySnapshot(plan(blocks), 4)
    expect(state.days[3].map(b => b.id)).toEqual(["a", "b"])
    expect(state.days[1]).toEqual([])
    expect(state.selectedDay).toBe(4)
    expect(state.selectedBlockId).toBeNull()
    expect(state.today).toBe(4)
    expect(state.unsaved.size).toBe(0)
  })

  it("selecting a block selects its day; selecting a day clears the block", () => {
    let state = applySnapshot(plan(blocks), 1)
    state = selectBlock(state, "c")
    expect(state.selectedDay).toBe(5)
    expect(state.selectedBlockId).toBe("c")
    state = selectDay(state, 2)
    expect(state.selectedDay).toBe(2)
    expect(state.selectedBlockId).toBeNull()
  })

  it("selecting an unknown block changes nothing", () => {
    const state = applySnapshot(plan(blocks), 1)
    expect(selectBlock(state, "missing")).toBe(state)
  })

  it("keeps names as plain text", () => {
    const state = applySnapshot(
      plan([{...block("x", 1, 0, 10), exercise_name: "<img src=x onerror=alert(1)>"}]),
      1,
    )
    expect(state.days[1][0].exerciseName).toBe("<img src=x onerror=alert(1)>")
  })
})

describe("validateField", () => {
  const message = (field: Parameters<typeof validateField>[0], raw: string | number) => {
    const result = validateField(field, raw)
    return result.ok ? null : result.message
  }

  it("accepts durations from 5 to 120 in steps of 5 and refuses the rest", () => {
    for (const ok of [5, 60, 120, "45"]) expect(validateField("duration_minutes", ok)).toEqual({ok: true, value: Number(ok)})
    for (const bad of [0, 3, 7, 125, "", "abc", 12.5]) {
      expect(message("duration_minutes", bad)).toContain("5 a 120")
    }
  })

  it("accepts whole tempos from 40 to 240", () => {
    expect(validateField("start_bpm", 40)).toEqual({ok: true, value: 40})
    expect(validateField("target_bpm", "240")).toEqual({ok: true, value: 240})
    expect(message("start_bpm", 39)).toContain("40 e 240")
    expect(message("target_bpm", 241)).toContain("40 e 240")
    expect(message("start_bpm", 60.5)).toContain("inteiro")
    expect(message("start_bpm", "")).toContain("inteiro")
  })

  it("counts notes in code points", () => {
    expect(validateField("notes", "é".repeat(2000)).ok).toBe(true)
    expect(validateField("notes", "😀".repeat(2000)).ok).toBe(true)
    expect(message("notes", "😀".repeat(2001))).toContain("2.000")
  })
})

describe("block edits", () => {
  const state = () => applySnapshot({id: "p", name: "x", blocks: [block("a", 2, 0, 15), block("b", 2, 1, 15)]}, 1)

  it("changes only the block edited", () => {
    const next = updateField(state(), "a", "duration_minutes", 45)
    expect(next.days[2][0].duration).toBe(45)
    expect(next.days[2][1].duration).toBe(15)
    expect(updateField(next, "a", "notes", "olá").days[2][0].notes).toBe("olá")
  })

  it("switches the metronome on and off", () => {
    const on = setBlockTool(state(), "a", "metronome", true)
    expect(on.days[2][0].tools).toEqual(["metronome"])
    expect(setBlockTool(on, "a", "metronome", true).days[2][0].tools).toEqual(["metronome"])
    expect(setBlockTool(on, "a", "metronome", false).days[2][0].tools).toEqual([])
    expect(setBlockTool(on, "zzz", "metronome", false)).toBe(on)
  })

  it("switches Note Reader on and off, keeping the other tools", () => {
    const base = setBlockTool(state(), "a", "metronome", true)
    const on = setBlockTool(base, "a", "note_reader", true)
    expect(on.days[2][0].tools).toEqual(["metronome", "note_reader"])
    expect(setBlockTool(on, "a", "note_reader", true).days[2][0].tools).toEqual(["metronome", "note_reader"])
    expect(setBlockTool(on, "a", "note_reader", false).days[2][0].tools).toEqual(["metronome"])
  })

  it("accepts note_reader in the set_tool op", () => {
    const change: Change = {id: "c1", plan_id: "p", op: "set_tool", block_id: "a", tool: "note_reader", on: true}
    expect(change.op).toBe("set_tool")
  })
})

describe("moves, duplicate and remove", () => {
  const state = (blocks: ServerBlock[]) => applySnapshot(plan(blocks), 1)
  const ids = (s: ReturnType<typeof state>, day: 1 | 2 | 3 | 4 | 5 | 6 | 7) => s.days[day].map(b => b.id)
  const three = state([block("a", 3, 0, 15), block("b", 3, 1, 15), block("c", 3, 2, 15)])

  it("reports why a move is unavailable", () => {
    expect(moveUnavailableKey(three, "a", "up")).toBe("plan.block.unavailable.first")
    expect(moveUnavailableKey(three, "c", "down")).toBe("plan.block.unavailable.last")
    expect(moveUnavailableKey(three, "b", "up")).toBeNull()
    expect(moveUnavailableKey(state([block("a", 1, 0, 5)]), "a", "prev_day")).toBe("plan.block.unavailable.no_prev_day")
    expect(moveUnavailableKey(state([block("a", 7, 0, 5)]), "a", "next_day")).toBe("plan.block.unavailable.no_next_day")
    expect(moveUnavailableKey(state([block("a", 7, 0, 5)]), "a", "up")).toBe("plan.block.unavailable.first")
    expect(moveUnavailableKey(state([block("a", 7, 0, 5)]), "a", "down")).toBe("plan.block.unavailable.last")
    const full = Array.from({length: 30}, (_, i) => block(`f${i}`, 4, i, 5))
    expect(moveUnavailableKey(state([block("a", 3, 0, 5), ...full]), "a", "next_day")).toBe("plan.error.day_full")
    expect(moveUnavailableKey(three, "zzz", "up")).toBeNull()
  })

  it("swaps within a day and moves across days to the end", () => {
    expect(ids(moveBlock(three, "b", "up"), 3)).toEqual(["b", "a", "c"])
    expect(ids(moveBlock(three, "b", "down"), 3)).toEqual(["a", "c", "b"])

    const moved = moveBlock(selectBlock(three, "b"), "b", "next_day")
    expect(ids(moved, 3)).toEqual(["a", "c"])
    expect(ids(moved, 4)).toEqual(["b"])
    expect(moved.selectedDay).toBe(4)
    expect(moved.selectedBlockId).toBe("b")
    expect(dayTotal(moved, 3)).toBe(30)
  })

  it("an impossible move changes nothing", () => {
    expect(moveBlock(three, "a", "up")).toBe(three)
    expect(moveBlock(three, "zzz", "down")).toBe(three)
  })

  it("duplicates below the source and selects the copy, but not into a full day", () => {
    const copy = {...three.days[3][0], id: "copy"}
    const next = duplicateBlock(three, "a", copy)
    expect(ids(next, 3)).toEqual(["a", "copy", "b", "c"])
    expect(next.selectedBlockId).toBe("copy")

    const full = state(Array.from({length: 30}, (_, i) => block(`f${i}`, 2, i, 5)))
    expect(duplicateBlock(full, "f0", copy)).toBe(full)
  })
})

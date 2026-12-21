import {describe, expect, it} from "vitest"
import {
  prefillTrainer,
  programFor,
  stepAtBar,
  stepBpm,
  stepCount,
  validateTrainer,
  type TrainerDraft,
  type TrainerSettings,
} from "../js/practice/speed_trainer"

const settings = (over: Partial<TrainerSettings> = {}): TrainerSettings => ({
  startBpm: 60,
  targetBpm: 80,
  increment: 5,
  barsPerStep: 2,
  atTarget: "hold",
  ...over,
})

const draft = (over: Partial<TrainerDraft> = {}): TrainerDraft => ({
  start: "60",
  target: "80",
  increment: "5",
  bars: "2",
  atTarget: "hold",
  errors: {},
  ...over,
})

describe("step table (SC-001, US1-1)", () => {
  it("climbs 60→80 +5 every 2 bars and holds after bar 10", () => {
    const s = settings()
    const bpms = Array.from({length: 10}, (_, bar) => stepAtBar(s, bar))
    expect(bpms.map(b => (b.kind === "end" ? null : b.bpm))).toEqual([60, 60, 65, 65, 70, 70, 75, 75, 80, 80])
    expect(bpms.every(b => b.kind === "step")).toBe(true)
    expect(stepAtBar(s, 8)).toEqual({kind: "step", index: 4, bpm: 80, last: true})
    expect(stepAtBar(s, 9)).toEqual({kind: "step", index: 4, bpm: 80, last: true})
    expect(stepAtBar(s, 3)).toEqual({kind: "step", index: 1, bpm: 65, last: false})
    expect(stepAtBar(s, 10)).toEqual({kind: "hold", index: 4, bpm: 80})
    expect(stepAtBar(s, 500)).toEqual({kind: "hold", index: 4, bpm: 80})
  })

  it("clamps the last step to the target: 60→83 +5 (US1-4, FR-007)", () => {
    const s = settings({targetBpm: 83})
    expect(Array.from({length: stepCount(s)}, (_, i) => stepBpm(s, i))).toEqual([60, 65, 70, 75, 80, 83])
    expect(stepAtBar(s, 10)).toEqual({kind: "step", index: 5, bpm: 83, last: true})
  })
})

describe("step counts (FR-008)", () => {
  it.each([
    [{startBpm: 40, targetBpm: 41, increment: 1}, 2],
    [{startBpm: 40, targetBpm: 240, increment: 1}, 201],
    [{startBpm: 60, targetBpm: 62, increment: 5}, 2],
    [{startBpm: 92, targetBpm: 120, increment: 2}, 15],
  ])("%j has %i steps", (over, count) => {
    const s = settings(over)
    expect(stepCount(s)).toBe(count)
    expect(stepBpm(s, 0)).toBe(s.startBpm)
    expect(stepBpm(s, count - 1)).toBe(s.targetBpm)
  })

  it("lists 60 then 62 for 60→62 +5", () => {
    const s = settings({targetBpm: 62})
    expect([stepBpm(s, 0), stepBpm(s, 1)]).toEqual([60, 62])
  })
})

describe("stop at target (US3-2)", () => {
  it("returns end only after the last step", () => {
    const s = settings({atTarget: "stop"})
    for (let bar = 0; bar < 10; bar++) expect(stepAtBar(s, bar).kind).toBe("step")
    expect(stepAtBar(s, 10)).toEqual({kind: "end"})
    expect(stepAtBar(s, 11)).toEqual({kind: "end"})
  })
})

describe("validation (SC-004, FR-005)", () => {
  it("accepts a valid draft and returns the settings", () => {
    expect(validateTrainer(draft({atTarget: "stop"}))).toEqual({ok: true, settings: settings({atTarget: "stop"})})
  })

  it("trims surrounding spaces of a valid number", () => {
    const result = validateTrainer(draft({start: " 60 "}))
    expect(result.ok).toBe(true)
  })

  it.each(["", " ", "-5", "5.5", "1e2", "abc", "+5", "5 5"])("rejects %j as not whole", value => {
    for (const field of ["start", "target", "increment", "bars"] as const) {
      const result = validateTrainer(draft({[field]: value}))
      expect(result).toEqual({ok: false, errors: {[field]: "whole"}})
    }
  })

  it("rejects a target equal to or below the start", () => {
    expect(validateTrainer(draft({start: "80", target: "80"}))).toEqual({ok: false, errors: {target: "target_above_start"}})
    expect(validateTrainer(draft({start: "80", target: "70"}))).toEqual({ok: false, errors: {target: "target_above_start"}})
  })

  it("rejects BPM outside 40–240", () => {
    expect(validateTrainer(draft({start: "39"}))).toEqual({ok: false, errors: {start: "bpm_range"}})
    expect(validateTrainer(draft({start: "40", target: "241"}))).toEqual({ok: false, errors: {target: "bpm_range"}})
    expect(validateTrainer(draft({start: "40", target: "240"})).ok).toBe(true)
  })

  it("does not compare the target to an invalid start", () => {
    expect(validateTrainer(draft({start: "300", target: "100"}))).toEqual({ok: false, errors: {start: "bpm_range"}})
  })

  it("rejects an increment of 0 and 201, accepts 200", () => {
    expect(validateTrainer(draft({increment: "0"}))).toEqual({ok: false, errors: {increment: "increment_range"}})
    expect(validateTrainer(draft({increment: "201"}))).toEqual({ok: false, errors: {increment: "increment_range"}})
    expect(validateTrainer(draft({start: "40", target: "240", increment: "200"})).ok).toBe(true)
  })

  it("rejects bars of 0 and 65, accepts 64", () => {
    expect(validateTrainer(draft({bars: "0"}))).toEqual({ok: false, errors: {bars: "bars_range"}})
    expect(validateTrainer(draft({bars: "65"}))).toEqual({ok: false, errors: {bars: "bars_range"}})
    expect(validateTrainer(draft({bars: "64"})).ok).toBe(true)
  })

  it("reports every invalid field at once and leaves the draft strings untouched", () => {
    const bad = draft({start: "20", target: "x", increment: "0", bars: "65"})
    const copy = structuredClone(bad)
    expect(validateTrainer(bad)).toEqual({
      ok: false,
      errors: {start: "bpm_range", target: "whole", increment: "increment_range", bars: "bars_range"},
    })
    expect(bad).toEqual(copy)
  })
})

describe("prefill (FR-004)", () => {
  it.each([
    [80, 120, "80", "120"],
    [20, 300, "40", "240"],
    [120, 120, "60", "100"],
    [200, 100, "60", "100"],
    [null, null, "60", "100"],
    [80, null, "60", "100"],
  ])("(%s, %s) → %s/%s", (start, target, expectedStart, expectedTarget) => {
    const d = prefillTrainer(start, target)
    expect([d.start, d.target]).toEqual([expectedStart, expectedTarget])
    expect(d).toMatchObject({increment: "5", bars: "4", atTarget: "hold", errors: {}})
  })
})

describe("programFor", () => {
  it("returns the step BPM per bar and holds at the target", () => {
    const program = programFor(settings())
    expect([0, 1, 2, 4, 8, 9, 10, 99].map(program)).toEqual([60, 60, 65, 70, 80, 80, 80, 80])
  })

  it("returns null at the end bar only in stop mode", () => {
    const program = programFor(settings({atTarget: "stop"}))
    expect([9, 10, 11].map(program)).toEqual([80, null, null])
  })
})

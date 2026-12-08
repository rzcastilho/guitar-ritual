import {describe, expect, it} from "vitest"
import {MAX_BPM, MIN_BPM, canStep, clampBpm, step, tap, type TapState} from "../js/practice/tempo"

describe("step", () => {
  it("moves by 1 or 5 and clamps at the limits", () => {
    expect(step(100, 5)).toBe(105)
    expect(step(100, -1)).toBe(99)
    expect(step(238, 5)).toBe(240)
    expect(step(42, -5)).toBe(40)
  })

  it("reports whether a step is possible", () => {
    expect(canStep(240, 1)).toBe(false)
    expect(canStep(239, 5)).toBe(true)
    expect(canStep(40, -1)).toBe(false)
    expect(canStep(41, -5)).toBe(true)
  })
})

describe("clampBpm", () => {
  it("keeps 40–240 and whole numbers", () => {
    expect(clampBpm(10)).toBe(MIN_BPM)
    expect(clampBpm(999)).toBe(MAX_BPM)
    expect(clampBpm(100.6)).toBe(101)
  })
})

describe("tap", () => {
  const run = (times: number[]) => {
    let state: TapState = {times: []}
    let bpm: number | null = null
    for (const t of times) ({state, bpm} = tap(state, t))
    return {state, bpm}
  }

  it("returns 120 for 500 ms taps", () => {
    expect(run([0, 500, 1000, 1500]).bpm).toBe(120)
  })

  it("changes nothing on a lone tap", () => {
    expect(run([0]).bpm).toBeNull()
  })

  it("starts over after a gap longer than 2 s", () => {
    const result = run([0, 500, 3000])
    expect(result.bpm).toBeNull()
    expect(result.state.times).toEqual([3000])
  })

  it("uses only the last 4 intervals", () => {
    // 1000 ms intervals first, then four of 500 ms
    expect(run([0, 1000, 1500, 2000, 2500, 3000]).bpm).toBe(120)
  })

  it("clamps outside 40–240", () => {
    expect(run([0, 100, 200]).bpm).toBe(240)
    expect(run([0, 1900]).bpm).toBe(40)
  })
})

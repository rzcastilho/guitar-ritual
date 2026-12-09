import {describe, expect, it} from "vitest"
import {Timer, formatClock, restoreRemaining} from "../js/practice/timer"

function fakeClock(start = 1_000_000) {
  let now = start
  return {now: () => now, advance: (ms: number) => void (now += ms)}
}

describe("Timer", () => {
  it("counts down from the duration", () => {
    const clock = fakeClock()
    const timer = new Timer({durationMs: 600_000, clock})
    timer.start()
    clock.advance(90_000)
    expect(timer.remaining()).toBe(510_000)
    expect(timer.running).toBe(true)
  })

  it("keeps the time left when paused", () => {
    const clock = fakeClock()
    const timer = new Timer({durationMs: 600_000, clock})
    timer.start()
    clock.advance(120_000)
    timer.pause()
    clock.advance(300_000)
    expect(timer.remaining()).toBe(480_000)
    expect(timer.running).toBe(false)
  })

  it("rounds seconds up so 00:00 only shows at true zero", () => {
    expect(formatClock(600_000)).toBe("10:00")
    expect(formatClock(462_000)).toBe("07:42")
    expect(formatClock(900_000)).toBe("15:00")
    expect(formatClock(7_200_000)).toBe("120:00")
    expect(formatClock(59_001)).toBe("01:00")
    expect(formatClock(9_000)).toBe("00:09")
    expect(formatClock(1)).toBe("00:01")
    expect(formatClock(0)).toBe("00:00")
  })

  it("stays correct after 3 minutes hidden in a 10-minute run (|shown - real| <= 1 s)", () => {
    const clock = fakeClock()
    const timer = new Timer({durationMs: 600_000, clock})
    timer.start()
    // 2 min visible in 250 ms refreshes, 3 min with no refresh at all, then 5 more.
    for (let i = 0; i < 480; i++) clock.advance(250)
    clock.advance(180_000)
    const real = 600_000 - (120_000 + 180_000)
    expect(Math.abs(timer.remaining() - real)).toBeLessThanOrEqual(1000)
    clock.advance(300_000)
    expect(timer.remaining()).toBe(0)
    expect(timer.atZero()).toBe(true)
  })

  it("clamps to [0, duration] and cannot start at zero", () => {
    const clock = fakeClock()
    const timer = new Timer({durationMs: 300_000, remainingMs: 0, clock})
    timer.start()
    expect(timer.running).toBe(false)
    expect(new Timer({durationMs: 300_000, remainingMs: 999_999, clock}).remaining()).toBe(300_000)
  })

  it("resets to the full duration, paused", () => {
    const clock = fakeClock()
    const timer = new Timer({durationMs: 300_000, clock})
    timer.start()
    clock.advance(100_000)
    timer.reset()
    expect(timer.remaining()).toBe(300_000)
    expect(timer.running).toBe(false)
  })

  it("a crash restore never shows more than the real remaining time", () => {
    const checkpoint = 245_000
    const realAtCrash = 244_400 // up to 1 s of the run was not checkpointed
    expect(restoreRemaining(checkpoint)).toBe(244_000)
    expect(restoreRemaining(checkpoint)).toBeLessThanOrEqual(realAtCrash)
    expect(restoreRemaining(400)).toBe(0)
  })

  it("a timer built from a restored checkpoint starts paused and continues from it", () => {
    const clock = fakeClock()
    const timer = new Timer({durationMs: 600_000, remainingMs: restoreRemaining(245_000), clock})
    expect(timer.running).toBe(false)
    expect(timer.remaining()).toBe(244_000)
    timer.start()
    clock.advance(4_000)
    expect(timer.remaining()).toBe(240_000)
  })

  it("a restore at zero stays at zero and cannot be started", () => {
    const timer = new Timer({durationMs: 600_000, remainingMs: restoreRemaining(0), clock: fakeClock()})
    timer.start()
    expect(timer.running).toBe(false)
    expect(timer.atZero()).toBe(true)
  })
})

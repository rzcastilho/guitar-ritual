import {describe, expect, it, vi} from "vitest"
import {createPlanReplacer} from "../js/practice/replace_plan"
import type {KeptWeek} from "../js/practice/kept_week"

function week(confirmedAt: string, over: Partial<KeptWeek> = {}): KeptWeek {
  return {
    owner_id: "u1",
    week_start: "2026-12-28",
    week_end: "2027-01-03",
    confirmed_at: confirmedAt,
    locale: "en",
    time_zone: "America/Sao_Paulo",
    days: [],
    streak: null,
    csrf_token: "t",
    schema: 1,
    ...over,
  }
}

function setup(initial = week("2026-12-30T10:00:00Z")) {
  vi.useFakeTimers()
  let shown = initial
  let busy = false
  const applied: KeptWeek[] = []
  const replacer = createPlanReplacer({
    busy: () => busy,
    current: () => shown,
    apply(next) {
      shown = next
      applied.push(next)
    },
  })
  return {
    replacer,
    applied,
    setBusy: (value: boolean) => (busy = value),
  }
}

describe("createPlanReplacer", () => {
  it("applies a newer week at once when nothing is running", () => {
    const {replacer, applied} = setup()
    const next = week("2026-12-30T11:00:00Z")
    replacer.offer(next)
    expect(applied).toEqual([next])
    expect(replacer.pending()).toBe(false)
    replacer.destroy()
    vi.useRealTimers()
  })

  it("waits while a timer, metronome, tuner or recorder is active, then applies once idle", () => {
    const {replacer, applied, setBusy} = setup()
    setBusy(true)
    const next = week("2026-12-30T11:00:00Z")
    replacer.offer(next)
    expect(applied).toEqual([])
    expect(replacer.pending()).toBe(true)
    vi.advanceTimersByTime(5000)
    expect(applied).toEqual([])
    setBusy(false)
    vi.advanceTimersByTime(1000)
    expect(applied).toEqual([next])
    expect(replacer.pending()).toBe(false)
    vi.advanceTimersByTime(5000)
    expect(applied).toEqual([next])
    replacer.destroy()
    vi.useRealTimers()
  })

  it("keeps only the newest of several weeks that arrive while busy", () => {
    const {replacer, applied, setBusy} = setup()
    setBusy(true)
    replacer.offer(week("2026-12-30T11:00:00Z"))
    const newest = week("2026-12-30T12:00:00Z")
    replacer.offer(newest)
    replacer.offer(week("2026-12-30T11:30:00Z"))
    setBusy(false)
    vi.advanceTimersByTime(1000)
    expect(applied).toEqual([newest])
    replacer.destroy()
    vi.useRealTimers()
  })

  it("ignores an answer that is missing, older, repeated or from another owner (a late answer never swaps the screen)", () => {
    const {replacer, applied} = setup()
    replacer.offer(null)
    replacer.offer(undefined)
    replacer.offer(week("2026-12-30T09:00:00Z"))
    replacer.offer(week("2026-12-30T10:00:00Z"))
    replacer.offer(week("2026-12-30T12:00:00Z", {owner_id: "u2"}))
    expect(applied).toEqual([])
    expect(replacer.pending()).toBe(false)
    replacer.destroy()
    vi.useRealTimers()
  })

  it("drops a waiting week on destroy", () => {
    const {replacer, applied, setBusy} = setup()
    setBusy(true)
    replacer.offer(week("2026-12-30T11:00:00Z"))
    replacer.destroy()
    setBusy(false)
    vi.advanceTimersByTime(5000)
    expect(applied).toEqual([])
    vi.useRealTimers()
  })
})

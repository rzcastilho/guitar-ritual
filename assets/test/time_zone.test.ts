import {describe, expect, it} from "vitest"
import {localDateFor, todayFor} from "../js/time_zone"

describe("localDateFor", () => {
  it("uses the zone's calendar day, not UTC's", () => {
    // 01:30 UTC on the 9th is still the 8th (Tuesday) at UTC-3.
    expect(localDateFor(new Date("2026-12-09T01:30:00Z"), "America/Sao_Paulo")).toEqual({
      date: "2026-12-08",
      weekday: 2,
    })
    expect(localDateFor(new Date("2026-12-09T01:30:00Z"), "UTC")).toEqual({
      date: "2026-12-09",
      weekday: 3,
    })
  })

  it("is ahead of UTC in the east", () => {
    expect(localDateFor(new Date("2026-12-08T20:00:00Z"), "Asia/Tokyo")).toEqual({
      date: "2026-12-09",
      weekday: 3,
    })
  })

  it("falls back to Sao Paulo for an empty or unknown zone", () => {
    const now = new Date("2026-12-09T01:30:00Z")
    const expected = {date: "2026-12-08", weekday: 2}
    expect(localDateFor(now, "")).toEqual(expected)
    expect(localDateFor(now, "Not/AZone")).toEqual(expected)
  })

  it("numbers Sunday as 7", () => {
    expect(localDateFor(new Date("2026-12-13T12:00:00Z"), "UTC").weekday).toBe(7)
  })

  it("agrees with todayFor", () => {
    const now = new Date("2026-12-09T01:30:00Z")
    expect(todayFor(now, "America/Sao_Paulo")).toBe(localDateFor(now, "America/Sao_Paulo").weekday)
  })
})

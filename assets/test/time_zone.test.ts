import {afterEach, describe, expect, it, vi} from "vitest"
import {connectZoneParams, localDateFor, todayFor} from "../js/time_zone"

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

describe("connectZoneParams", () => {
  afterEach(() => vi.restoreAllMocks())

  function stubZone(timeZone: string | undefined) {
    const real = Intl.DateTimeFormat
    vi.spyOn(Intl, "DateTimeFormat").mockImplementation(function (this: unknown, ...args: unknown[]) {
      const format = new (real as any)(...args)
      if (args.length === 0) format.resolvedOptions = () => ({timeZone})
      return format
    } as any)
  }

  it("returns the device zone and its calendar day", () => {
    stubZone("Asia/Tokyo")
    expect(connectZoneParams(new Date("2026-12-08T20:00:00Z"))).toEqual({
      time_zone: "Asia/Tokyo",
      today: "2026-12-09",
    })
  })

  it("sends an empty zone when unavailable and dates in America/Sao_Paulo", () => {
    stubZone(undefined)
    expect(connectZoneParams(new Date("2026-12-09T01:30:00Z"))).toEqual({
      time_zone: "",
      today: "2026-12-08",
    })
  })
})

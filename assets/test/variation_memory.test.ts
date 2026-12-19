import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {forgetSession, remember, remembered} from "../js/practice/variation_memory"

const LABELS = ["Position 5", "Legato", null]

beforeEach(() => sessionStorage.clear())
afterEach(() => vi.restoreAllMocks())

describe("variation memory (contracts/practice-payload.md § 4)", () => {
  it("stores the trimmed, lowercased label under fretmonk:variation:<plan>:<day>:<block>", () => {
    remember("p1", "2026-12-19", "b1", "  Legato ")
    expect(sessionStorage.getItem("fretmonk:variation:p1:2026-12-19:b1")).toBe("legato")
  })

  it("returns the index of the remembered label, ignoring case and spaces", () => {
    remember("p1", "2026-12-19", "b1", " LEGATO")
    expect(remembered("p1", "2026-12-19", "b1", LABELS)).toBe(1)
  })

  it("returns 0 when nothing is stored", () => {
    expect(remembered("p1", "2026-12-19", "b1", LABELS)).toBe(0)
  })

  it("returns 0 when the remembered label no longer exists", () => {
    remember("p1", "2026-12-19", "b1", "Gone")
    expect(remembered("p1", "2026-12-19", "b1", LABELS)).toBe(0)
  })

  it("keeps one choice per block", () => {
    remember("p1", "2026-12-19", "b1", "Legato")
    expect(remembered("p1", "2026-12-19", "b2", LABELS)).toBe(0)
  })

  it("returns 0 when sessionStorage throws", () => {
    vi.spyOn(Storage.prototype, "getItem").mockImplementation(() => {
      throw new Error("denied")
    })
    expect(remembered("p1", "2026-12-19", "b1", LABELS)).toBe(0)
  })

  it("remember does not throw when sessionStorage throws", () => {
    vi.spyOn(Storage.prototype, "setItem").mockImplementation(() => {
      throw new Error("quota")
    })
    expect(() => remember("p1", "2026-12-19", "b1", "Legato")).not.toThrow()
  })

  it("forgetSession clears the keys of the day only", () => {
    remember("p1", "2026-12-19", "b1", "Legato")
    remember("p1", "2026-12-19", "b2", "Legato")
    remember("p1", "2026-12-20", "b1", "Legato")
    forgetSession("p1", "2026-12-19")
    expect(remembered("p1", "2026-12-19", "b1", LABELS)).toBe(0)
    expect(remembered("p1", "2026-12-19", "b2", LABELS)).toBe(0)
    expect(remembered("p1", "2026-12-20", "b1", LABELS)).toBe(1)
  })

  it("forgetSession does not throw when sessionStorage throws", () => {
    vi.spyOn(Storage.prototype, "key").mockImplementation(() => {
      throw new Error("denied")
    })
    remember("p1", "2026-12-19", "b1", "Legato")
    expect(() => forgetSession("p1", "2026-12-19")).not.toThrow()
  })
})

import {describe, expect, it} from "vitest"
import {
  MAX_TAKE_MS,
  MIME_CANDIDATES,
  chooseMimeType,
  elapsedText,
  limitFraction,
  limitText,
} from "../js/practice/recorder_model"

describe("elapsedText", () => {
  it("formats whole seconds as m:ss", () => {
    expect(elapsedText(42_000)).toBe("0:42")
    expect(elapsedText(42_999)).toBe("0:42")
    expect(elapsedText(125_000)).toBe("2:05")
  })

  it("reads 0:00 under one second", () => {
    expect(elapsedText(0)).toBe("0:00")
    expect(elapsedText(999)).toBe("0:00")
  })
})

describe("limitText", () => {
  it("formats the limit", () => {
    expect(limitText(MAX_TAKE_MS)).toBe("2:00")
    expect(limitText(5_000)).toBe("0:05")
  })
})

describe("limitFraction", () => {
  it("is the share of the limit used", () => {
    expect(limitFraction(60_000, 120_000)).toBe(0.5)
  })

  it("clamps to 0..1", () => {
    expect(limitFraction(-5, 120_000)).toBe(0)
    expect(limitFraction(500_000, 120_000)).toBe(1)
  })

  it("is 0 for a non-positive limit", () => {
    expect(limitFraction(10, 0)).toBe(0)
  })
})

describe("chooseMimeType", () => {
  it("picks the first supported candidate in order", () => {
    expect(chooseMimeType(() => true)).toBe(MIME_CANDIDATES[0])
    expect(chooseMimeType(type => type !== MIME_CANDIDATES[0])).toBe("audio/mp4;codecs=mp4a.40.2")
    expect(chooseMimeType(type => type === "audio/ogg;codecs=opus")).toBe("audio/ogg;codecs=opus")
  })

  it("falls back to the empty string", () => {
    expect(chooseMimeType(() => false)).toBe("")
  })
})

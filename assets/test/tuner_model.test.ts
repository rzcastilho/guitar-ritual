import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {HOLD_MS, ReadingTracker, readingFor, statusText} from "../js/practice/tuner_model"
import type {PitchFrame} from "../js/practice/pitch"
import {noteKey, spellingFor, stringTarget} from "../js/music/theory"
import {t} from "../js/i18n/catalog"

beforeEach(() => {
  document.documentElement.lang = "en-US"
})
afterEach(() => {
  document.documentElement.lang = "pt-BR"
})

const E2 = 82.4069
const at = (cents: number, base = E2) => base * Math.pow(2, cents / 1200)
const pitched = (frequency: number): PitchFrame => ({frequency, clarity: 0.99, rms: 0.1, pitched: true})
const unpitched: PitchFrame = {frequency: 0, clarity: 0, rms: 0, pitched: false}

describe("readingFor", () => {
  it("81.0 Hz is E, about 30 cents flat, with the tighten text (US1-1)", () => {
    const r = readingFor(81.0, 0, "standard", null)
    expect(t(noteKey(r.pc))).toBe("E")
    expect(r.rounded).toBe(-30)
    expect(r.status).toBe("flat")
    expect(statusText(r)).toBe("30 cents flat · tighten the string")
  })

  it("±5 cents is in tune, inclusive (US1-2)", () => {
    for (const cents of [-5, -2, 0, 5]) {
      const r = readingFor(at(cents), 0, "standard", null)
      expect(r.status, `${cents}`).toBe("in_tune")
    }
    expect(readingFor(at(-6), 0, "standard", null).status).toBe("flat")
    expect(readingFor(at(6), 0, "standard", null).status).toBe("sharp")
    expect(statusText(readingFor(at(0), 0, "standard", null))).toBe("In tune")
  })

  it("a sharp reading says loosen (US1-3)", () => {
    const r = readingFor(at(20), 0, "standard", null)
    expect(r.status).toBe("sharp")
    expect(statusText(r)).toBe("20 cents sharp · loosen the string")
  })

  it("clamps the needle to ±1 but keeps the full amount (US1-7)", () => {
    // Against the chosen string (6, E2) the offset is not folded into the nearest note.
    const r = readingFor(at(-80), 0, "standard", 6)
    expect(r.needle).toBe(-1)
    expect(r.amount).toBe(80)
    expect(readingFor(at(-25), 0, "standard", null).needle).toBeCloseTo(-0.5, 1)
  })

  it("never rounds to -0", () => {
    const r = readingFor(E2 * Math.pow(2, -0.2 / 1200), 0, "standard", null)
    expect(Object.is(r.rounded, -0)).toBe(false)
    expect(r.rounded).toBe(0)
    expect(Object.is(r.needle, -0)).toBe(false)
  })

  it("records the time of the frame", () => {
    expect(readingFor(E2, 1234, "standard", null).at).toBe(1234)
  })
})

describe("ReadingTracker", () => {
  it("answers with the median of the last three pitched frames", () => {
    const tracker = new ReadingTracker()
    expect(tracker.push(pitched(100), 0)).toBe(100)
    expect(tracker.push(pitched(110), 10)).toBe(110)
    expect(tracker.push(pitched(300), 20)).toBe(110)
    expect(tracker.push(pitched(112), 30)).toBe(112)
  })

  it("holds the reading and clears after one second without a pitched frame (US1-5)", () => {
    const tracker = new ReadingTracker()
    tracker.push(pitched(100), 0)
    expect(tracker.push(unpitched, HOLD_MS - 1)).toBe(100)
    expect(tracker.push(unpitched, HOLD_MS)).toBeNull()
    expect(tracker.current(HOLD_MS + 1)).toBeNull()
  })

  it("starts the median afresh after a clear", () => {
    const tracker = new ReadingTracker()
    tracker.push(pitched(100), 0)
    tracker.push(unpitched, HOLD_MS)
    expect(tracker.push(pitched(200), HOLD_MS + 10)).toBe(200)
  })

  it("reset forgets everything", () => {
    const tracker = new ReadingTracker()
    tracker.push(pitched(100), 0)
    tracker.reset()
    expect(tracker.current(1)).toBeNull()
  })
})

describe("readingFor in string mode (US3)", () => {
  const D2 = 73.416
  const A2 = 110

  it("Drop D string 6 targets D2 and keeps the nearest note otherwise", () => {
    const r = readingFor(D2, 0, "drop_d", 6)
    expect(r.rounded).toBe(0)
    expect(r.status).toBe("in_tune")
    expect(t(noteKey(r.pc))).toBe("D")
  })

  it("half-step down targets are a half step lower and spelled with flats", () => {
    const r = readingFor(stringTarget("half_step_down", 3).frequency, 0, "half_step_down", 3)
    expect(r.rounded).toBe(0)
    expect(t(noteKey(r.pc, spellingFor("half_step_down")))).toBe("G♭")
  })

  it("measures against the chosen string while the note stays the nearest", () => {
    const r = readingFor(A2, 0, "drop_d", 6)
    expect(t(noteKey(r.pc))).toBe("A")
    expect(r.rounded).toBeGreaterThan(0)
    expect(r.status).toBe("sharp")
    expect(readingFor(A2, 0, "drop_d", null).rounded).toBe(0)
  })

  it("a wrong octave away pins the needle at the edge (+1,200 cents)", () => {
    const r = readingFor(D2 * 2, 0, "drop_d", 6)
    expect(r.needle).toBe(1)
    expect(r.amount).toBe(1200)
  })

  it("standard is the default string table", () => {
    expect(readingFor(stringTarget("standard", 6).frequency, 0, "standard", 6).rounded).toBe(0)
  })
})

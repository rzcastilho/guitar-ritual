import {describe, expect, it} from "vitest"
import {HOP, MAX_HZ, MIN_HZ, WINDOW, detectPitch} from "../js/practice/pitch"
import {TUNINGS, stringTarget} from "../js/music/theory"
import {clicks, pinkNoise, pluck, silence, whiteNoise} from "./support/tuner_signals"

const RATES = [44100, 48000]
const STRINGS = [1, 2, 3, 4, 5, 6] as const

const targets = TUNINGS.flatMap(tuning => STRINGS.map(string => stringTarget(tuning, string).frequency))

/** The window that ends 0.3 s into the pluck, after the attack has passed. */
function windowOf(signal: Float32Array, rate: number, at = 0.3): Float32Array {
  const end = Math.round(at * rate)
  return signal.slice(end - WINDOW, end)
}

const centsBetween = (a: number, b: number) => Math.abs(1200 * Math.log2(a / b))

describe("accuracy (SC-001)", () => {
  it("covers the 18 string targets of the three tunings", () => {
    expect(targets).toHaveLength(18)
  })

  for (const rate of RATES) {
    it(`reads every target within 3 cents at ${rate} Hz, offsets 0, ±10, ±25`, () => {
      for (const f of targets) {
        for (const cents of [0, -10, 10, -25, 25]) {
          const frame = detectPitch(windowOf(pluck(f, cents, rate), rate), rate)
          expect(frame.pitched, `${f} Hz ${cents}c`).toBe(true)
          const expected = f * Math.pow(2, cents / 1200)
          expect(centsBetween(frame.frequency, expected), `${f} Hz ${cents}c`).toBeLessThan(3)
        }
      }
    }, 30_000)
  }
})

describe("resolution", () => {
  it("tells apart tones one cent apart", () => {
    const rate = 48000
    const a = detectPitch(windowOf(pluck(110, 0, rate), rate), rate).frequency
    const b = detectPitch(windowOf(pluck(110, 1, rate), rate), rate).frequency
    expect(b).toBeGreaterThan(a)
  })
})

describe("range", () => {
  it("reads 70 Hz to 1,000 Hz", () => {
    for (const f of [MIN_HZ + 2, 82.41, 329.63, 659.26, 990]) {
      const frame = detectPitch(windowOf(pluck(f, 0, 48000), 48000), 48000)
      expect(frame.pitched, `${f} Hz`).toBe(true)
      expect(centsBetween(frame.frequency, f)).toBeLessThan(5)
    }
  })

  it("does not report a pitch above the range", () => {
    const frame = detectPitch(windowOf(pluck(1500, 0, 48000), 48000), 48000)
    expect(frame.pitched && frame.frequency > MAX_HZ).toBe(false)
  })
})

describe("noise and silence (SC-006)", () => {
  it("reads silence as unpitched", () => {
    expect(detectPitch(silence(48000).slice(0, WINDOW), 48000).pitched).toBe(false)
  })

  for (const [name, make] of [
    ["white noise", whiteNoise],
    ["pink noise", pinkNoise],
    ["clicks", clicks],
  ] as const) {
    it(`rejects at least 95 % of ${name} windows`, () => {
      const rate = 48000
      const signal = make(rate, 4)
      let total = 0
      let rejected = 0
      for (let i = 0; i + WINDOW <= signal.length; i += HOP) {
        total++
        if (!detectPitch(signal.slice(i, i + WINDOW), rate).pitched) rejected++
      }
      expect(rejected / total).toBeGreaterThanOrEqual(0.95)
    })
  }
})

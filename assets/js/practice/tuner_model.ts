// Tuner reading model (research R-06; data-model.md § 5; contracts/tuner-engine.md § 3).

import {midiFrequency, nearestMidi, stringTarget, type Tuning} from "../music/theory"
import {t} from "../i18n/catalog"
import type {PitchFrame} from "./pitch"

export type TunerStatus = "in_tune" | "flat" | "sharp"
export type TunerReading = {
  frequency: number
  pc: number
  cents: number
  rounded: number
  status: TunerStatus
  amount: number
  needle: number
  at: number
}

export const HOLD_MS = 1000
export const IN_TUNE_CENTS = 5
export const DIAL_CENTS = 50

/** Reading of a frequency against the nearest note (chromatic) or the chosen string's target. */
export function readingFor(
  frequency: number,
  at: number,
  tuning: Tuning,
  string: 1 | 2 | 3 | 4 | 5 | 6 | null,
): TunerReading {
  const midi = nearestMidi(frequency)
  const reference = string === null ? midiFrequency(midi) : stringTarget(tuning, string).frequency
  const cents = 1200 * Math.log2(frequency / reference)
  const rounded = Math.round(cents) + 0 // `-0` → 0
  const status: TunerStatus = Math.abs(rounded) <= IN_TUNE_CENTS ? "in_tune" : rounded < 0 ? "flat" : "sharp"
  const needle = Math.max(-DIAL_CENTS, Math.min(DIAL_CENTS, cents)) / DIAL_CENTS
  return {
    frequency,
    pc: ((midi % 12) + 12) % 12,
    cents,
    rounded,
    status,
    amount: Math.abs(rounded),
    needle: needle + 0,
    at,
  }
}

/** The status line of a reading: direction, amount and action. */
export function statusText(r: TunerReading): string {
  return t(`tuner.${r.status}`, {cents: r.amount})
}

const MEDIAN_OF = 3

/** Median of the last three pitched frames, held for `HOLD_MS` after the last one. */
export class ReadingTracker {
  private recent: number[] = []
  private last: {frequency: number; at: number} | null = null

  push(frame: PitchFrame, now: number): number | null {
    if (frame.pitched) {
      this.recent.push(frame.frequency)
      if (this.recent.length > MEDIAN_OF) this.recent.shift()
      const sorted = [...this.recent].sort((a, b) => a - b)
      this.last = {frequency: sorted[sorted.length >> 1], at: now}
    }
    return this.current(now)
  }

  current(now: number): number | null {
    if (!this.last) return null
    if (now - this.last.at >= HOLD_MS) {
      this.reset()
      return null
    }
    return this.last.frequency
  }

  /** Time of the newest pitched frame, or null. */
  get at(): number | null {
    return this.last?.at ?? null
  }

  reset(): void {
    this.recent = []
    this.last = null
  }
}

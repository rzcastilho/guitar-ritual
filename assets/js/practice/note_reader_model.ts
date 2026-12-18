// Note Reader reading model (data-model.md § 2; contracts/note-reader-engine.md § 3). Pure and DOM-free.

import {midiFrequency, nearestMidi, octaveOf, type Spelling} from "../music/theory"

/** The detector's ceiling for Note Reader: the tuner stops at 1,000 Hz, this tool reads up to D6–E6 and beyond. */
export const NOTE_READER_MAX_HZ = 1400

/** How long a note must last, in ms of audio time, before it is a stable note (data-model.md § 3). */
export const STABLE_MS = 150

/** The trail holds the last 8 stable notes (data-model.md § 4). */
export const TRAIL_SIZE = 8

export type NoteReading = {
  frequency: number
  midi: number
  pc: number
  octave: number
  cents: number
  rounded: number
  spelling: Spelling
  at: number
}

/** The note a frequency is nearest to, with its octave and its distance from that note in cents. */
export function noteReadingFor(frequency: number, at: number, spelling: Spelling): NoteReading {
  const midi = nearestMidi(frequency)
  const cents = 1200 * Math.log2(frequency / midiFrequency(midi))
  const rounded = Math.max(-50, Math.min(50, Math.round(cents))) + 0 // `-0` → 0
  return {
    frequency,
    midi,
    pc: ((midi % 12) + 12) % 12,
    octave: octaveOf(midi),
    cents,
    rounded,
    spelling,
    at,
  }
}

/** Times the note being read and reports it once, when it has lasted `STABLE_MS` on the same note number. */
export class StableNoteTracker {
  private candidate: number | null = null
  private since = 0
  private committed = false

  /** Returns the midi number when the note has just become stable, otherwise null. */
  push(reading: NoteReading | null): number | null {
    if (reading === null) {
      this.candidate = null
      return null
    }
    if (reading.midi !== this.candidate) {
      this.candidate = reading.midi
      this.since = reading.at
      this.committed = false
      return null
    }
    if (!this.committed && reading.at - this.since >= STABLE_MS) {
      this.committed = true
      return reading.midi
    }
    return null
  }

  reset(): void {
    this.candidate = null
    this.committed = false
  }
}

/** The last stable notes, oldest first, as note numbers: the text follows the current spelling and language. */
export class NoteTrail {
  private list: number[] = []

  /** Returns true when the entry was added; the newest entry is never repeated. */
  add(midi: number): boolean {
    if (this.list[this.list.length - 1] === midi) return false
    this.list.push(midi)
    while (this.list.length > TRAIL_SIZE) this.list.shift()
    return true
  }

  clear(): void {
    this.list = []
  }

  get entries(): readonly number[] {
    return [...this.list]
  }
}

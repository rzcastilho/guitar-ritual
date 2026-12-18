import {describe, expect, it} from "vitest"
import {NOTE_READER_MAX_HZ, STABLE_MS, TRAIL_SIZE, NoteTrail, StableNoteTracker, noteReadingFor, type NoteReading} from "../js/practice/note_reader_model"
import {midiFrequency} from "../js/music/theory"

describe("noteReadingFor", () => {
  it("reads E2 at 82.41 Hz with 0 cents", () => {
    const r = noteReadingFor(82.41, 100, "sharp")
    expect(r.midi).toBe(40)
    expect(r.pc).toBe(4)
    expect(r.octave).toBe(2)
    expect(r.rounded).toBe(0)
    expect(r.at).toBe(100)
    expect(r.frequency).toBe(82.41)
  })

  it("reads A4 at 440 Hz and C4 at 261.63 Hz", () => {
    expect(noteReadingFor(440, 0, "sharp")).toMatchObject({midi: 69, pc: 9, octave: 4, rounded: 0})
    expect(noteReadingFor(261.63, 0, "sharp")).toMatchObject({midi: 60, pc: 0, octave: 4, rounded: 0})
  })

  it("keeps C4 with a flat reading of −4 cents at 261.0 Hz", () => {
    const r = noteReadingFor(261.0, 0, "sharp")
    expect(r.midi).toBe(60)
    expect(r.octave).toBe(4)
    expect(r.rounded).toBe(-4)
  })

  it("reads D6 at 1,174.66 Hz", () => {
    expect(noteReadingFor(1174.66, 0, "sharp")).toMatchObject({midi: 86, pc: 2, octave: 6, rounded: 0})
  })

  it("reads A3 ±20 cents", () => {
    const a3 = midiFrequency(57)
    for (const cents of [-20, 20]) {
      const r = noteReadingFor(a3 * Math.pow(2, cents / 1200), 0, "sharp")
      expect(r.midi).toBe(57)
      expect(r.octave).toBe(3)
      expect(r.rounded).toBe(cents)
      expect(r.cents).toBeCloseTo(cents, 6)
    }
  })

  it("turns -0 into 0", () => {
    const r = noteReadingFor(440 * Math.pow(2, -0.1 / 1200), 0, "sharp")
    expect(Object.is(r.rounded, 0)).toBe(true)
  })

  it("keeps rounded within −50…+50", () => {
    for (let midi = 40; midi < 80; midi++) {
      for (const cents of [-49.9, -50, 0, 49.9, 50, 49.5]) {
        const r = noteReadingFor(midiFrequency(midi) * Math.pow(2, cents / 1200), 0, "sharp")
        expect(r.rounded).toBeGreaterThanOrEqual(-50)
        expect(r.rounded).toBeLessThanOrEqual(50)
      }
    }
  })

  it("carries the spelling", () => {
    expect(noteReadingFor(midiFrequency(63), 0, "flat").spelling).toBe("flat")
    expect(noteReadingFor(midiFrequency(63), 0, "sharp").spelling).toBe("sharp")
  })

  it("errs by under 3 cents across the range (FR-009, SC-001)", () => {
    expect(NOTE_READER_MAX_HZ).toBe(1400)
    for (const f of [70, 73.42, 82.41, 261.63, 440, 1174.66, 1318.51, 1400]) {
      const r = noteReadingFor(f, 0, "sharp")
      const reference = midiFrequency(r.midi)
      expect(Math.abs(r.cents - 1200 * Math.log2(f / reference)), `${f} Hz`).toBeLessThan(1e-9)
      expect(Math.abs(r.cents), `${f} Hz`).toBeLessThanOrEqual(50)
    }
    // Named notes read on the right note within 3 cents of their equal-tempered frequency.
    for (const [midi, f] of [[40, 82.41], [38, 73.42], [60, 261.63], [69, 440], [86, 1174.66], [88, 1318.51]] as const) {
      const r = noteReadingFor(f, 0, "sharp")
      expect(r.midi).toBe(midi)
      expect(Math.abs(r.cents)).toBeLessThan(3)
    }
  })
})

const at = (midi: number, ms: number, cents = 0): NoteReading =>
  noteReadingFor(midiFrequency(midi) * Math.pow(2, cents / 1200), ms, "sharp")

/** Feeds `midi` every 10 ms from `from` to `to` (ms) and returns the notes reported stable. */
function hold(tracker: StableNoteTracker, midi: number, from: number, to: number, cents = () => 0): number[] {
  const out: number[] = []
  for (let t = from; t <= to; t += 10) {
    const stable = tracker.push(at(midi, t, cents()))
    if (stable !== null) out.push(stable)
  }
  return out
}

describe("StableNoteTracker", () => {
  it("uses 150 ms and a trail of 8", () => {
    expect(STABLE_MS).toBe(150)
    expect(TRAIL_SIZE).toBe(8)
  })

  it("reports a note once it has lasted 150 ms on the same midi", () => {
    const tracker = new StableNoteTracker()
    expect(hold(tracker, 45, 0, 140)).toEqual([])
    expect(tracker.push(at(45, 150))).toBe(45)
  })

  it("restarts the count when the note changes before 150 ms", () => {
    const tracker = new StableNoteTracker()
    expect(hold(tracker, 45, 0, 100)).toEqual([])
    expect(hold(tracker, 47, 110, 200)).toEqual([])
    expect(hold(tracker, 47, 210, 260)).toEqual([47])
  })

  it("is not restarted by cents movement inside the same note", () => {
    const tracker = new StableNoteTracker()
    let i = 0
    const vibrato = () => 30 * Math.sin(i++)
    expect(hold(tracker, 45, 0, 300, vibrato)).toEqual([45])
  })

  it("reports a long hold once", () => {
    const tracker = new StableNoteTracker()
    expect(hold(tracker, 45, 0, 5000)).toEqual([45])
  })

  it("drops the candidate on null", () => {
    const tracker = new StableNoteTracker()
    hold(tracker, 45, 0, 100)
    expect(tracker.push(null)).toBeNull()
    // Same note again: the count starts over.
    expect(hold(tracker, 45, 200, 340)).toEqual([])
    expect(hold(tracker, 45, 350, 360)).toEqual([45])
  })

  it("reports the same note again after a silence", () => {
    const tracker = new StableNoteTracker()
    expect(hold(tracker, 45, 0, 200)).toEqual([45])
    tracker.push(null)
    expect(hold(tracker, 45, 300, 500)).toEqual([45])
  })

  it("reset() forgets the candidate", () => {
    const tracker = new StableNoteTracker()
    hold(tracker, 45, 0, 100)
    tracker.reset()
    expect(hold(tracker, 45, 110, 250)).toEqual([])
  })

  it("keeps a slide through passing notes out of the stable notes (SC-003)", () => {
    const tracker = new StableNoteTracker()
    const stable: number[] = []
    // Slide from midi 45 to 52, 60 ms on each step.
    for (let step = 0; step < 8; step++) {
      for (let t = 0; t < 60; t += 10) {
        const note = tracker.push(at(45 + step, step * 60 + t))
        if (note !== null) stable.push(note)
      }
    }
    expect(stable).toEqual([])
    expect(hold(tracker, 52, 480, 700)).toEqual([52])
  })
})

describe("NoteTrail", () => {
  it("starts empty", () => {
    expect(new NoteTrail().entries).toEqual([])
  })

  it("adds notes oldest first and says so", () => {
    const trail = new NoteTrail()
    expect(trail.add(45)).toBe(true)
    expect(trail.add(47)).toBe(true)
    expect(trail.entries).toEqual([45, 47])
  })

  it("ignores a note equal to the newest entry", () => {
    const trail = new NoteTrail()
    trail.add(45)
    expect(trail.add(45)).toBe(false)
    expect(trail.entries).toEqual([45])
  })

  it("keeps A2 B2 A2 in full", () => {
    const trail = new NoteTrail()
    for (const midi of [45, 47, 45]) trail.add(midi)
    expect(trail.entries).toEqual([45, 47, 45])
  })

  it("adds A2 then A3 (same letter, other octave)", () => {
    const trail = new NoteTrail()
    trail.add(45)
    trail.add(57)
    expect(trail.entries).toEqual([45, 57])
  })

  it("caps at 8 and drops the oldest", () => {
    const trail = new NoteTrail()
    for (let midi = 40; midi < 50; midi++) trail.add(midi)
    expect(trail.entries).toEqual([42, 43, 44, 45, 46, 47, 48, 49])
  })

  it("clear() empties it", () => {
    const trail = new NoteTrail()
    trail.add(45)
    trail.clear()
    expect(trail.entries).toEqual([])
    expect(trail.add(45)).toBe(true)
  })

  it("hands out a read-only copy", () => {
    const trail = new NoteTrail()
    trail.add(45)
    ;(trail.entries as number[]).push(99)
    expect(trail.entries).toEqual([45])
  })

  it("follows vibrato, a slide and a repeated note without extra entries (SC-003)", () => {
    const tracker = new StableNoteTracker()
    const trail = new NoteTrail()
    let clock = 0
    const play = (midi: number, ms: number, wobble = false) => {
      for (let t = 0; t < ms; t += 10) {
        const stable = tracker.push(at(midi, clock, wobble ? 25 * Math.sin(t) : 0))
        clock += 10
        if (stable !== null) trail.add(stable)
      }
      tracker.push(null)
      clock += 50
    }
    play(40, 300)
    play(42, 300, true) // vibrato
    play(43, 300)
    // A slide: passing notes of 40 ms each, then the landing note.
    for (let midi = 44; midi < 50; midi++) play(midi, 40)
    play(50, 300)
    play(50, 300) // the same note played again after a pause: newest entry, not repeated
    play(45, 300)
    play(47, 300)
    play(45, 300)
    play(52, 300)
    expect(trail.entries).toEqual([40, 42, 43, 50, 45, 47, 45, 52])
  })
})

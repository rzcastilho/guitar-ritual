// Music-theory helpers shared by the tablature editor, the fretboard and the practice view (data-model.md § 4).

import formulas from "./formulas.json"
import type {FretboardConfig} from "../fretboard/model"

export type Tuning = "standard" | "drop_d" | "half_step_down"

export const TUNINGS: readonly Tuning[] = ["standard", "drop_d", "half_step_down"]

const STRING_NAMES: Record<Tuning, readonly string[]> = {
  standard: ["e", "B", "G", "D", "A", "E"],
  drop_d: ["e", "B", "G", "D", "A", "D"],
  half_step_down: ["e♭", "B♭", "G♭", "D♭", "A♭", "E♭"],
}

/** Names of strings 1 → 6 (highest string first, drawn at the top). */
export function stringNames(tuning: Tuning): readonly string[] {
  return STRING_NAMES[tuning]
}

// Fretboard scales, chords and degrees (data-model.md § 3–4, contracts/theory-and-model.md § 1).

export type ScaleId = keyof typeof formulas.scales
export type ChordId = keyof typeof formulas.chords
export type Family = "root" | "third" | "fifth" | "seventh" | "other"
export type Kind = "chord" | "scale" | "extra"

export type MarkType = "note" | "root" | "third" | "fifth" | "seventh" | "highlight"

/** Mark types of a manual drawing, in button order. */
export const MARK_TYPES: readonly MarkType[] = ["note", "root", "third", "fifth", "seventh", "highlight"]

export type Position = {
  string: 1 | 2 | 3 | 4 | 5 | 6
  fret: number
  pitch: number
  interval: number
  kind: Kind
  label: string
  family: Family
  highlighted: boolean
  /** The mark type of a manual drawing; absent in the automatic modes. */
  mark?: MarkType
}

type Formula = {intervals: number[]; spelling: Record<string, string>}

export const MAX_FRET = 17

/** Scale ids in catalog order (FR-003). */
export const SCALES: readonly ScaleId[] = [
  "major",
  "dorian",
  "phrygian",
  "lydian",
  "mixolydian",
  "minor",
  "locrian",
  "harmonic_minor",
  "melodic_minor",
  "minor_pentatonic",
  "major_pentatonic",
  "blues",
]

/** Chord ids in catalog order (FR-004). */
export const CHORDS: readonly ChordId[] = [
  "major",
  "minor",
  "diminished",
  "augmented",
  "sus2",
  "sus4",
  "maj7",
  "dom7",
  "min7",
  "half_dim",
  "dim7",
  "min_maj7",
  "maj6",
  "min6",
  "add9",
  "dom9",
]

const OPEN_PITCH: Record<Tuning, readonly number[]> = {
  standard: [4, 11, 7, 2, 9, 4],
  drop_d: [4, 11, 7, 2, 9, 2],
  half_step_down: [3, 10, 6, 1, 8, 3],
}

/** Open-string MIDI numbers, string 6 → 1 (Notes per string works on absolute pitch). */
const OPEN_MIDI: Record<Tuning, readonly number[]> = {
  standard: [40, 45, 50, 55, 59, 64],
  drop_d: [38, 45, 50, 55, 59, 64],
  half_step_down: [39, 44, 49, 54, 58, 63],
}

const NOTE_KEYS = ["c", "cs", "d", "ds", "e", "f", "fs", "g", "gs", "a", "as", "b"]

const mod12 = (n: number): number => ((n % 12) + 12) % 12

const scaleFormula = (id: string): Formula => (formulas.scales as Record<string, Formula>)[id]
const chordFormula = (id: string): Formula => (formulas.chords as Record<string, Formula>)[id]

/** Pitch classes of strings 1 → 6 (open strings). */
export function openPitches(t: Tuning): readonly number[] {
  return OPEN_PITCH[t]
}

const FLAT_NOTE_KEYS = ["c", "db", "d", "eb", "e", "f", "gb", "g", "ab", "a", "bb", "b"]

export type Spelling = "sharp" | "flat"

/** Note spelling of a tuning: flats in half-step down, sharps otherwise. */
export function spellingFor(t: Tuning): Spelling {
  return t === "half_step_down" ? "flat" : "sharp"
}

/** Catalog key of a pitch class (sharps unless `spelling` is "flat"). */
export function noteKey(pc: number, spelling: Spelling = "sharp"): string {
  const keys = spelling === "flat" ? FLAT_NOTE_KEYS : NOTE_KEYS
  return `fretboard.note.${keys[mod12(pc)]}`
}

const NATURAL_LETTERS = ["c", "d", "e", "f", "g", "a", "b"] as const

export type NoteLetter = (typeof NATURAL_LETTERS)[number]

// Pitch class → index in NATURAL_LETTERS and accidental, per spelling.
const SHARP_SPELLING: readonly (readonly [number, "" | "♯"])[] = [
  [0, ""], [0, "♯"], [1, ""], [1, "♯"], [2, ""], [3, ""], [3, "♯"], [4, ""], [4, "♯"], [5, ""], [5, "♯"], [6, ""],
]
const FLAT_SPELLING: readonly (readonly [number, "" | "♭"])[] = [
  [0, ""], [1, "♭"], [1, ""], [2, "♭"], [2, ""], [3, ""], [4, "♭"], [4, ""], [5, "♭"], [5, ""], [6, "♭"], [6, ""],
]

/** Natural letter key ("c"…"b") and accidental symbol ("", "♯", "♭") of a pitch class in a spelling. */
export function accidental(pc: number, spelling: Spelling): {letter: NoteLetter; symbol: "" | "♯" | "♭"} {
  const [letter, symbol] = (spelling === "flat" ? FLAT_SPELLING : SHARP_SPELLING)[mod12(pc)]
  return {letter: NATURAL_LETTERS[letter], symbol}
}

/** Scientific-pitch octave of a MIDI number: floor(midi / 12) - 1 (C4 = 60). */
export function octaveOf(midi: number): number {
  return Math.floor(midi / 12) - 1
}

/** Frequency in Hz of a MIDI note number (A4 = 69 = 440 Hz). */
export function midiFrequency(midi: number): number {
  return 440 * Math.pow(2, (midi - 69) / 12)
}

/** The MIDI note number nearest to a frequency. */
export function nearestMidi(frequency: number): number {
  return Math.round(69 + 12 * Math.log2(frequency / 440))
}

/** Target of one string (1 = highest) in a tuning: MIDI number, frequency and pitch class. */
export function stringTarget(t: Tuning, string: 1 | 2 | 3 | 4 | 5 | 6): {midi: number; frequency: number; pc: number} {
  const midi = OPEN_MIDI[t][6 - string]
  return {midi, frequency: midiFrequency(midi), pc: mod12(midi)}
}

/** The reference root: intervals are counted from it. */
export function referenceRoot(c: FretboardConfig): number {
  return c.mode === "both" ? c.chord_root : c.root
}

/** Base intervals (semitones from the reference root) and which part holds each one. */
export function base(c: FretboardConfig): Map<number, Kind> {
  const out = new Map<number, Kind>()
  if (c.mode === "scale") {
    for (const i of scaleFormula(c.scale).intervals) out.set(i, "scale")
    return out
  }
  for (const i of chordFormula(c.chord).intervals) out.set(i, "chord")
  if (c.mode === "both") {
    const shift = mod12(c.root - c.chord_root)
    for (const i of scaleFormula(c.scale).intervals) {
      const shifted = (i + shift) % 12
      if (!out.has(shifted)) out.set(shifted, "scale")
    }
  }
  return out
}

/** Text of an interval: overrides of the active formula (the chord's in layers), else default. */
export function intervalLabel(c: FretboardConfig, i: number): string {
  const formula = c.mode === "scale" ? scaleFormula(c.scale) : chordFormula(c.chord)
  const kind = base(c).get(i)
  const override = c.mode === "both" && kind !== "chord" ? undefined : formula.spelling[String(i)]
  return override ?? formulas.labels[mod12(i)]
}

export function family(label: string): Family {
  if (label === "1") return "root"
  const families = formulas.families as Record<string, string[]>
  for (const name of ["third", "fifth", "seventh"] as const) {
    if (families[name].includes(label)) return name
  }
  return "other"
}

function shownKinds(c: FretboardConfig): Map<number, Kind> {
  const shown = base(c)
  for (const i of c.extras) if (!shown.has(i)) shown.set(i, "extra")
  return shown
}

// Fretboard regions (data-model.md § 5, contracts/theory-and-model.md § 1).

export type RegionKind = "whole" | "frets" | "caged" | "nps"
export type Shape = "C" | "A" | "G" | "E" | "D"

/** CAGED shapes in display order. */
export const SHAPES: readonly Shape[] = ["C", "A", "G", "E", "D"]

const SHAPE_PITCH: Record<Shape, number> = {C: 0, A: 9, G: 7, E: 4, D: 2}

/** Open-string MIDI numbers of strings 6 → 1. */
export function openMidi(t: Tuning): readonly number[] {
  return OPEN_MIDI[t]
}

/** Semitones the tuning lowers the open strings by relative to the CAGED shapes' reference. */
export function tuningOffset(t: Tuning): number {
  return t === "half_step_down" ? 1 : 0
}

/** First fret (0–11) of the CAGED window of the config's shape, tuning-aware. */
export function cagedShift(c: FretboardConfig, t: Tuning): number {
  return mod12(referenceRoot(c) - SHAPE_PITCH[c.region.shape] + tuningOffset(t))
}

/** Notes per string needs one scale: not chord or layers, and not the six-note blues. */
export function npsAvailable(c: FretboardConfig): boolean {
  return c.mode === "scale" && c.scale !== "blues"
}

/** Number of Notes per string positions: one per scale degree (7 or 5). */
export function npsPositionCount(c: FretboardConfig): 5 | 7 {
  return scaleFormula(c.scale).intervals.length === 5 ? 5 : 7
}

/** Notes on each string: three for seven-note scales, two for pentatonics. */
export function npsPerString(c: FretboardConfig): 2 | 3 {
  return npsPositionCount(c) === 5 ? 2 : 3
}

/** Pattern of a Notes per string position on strings 6 → 1; empty when unavailable. */
export function npsPattern(c: FretboardConfig, t: Tuning): {string: number; fret: number}[] {
  if (!npsAvailable(c)) return []
  const intervals = scaleFormula(c.scale).intervals
  const count = npsPositionCount(c)
  const perString = npsPerString(c)
  const position = Math.min(Math.max(c.region.position, 1), count)
  const open = OPEN_MIDI[t]
  const startPc = mod12(c.root + intervals[position - 1])
  const inScale = (pitch: number): boolean => intervals.includes(mod12(pitch - c.root))
  let lowest = 0
  while (mod12(open[0] + lowest) !== startPc) lowest++

  const build = (start: number): {string: number; fret: number}[] | null => {
    const out: {string: number; fret: number}[] = []
    let pitch = open[0] + start
    for (let index = 0; index < open.length; index++) {
      for (let n = 0; n < perString; n++) {
        const fret = pitch - open[index]
        if (fret < 0 || fret > MAX_FRET) return null
        out.push({string: 6 - index, fret})
        do pitch++
        while (!inScale(pitch))
      }
    }
    return out
  }

  return build(lowest) ?? build(lowest + 12) ?? []
}

/** Text of a mark: the plain label of its interval, with ♯5 and ♭♭7 kept for fifth and seventh marks. */
export function manualLabel(type: MarkType, interval: number): string {
  const i = mod12(interval)
  if (type === "fifth" && i === 8) return "♯5"
  if (type === "seventh" && i === 9) return "♭♭7"
  return formulas.labels[i]
}

const MARK_FAMILY: Record<MarkType, Family> = {
  note: "other",
  root: "root",
  third: "third",
  fifth: "fifth",
  seventh: "seventh",
  highlight: "other",
}

/** Frets the region covers; Whole neck is 0–17. */
export function regionFrets(c: FretboardConfig, t: Tuning): {from: number; to: number} {
  if (c.mode === "manual") return {from: 0, to: MAX_FRET}
  const {kind, from, to} = c.region
  if (kind === "frets") return {from, to}
  if (kind === "caged") {
    const shift = cagedShift(c, t)
    return {from: shift, to: shift + 4}
  }
  if (kind === "nps" && npsAvailable(c)) {
    const frets = npsPattern(c, t).map((p) => p.fret)
    if (frets.length > 0) return {from: Math.min(...frets), to: Math.max(...frets)}
  }
  return {from: 0, to: MAX_FRET}
}

/** Whether a position belongs to the region (string is 1 = highest). */
export function inRegion(c: FretboardConfig, t: Tuning): (string: number, fret: number) => boolean {
  if (c.mode === "manual") return () => true
  if (c.region.kind === "nps" && npsAvailable(c)) {
    const keys = new Set(npsPattern(c, t).map((p) => `${p.string}:${p.fret}`))
    return (string, fret) => keys.has(`${string}:${fret}`)
  }
  const {from, to} = regionFrets(c, t)
  return (_string, fret) => fret >= from && fret <= to
}

/** Every marked position of the region on the enabled strings (string 1 first). */
export function positions(c: FretboardConfig, t: Tuning): Position[] {
  if (c.mode === "manual") return manualPositions(c, t)
  const inside = inRegion(c, t)
  const shown = shownKinds(c)
  const root = referenceRoot(c)
  const highlights = new Set(c.highlights)
  const out: Position[] = []
  openPitches(t).forEach((open, index) => {
    if (!c.strings[index]) return
    for (let fret = 0; fret <= MAX_FRET; fret++) {
      const pitch = mod12(open + fret)
      const interval = mod12(pitch - root)
      const kind = shown.get(interval)
      if (kind === undefined || !inside(index + 1, fret)) continue
      const label = intervalLabel(c, interval)
      out.push({
        string: (index + 1) as Position["string"],
        fret,
        pitch,
        interval,
        kind,
        label,
        family: family(label),
        highlighted: interval === 0 || highlights.has(interval),
      })
    }
  })
  return out
}

/** One position per mark on an enabled string: string 1 first, then fret ascending. */
function manualPositions(c: FretboardConfig, t: Tuning): Position[] {
  const open = openPitches(t)
  return c.marks
    .filter((m) => c.strings[m.string - 1])
    .sort((a, b) => a.string - b.string || a.fret - b.fret)
    .map((m) => {
      const pitch = mod12(open[m.string - 1] + m.fret)
      const interval = mod12(pitch - c.root)
      return {
        string: m.string as Position["string"],
        fret: m.fret,
        pitch,
        interval,
        kind: "chord",
        label: manualLabel(m.type, interval),
        family: MARK_FAMILY[m.type],
        highlighted: m.type !== "note",
        mark: m.type,
      }
    })
}

/** Fret window of the session view: at least five frets, kept inside 0–17. */
export function crop(ps: Position[]): {from: number; to: number} | null {
  if (ps.length === 0) return null
  let from = Math.min(...ps.map((p) => p.fret))
  let to = Math.max(...ps.map((p) => p.fret))
  if (to - from + 1 < 5) to = from + 4
  if (to > MAX_FRET) {
    to = MAX_FRET
    from = MAX_FRET - 4
  }
  return {from, to}
}

type Translate = (key: string, bindings?: Record<string, string | number>) => string

/** Name shown in the status line and the accessible label, e.g. "A Minor 7th over C Major". */
export function diagramName(c: FretboardConfig, t: Translate): string {
  if (c.mode === "manual") return c.name.trim() || t("fretboard.manual.default_name")
  const scale = `${t(noteKey(c.root))} ${t(`fretboard.scale.${c.scale}`)}`
  const chord = `${t(noteKey(c.mode === "both" ? c.chord_root : c.root))} ${t(`fretboard.chord.${c.chord}`)}`
  if (c.mode === "scale") return scale
  if (c.mode === "chord") return chord
  return t("fretboard.name.over", {chord, scale})
}

/** Whether a seventh (♭♭7, ♭7 or 7) is shown. */
export function hasSeventh(c: FretboardConfig): boolean {
  for (const i of shownKinds(c).keys()) {
    if (family(intervalLabel(c, i)) === "seventh") return true
  }
  return false
}

/** The seventh "Add and highlight the 7th" adds: ♭7 when a minor third is shown, else 7. */
export function seventhToAdd(c: FretboardConfig): 10 | 11 {
  return shownKinds(c).has(3) ? 10 : 11
}

// Chord editor theory (contracts/chord-theory.md). `intervalLabel` keeps the fretboard meaning
// here; the chord box one is exported as `chordIntervalLabel`.
export {
  autoName,
  effectiveMode,
  heardNotes,
  intervalLabel as chordIntervalLabel,
  noteName,
  pitchClasses,
  recognize,
  rootIdOf,
  rootPc,
  ROOT_IDS,
  sameShape,
  STANDARD_OPEN,
  stringLabel,
  suggestShapes,
  variation,
  VARIATIONS,
} from "./chords"
export type {LabelMode, RootId, SuggestedShape, Variation, VariationId} from "./chords"

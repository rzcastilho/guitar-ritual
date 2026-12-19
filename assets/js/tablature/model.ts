// Client tablature model: pure functions over an immutable state (data-model.md § 5,
// contracts/tablature-model.md): types, constants, serialization and the editing transitions.
import {stringNames, type Tuning} from "../music/theory"
import {t} from "../i18n/catalog"

export type {Tuning}

export type Signature = "4/4" | "3/4" | "6/8"
export type Mark = "h" | "p" | "/" | "b" | "~"

export type Note = {
  string: number
  position: number
  fret: number | null
  muted: boolean
  technique: Mark | null
}

export type Selection = {string: number; position: number}

export type TabState = {
  signature: Signature
  measures: number
  tuning: Tuning
  notes: ReadonlyMap<string, Note>
  selection: Selection | null
  /** Two-digit entry in progress (research R-14). */
  sequence: {string: number; position: number; first: number} | null
}

/** Compact note form of the wire: `[string, position, fret | "x", technique | null]`. */
export type WireNote = [number, number, number | "x", Mark | null]

export type Tablature = {
  tuning?: Tuning
  signature: Signature
  measures: number
  notes: WireNote[]
}

/** One tablature of an exercise on the wire (contracts/editor-form.md § 2). */
export type Variation = {
  /** `null` only when the exercise has exactly one tablature. */
  label: string | null
  signature: Signature
  measures: number
  /** A whole number 40–240, or `null`. */
  tempo_hint: number | null
  notes: WireNote[]
}

/** The editor, read-only and practice payload: the shared tuning and the ordered tablatures. */
export type TablaturePayload = {
  tuning: Tuning
  tablatures: Variation[]
}

export const SIGNATURES: readonly Signature[] = ["4/4", "3/4", "6/8"]
export const PER_MEASURE: Record<Signature, number> = {"4/4": 16, "3/4": 12, "6/8": 12}
export const MIN_MEASURES = 1
export const MAX_MEASURES = 16
export const MAX_NOTES = 1536
export const MAX_FRET = 24

export const perMeasure = (signature: Signature): number => PER_MEASURE[signature]
export const capacity = (state: Pick<TabState, "signature" | "measures">): number =>
  state.measures * PER_MEASURE[state.signature]

const key = (string: number, position: number): string => `${string}:${position}`

export function defaultState(): TabState {
  return {
    signature: "4/4",
    measures: 2,
    tuning: "standard",
    notes: new Map(),
    selection: null,
    sequence: null,
  }
}

/** State from the server payload (`data-initial`, `tablature:stored`); selection is null. */
export function fromPayload(payload: Tablature): TabState {
  const notes = new Map<string, Note>()
  for (const [string, position, fret, technique] of payload.notes) {
    const muted = fret === "x"
    notes.set(key(string, position), {
      string,
      position,
      fret: muted ? null : (fret as number),
      muted,
      technique: muted ? null : technique,
    })
  }
  return {
    signature: payload.signature,
    measures: payload.measures,
    tuning: payload.tuning ?? "standard",
    notes,
    selection: null,
    sequence: null,
  }
}

const byPosition = (a: Note, b: Note): number => a.position - b.position || a.string - b.string

/** Notes inside the staff (position ≤ capacity), sorted by `(position, string)`. */
export function visibleNotes(state: TabState): Note[] {
  const limit = capacity(state)
  return [...state.notes.values()].filter((note) => note.position <= limit).sort(byPosition)
}

/** Notes past the last measure: kept until Save, never serialized. */
export function hiddenCount(state: TabState): number {
  const limit = capacity(state)
  let count = 0
  for (const note of state.notes.values()) if (note.position > limit) count += 1
  return count
}

const toWire = (note: Note): WireNote => [
  note.string,
  note.position,
  note.muted ? "x" : (note.fret as number),
  note.technique,
]

/** Tablature of the visible notes in the compact wire form (without the tuning). */
export function toTablature(state: TabState): Tablature {
  return {
    signature: state.signature,
    measures: state.measures,
    notes: visibleNotes(state).map(toWire),
  }
}

/** Form value of `#exercise_tablature` (contracts/editor-form.md § 1): visible notes only. */
export function serialize(state: TabState): string {
  return JSON.stringify(toTablature(state))
}

/** Equality by value, so key order and note order never make a fresh editor dirty. */
export function sameTablature(a: Tablature, b: Tablature): boolean {
  if (a.signature !== b.signature || a.measures !== b.measures) return false
  if (a.notes.length !== b.notes.length) return false
  const sort = (notes: WireNote[]): WireNote[] =>
    [...notes].sort((x, y) => x[1] - y[1] || x[0] - y[0])
  const left = sort(a.notes)
  const right = sort(b.notes)
  return left.every((note, index) => {
    const other = right[index]
    return (
      note[0] === other[0] && note[1] === other[1] && note[2] === other[2] && note[3] === other[3]
    )
  })
}

/** `{measure, positionInMeasure}` of a staff position (both 1-based). */
export function locate(
  position: number,
  signature: Signature,
): {measure: number; positionInMeasure: number} {
  const per = PER_MEASURE[signature]
  return {measure: Math.floor((position - 1) / per) + 1, positionInMeasure: ((position - 1) % per) + 1}
}

// ---- Editing transitions (contracts/tablature-model.md; research R-14) ----

export type Direction = "left" | "right" | "up" | "down"

const clamp = (value: number, low: number, high: number): number =>
  Math.min(Math.max(value, low), high)

/** The note at a cell, if any. */
export const noteAt = (state: TabState, string: number, position: number): Note | undefined =>
  state.notes.get(key(string, position))

const withNotes = (state: TabState, notes: Map<string, Note>): TabState => ({...state, notes})

/** Selects a staff cell; ends any two-digit sequence. */
export function select(state: TabState, string: number, position: number): TabState {
  const limit = capacity(state)
  if (string < 1 || string > 6 || position < 1 || position > limit) return state
  return {...state, selection: {string, position}, sequence: null}
}

/** Arrow movement; stops at the edges of the staff. */
export function move(state: TabState, direction: Direction): TabState {
  const current = state.selection
  if (!current) return state
  const string =
    direction === "up"
      ? clamp(current.string - 1, 1, 6)
      : direction === "down"
        ? clamp(current.string + 1, 1, 6)
        : current.string
  const position =
    direction === "left"
      ? clamp(current.position - 1, 1, capacity(state))
      : direction === "right"
        ? clamp(current.position + 1, 1, capacity(state))
        : current.position
  return {...state, selection: {string, position}, sequence: null}
}

/** Types a fret digit at the selection (two-digit rule, R-14). Never moves the selection. */
export function digit(state: TabState, d: number): TabState {
  const sel = state.selection
  if (!sel || !Number.isInteger(d) || d < 0 || d > 9) return state
  const seq = state.sequence
  const continues =
    seq !== null &&
    seq.string === sel.string &&
    seq.position === sel.position &&
    (seq.first === 1 || seq.first === 2) &&
    seq.first * 10 + d <= MAX_FRET
  const fret = continues ? (seq as NonNullable<typeof seq>).first * 10 + d : d
  const previous = noteAt(state, sel.string, sel.position)
  const notes = new Map(state.notes)
  notes.set(key(sel.string, sel.position), {
    string: sel.string,
    position: sel.position,
    fret,
    muted: false,
    technique: previous && !previous.muted ? previous.technique : null,
  })
  return {
    ...withNotes(state, notes),
    sequence: continues ? null : {string: sel.string, position: sel.position, first: d},
  }
}

/** Deletes the note at the selection. */
export function erase(state: TabState): TabState {
  const sel = state.selection
  if (!sel) return state
  const notes = new Map(state.notes)
  notes.delete(key(sel.string, sel.position))
  return {...withNotes(state, notes), sequence: null}
}

/** Techniques apply to a written note only: not to an empty or a muted cell. */
export function techniquesEnabled(state: TabState): boolean {
  const sel = state.selection
  const note = sel ? noteAt(state, sel.string, sel.position) : undefined
  return Boolean(note && !note.muted)
}

/** Sets a technique on the selected note; the same technique again removes it (R-14). */
export function toggleTechnique(state: TabState, mark: Mark): TabState {
  const sel = state.selection
  if (!sel || !techniquesEnabled(state)) return state
  const note = noteAt(state, sel.string, sel.position) as Note
  const notes = new Map(state.notes)
  notes.set(key(sel.string, sel.position), {...note, technique: note.technique === mark ? null : mark})
  return {...withNotes(state, notes), sequence: null}
}

/** Toggles muted: an empty or fretted cell becomes "x" (fret and technique dropped); "x" empties. */
export function toggleMuted(state: TabState): TabState {
  const sel = state.selection
  if (!sel) return state
  const note = noteAt(state, sel.string, sel.position)
  const notes = new Map(state.notes)
  if (note?.muted) notes.delete(key(sel.string, sel.position))
  else
    notes.set(key(sel.string, sel.position), {
      string: sel.string,
      position: sel.position,
      fret: null,
      muted: true,
      technique: null,
    })
  return {...withNotes(state, notes), sequence: null}
}

const clampSelection = (state: TabState): TabState => {
  const sel = state.selection
  const limit = capacity(state)
  if (!sel || sel.position <= limit) return state
  return {...state, selection: {string: sel.string, position: limit}}
}

export const canAddMeasure = (state: TabState): boolean => state.measures < MAX_MEASURES
export const canRemoveMeasure = (state: TabState): boolean => state.measures > MIN_MEASURES

/** One more measure (up to 16); hidden notes that now fit reappear. */
export function addMeasure(state: TabState): TabState {
  if (!canAddMeasure(state)) return state
  return {...state, measures: state.measures + 1, sequence: null}
}

/** One measure less (down to 1); notes past the new last position, hidden ones too, go. */
export function removeMeasure(state: TabState): TabState {
  if (!canRemoveMeasure(state)) return state
  const next = {...state, measures: state.measures - 1, sequence: null}
  const limit = capacity(next)
  const notes = new Map<string, Note>()
  for (const [k, note] of state.notes) if (note.position <= limit) notes.set(k, note)
  return clampSelection(withNotes(next, notes))
}

/** Notes that would fall past the last measure if the signature were `signature`. */
export function hiddenAfter(state: TabState, signature: Signature): number {
  const limit = state.measures * PER_MEASURE[signature]
  let count = 0
  for (const note of state.notes.values()) if (note.position > limit) count += 1
  return count
}

/** Changes the signature; notes keep their absolute position, so they reflow into measures. */
export function setSignature(state: TabState, signature: Signature): TabState {
  if (!SIGNATURES.includes(signature) || signature === state.signature) return state
  return clampSelection({...state, signature, sequence: null})
}

/** Changes the tuning; frets stay, only the string names change. */
export function setTuning(state: TabState, tuning: Tuning): TabState {
  return tuning === state.tuning ? state : {...state, tuning, sequence: null}
}

/**
 * A tuning change asks for confirmation whenever any tablature note exists (hidden ones
 * included) or the fretboard diagram is active, since its notes are recomputed too.
 */
export const needsTuningConfirm = (state: TabState, fretboardActive = false): boolean =>
  state.notes.size > 0 || fretboardActive

/** Warning text key for a tuning change, by what it affects. */
export function tuningWarningKey(state: TabState, fretboardActive: boolean): string {
  if (fretboardActive && state.notes.size > 0) return "tablature.warning.tuning_both"
  return fretboardActive ? "tablature.warning.tuning_fretboard" : "tablature.warning.tuning"
}

/** Deletes every note, visible and hidden; measures, signature and tuning stay. */
export function clear(state: TabState): TabState {
  return {...state, notes: new Map(), sequence: null}
}

/** Clear asks for confirmation only when there is something to lose. */
export const needsClearConfirm = (state: TabState): boolean => state.notes.size > 0

const TECHNIQUE_KEYS: Record<Mark, string> = {
  h: "tablature.technique.h",
  p: "tablature.technique.p",
  "/": "tablature.technique.slide",
  b: "tablature.technique.b",
  "~": "tablature.technique.vibrato",
}

/** Spoken description of a cell: string, measure, position and content (FR-005, FR-015). */
export function cellLabel(state: TabState, string: number, position: number): string {
  const note = noteAt(state, string, position)
  const {measure, positionInMeasure} = locate(position, state.signature)
  const content = !note
    ? t("tablature.content.empty")
    : note.muted
      ? t("tablature.content.muted")
      : t("tablature.content.fret", {fret: note.fret as number})
  const base = t("tablature.cell", {
    string: stringNames(state.tuning)[string - 1],
    measure,
    position: positionInMeasure,
    content,
  })
  return note?.technique ? `${base}, ${t(TECHNIQUE_KEYS[note.technique])}` : base
}

/** Description of the selected cell; empty when nothing is selected. */
export function describe(state: TabState): string {
  const sel = state.selection
  return sel ? cellLabel(state, sel.string, sel.position) : ""
}

/** `{positionInMeasure, label}` of each beat of a measure (mirrors `Tablature.beats/1`). */
export const BEATS: Record<Signature, ReadonlyArray<readonly [number, number]>> = {
  "4/4": [[1, 1], [5, 2], [9, 3], [13, 4]],
  "3/4": [[1, 1], [5, 2], [9, 3]],
  "6/8": [[1, 1], [3, 2], [5, 3], [7, 4], [9, 5], [11, 6]],
}

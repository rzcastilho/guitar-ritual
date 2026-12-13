// Pure state of the chord editor (data-model.md § 2): the stored list, the draft being
// drawn and the transitions between them. Strings run from the 6th (index 0) to the 1st.

import {autoName, recognize, type LabelMode, type RootId, type VariationId} from "../music/chords"

export const MAX_CHORDS = 12
export const MAX_NAME = 30
export const MIN_FRET = 1
export const MAX_FRET = 15
export const ROWS = 5
export const STRING_COUNT = 6

export type StringState =
  | {state: "muted"}
  | {state: "open"}
  | {state: "fretted"; row: number; finger?: Finger}

/** A finger: 1 (index) to 4 (little), or "T" (thumb). */
export type Finger = 1 | 2 | 3 | 4 | "T"

export type Barre = {row: number; from: number}

export type Chord = {
  name: string
  starting_fret: number
  strings: StringState[]
  barre: Barre | null
  /** Both present or both absent; a chord stored before the root existed has neither. */
  root?: RootId
  variation?: VariationId
}

export type ChordError = "name" | "empty"

export type ChordState = {
  chords: Chord[]
  /** How circles are labelled; stored per exercise and written to the hidden input. */
  labelMode: LabelMode
  root: RootId
  variation: VariationId
  name: string
  /** The name follows the selects until the author types one. */
  nameAuto: boolean
  startingFret: number
  strings: StringState[]
  barre: Barre | null
  /** Index of the ringed (last placed) string, or `null`. */
  selected: number | null
  /** List index of the chord being edited, or `null`. */
  editing: number | null
  /** Any draft change since the last `chords:stored` or blank reset. */
  touched: boolean
  error: ChordError | null
}

/** The string number (6 … 1) of a string index (0 … 5). */
export const stringNumber = (index: number): number => STRING_COUNT - index

export const blankStrings = (): StringState[] =>
  Array.from({length: STRING_COUNT}, () => ({state: "muted"}) as StringState)

const DEFAULT_ROOT: RootId = "C"
const DEFAULT_VARIATION: VariationId = "maj"

export function initial(chords: Chord[] = [], labelMode: LabelMode = "notes"): ChordState {
  return {
    chords,
    labelMode,
    root: DEFAULT_ROOT,
    variation: DEFAULT_VARIATION,
    name: autoName(DEFAULT_ROOT, DEFAULT_VARIATION),
    nameAuto: true,
    startingFret: MIN_FRET,
    strings: blankStrings(),
    barre: null,
    selected: null,
    editing: null,
    touched: false,
    error: null,
  }
}

const blankDraft = (state: ChordState): ChordState => ({
  ...state,
  name: autoName(state.root, state.variation),
  nameAuto: true,
  startingFret: MIN_FRET,
  strings: blankStrings(),
  barre: null,
  selected: null,
  editing: null,
  touched: false,
  error: null,
})

/** A draft change: marks the exercise unsaved and clears the error (C-7). */
const changed = (state: ChordState, patch: Partial<ChordState>): ChordState => ({
  ...state,
  ...patch,
  touched: true,
  error: null,
})

const copyString = (s: StringState): StringState => ({...s})
const copyChord = (c: Chord): Chord => ({
  name: c.name,
  starting_fret: c.starting_fret,
  strings: c.strings.map(copyString),
  barre: c.barre ? {...c.barre} : null,
  ...(c.root && c.variation ? {root: c.root, variation: c.variation} : {}),
})

export const clamp = (n: number, min: number, max: number): number => Math.min(max, Math.max(min, n))

export const isFretted = (s: StringState | undefined): s is {state: "fretted"; row: number; finger?: Finger} =>
  s?.state === "fretted"

/** The draft as a stored chord: trimmed name, root and variation always, `finger` only when set. */
export function toStored(state: ChordState): Chord {
  return {
    name: state.name.trim(),
    starting_fret: state.startingFret,
    strings: state.strings.map(copyString),
    barre: state.barre ? {...state.barre} : null,
    root: state.root,
    variation: state.variation,
  }
}

/** Name first, then "nothing marked" (C-7). */
export function validateDraft(state: ChordState): ChordError | null {
  if (state.name.trim() === "") return "name"
  const anyFretted = state.strings.some(isFretted)
  return anyFretted || state.barre !== null ? null : "empty"
}

/** Typing a name makes it custom: the selects no longer rewrite it. */
export function setName(state: ChordState, name: string): ChordState {
  return changed(state, {name, nameAuto: false})
}

/** Changes the selects only: the name follows while automatic; the drawing never moves. */
function reselect(state: ChordState, root: RootId, variation: VariationId): ChordState {
  return changed(state, {root, variation, ...(state.nameAuto ? {name: autoName(root, variation)} : {})})
}

export function setRoot(state: ChordState, root: RootId): ChordState {
  return reselect(state, root, state.variation)
}

export function setVariation(state: ChordState, variation: VariationId): ChordState {
  return reselect(state, state.root, variation)
}

/** The "back to automatic name" link. */
export function restoreAutoName(state: ChordState): ChordState {
  return changed(state, {name: autoName(state.root, state.variation), nameAuto: true})
}

/** Fills the drawing with a suggested shape; name, root and variation stay. */
export function applyShape(
  state: ChordState,
  shape: {starting_fret: number; strings: StringState[]; barre: Barre | null},
): ChordState {
  return changed(state, {
    startingFret: shape.starting_fret,
    strings: shape.strings.map(copyString),
    barre: shape.barre ? {...shape.barre} : null,
    selected: null,
  })
}

/** True when the name differs from the automatic one and was typed. */
export const customName = (state: ChordState): boolean => !state.nameAuto && state.name !== autoName(state.root, state.variation)

/** What the strings of the draft spell, or `null` (fewer than two sounding strings or no match). */
export const recognizedChord = (state: ChordState): Recognized | null => recognize(toStored(state))

export type Recognized = {root: RootId; variation: VariationId; name: string}

/** The "Use [name]" link shows only when the guess differs from root, variation or name. */
export const canAdopt = (state: ChordState, guess: Recognized | null = recognizedChord(state)): boolean =>
  guess !== null && (guess.root !== state.root || guess.variation !== state.variation || guess.name !== state.name)

/** Adopts a recognized chord: root, variation and name; the name stays automatic only when it equals the auto name. */
export function adoptRecognized(state: ChordState, guess: Recognized): ChordState {
  return changed(state, {
    root: guess.root,
    variation: guess.variation,
    name: guess.name,
    nameAuto: guess.name === autoName(guess.root, guess.variation),
  })
}

/** The top marker: open ⇄ muted; a fretted string becomes open and loses its finger (C-2). */
export function pressMarker(state: ChordState, index: number): ChordState {
  const current = state.strings[index]
  if (!current) return state
  const next: StringState = current.state === "open" ? {state: "muted"} : {state: "open"}
  const strings = state.strings.map((s, i) => (i === index ? next : s))
  return changed(state, {strings, selected: state.selected === index ? null : state.selected})
}

/** An empty cell frets the string there; the fretted cell makes it open (C-2). */
export function pressCell(state: ChordState, index: number, row: number): ChordState {
  const current = state.strings[index]
  if (!current || row < 1 || row > ROWS) return state
  const same = isFretted(current) && current.row === row
  const next: StringState = same ? {state: "open"} : {state: "fretted", row}
  const strings = state.strings.map((s, i) => (i === index ? next : s))
  return changed(state, {strings, selected: same ? null : index})
}

/** Sets or clears the finger of the ringed note; ignored unless it is fretted. */
export function setFinger(state: ChordState, finger: Finger | null): ChordState {
  const index = state.selected
  const current = index === null ? undefined : state.strings[index]
  if (index === null || !isFretted(current)) return state
  if (finger !== null && finger !== "T" && (finger < 1 || finger > 4)) return state
  const next: StringState = finger === null ? {state: "fretted", row: current.row} : {state: "fretted", row: current.row, finger}
  return changed(state, {strings: state.strings.map((s, i) => (i === index ? next : s))})
}

export function setStartingFret(state: ChordState, fret: number): ChordState {
  return changed(state, {startingFret: clamp(Math.trunc(fret), MIN_FRET, MAX_FRET)})
}

/** Toggled on, the barre is on row 1 from the 6th string (C-5). */
export function toggleBarre(state: ChordState): ChordState {
  return changed(state, {barre: state.barre ? null : {row: 1, from: 6}})
}

export function setBarreRow(state: ChordState, row: number): ChordState {
  if (!state.barre || row < 1 || row > ROWS) return state
  return changed(state, {barre: {...state.barre, row}})
}

/** `from` is the real string number, 6 … 2. */
export function setBarreFrom(state: ChordState, from: number): ChordState {
  if (!state.barre || from < 2 || from > 6) return state
  return changed(state, {barre: {...state.barre, from}})
}

export const atLimit = (state: ChordState): boolean => state.chords.length >= MAX_CHORDS

/** Add (or save when editing). An invalid draft only sets the error; a full list refuses. */
export function submit(state: ChordState): ChordState {
  const error = validateDraft(state)
  if (error) return {...state, error}
  const chord = toStored(state)
  if (state.editing !== null) {
    if (state.editing >= state.chords.length) return state
    return blankDraft({...state, chords: state.chords.map((c, i) => (i === state.editing ? chord : c))})
  }
  if (atLimit(state)) return state
  return blankDraft({...state, chords: [...state.chords, chord]})
}

/** "Clear" and "Cancel editing": the list stays as it is. */
export function reset(state: ChordState): ChordState {
  return blankDraft(state)
}

export function edit(state: ChordState, index: number): ChordState {
  const chord = state.chords[index]
  if (!chord) return state
  const copy = copyChord(chord)
  const root = copy.root ?? DEFAULT_ROOT
  const variation = copy.variation ?? DEFAULT_VARIATION
  return {
    ...state,
    root,
    variation,
    nameAuto: copy.root !== undefined && copy.name === autoName(root, variation),
    name: copy.name,
    startingFret: copy.starting_fret,
    strings: copy.strings,
    barre: copy.barre,
    selected: null,
    editing: index,
    touched: false,
    error: null,
  }
}

/** Moves a chord by `delta` (−1 earlier, +1 later); ends edit mode, keeps the draft. */
export function move(state: ChordState, index: number, delta: number): ChordState {
  const target = index + delta
  if (index < 0 || index >= state.chords.length || target < 0 || target >= state.chords.length) return state
  const chords = state.chords.slice()
  const [item] = chords.splice(index, 1)
  chords.splice(target, 0, item)
  return {...state, chords, editing: null}
}

export function remove(state: ChordState, index: number): ChordState {
  if (index < 0 || index >= state.chords.length) return state
  return {...state, chords: state.chords.filter((_, i) => i !== index), editing: null}
}

/** The server stored the list: adopt it and start from a blank draft. */
export function stored(state: ChordState, chords: Chord[], labelMode: LabelMode = state.labelMode): ChordState {
  return blankDraft({...state, chords, labelMode})
}

/** Switches how the circles are labelled; the exercise is unsaved through the hidden input (R-10). */
export function setLabelMode(state: ChordState, mode: LabelMode): ChordState {
  return mode === state.labelMode ? state : {...state, labelMode: mode}
}

/** The stored mode from `data-label-mode` or the hidden input; anything unknown is notes. */
export function parseLabelMode(value: string | undefined | null): LabelMode {
  return value === "intervals" ? "intervals" : "notes"
}

/** Parses the list from `data-initial` or the hidden input; anything unreadable is `[]`. */
export function parseList(value: string | undefined): Chord[] {
  if (!value) return []
  try {
    const parsed: unknown = JSON.parse(value)
    return Array.isArray(parsed) ? (parsed as Chord[]) : []
  } catch {
    return []
  }
}

/** The compact JSON the hidden input holds (the list only, never the draft). */
export function serialize(chords: Chord[]): string {
  return JSON.stringify(chords)
}

export function sameChords(a: Chord[], b: Chord[]): boolean {
  return JSON.stringify(a) === JSON.stringify(b)
}

/** The real fret of a row: `starting_fret + row − 1`. */
export const realFret = (startingFret: number, row: number): number => startingFret + row - 1

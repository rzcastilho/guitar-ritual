// Pure state of the fretboard editor (data-model.md § 5). Rendering lives elsewhere.

import {
  base,
  family,
  hasSeventh,
  intervalLabel,
  MAX_FRET,
  seventhToAdd,
  type ChordId,
  type Family,
  type ScaleId,
  type Tuning,
} from "../music/theory"

export type Mode = "scale" | "chord" | "both"
export type Label = "interval" | "note"

/** The stored object: every key is always present (data-model.md § 2). */
export type FretboardConfig = {
  mode: Mode
  root: number
  scale: ScaleId
  chord: ChordId
  chord_root: number
  extras: number[]
  highlights: number[]
  strings: boolean[]
  label: Label
  mirrored: boolean
}

export type Focus = {string: number; fret: number}

export type FretboardState = {
  /** `null` is Blank (no diagram). */
  config: FretboardConfig | null
  /** Restored when leaving Blank before saving. */
  lastConfig: FretboardConfig | null
  tuning: Tuning
  focus: Focus
}

/** The server value of a block or exercise: the configuration plus the tuning. */
export type FretboardPayload = FretboardConfig & {tuning?: Tuning}

const KEYS = [
  "mode",
  "root",
  "scale",
  "chord",
  "chord_root",
  "extras",
  "highlights",
  "strings",
  "label",
  "mirrored",
] as const

/** Configuration of the first non-Blank pick: C major, root highlighted, all strings on. */
export function defaultConfig(mode: Mode): FretboardConfig {
  return {
    mode,
    root: 0,
    scale: "major",
    chord: "major",
    chord_root: 0,
    extras: [],
    highlights: [0],
    strings: [true, true, true, true, true, true],
    label: "interval",
    mirrored: false,
  }
}

const sortedUnique = (values: readonly number[]): number[] =>
  [...new Set(values)].sort((a, b) => a - b)

/** Same rules as the server: extras minus base, highlights within the shown set plus the root. */
export function normalize(config: FretboardConfig): FretboardConfig {
  const inBase = base(config)
  const extras = sortedUnique(config.extras.filter((i) => !inBase.has(i)))
  const shown = new Set([...inBase.keys(), ...extras])
  const highlights = sortedUnique([0, ...config.highlights.filter((i) => shown.has(i))])
  return {...config, extras, highlights}
}

/** Compact JSON of a configuration, keys in stored order. */
export function serializeConfig(config: FretboardConfig): string {
  const ordered: Record<string, unknown> = {}
  for (const key of KEYS) ordered[key] = config[key]
  return JSON.stringify(ordered)
}

/** The form value: `"blank"` or the compact JSON of the normalized configuration. */
export function serialize(state: Pick<FretboardState, "config">): string {
  return state.config === null ? "blank" : serializeConfig(normalize(state.config))
}

/** State from the server value (`null` = Blank). */
export function fromPayload(
  payload: FretboardPayload | null | undefined,
  tuning: Tuning = "standard",
): FretboardState {
  const focus = {string: 1, fret: 0}
  if (!payload) return {config: null, lastConfig: null, tuning, focus}
  const {tuning: payloadTuning, ...rest} = payload
  const config = normalize(rest)
  return {config, lastConfig: config, tuning: payloadTuning ?? tuning, focus}
}

/** Whether two diagrams are equal by value (`null` = Blank). */
export function sameFretboard(a: FretboardConfig | null, b: FretboardConfig | null): boolean {
  if (a === null || b === null) return a === b
  return serializeConfig(normalize(a)) === serializeConfig(normalize(b))
}

const replace = (state: FretboardState, config: FretboardConfig): FretboardState => ({
  ...state,
  config: normalize(config),
})

/** Changes one field of the active configuration; Blank has nothing to change. */
function update(state: FretboardState, change: Partial<FretboardConfig>): FretboardState {
  return state.config === null ? state : replace(state, {...state.config, ...change})
}

/**
 * Mode switch. Leaving Blank restores the last diagram (the default one when there is none);
 * layers take the single root as both roots, and back again.
 */
export function setMode(state: FretboardState, mode: Mode | "blank"): FretboardState {
  if (mode === "blank") {
    return {...state, config: null, lastConfig: state.config ?? state.lastConfig}
  }
  const from = state.config ?? state.lastConfig
  if (from === null) {
    const config = defaultConfig(mode)
    return {...state, config, lastConfig: config}
  }
  let next: FretboardConfig = {...from, mode}
  if (mode === "both" && from.mode !== "both") next = {...next, chord_root: from.root}
  if (mode !== "both" && from.mode === "both") next = {...next, root: from.chord_root}
  return replace(state, next)
}

export const setRoot = (state: FretboardState, root: number): FretboardState =>
  update(state, {root})

export const setChordRoot = (state: FretboardState, chordRoot: number): FretboardState =>
  update(state, {chord_root: chordRoot})

export const setScale = (state: FretboardState, scale: ScaleId): FretboardState =>
  update(state, {scale})

export const setChord = (state: FretboardState, chord: ChordId): FretboardState =>
  update(state, {chord})

/** A new tuning only changes the notes drawn; the configuration is unchanged. */
export const setTuning = (state: FretboardState, tuning: Tuning): FretboardState => ({
  ...state,
  tuning,
})

/** Intervals shown on the board: the base plus the extras. */
export function shownIntervals(config: FretboardConfig): number[] {
  return sortedUnique([...base(config).keys(), ...config.extras])
}

/** Adds an interval outside the base, or removes it with its highlight. */
export function toggleExtra(state: FretboardState, interval: number): FretboardState {
  const config = state.config
  if (config === null || base(config).has(interval)) return state
  if (config.extras.includes(interval)) {
    return update(state, {
      extras: config.extras.filter((i) => i !== interval),
      highlights: config.highlights.filter((i) => i !== interval),
    })
  }
  return update(state, {extras: [...config.extras, interval]})
}

/** Toggles the highlight of a shown interval; the root always stays highlighted. */
export function toggleHighlight(state: FretboardState, interval: number): FretboardState {
  const config = state.config
  if (config === null || interval === 0 || !shownIntervals(config).includes(interval)) return state
  const highlights = config.highlights.includes(interval)
    ? config.highlights.filter((i) => i !== interval)
    : [...config.highlights, interval]
  return update(state, {highlights})
}

const ofFamily = (config: FretboardConfig, name: Family): number[] =>
  shownIntervals(config).filter((i) => family(intervalLabel(config, i)) === name)

/** Whether the family shortcut has a shown interval to highlight. */
export function canHighlightFamily(state: FretboardState, name: Family): boolean {
  return state.config !== null && ofFamily(state.config, name).length > 0
}

/** Highlights every shown interval of the family; shortcuts only ever add highlights. */
export function highlightFamily(state: FretboardState, name: Family): FretboardState {
  const config = state.config
  if (config === null || !canHighlightFamily(state, name)) return state
  return update(state, {highlights: [...config.highlights, ...ofFamily(config, name)]})
}

export function highlightAll(state: FretboardState): FretboardState {
  return state.config === null ? state : update(state, {highlights: shownIntervals(state.config)})
}

/** Drops the extras and every highlight but the root. */
export function clearExtras(state: FretboardState): FretboardState {
  return update(state, {extras: [], highlights: [0]})
}

/** "Add and highlight the 7th" is offered only when no seventh is shown. */
export function canAddSeventh(state: FretboardState): boolean {
  return state.config !== null && !hasSeventh(state.config)
}

export function addSeventh(state: FretboardState): FretboardState {
  const config = state.config
  if (config === null || !canAddSeventh(state)) return state
  const interval = seventhToAdd(config)
  return update(state, {
    extras: [...config.extras, interval],
    highlights: [...config.highlights, interval],
  })
}

/** Turns one string (1 = highest) on or off; all six may be off. */
export function toggleString(state: FretboardState, string: number): FretboardState {
  const config = state.config
  if (config === null || !Number.isInteger(string) || string < 1 || string > config.strings.length) return state
  return update(state, {strings: config.strings.map((on, i) => (i === string - 1 ? !on : on))})
}

export const setLabel = (state: FretboardState, label: Label): FretboardState => update(state, {label})

export const toggleMirror = (state: FretboardState): FretboardState =>
  state.config === null ? state : update(state, {mirrored: !state.config.mirrored})

export type FocusKey = "ArrowUp" | "ArrowDown" | "ArrowLeft" | "ArrowRight"

/**
 * Moves the board's focused position by one step; string 1 is the top row, so Up goes to a
 * lower string number. Left/Right follow the screen: frets run right to left when mirrored.
 * The edges stop (no wrapping); the same state is returned when nothing moves.
 */
export function moveFocus(state: FretboardState, key: FocusKey): FretboardState {
  const {string, fret} = state.focus
  const rows = state.config?.strings.length ?? 6
  const step = state.config?.mirrored ? -1 : 1
  const next: Focus =
    key === "ArrowUp"
      ? {string: string - 1, fret}
      : key === "ArrowDown"
        ? {string: string + 1, fret}
        : key === "ArrowLeft"
          ? {string, fret: fret - step}
          : {string, fret: fret + step}
  if (next.string < 1 || next.string > rows || next.fret < 0 || next.fret > MAX_FRET) return state
  return {...state, focus: next}
}

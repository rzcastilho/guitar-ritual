// Pure state of the fretboard editor (data-model.md § 5). Rendering lives elsewhere.

import {
  base,
  family,
  hasSeventh,
  intervalLabel,
  MAX_FRET,
  npsAvailable,
  npsPositionCount,
  seventhToAdd,
  type ChordId,
  type Family,
  type RegionKind,
  type ScaleId,
  type Shape,
  type Tuning,
} from "../music/theory"

export type Mode = "scale" | "chord" | "both"
export type Label = "interval" | "note"

/** Which frets of the neck are marked (data-model.md § 2); every value is always present. */
export type Region = {
  kind: RegionKind
  from: number
  to: number
  shape: Shape
  position: number
}

/** Why Notes per string fell back to Whole neck. */
export type RegionNotice = "blues" | "chord" | "both"

/** The region of a new diagram: the whole neck. */
export const DEFAULT_REGION: Region = {kind: "whole", from: 0, to: MAX_FRET, shape: "E", position: 1}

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
  region: Region
}

export type Focus = {string: number; fret: number}

export type FretboardState = {
  /** `null` is Blank (no diagram). */
  config: FretboardConfig | null
  /** Restored when leaving Blank before saving. */
  lastConfig: FretboardConfig | null
  tuning: Tuning
  focus: Focus
  /** Announced fallback of the region; not stored, not serialized. */
  notice: RegionNotice | null
}

/** The server value of a block or exercise: the configuration plus the tuning. */
export type FretboardPayload = Omit<FretboardConfig, "region"> & {
  region?: Region
  tuning?: Tuning
}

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
  "region",
] as const

const REGION_KEYS = ["kind", "from", "to", "shape", "position"] as const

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
    region: {...DEFAULT_REGION},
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
  const region: Record<string, unknown> = {}
  for (const key of REGION_KEYS) region[key] = config.region[key]
  ordered.region = region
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
  if (!payload) return {config: null, lastConfig: null, tuning, focus, notice: null}
  const {tuning: payloadTuning, ...rest} = payload
  const config = normalize({...rest, region: rest.region ?? {...DEFAULT_REGION}})
  return {config, lastConfig: config, tuning: payloadTuning ?? tuning, focus, notice: null}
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
    return {...state, config: null, lastConfig: state.config ?? state.lastConfig, notice: null}
  }
  const from = state.config ?? state.lastConfig
  if (from === null) {
    const config = defaultConfig(mode)
    return reconcileRegion({...state, config, lastConfig: config})
  }
  let next: FretboardConfig = {...from, mode}
  if (mode === "both" && from.mode !== "both") next = {...next, chord_root: from.root}
  if (mode !== "both" && from.mode === "both") next = {...next, root: from.chord_root}
  return reconcileRegion(replace(state, next))
}

/**
 * Keeps Notes per string valid after a mode or scale change: it falls back to Whole neck with a
 * notice when unavailable, and goes back to position 1 when the position no longer exists.
 */
function reconcileRegion(state: FretboardState): FretboardState {
  const config = state.config
  if (config === null || config.region.kind !== "nps") return state
  if (!npsAvailable(config)) {
    const notice: RegionNotice = config.mode === "scale" ? "blues" : config.mode
    return {...replace(state, {...config, region: {...config.region, kind: "whole"}}), notice}
  }
  if (config.region.position > npsPositionCount(config)) {
    return replace(state, {...config, region: {...config.region, position: 1}})
  }
  return state
}

export const setRoot = (state: FretboardState, root: number): FretboardState =>
  update(state, {root})

export const setChordRoot = (state: FretboardState, chordRoot: number): FretboardState =>
  update(state, {chord_root: chordRoot})

export const setScale = (state: FretboardState, scale: ScaleId): FretboardState =>
  reconcileRegion(update(state, {scale}))

export const setChord = (state: FretboardState, chord: ChordId): FretboardState =>
  update(state, {chord})

/** A new tuning only changes the notes drawn; the configuration is unchanged. */
export const setTuning = (state: FretboardState, tuning: Tuning): FretboardState => ({
  ...state,
  tuning,
})

/** Chooses which region kind marks the neck; the other region values are kept. */
export function setRegionKind(state: FretboardState, kind: RegionKind): FretboardState {
  const config = state.config
  if (config === null || (kind === "nps" && !npsAvailable(config))) return state
  const position = kind === "nps" && config.region.position > npsPositionCount(config) ? 1 : config.region.position
  return {...update(state, {region: {...config.region, kind, position}}), notice: null}
}

/** Chooses the Notes per string position, clamped to 1…count. */
export function setPosition(state: FretboardState, position: number): FretboardState {
  const config = state.config
  if (config === null || !Number.isFinite(position)) return state
  const next = Math.min(Math.max(Math.trunc(position), 1), npsPositionCount(config))
  return {...update(state, {region: {...config.region, position: next}}), notice: null}
}

/** Moves to the next (+1) or previous (-1) position; the ends stop. */
export function stepPosition(state: FretboardState, delta: number): FretboardState {
  return state.config === null ? state : setPosition(state, state.config.region.position + delta)
}

/** Chooses the CAGED shape; the window follows from the shape, the root and the tuning. */
export function setShape(state: FretboardState, shape: Shape): FretboardState {
  const config = state.config
  if (config === null) return state
  return {...update(state, {region: {...config.region, shape}}), notice: null}
}

const clampFret = (fret: number): number => Math.min(Math.max(Math.trunc(fret), 0), MAX_FRET)

/** Sets the first fret of the range (clamped to 0–17); the last fret follows when it would be passed. */
export function setFretFrom(state: FretboardState, fret: number): FretboardState {
  const config = state.config
  if (config === null || !Number.isFinite(fret)) return state
  const from = clampFret(fret)
  const to = Math.max(config.region.to, from)
  return {...update(state, {region: {...config.region, from, to}}), notice: null}
}

/** Sets the last fret of the range (clamped to 0–17); the first fret follows when it would be passed. */
export function setFretTo(state: FretboardState, fret: number): FretboardState {
  const config = state.config
  if (config === null || !Number.isFinite(fret)) return state
  const to = clampFret(fret)
  const from = Math.min(config.region.from, to)
  return {...update(state, {region: {...config.region, from, to}}), notice: null}
}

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

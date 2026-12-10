// Pure state of the fretboard editor (data-model.md § 5). Rendering lives elsewhere.

import {
  base,
  family,
  hasSeventh,
  intervalLabel,
  MAX_FRET,
  npsAvailable,
  npsPositionCount,
  positions,
  referenceRoot,
  diagramName,
  seventhToAdd,
  type Position,
  type ChordId,
  type Family,
  type MarkType,
  type RegionKind,
  type ScaleId,
  type Shape,
  type Tuning,
} from "../music/theory"

export type AutoMode = "scale" | "chord" | "both"
export type Mode = AutoMode | "manual"
export type {MarkType}

/** One mark of a manual drawing (data-model.md § 3); string 1 is the highest string. */
export type Mark = {string: number; fret: number; type: MarkType}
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
  marks: Mark[]
  name: string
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
  /** The mark type placed by the next activation in Manual; editor-only, not serialized. */
  mark: MarkType
  /** The automatic mode most recently shown since the editor opened; editor-only. */
  autoSource: AutoMode | null
}

/** The server value of a block or exercise: the configuration plus the tuning. */
export type FretboardPayload = Omit<FretboardConfig, "region" | "marks" | "name"> & {
  region?: Region
  marks?: Mark[]
  name?: string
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
  "marks",
  "name",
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
    marks: [],
    name: "",
  }
}

const sortedUnique = (values: readonly number[]): number[] =>
  [...new Set(values)].sort((a, b) => a - b)

/** Same rules as the server: extras minus base, highlights within the shown set plus the root. */
export function normalize(config: FretboardConfig): FretboardConfig {
  if (config.mode === "manual") return config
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
  ordered.marks = [...config.marks]
    .sort((a, b) => a.string - b.string || a.fret - b.fret)
    .map((m) => ({string: m.string, fret: m.fret, type: m.type}))
  ordered.name = config.name.trim()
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
  const editor = {mark: "note" as MarkType}
  if (!payload) {
    return {config: null, lastConfig: null, tuning, focus, notice: null, ...editor, autoSource: null}
  }
  const {tuning: payloadTuning, ...rest} = payload
  const config = normalize({
    ...rest,
    region: rest.region ?? {...DEFAULT_REGION},
    marks: rest.marks ?? [],
    name: rest.name ?? "",
  })
  return {
    config,
    lastConfig: config,
    tuning: payloadTuning ?? tuning,
    focus,
    notice: null,
    ...editor,
    autoSource: config.mode === "manual" ? null : config.mode,
  }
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
 * layers take the single root as both roots, and back again (Manual is a single-root mode).
 * Automatic modes become the Start source; entering Manual resets the brush to "note".
 */
export function setMode(state: FretboardState, mode: Mode | "blank"): FretboardState {
  if (mode === "blank") {
    return {...state, config: null, lastConfig: state.config ?? state.lastConfig, notice: null}
  }
  const tracked: FretboardState = {
    ...state,
    mark: mode === "manual" ? "note" : state.mark,
    autoSource: mode === "manual" ? state.autoSource : mode,
  }
  const from = state.config ?? state.lastConfig
  if (from === null) {
    const config = defaultConfig(mode)
    return reconcileRegion({...tracked, config, lastConfig: config})
  }
  let next: FretboardConfig = {...from, mode}
  if (mode === "both" && from.mode !== "both") next = {...next, chord_root: from.root}
  if (mode !== "both" && from.mode === "both") next = {...next, root: from.chord_root}
  return reconcileRegion(replace(tracked, next))
}

/**
 * Keeps Notes per string valid after a mode or scale change: it falls back to Whole neck with a
 * notice when unavailable, and goes back to position 1 when the position no longer exists.
 */
function reconcileRegion(state: FretboardState): FretboardState {
  const config = state.config
  if (config === null || config.mode === "manual" || config.region.kind !== "nps") return state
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

/** Stores the drawing name as typed; it is trimmed when serialized (`Fretboard.name`). */
export const setName = (state: FretboardState, name: string): FretboardState => update(state, {name})

/** Chooses the mark type the next activation places; not a change of the drawing. */
export const setMarkType = (state: FretboardState, mark: MarkType): FretboardState => ({...state, mark})

/** What `toggleMark` did, for the announcement. */
export type MarkOutcome =
  | {kind: "added" | "removed" | "string_off" | "ignored"}
  | {kind: "replaced"; from: MarkType}

/** Marks the drawing shows: those on strings that are turned on. */
export function markCount(config: FretboardConfig): number {
  return config.marks.filter((m) => config.strings[m.string - 1]).length
}

/**
 * Whether a tuning change alters what the stored fretboard value shows: false for Blank or an
 * unreadable value, true for an automatic configuration, and for Manual only with visible marks.
 */
export function affectsTuning(value: string): boolean {
  if (value === "blank") return false
  try {
    const parsed: unknown = JSON.parse(value)
    if (!parsed || typeof parsed !== "object") return false
    const payload = parsed as Partial<FretboardPayload>
    if (payload.mode !== "manual") return true
    const strings = payload.strings ?? []
    return (payload.marks ?? []).some((m) => strings[m.string - 1])
  } catch {
    return false
  }
}

/**
 * Applies the current mark at a position (Manual only, string on): a free position gains it,
 * the same type removes it and another type replaces it.
 */
export function toggleMark(
  state: FretboardState,
  string: number,
  fret: number,
): {state: FretboardState; outcome: MarkOutcome} {
  const config = state.config
  if (config === null || config.mode !== "manual") return {state, outcome: {kind: "ignored"}}
  if (!config.strings[string - 1]) return {state, outcome: {kind: "string_off"}}
  const current = config.marks.find((m) => m.string === string && m.fret === fret)
  const others = config.marks.filter((m) => m !== current)
  if (!current) {
    return {state: update(state, {marks: [...others, {string, fret, type: state.mark}]}), outcome: {kind: "added"}}
  }
  if (current.type === state.mark) return {state: update(state, {marks: others}), outcome: {kind: "removed"}}
  return {
    state: update(state, {marks: [...others, {string, fret, type: state.mark}]}),
    outcome: {kind: "replaced", from: current.type},
  }
}

/** Removes every mark, hidden ones included; name, root, strings, label and mirroring stay. */
export function clearMarks(state: FretboardState): FretboardState {
  if (state.config === null || state.config.marks.length === 0) return state
  return update(state, {marks: []})
}

/** Start is available in Manual once an automatic mode has been shown since the editor opened. */
export function canStart(state: FretboardState): boolean {
  return state.config?.mode === "manual" && state.autoSource !== null
}

/** The mark type of a source position (data-model.md § 5, "Start mapping"). */
function toMark(p: Position): MarkType {
  if (p.interval === 0) return "root"
  if (!p.highlighted) return "note"
  const kind = family(p.label)
  return kind === "third" || kind === "fifth" || kind === "seventh" ? kind : "highlight"
}

/**
 * Replaces the marks with the notes of the automatic diagram shown last; the root and, when the
 * name is empty, the name follow the source. The mode stays Manual.
 */
export function startFromAuto(
  state: FretboardState,
  tuning: Tuning,
  translate: (key: string, bindings?: Record<string, string | number>) => string,
): FretboardState {
  const config = state.config
  if (!canStart(state) || config === null || state.autoSource === null) return state
  const source = setMode(state, state.autoSource).config
  if (source === null) return state
  const marks: Mark[] = positions(source, tuning).map((p) => ({string: p.string, fret: p.fret, type: toMark(p)}))
  return update(state, {
    marks,
    root: referenceRoot(source),
    name: config.name.trim() || diagramName(source, translate),
  })
}

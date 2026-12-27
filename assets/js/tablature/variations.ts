// Client state of the tablatures of one exercise (research R-04, data-model.md § 8 and § 9):
// pure functions over an immutable `{items, selected}`. The editor swaps the `TabState` of its
// single staff when the selection changes; the other items stay here, so no edit is lost.
import {t} from "../i18n/catalog"
import {
  defaultState,
  fromPayload as tabFromPayload,
  sameTablature,
  toTablature,
  type TabState,
  type Tuning,
  type Variation,
} from "./model"

export const MAX_LABEL = 40
export const MIN_TEMPO = 40
export const MAX_TEMPO = 240

/**
 * A tempo hint as the field holds it: a whole number, or the text as typed when it is not one
 * (held as invalid, shown inline and sent as typed so that the server refuses it too).
 */
export type TempoHint = number | string | null

export type VariationItem = {
  /** As typed; `""` means unlabeled. */
  label: string
  tempoHint: TempoHint
  tab: TabState
}

export type VariationsState = {
  items: readonly VariationItem[]
  selected: number
  /** The account's variation limit, delivered by the server with the screen (FR-016). */
  max: number
}

export type ProblemKey = "label_long" | "label_required" | "label_duplicate" | "tempo"

export type Problem = {
  index: number
  field: "label" | "tempo"
  key: ProblemKey
}

/** `trim().toLowerCase()`: how two labels are compared (L6). */
export const normalize = (label: string): string => label.trim().toLowerCase()

const codePoints = (text: string): number => Array.from(text).length

/**
 * State from the server payload (`data-initial`, `tablature:stored`); selection is the first.
 * `max` is the account's limit; a missing or invalid one never refuses sooner than the server.
 */
export function fromPayload(
  payload: {tuning?: Tuning; tablatures: readonly Variation[]},
  max: number = Number.POSITIVE_INFINITY,
): VariationsState {
  const tuning = payload.tuning ?? "standard"
  const items = payload.tablatures.map((v) => ({
    label: v.label ?? "",
    tempoHint: v.tempo_hint,
    tab: tabFromPayload({...v, tuning}),
  }))
  return items.length > 0
    ? {items, selected: 0, max}
    : {items: [{label: "", tempoHint: null, tab: defaultState()}], selected: 0, max}
}

export const current = (state: VariationsState): VariationItem => state.items[state.selected]

export const tuning = (state: VariationsState): Tuning => current(state).tab.tuning

/** True when the item has any note, hidden ones included (they count for confirmations). */
export const hasNotes = (item: VariationItem): boolean => item.tab.notes.size > 0

/** True when any tablature has a note (the tuning warning and the remove confirmation). */
export const anyNotes = (state: VariationsState): boolean => state.items.some(hasNotes)

const replaceAt = (state: VariationsState, index: number, patch: Partial<VariationItem>): VariationsState => ({
  ...state,
  items: state.items.map((item, i) => (i === index ? {...item, ...patch} : item)),
})

/** The staff state of the selected tablature changed. */
export function updateTab(state: VariationsState, tab: TabState): VariationsState {
  return replaceAt(state, state.selected, {tab})
}

/** The shared tuning applies to every tablature. */
export function setTuning(state: VariationsState, next: Tuning): VariationsState {
  return {...state, items: state.items.map((item) => ({...item, tab: {...item.tab, tuning: next, sequence: null}}))}
}

/** Shows tablature `index`; every item keeps its edits. */
export function select(state: VariationsState, index: number): VariationsState {
  if (index < 0 || index >= state.items.length || index === state.selected) return state
  return {...state, selected: index}
}

/** "Variation N" with the lowest N that no label of `labels` uses (ignoring case and spaces). */
export function defaultLabel(labels: readonly string[]): string {
  const used = new Set(labels.map(normalize))
  for (let n = 1; ; n += 1) {
    const candidate = t("tablature.variations.default_label", {n})
    if (!used.has(normalize(candidate))) return candidate
  }
}

export const canAdd = (state: VariationsState): boolean => state.items.length < state.max
export const canRemove = (state: VariationsState): boolean => state.items.length > 1

function append(state: VariationsState, tab: TabState, tempoHint: TempoHint): VariationsState {
  if (!canAdd(state)) return state
  let items = [...state.items]
  // Going from one tablature to two: the unlabeled original gets a name of its own.
  if (items.length === 1 && items[0].label.trim() === "") {
    items = [{...items[0], label: defaultLabel([])}]
  }
  const label = defaultLabel(items.map((item) => item.label))
  items.push({label, tempoHint, tab})
  return {...state, items, selected: items.length - 1}
}

/** A new blank tablature (4/4, 2 measures, the shared tuning), selected. */
export function addBlank(state: VariationsState): VariationsState {
  return append(state, {...defaultState(), tuning: tuning(state)}, null)
}

/** An independent copy of the selected tablature (its tempo hint too), selected. */
export function addCopy(state: VariationsState): VariationsState {
  const source = current(state)
  const tab = tabFromPayload({...toTablature(source.tab), tuning: source.tab.tuning})
  return append(state, tab, source.tempoHint)
}

export function rename(state: VariationsState, index: number, label: string): VariationsState {
  return replaceAt(state, index, {label})
}

/** Parses the tempo field text: empty is `null`, a whole number is a number, anything else stays text. */
export function parseTempo(text: string): TempoHint {
  const trimmed = text.trim()
  if (trimmed === "") return null
  return /^\d+$/.test(trimmed) ? Number(trimmed) : text
}

/** The text a tempo field shows for a hint. */
export const tempoText = (hint: TempoHint): string => (hint === null ? "" : String(hint))

export function setTempoHint(state: VariationsState, index: number, text: string): VariationsState {
  return replaceAt(state, index, {tempoHint: parseTempo(text)})
}

/** Moves tablature `from` to position `to`; the selection stays on the tablature it was on. */
export function move(state: VariationsState, from: number, to: number): VariationsState {
  const last = state.items.length - 1
  if (from < 0 || from > last || to < 0 || to > last || from === to) return state
  const items = [...state.items]
  const [moved] = items.splice(from, 1)
  items.splice(to, 0, moved)
  const selectedItem = state.items[state.selected]
  return {...state, items, selected: items.indexOf(selectedItem)}
}

/** Removes tablature `index` (never the last one) and selects `min(index, n - 2)`. */
export function remove(state: VariationsState, index: number): VariationsState {
  if (!canRemove(state) || index < 0 || index >= state.items.length) return state
  const items = state.items.filter((_, i) => i !== index)
  return {...state, items, selected: Math.min(index, items.length - 1)}
}

/** The client mirror of the list rules L4–L7 (data-model.md § 3). */
export function validate(state: VariationsState): Problem[] {
  const problems: Problem[] = []
  const many = state.items.length >= 2
  const counts = new Map<string, number>()
  for (const item of state.items) {
    const key = normalize(item.label)
    if (key !== "") counts.set(key, (counts.get(key) ?? 0) + 1)
  }
  state.items.forEach((item, index) => {
    const label = item.label.trim()
    if (codePoints(label) > MAX_LABEL) problems.push({index, field: "label", key: "label_long"})
    else if (many && label === "") problems.push({index, field: "label", key: "label_required"})
    else if ((counts.get(normalize(label)) ?? 0) > 1) problems.push({index, field: "label", key: "label_duplicate"})
    const hint = item.tempoHint
    if (hint !== null && !(typeof hint === "number" && hint >= MIN_TEMPO && hint <= MAX_TEMPO)) {
      problems.push({index, field: "tempo", key: "tempo"})
    }
  })
  return problems
}

/** The wire list of `contracts/editor-form.md` § 2: visible notes only, labels as typed. */
export function toWire(state: VariationsState): Variation[] {
  return state.items.map((item) => {
    const {signature, measures, notes} = toTablature(item.tab)
    return {
      label: item.label === "" ? null : item.label,
      signature,
      measures,
      tempo_hint: item.tempoHint as number | null,
      notes,
    }
  })
}

/** Form value of `#exercise_tablatures`. */
export function serialize(state: VariationsState): string {
  return JSON.stringify(toWire(state))
}

/** Two lists are equal at every index by label, tempo hint and tablature content (editor-form.md § 6). */
export function sameVariations(a: readonly Variation[], b: readonly Variation[]): boolean {
  return (
    a.length === b.length &&
    a.every((left, i) => {
      const right = b[i]
      return left.label === right.label && left.tempo_hint === right.tempo_hint && sameTablature(left, right)
    })
  )
}

/** Warning key for a tuning change across the whole list (FR-009). */
export function tuningWarningKey(state: VariationsState, fretboardActive: boolean): string {
  const notes = anyNotes(state)
  if (fretboardActive && notes) return "tablature.warning.tuning_both"
  if (fretboardActive) return "tablature.warning.tuning_fretboard"
  return state.items.length > 1 ? "tablature.variations.warning.tuning" : "tablature.warning.tuning"
}

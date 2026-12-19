// Renders a `TabState` as a six-string staff (contracts/ui-tablature.md § 1). Two measures per
// line; a single cell can be patched after an edit so typing never redraws the whole staff.
import {stringNames} from "../music/theory"
import {t, tn} from "../i18n/catalog"
import {
  BEATS,
  capacity,
  cellLabel,
  fromPayload,
  noteAt,
  perMeasure,
  type Note,
  type Tablature,
  type TabState,
} from "./model"

const MEASURES_PER_LINE = 2

export const cellId = (string: number, position: number): string =>
  `tab-cell-${string}-${position}`

function noteText(note: Note | undefined): string {
  if (!note) return ""
  return note.muted ? "x" : String(note.fret)
}

function fillCell(cell: HTMLElement, state: TabState, string: number, position: number): void {
  const note = noteAt(state, string, position)
  cell.setAttribute("aria-label", cellLabel(state, string, position))
  cell.classList.toggle("tab-cell--note", Boolean(note))
  cell.classList.toggle("tab-cell--muted", Boolean(note?.muted))
  const fret = cell.querySelector<HTMLElement>(".tab-fret")
  const mark = cell.querySelector<HTMLElement>(".tab-mark")
  if (fret) fret.textContent = noteText(note)
  if (mark) mark.textContent = note?.technique ?? ""
}

/** Roving tabindex target: the selected cell, else the first one. */
function focusTarget(state: TabState): string {
  const sel = state.selection
  return sel && sel.position <= capacity(state) ? cellId(sel.string, sel.position) : cellId(1, 1)
}

function buildCell(state: TabState, string: number, position: number, readOnly = false): HTMLElement {
  const per = perMeasure(state.signature)
  const inMeasure = (position - 1) % per
  const cell = document.createElement(readOnly ? "span" : "button")
  cell.className = "tab-cell"
  if (!readOnly) {
    ;(cell as HTMLButtonElement).type = "button"
    cell.id = cellId(string, position)
    cell.tabIndex = -1
  }
  cell.dataset.string = String(string)
  cell.dataset.position = String(position)
  if (inMeasure === 0) cell.dataset.barStart = ""
  if (inMeasure === per - 1) cell.dataset.barEnd = ""
  const fret = document.createElement("span")
  fret.className = "tab-fret"
  const mark = document.createElement("span")
  mark.className = "tab-mark"
  mark.setAttribute("aria-hidden", "true")
  cell.append(fret, mark)
  if (readOnly) {
    // One described image for the whole staff: the cells are silent (FR-018).
    cell.setAttribute("aria-hidden", "true")
    cell.classList.toggle("tab-cell--note", Boolean(noteAt(state, string, position)))
    fret.textContent = noteText(noteAt(state, string, position))
    mark.textContent = noteAt(state, string, position)?.technique ?? ""
  } else {
    fillCell(cell, state, string, position)
  }
  return cell
}

function buildBeats(state: TabState, firstMeasure: number, count: number): HTMLElement {
  const per = perMeasure(state.signature)
  const beats = document.createElement("div")
  beats.className = "tab-beats"
  beats.setAttribute("aria-hidden", "true")
  beats.append(document.createElement("span"))
  for (let measure = 0; measure < count; measure += 1) {
    for (let index = 1; index <= per; index += 1) {
      const slot = document.createElement("span")
      slot.className = "tab-beat"
      const beat = BEATS[state.signature].find(([at]) => at === index)
      if (beat) slot.textContent = String(beat[1])
      beats.append(slot)
    }
  }
  beats.dataset.firstMeasure = String(firstMeasure)
  return beats
}

function buildLine(state: TabState, firstMeasure: number, count: number, readOnly = false): HTMLElement {
  const per = perMeasure(state.signature)
  const names = stringNames(state.tuning)
  const line = document.createElement("div")
  line.className = "tab-line"
  // The grid is always a full line wide, so a lone last measure keeps its single-measure width;
  // only the measures that exist get cells, and the string line spans just those (#114).
  line.style.setProperty("--tab-positions", String(MEASURES_PER_LINE * per))
  line.style.setProperty("--tab-measures", String(count))
  line.append(buildBeats(state, firstMeasure, count))
  for (let string = 1; string <= 6; string += 1) {
    const row = document.createElement("div")
    row.className = "tab-row"
    row.dataset.string = String(string)
    const name = document.createElement("span")
    name.className = "tab-string-name"
    name.setAttribute("aria-hidden", "true")
    name.textContent = names[string - 1]
    row.append(name)
    for (let offset = 0; offset < count * per; offset += 1) {
      row.append(buildCell(state, string, (firstMeasure - 1) * per + offset + 1, readOnly))
    }
    line.append(row)
  }
  return line
}

/** The editor staff `#tablature-staff`: lines of two measures, last line holds the odd one. */
export function renderEditor(state: TabState): HTMLElement {
  const staff = document.createElement("div")
  staff.id = "tablature-staff"
  staff.className = "tab tab--editor"
  // The grid is a labelled group of named buttons; the hint explains how to type into it.
  staff.setAttribute("role", "group")
  staff.setAttribute("aria-label", t("tablature.caption"))
  staff.setAttribute("aria-describedby", "tablature-hint")
  for (let first = 1; first <= state.measures; first += MEASURES_PER_LINE) {
    staff.append(buildLine(state, first, Math.min(MEASURES_PER_LINE, state.measures - first + 1)))
  }
  patchSelection(staff, state)
  return staff
}

export type Density = "session"

/**
 * The read-only staff `#practice-tablature` (contracts/practice-payload.md): one `role="img"`
 * with a text description; no buttons, cell tabindex or listeners (only the scrolling well is focusable), so nothing is selectable or plays.
 */
export function renderReadOnly(tablature: Tablature, density: Density): HTMLElement {
  const state = fromPayload(tablature)
  const tuning = t(`tablature.tuning.${state.tuning}`)
  const figure = document.createElement("figure")
  figure.id = "practice-tablature"
  figure.className = `tab tab--${density}`

  const caption = document.createElement("figcaption")
  caption.className = "tab-meta"
  caption.textContent = `${state.signature} · ${tuning}`

  const well = document.createElement("div")
  well.className = "tab-well"
  // The well scrolls sideways at narrow widths, so it takes keyboard focus (axe: scrollable-region-focusable).
  well.tabIndex = 0
  well.setAttribute("role", "region")
  well.setAttribute("aria-label", t("tablature.caption"))
  const staff = document.createElement("div")
  staff.className = "tab-staff"
  staff.setAttribute("role", "img")
  staff.setAttribute(
    "aria-label",
    t("tablature.description", {
      signature: state.signature,
      tuning,
      measures: tn("tablature.measures_count", state.measures),
      count: state.notes.size,
    }),
  )
  for (let first = 1; first <= state.measures; first += MEASURES_PER_LINE) {
    staff.append(buildLine(state, first, Math.min(MEASURES_PER_LINE, state.measures - first + 1), true))
  }
  well.append(staff)
  figure.append(caption, well)
  return figure
}

/** Redraws one cell after an edit. */
export function patchCell(staff: ParentNode, state: TabState, string: number, position: number): void {
  const cell = staff.querySelector<HTMLElement>(`#${cellId(string, position)}`)
  if (cell) fillCell(cell, state, string, position)
}

/** Moves `aria-pressed` and the roving `tabindex` to the selected cell. */
export function patchSelection(staff: ParentNode, state: TabState): void {
  for (const cell of staff.querySelectorAll<HTMLElement>('.tab-cell[tabindex="0"], .tab-cell[aria-pressed]')) {
    cell.tabIndex = -1
    cell.removeAttribute("aria-pressed")
  }
  const target = staff.querySelector<HTMLElement>(`#${focusTarget(state)}`)
  if (target) target.tabIndex = 0
  const sel = state.selection
  if (sel) staff.querySelector(`#${cellId(sel.string, sel.position)}`)?.setAttribute("aria-pressed", "true")
}

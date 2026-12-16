// Pure view builders of the fretboard (docs/system-design/03-domain-components.md § 11):
// each takes plain state and returns an HTMLElement. Text is set through `textContent`.

import {t, tn} from "../i18n/catalog"
import {
  base,
  crop,
  diagramName,
  family,
  intervalLabel,
  MARK_TYPES,
  MAX_FRET,
  noteKey,
  npsAvailable,
  npsPerString,
  npsPositionCount,
  positions,
  regionFrets,
  SHAPES,
  stringNames,
  type MarkType,
  type Position,
  type Tuning,
} from "../music/theory"
import {
  canAddSeventh,
  canHighlightFamily,
  shownIntervals,
  type Focus,
  type FretboardConfig,
  type FretboardState,
  type RegionNotice,
} from "./model"

/** Frets that carry a number when the whole 0–17 range is drawn. */
const NUMBERED = new Set([3, 5, 7, 9, 12, 15, 17])

export const positionId = (string: number, fret: number): string => `fb-pos-${string}-${fret}`

export function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  attrs: Record<string, string> = {},
  text?: string,
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag)
  for (const [name, value] of Object.entries(attrs)) node.setAttribute(name, value)
  if (text !== undefined) node.textContent = text
  return node
}

/**
 * Sets `text` on `node`, each ♯ / ♭ in its own `.accidental` span (#52): the font glyphs are
 * small and low, so CSS draws them at cap height. The text content stays the same.
 */
export function setMusicText(node: HTMLElement, text: string): HTMLElement {
  const parts = text.split(/([♯♭])/u).filter((part) => part !== "")
  node.replaceChildren(
    ...parts.map((part) =>
      part === "♯" || part === "♭"
        ? el("span", {class: "accidental", "data-glyph": part === "♯" ? "sharp" : "flat"}, part)
        : document.createTextNode(part),
    ),
  )
  return node
}

/** Text inside a note: the interval label or the note name. */
export function positionText(config: FretboardConfig, p: Position): string {
  return config.label === "note" ? t(noteKey(p.pitch)) : p.label
}

/** The spoken name of a position: "String B, fret 13, C, third" or "…, empty". */
export function positionName(tuning: Tuning, string: number, fret: number, p?: Position): string {
  const name = stringNames(tuning)[string - 1]
  if (!p) return t("fretboard.position_empty", {string: name, fret})
  const note = t(noteKey(p.pitch))
  if (p.mark) return t("fretboard.position", {string: name, fret, name: `${note}, ${t(`fretboard.manual.spoken.${p.mark}`)}`})
  return t("fretboard.position", {string: name, fret, name: `${note}, ${t(`fretboard.family.${p.family}`)}`})
}

/** "In the session it shows as: {name} · {count} notes", or the empty variant. */
export function statusText(config: FretboardConfig, tuning: Tuning): string {
  const count = positions(config, tuning).length
  if (config.mode === "manual" || config.region.kind === "whole") {
    if (count === 0) return t("fretboard.preview_empty")
    return tn("fretboard.preview", count, {name: diagramName(config, t)})
  }
  const {from, to} = regionFrets(config, tuning)
  if (count === 0) return t("fretboard.preview_empty_frets", {from, to})
  return tn("fretboard.preview_frets", count, {name: diagramName(config, t), from, to})
}

/** The live hint under the region controls: what the region covers. */
export function regionHint(config: FretboardConfig, tuning: Tuning): string {
  if (config.region.kind === "whole") return t("fretboard.region.hint_whole")
  const {from, to} = regionFrets(config, tuning)
  const frets = t("fretboard.region.hint_frets", {from, to})
  if (config.region.kind !== "nps") return frets
  const position = t("fretboard.region.position", {position: config.region.position, count: npsPositionCount(config)})
  return `${frets} · ${position}`
}

/** The fallback notice text, or empty when there is none. */
export function noticeText(notice: RegionNotice | null): string {
  return notice === null ? "" : t(`fretboard.region.notice.${notice}`)
}

type BoardOptions = {session?: boolean; from?: number; to?: number; focus?: Focus}

/**
 * The neck: six string rows (string 1 on top) of frets 0–17 and the fret numbers. The session
 * mode draws only the cropped window `from..to`, read-only, without per-position ids.
 */
function buildBoard(config: FretboardConfig, tuning: Tuning, options: BoardOptions = {}): HTMLElement {
  const session = options.session === true
  const marked = new Map<string, Position>()
  for (const p of positions(config, tuning)) marked.set(positionId(p.string, p.fret), p)
  const span = regionFrets(config, tuning)

  const first = options.from ?? 0
  const last = options.to ?? MAX_FRET
  const frets = Array.from({length: last - first + 1}, (_, i) => first + i)
  if (config.mirrored) frets.reverse()

  const board = el("div", {
    class: session ? "fretboard fretboard--session" : "fretboard fretboard--editor",
    "data-mirrored": String(config.mirrored),
    // The layer style of the scale notes applies only while a chord is drawn over them (R-14).
    "data-chord-highlight": String(Array.from(marked.values()).some((p) => p.kind === "chord")),
  })
  stringNames(tuning).forEach((name, index) => {
    const string = index + 1
    const row = el("div", {class: "fb-row", "data-string": String(string)})
    if (!config.strings[index]) row.dataset.off = "true"
    const label = el("span", {class: "fb-string-name"}, name)
    const cells = frets.map((fret) => {
      const key = positionId(string, fret)
      const cell = el("div", {class: "fb-cell", "data-fret": String(fret)})
      const p = marked.get(key)
      if (!session) {
        cell.id = key
        cell.setAttribute("role", "img")
        const outside = fret < span.from || fret > span.to
        cell.setAttribute(
          "aria-label",
          outside
            ? t("fretboard.position_outside", {string: stringNames(tuning)[string - 1], fret})
            : positionName(tuning, string, fret, p),
        )
        if (outside) cell.dataset.outside = "true"
        if (options.focus?.string === string && options.focus.fret === fret) cell.dataset.focused = "true"
      }
      if (p) {
        cell.dataset.kind = p.kind
        cell.dataset.family = p.family
        cell.dataset.highlighted = String(p.highlighted)
        if (p.mark) cell.dataset.mark = p.mark
        cell.append(setMusicText(el("span", {class: "fb-note"}), positionText(config, p)))
      }
      return cell
    })
    row.append(label, ...cells)
    board.append(row)
  })

  const numbers = el("div", {class: "fb-row fb-numbers", "aria-hidden": "true"})
  numbers.append(el("span", {class: "fb-string-name"}))
  for (const fret of frets) {
    numbers.append(el("span", {class: "fb-number"}, session || NUMBERED.has(fret) ? String(fret) : ""))
  }
  board.append(numbers)
  return board
}

export const renderBoard = (config: FretboardConfig, tuning: Tuning, focus?: Focus): HTMLElement =>
  buildBoard(config, tuning, {focus})

/** The legend key of a position: its highlighted family, or the plain note / scale layer. */
function legendKey(p: Position): string {
  if (p.mark) return p.mark
  if (p.highlighted) return p.family
  return p.kind === "chord" ? "note" : "scale_layer"
}

const LEGEND_ORDER = ["root", "third", "fifth", "seventh", "other", "note", "scale_layer"]
const MANUAL_LEGEND_ORDER: readonly MarkType[] = ["root", "third", "fifth", "seventh", "highlight", "note"]

/** The mark types present in the diagram, each as a swatch and a word (never color alone). */
export function renderLegend(config: FretboardConfig, tuning: Tuning, id = "fretboard-legend"): HTMLElement {
  const present = new Set(positions(config, tuning).map(legendKey))
  const legend = el("ul", {id, class: "fb-legend", "aria-label": t("fretboard.legend.title")})
  if (config.mode === "manual") {
    for (const type of MANUAL_LEGEND_ORDER.filter((k) => present.has(k))) {
      const item = el("li", {class: "fb-legend-item"})
      const swatch = el("span", {class: "fb-legend-swatch", "aria-hidden": "true"})
      swatch.dataset.mark = type
      item.append(swatch, el("span", {}, t(`fretboard.manual.mark.${type}`)))
      legend.append(item)
    }
    return legend
  }
  for (const key of LEGEND_ORDER.filter((k) => present.has(k))) {
    const item = el("li", {class: "fb-legend-item"})
    const swatch = el("span", {class: "fb-legend-swatch", "aria-hidden": "true"})
    if (key === "note" || key === "scale_layer") {
      swatch.dataset.kind = key === "note" ? "chord" : "scale"
      swatch.dataset.highlighted = "false"
    } else {
      swatch.dataset.family = key
      swatch.dataset.highlighted = "true"
    }
    item.append(swatch, el("span", {}, t(`fretboard.legend.${key}`)))
    legend.append(item)
  }
  return legend
}

/**
 * The read-only session diagram (contracts/practice-payload.md § 3): the cropped neck as an
 * image with an accessible name, the legend and the "Frets {from}–{to}" caption; `null` when
 * there is nothing to show.
 */
export function renderSession(config: FretboardConfig, tuning: Tuning): HTMLElement | null {
  const ps = positions(config, tuning)
  const window = crop(ps)
  if (!window) return null
  const wrap = el("div", {class: "fb-session"})
  const board = buildBoard(config, tuning, {session: true, ...window})
  board.id = "practice-fretboard"
  board.setAttribute("role", "img")
  board.setAttribute("aria-label", t("fretboard.diagram", {name: diagramName(config, t), from: window.from, to: window.to, count: ps.length}))
  wrap.append(
    board,
    el("p", {id: "practice-fretboard-name", class: "fb-frets"}, tn("fretboard.session_name", ps.length, {name: diagramName(config, t)})),
    renderLegend(config, tuning, "practice-fretboard-legend"),
    el("p", {id: "practice-fretboard-frets", class: "fb-frets"}, t("fretboard.frets", {from: window.from, to: window.to})),
  )
  return wrap
}

/** The short word inside an included cell: "acorde", "escala" or "incluído". */
const cellKey = (kind: string): string =>
  kind === "chord" ? "fretboard.degrees.cell_chord" : kind === "scale" ? "fretboard.degrees.cell_scale" : "fretboard.degrees.state_extra"

/** Reason names a disabled grid button carries, so no state is told by color alone. */
const stateKey = (kind: string): string =>
  kind === "chord" ? "fretboard.degrees.state_chord" : kind === "scale" ? "fretboard.degrees.state_scale" : "fretboard.degrees.state_extra"

function gridButton(id: string, action: string, interval: number, text: string): HTMLButtonElement {
  const b = el("button", {type: "button", id, class: "degree-cell", "data-action": action, "aria-pressed": "false"}, text)
  b.dataset.interval = String(interval)
  return b
}

/**
 * The twelve-interval grid (rows Degree / Show / Highlight). Base intervals are always shown,
 * the root is always highlighted and hidden intervals cannot be highlighted.
 */
export function renderDegrees(config: FretboardConfig, quick?: HTMLElement): HTMLElement {
  const kinds = base(config)
  const shown = new Set(shownIntervals(config))
  const highlights = new Set([0, ...config.highlights])
  const intervals = Array.from({length: 12}, (_, i) => i)

  const grid = el("div", {class: "degree-grid"})
  const row = (name: string, text: string) => {
    const node = el("div", {class: `degree-row degree-row--${name}`, "data-row": name})
    node.append(el("span", {class: "degree-row-label"}, text))
    grid.append(node)
    return node
  }
  const degreeRow = row("degree", t("fretboard.degrees.degree"))
  const showRow = row("show", t("fretboard.degrees.show"))
  const highlightRow = row("highlight", t("fretboard.degrees.highlight"))

  for (const i of intervals) {
    const label = intervalLabel(config, i)
    const kind = kinds.get(i) ?? (shown.has(i) ? "extra" : null)
    degreeRow.append(setMusicText(el("span", {class: "degree-label", "data-interval": String(i)}), label))

    // Included degrees read as a filled cell with a short word; addable ones as a quiet "+" (#52).
    const show = gridButton(`degree-show-${i}`, "show", i, kind === null ? "+" : t(cellKey(kind)))
    show.dataset.state = kind ?? "off"
    if (kinds.has(i)) {
      show.disabled = true
      show.setAttribute("aria-pressed", "true")
      show.setAttribute("aria-label", `${label}, ${t(stateKey(kind as string))} (${t("fretboard.degrees.always_shown")})`)
    } else {
      show.setAttribute("aria-pressed", String(shown.has(i)))
      show.setAttribute("aria-label", `${label}, ${t("fretboard.degrees.show")}`)
    }
    showRow.append(show)

    const hl = gridButton(`degree-highlight-${i}`, "highlight", i, "")
    const swatch = el("span", {class: "degree-swatch", "data-family": family(label), "aria-hidden": "true"})
    swatch.dataset.on = String(highlights.has(i))
    hl.append(swatch)
    hl.setAttribute("aria-pressed", String(highlights.has(i)))
    if (i === 0) {
      hl.disabled = true
      hl.setAttribute("aria-label", `${label}, ${t("fretboard.degrees.always_highlighted")}`)
    } else if (!shown.has(i)) {
      hl.disabled = true
      hl.setAttribute("aria-label", `${label}, ${t("fretboard.degrees.not_shown")}`)
    } else {
      hl.setAttribute("aria-label", `${label}, ${t("fretboard.degrees.highlight")}`)
    }
    highlightRow.append(hl)
  }

  const box = el("div", {class: "degree-scroll"})
  box.append(grid)
  const well = el("div", {id: "fretboard-degrees", class: "degree-well"})
  well.append(el("p", {class: "degree-title"}, t("fretboard.degrees.title")), el("p", {class: "degree-intro"}, t("fretboard.degrees.intro")))
  // The shortcut chips sit inside the box, above the grid (#52).
  if (quick) well.append(quick)
  well.append(box)
  return well
}

/** Shortcut chips; "Add and highlight the 7th" replaces "Highlight 7ths" when no seventh is shown. */
export function renderQuick(state: FretboardState): HTMLElement {
  const group = el("div", {id: "fretboard-quick", class: "fb-chips", role: "group", "aria-label": t("fretboard.degrees.highlight")})
  const chip = (id: string, key: string, action: string, enabled: boolean) => {
    const b = el("button", {type: "button", id: `quick-${id}`, class: "fb-chip degree-quick", "data-action": action}, t(`fretboard.quick.${key}`))
    b.disabled = !enabled
    group.append(b)
  }
  chip("thirds", "thirds", "thirds", canHighlightFamily(state, "third"))
  chip("fifths", "fifths", "fifths", canHighlightFamily(state, "fifth"))
  if (canAddSeventh(state)) chip("add-seventh", "add_seventh", "add-seventh", true)
  else chip("sevenths", "sevenths", "sevenths", canHighlightFamily(state, "seventh"))
  chip("all", "all", "all", true)
  chip("reset", "reset", "reset", true)
  return group
}

const REGION_KINDS = ["whole", "frets", "caged", "nps"] as const

function fretStepper(which: "from" | "to", config: FretboardConfig): HTMLElement {
  const id = `fretboard-fret-${which}`
  const value = config.region[which]
  const label = t(`fretboard.region.${which}`)
  // The same large stepper as Duração and Andamento (#52): a well, round − / + and a big value.
  const well = el("div", {id, class: "fb-stepper stepper well"})
  const inputId = `${id}-input`
  const step = (suffix: "dec" | "inc", symbol: string, atBound: boolean, boundKey: string) => {
    const b = el("button", {type: "button", id: `${id}-${suffix}`, class: "fb-step icon-button-circular", "data-action": suffix}, symbol)
    b.setAttribute("aria-label", atBound ? t(boundKey, {which: label}) : t(`fretboard.region.${suffix}`, {which: label}))
    b.disabled = atBound
    return b
  }
  const input = el("input", {
    type: "number",
    id: inputId,
    class: "fb-step-input stepper-input",
    inputmode: "numeric",
    min: "0",
    max: String(MAX_FRET),
    step: "1",
  })
  input.value = String(value)
  const row = el("div", {class: "stepper-row"})
  row.append(step("dec", "−", value <= 0, "fretboard.region.at_min"), input, step("inc", "+", value >= MAX_FRET, "fretboard.region.at_max"))
  well.append(el("label", {for: inputId, class: "field-label"}, label), row)
  return well
}

/** Previous / next position with the current one between them; disabled at the ends. */
function positionStepper(config: FretboardConfig): HTMLElement {
  const count = npsPositionCount(config)
  const position = config.region.position
  const well = el("div", {id: "fretboard-position", class: "fb-stepper fb-stepper--position"})
  const step = (suffix: "dec" | "inc", symbol: string, atBound: boolean, boundKey: string, key: string) => {
    const b = el("button", {type: "button", id: `fretboard-position-${suffix}`, class: "fb-step", "data-action": suffix}, symbol)
    b.setAttribute("aria-label", t(atBound ? boundKey : key))
    b.disabled = atBound
    return b
  }
  const value = el("span", {id: "fretboard-position-value", class: "fb-position-value"}, t("fretboard.region.position", {position, count}))
  well.append(
    step("dec", "−", position <= 1, "fretboard.region.position_first", "fretboard.region.position_prev"),
    value,
    step("inc", "+", position >= count, "fretboard.region.position_last", "fretboard.region.position_next"),
  )
  return well
}

/** The region controls: the kind group and, for Fret range, the two fret steppers. */
export function renderRegion(config: FretboardConfig): HTMLElement {
  const box = el("div", {id: "fretboard-region-controls", class: "fb-region"})
  const title = el("span", {id: "fretboard-region-label", class: "fb-field-label"}, t("fretboard.region.title"))
  const group = el("div", {id: "fretboard-region", class: "segmented fb-segmented", role: "group", "aria-labelledby": title.id})
  let unavailable: string | null = null
  for (const kind of REGION_KINDS) {
    const b = el("button", {type: "button", id: `fretboard-region-${kind}`, class: "segmented-option", "data-value": kind}, t(`fretboard.region.kind.${kind}`))
    b.setAttribute("aria-pressed", String(config.region.kind === kind))
    if (kind === "nps") {
      if (npsAvailable(config)) b.textContent = tn("fretboard.region.nps_count", npsPerString(config))
      else {
        const reason = config.mode === "scale" ? "blues" : config.mode
        b.setAttribute("aria-disabled", "true")
        b.setAttribute("aria-label", t(`fretboard.region.unavailable.${reason}`))
        unavailable = t(`fretboard.region.unavailable.${reason}`)
      }
    }
    group.append(b)
  }
  box.append(title, group)
  // The disabled option says why, in words beside the control (#52).
  if (unavailable) box.append(el("p", {id: "fretboard-region-unavailable", class: "field-hint fb-region-unavailable"}, `${unavailable}.`))
  if (config.region.kind === "caged") {
    const chips = el("div", {id: "fretboard-shape", class: "fb-chips", role: "group", "aria-label": t("fretboard.region.shape_title")})
    for (const shape of SHAPES) {
      const b = el("button", {type: "button", id: `fretboard-shape-${shape}`, class: "fb-chip fb-shape", "data-value": shape}, shape)
      b.setAttribute("aria-label", t("fretboard.region.shape", {shape}))
      b.setAttribute("aria-pressed", String(config.region.shape === shape))
      chips.append(b)
    }
    box.append(chips)
  }
  if (config.region.kind === "nps") box.append(positionStepper(config))
  if (config.region.kind === "frets") {
    const steppers = el("div", {class: "fb-steppers"})
    steppers.append(fretStepper("from", config), fretStepper("to", config))
    box.append(steppers)
  }
  return box
}

/**
 * The Manual toolbar (contracts/ui-manual.md § 1): the mark-type group, the instruction and the
 * announcer. Built once; the editor updates the pressed button and the announcement.
 */
export function renderManual(mark: MarkType): HTMLElement {
  const box = el("div", {id: "fretboard-manual", class: "fb-manual"})
  const group = el("div", {id: "fretboard-marks", class: "fb-chips", role: "group", "aria-label": t("fretboard.manual.marks_title")})
  for (const type of MARK_TYPES) {
    const b = el("button", {type: "button", id: `fretboard-mark-${type}`, class: "fb-chip fb-mark-button", "data-value": type})
    b.setAttribute("aria-pressed", String(type === mark))
    const swatch = el("span", {class: "fb-legend-swatch", "aria-hidden": "true"})
    swatch.dataset.mark = type
    b.append(swatch, el("span", {}, t(`fretboard.manual.mark.${type}`)))
    group.append(b)
  }
  const nameLabel = el("label", {for: "fretboard-name", class: "fb-field-label"}, t("fretboard.manual.name_label"))
  const nameInput = el("input", {
    id: "fretboard-name",
    type: "text",
    class: "fb-select fb-name-input",
    autocomplete: "off",
    placeholder: t("fretboard.manual.name_placeholder"),
  })
  const nameField = el("div", {class: "fb-field"})
  nameField.append(nameLabel, nameInput)
  const start = el("button", {type: "button", id: "fretboard-start", class: "fb-chip fb-start"}, t("fretboard.manual.start"))
  const hint = el("p", {id: "fretboard-start-hint", class: "fb-field-label"}, t("fretboard.manual.start_unavailable"))
  const startField = el("div", {class: "fb-field"})
  startField.append(start, hint)
  const clear = el("button", {type: "button", id: "fretboard-clear", class: "fb-chip fb-clear"}, t("fretboard.manual.clear"))
  box.append(
    nameField,
    startField,
    renderStartDialog(),
    group,
    clear,
    el("p", {id: "fretboard-manual-help", class: "fb-field-label"}, t("fretboard.manual.help")),
    el("p", {id: "fretboard-manual-announce", class: "fb-manual-announce", role: "status"}),
  )
  return box
}

/** Re-reads the catalog text of a Manual toolbar built by `renderManual`; state and listeners stay. */
export function relabelManual(box: HTMLElement): void {
  const text = (selector: string, key: string) => {
    const node = box.querySelector<HTMLElement>(selector)
    if (node) node.textContent = t(key)
  }
  box.querySelector("#fretboard-marks")?.setAttribute("aria-label", t("fretboard.manual.marks_title"))
  for (const type of MARK_TYPES) text(`#fretboard-mark-${type} > span:not([aria-hidden])`, `fretboard.manual.mark.${type}`)
  text('label[for="fretboard-name"]', "fretboard.manual.name_label")
  box.querySelector("#fretboard-name")?.setAttribute("placeholder", t("fretboard.manual.name_placeholder"))
  text("#fretboard-start", "fretboard.manual.start")
  text("#fretboard-start-hint", "fretboard.manual.start_unavailable")
  text("#fretboard-clear", "fretboard.manual.clear")
  text("#fretboard-manual-help", "fretboard.manual.help")
  text("#fretboard-start-confirm", "fretboard.manual.confirm")
  text("#fretboard-start-cancel", "fretboard.manual.cancel")
}

/** The confirmation of Start when marks exist; the editor fills the message and opens it. */
function renderStartDialog(): HTMLElement {
  const dialog = el("dialog", {id: "fretboard-start-dialog", class: "confirm-dialog", "aria-labelledby": "fretboard-start-dialog-body"})
  const actions = el("div", {class: "confirm-dialog-actions"})
  actions.append(
    el("button", {type: "button", id: "fretboard-start-confirm", class: "fb-chip"}, t("fretboard.manual.confirm")),
    el("button", {type: "button", id: "fretboard-start-cancel", class: "fb-chip"}, t("fretboard.manual.cancel")),
  )
  dialog.append(el("p", {id: "fretboard-start-dialog-body", class: "confirm-dialog-text"}), actions)
  return dialog
}

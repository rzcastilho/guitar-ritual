// Pure view builders of the fretboard (docs/system-design/03-domain-components.md § 11):
// each takes plain state and returns an HTMLElement. Text is set through `textContent`.

import {t, tn} from "../i18n/catalog"
import {
  base,
  crop,
  diagramName,
  family,
  intervalLabel,
  MAX_FRET,
  noteKey,
  positions,
  stringNames,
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

/** Text inside a note: the interval label or the note name. */
export function positionText(config: FretboardConfig, p: Position): string {
  return config.label === "note" ? t(noteKey(p.pitch)) : p.label
}

/** The spoken name of a position: "String B, fret 13, C, third" or "…, empty". */
export function positionName(tuning: Tuning, string: number, fret: number, p?: Position): string {
  const name = stringNames(tuning)[string - 1]
  if (!p) return t("fretboard.position_empty", {string: name, fret})
  const note = t(noteKey(p.pitch))
  return t("fretboard.position", {string: name, fret, name: `${note}, ${t(`fretboard.family.${p.family}`)}`})
}

/** "In the session it shows as: {name} · {count} notes", or the empty variant. */
export function statusText(config: FretboardConfig, tuning: Tuning): string {
  const count = positions(config, tuning).length
  if (count === 0) return t("fretboard.preview_empty")
  return tn("fretboard.preview", count, {name: diagramName(config, t)})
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

  const first = options.from ?? 0
  const last = options.to ?? MAX_FRET
  const frets = Array.from({length: last - first + 1}, (_, i) => first + i)
  if (config.mirrored) frets.reverse()

  const board = el("div", {
    class: session ? "fretboard fretboard--session" : "fretboard fretboard--editor",
    "data-mirrored": String(config.mirrored),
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
        cell.setAttribute("aria-label", positionName(tuning, string, fret, p))
        if (options.focus?.string === string && options.focus.fret === fret) cell.dataset.focused = "true"
      }
      if (p) {
        cell.dataset.kind = p.kind
        cell.dataset.family = p.family
        cell.dataset.highlighted = String(p.highlighted)
        cell.append(el("span", {class: "fb-note"}, positionText(config, p)))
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
  if (p.highlighted) return p.family
  return p.kind === "chord" ? "note" : "scale_layer"
}

const LEGEND_ORDER = ["root", "third", "fifth", "seventh", "other", "note", "scale_layer"]

/** The mark types present in the diagram, each as a swatch and a word (never color alone). */
export function renderLegend(config: FretboardConfig, tuning: Tuning, id = "fretboard-legend"): HTMLElement {
  const present = new Set(positions(config, tuning).map(legendKey))
  const legend = el("ul", {id, class: "fb-legend", "aria-label": t("fretboard.legend.title")})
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
    renderLegend(config, tuning, "practice-fretboard-legend"),
    el("p", {id: "practice-fretboard-frets", class: "fb-frets"}, t("fretboard.frets", {from: window.from, to: window.to})),
  )
  return wrap
}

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
export function renderDegrees(config: FretboardConfig): HTMLElement {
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
    degreeRow.append(el("span", {class: "degree-label", "data-interval": String(i)}, label))

    const show = gridButton(`degree-show-${i}`, "show", i, kind === null ? "+" : t(stateKey(kind)))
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
  well.append(el("p", {class: "degree-title"}, t("fretboard.degrees.title")), el("p", {class: "degree-intro"}, t("fretboard.degrees.intro")), box)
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

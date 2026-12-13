// Pure view builders of the chord box (03 § 28.2): strings vertical (6th on the left), frets
// top to bottom. Columns are percentages and rows are points, so the box scales in width
// while its rows keep their height. Text goes through `textContent`; no data colour is used.

import {t} from "../i18n/catalog"
import {formatOrdinal} from "../i18n/format"
import {chordAlt} from "./alt"
import {isFretted, realFret, ROWS, STRING_COUNT, stringNumber, type Barre, type Chord, type StringState} from "./model"

export type BoxSize = "small" | "session" | "editor"

type Geometry = {width: number; row: number; note: number; markers: number; font: number}

/** Widths are caps (editor: fluid up to 300); rows and notes follow the size table. */
export const GEOMETRY: Record<BoxSize, Geometry> = {
  small: {width: 150, row: 30, note: 22, markers: 22, font: 12},
  session: {width: 190, row: 38, note: 26, markers: 24, font: 12},
  editor: {width: 300, row: 44, note: 28, markers: 44, font: 14},
}

const SVG_NS = "http://www.w3.org/2000/svg"

function svgEl<K extends keyof SVGElementTagNameMap>(tag: K, attrs: Record<string, string | number> = {}, text?: string): SVGElementTagNameMap[K] {
  const node = document.createElementNS(SVG_NS, tag)
  for (const [name, value] of Object.entries(attrs)) node.setAttribute(name, String(value))
  if (text !== undefined) node.textContent = text
  return node
}

function html<K extends keyof HTMLElementTagNameMap>(tag: K, attrs: Record<string, string> = {}, text?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag)
  for (const [name, value] of Object.entries(attrs)) node.setAttribute(name, value)
  if (text !== undefined) node.textContent = text
  return node
}

/** Centre of a string column, as a percentage of the box width. */
const pct = (index: number): string => `${((index + 0.5) / STRING_COUNT) * 100}%`

/** Index (0 = 6th) where a barre starts; `from` is the real string number. */
const barreIndex = (barre: Barre): number => STRING_COUNT - barre.from

type Shape = {starting_fret: number; strings: StringState[]; barre: Barre | null}

/**
 * The drawing: fret lines, strings, nut, barre, notes and (unless the caller draws them as
 * buttons) the open/muted markers. Always `aria-hidden`.
 */
export function drawGrid(shape: Shape, size: BoxSize, opts: {markers?: boolean; ringed?: number | null} = {}): SVGSVGElement {
  const g = GEOMETRY[size]
  const top = g.markers
  const height = top + ROWS * g.row + 3
  const svg = svgEl("svg", {class: "chord-box__svg", width: "100%", height, "aria-hidden": "true", focusable: "false"})

  const first = shape.starting_fret === 1
  for (let k = 0; k <= ROWS; k++) {
    const y = top + k * g.row
    const nut = k === 0 && first
    svg.append(
      svgEl("line", {
        class: nut ? "chord-box__nut" : "chord-box__fret",
        x1: pct(0),
        x2: pct(STRING_COUNT - 1),
        y1: y,
        y2: y,
      }),
    )
  }
  for (let i = 0; i < STRING_COUNT; i++) {
    svg.append(svgEl("line", {class: "chord-box__string", x1: pct(i), x2: pct(i), y1: top, y2: top + ROWS * g.row}))
  }

  const rowY = (row: number) => top + (row - 0.5) * g.row
  if (shape.barre) {
    const h = Math.round(g.note * 0.62)
    const start = barreIndex(shape.barre)
    svg.append(
      svgEl("rect", {
        class: "chord-box__barre",
        x: pct(start),
        y: rowY(shape.barre.row) - h / 2,
        width: `${((STRING_COUNT - 1 - start) / STRING_COUNT) * 100}%`,
        height: h,
        rx: h / 2,
      }),
    )
  }

  shape.strings.forEach((s, i) => {
    if (isFretted(s)) {
      const y = rowY(s.row)
      if (opts.ringed === i) svg.append(svgEl("circle", {class: "chord-box__ring", cx: pct(i), cy: y, r: g.note / 2 + 3}))
      svg.append(svgEl("circle", {class: "chord-box__note", cx: pct(i), cy: y, r: g.note / 2}))
      if (s.finger) {
        svg.append(
          svgEl(
            "text",
            {class: "chord-box__finger", x: pct(i), y, "text-anchor": "middle", "dominant-baseline": "central", "font-size": Math.round(g.note * 0.55)},
            String(s.finger),
          ),
        )
      }
    } else if (opts.markers !== false) {
      svg.append(
        svgEl(
          "text",
          {class: "chord-box__marker", x: pct(i), y: top / 2, "text-anchor": "middle", "dominant-baseline": "central", "font-size": g.font + 2},
          s.state === "muted" ? "×" : "○",
        ),
      )
    }
  })
  return svg
}

/** "first position" or "from fret 5". */
export function captionText(startingFret: number): string {
  return startingFret > 1 ? t("editor.chords.caption.from", {fret: startingFret}) : t("editor.chords.caption.first")
}

/** One read-only chord box: a single `role="img"` figure with the full text alternative. */
export function renderChordBox(chord: Chord, size: Exclude<BoxSize, "editor"> = "session"): HTMLElement {
  const box = html("figure", {class: `chord-box chord-box--${size}`, role: "img", "aria-label": chordAlt(chord)})
  box.append(
    html("div", {class: "chord-box__name", "aria-hidden": "true"}, chord.name),
    drawGrid(chord, size),
    html("div", {class: "chord-box__caption", "aria-hidden": "true"}, captionText(chord.starting_fret)),
  )
  return box
}

/** The wrapping row of boxes (session and read-only template views). */
export function renderChordRow(chords: Chord[], size: Exclude<BoxSize, "editor"> = "session"): HTMLElement {
  const row = html("div", {class: `chord-row chord-row--${size}`})
  row.append(...chords.map((c) => renderChordBox(c, size)))
  return row
}

export type EditorDraft = {name: string; startingFret: number; strings: StringState[]; barre: Barre | null; selected: number | null}

export type EditorHandlers = {
  marker: (index: number) => void
  cell: (index: number, row: number) => void
}

/** The interactive box of the editor: the drawing under a grid of native 44-point buttons. */
export function renderEditorBox(draft: EditorDraft, handlers: EditorHandlers): HTMLElement {
  const shape: Shape = {starting_fret: draft.startingFret, strings: draft.strings, barre: draft.barre}
  const box = html("div", {id: "chord-box", class: "chord-box chord-box--editor"})
  const stage = html("div", {class: "chord-box__stage"})
  const overlay = html("div", {class: "chord-box__overlay"})

  draft.strings.forEach((s, i) => {
    const string = formatOrdinal(stringNumber(i))
    const kind = s.state === "fretted" ? "fretted" : s.state
    const marker = html(
      "button",
      {
        type: "button",
        id: `chord-marker-${stringNumber(i)}`,
        class: "chord-box__button chord-box__button--marker",
        "aria-pressed": String(s.state === "muted"),
        "aria-label": t(`editor.chords.string.${kind}`, {string}),
        "data-state": s.state,
      },
      s.state === "muted" ? "×" : s.state === "open" ? "○" : "·",
    )
    marker.addEventListener("click", () => handlers.marker(i))
    overlay.append(marker)
  })
  for (let row = 1; row <= ROWS; row++) {
    draft.strings.forEach((s, i) => {
      const marked = isFretted(s) && s.row === row
      const string = formatOrdinal(stringNumber(i))
      const fret = realFret(draft.startingFret, row)
      const cell = html("button", {
        type: "button",
        id: `chord-cell-${stringNumber(i)}-${row}`,
        class: "chord-box__button chord-box__button--cell",
        "aria-pressed": String(marked),
        "aria-label": t(marked ? "editor.chords.cell.marked" : "editor.chords.cell", {string, fret}),
      })
      cell.addEventListener("click", () => handlers.cell(i, row))
      overlay.append(cell)
    })
  }

  stage.append(drawGrid(shape, "editor", {markers: false, ringed: draft.selected}), overlay)
  box.append(
    html("div", {class: "chord-box__name"}, draft.name.trim() || "\u2013"),
    stage,
    html("div", {class: "chord-box__caption"}, `${captionText(draft.startingFret)} · ${t("editor.chords.caption.orientation")}`),
  )
  return box
}

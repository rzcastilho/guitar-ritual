// Read-only tablature and diagram of a template (contracts/ui-material-views.md § 1). The host
// is `phx-update="ignore"` and carries the payload in `data-tablatures` (with `data-tuning`), `data-chords` (with `data-chord-label-mode`) or `data-fretboard`.
// A render error leaves one plain line from the catalog: material never blocks the page.

import {renderChordRow} from "./chords/view"
import type {Chord} from "./chords/model"
import {renderSession} from "./fretboard/view"
import {fromPayload, type FretboardPayload} from "./fretboard/model"
import {t} from "./i18n/catalog"
import {renderReadOnly} from "./tablature/staff"
import {renderSwitcher} from "./tablature/switcher"
import type {Variation} from "./tablature/model"
import {TUNINGS, type Tuning} from "./music/theory"

// One tablature: the staff alone. Two or more: the switcher above it, opening on the first and
// keeping no selection between visits (FR-011).
function renderTablatures(host: HTMLElement, payload: string, tuningName: string | undefined): void {
  const tablatures = JSON.parse(payload) as Variation[]
  if (!Array.isArray(tablatures) || tablatures.length === 0) throw new Error("no tablatures")
  const tuning: Tuning = TUNINGS.find(name => name === tuningName) ?? "standard"
  const staff = (index: number) => renderReadOnly({...tablatures[index]!, tuning}, "session")
  let figure = staff(0)
  if (tablatures.length === 1) {
    host.replaceChildren(figure)
    return
  }
  const switcher = renderSwitcher({
    idPrefix: "template-tablature",
    labels: tablatures.map(tab => tab.label ?? ""),
    selected: 0,
    controls: figure.id,
    onSelect: index => {
      try {
        const drawn = staff(index)
        figure.replaceWith(drawn)
        figure = drawn
      } catch {
        /* the previous staff stays */
      }
    },
  })
  host.replaceChildren(switcher.el, switcher.announce, figure)
}

/** Draws the payload of `host`, or the "unavailable" line when it cannot be drawn. */
export function renderMaterial(host: HTMLElement): void {
  try {
    if (host.dataset.tablatures) {
      renderTablatures(host, host.dataset.tablatures, host.dataset.tuning)
    } else if (host.dataset.chords) {
      const chords = JSON.parse(host.dataset.chords) as Chord[]
      if (!Array.isArray(chords) || chords.length === 0) throw new Error("no chords")
      host.replaceChildren(renderChordRow(chords, "session", host.dataset.chordLabelMode === "intervals" ? "intervals" : "notes"))
    } else if (host.dataset.fretboard) {
      const state = fromPayload(JSON.parse(host.dataset.fretboard) as FretboardPayload)
      const view = state.config ? renderSession(state.config, state.tuning) : null
      if (!view) throw new Error("empty diagram")
      // The diagram scrolls sideways at narrow widths, so it takes keyboard focus.
      view.tabIndex = 0
      view.setAttribute("role", "region")
      view.setAttribute("aria-label", view.querySelector("[role=img]")?.getAttribute("aria-label") ?? "")
      host.replaceChildren(view)
    }
  } catch {
    const line = document.createElement("p")
    line.className = "material-unavailable muted"
    line.textContent = t("material.unavailable")
    host.replaceChildren(line)
  }
}

export const MaterialView = {
  mounted(this: {el: HTMLElement}) {
    renderMaterial(this.el)
  },
}

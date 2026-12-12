// Read-only tablature and diagram of a template (contracts/ui-material-views.md § 1). The host
// is `phx-update="ignore"` and carries the payload in `data-tablature` or `data-fretboard`.
// A render error leaves one plain line from the catalog: material never blocks the page.

import {renderSession} from "./fretboard/view"
import {fromPayload, type FretboardPayload} from "./fretboard/model"
import {t} from "./i18n/catalog"
import {renderReadOnly} from "./tablature/staff"
import type {Tablature} from "./tablature/model"

/** Draws the payload of `host`, or the "unavailable" line when it cannot be drawn. */
export function renderMaterial(host: HTMLElement): void {
  try {
    if (host.dataset.tablature) {
      const tab = JSON.parse(host.dataset.tablature) as Tablature
      host.replaceChildren(renderReadOnly(tab, "session"))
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

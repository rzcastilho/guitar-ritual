// Pro tools on the device (feature 069, contracts/client-capabilities.md).
//
// The server derives `locked_tools` from `Fretmonk.Entitlements` and hands it to the device
// (`data-locked-tools`, or `locked_tools` in the kept week). This module reads that list, marks a
// locked control with the Pro tag and explains the tool inline. It holds the capability names it
// explains and the `pro.explain.<capability>` text keys, never a table of which tier has which
// capability (FR-001), and it never touches the metronome, timer, players, recorder, Note Reader or
// `feature_use.ts` (FR-003, FR-023): choosing a Pro tool is not use of it.

import {onLanguageChanged, t} from "./i18n/catalog"

export type Capability = string

/** The Pro tools that have an explanation, by the control that stands for each (R-06). */
export const CONTROL_CAPABILITY = {
  "metronome-mode": "speed_trainer",
  "clip-speed": "clip_speed",
  "audio-speed": "audio_speed",
  "note-reader": "note_reader",
  "block-note-reader": "note_reader",
  "audio-add": "add_backing_audio",
  "region-frets": "edit_fretboard_regions",
  "region-caged": "edit_caged",
  "drawing-manual": "edit_drawings",
} as const

const EXPLANATION_ID = "pro-explanation"
const CLOSE_ID = "pro-explanation-close"

/** The row an explanation follows: the nearest `[data-pro-row]`, else the anchor itself. */
const ROW_SELECTOR = "[data-pro-row]"

/** Reads the list the server delivered. Anything but an array of strings is "nothing locked" (FR-018). */
export function parseLockedTools(raw: unknown): ReadonlySet<Capability> {
  let value = raw
  if (typeof raw === "string") {
    try {
      value = JSON.parse(raw)
    } catch {
      return new Set()
    }
  }
  if (!Array.isArray(value)) return new Set()
  return new Set(value.filter((item): item is string => typeof item === "string" && item !== ""))
}

export function isLocked(locked: ReadonlySet<Capability>, cap: Capability): boolean {
  return locked.has(cap)
}

/** The Pro mark (Tag of `02-components.md` §8): text, never colour alone. */
export function proTag(id: string): HTMLElement {
  watchLanguage()
  const tag = document.createElement("span")
  tag.id = id
  tag.className = "tag"
  tag.dataset.proTag = ""
  tag.textContent = t("pro.tag")
  return tag
}

let watching = false

// A language switch rewrites every Pro tag and the open explanation in the new language, in place.
function watchLanguage(): void {
  if (watching) return
  watching = true
  onLanguageChanged(() => {
    for (const tag of document.querySelectorAll<HTMLElement>("[data-pro-tag]")) tag.textContent = t("pro.tag")
    const well = document.getElementById(EXPLANATION_ID)
    const cap = well?.dataset.capability
    if (!well || !cap) return
    const lead = well.querySelector(".notice-title")
    const text = well.querySelector(".notice-body")
    if (lead && text) {
      lead.textContent = t("pro.explain.lead")
      text.replaceChildren(lead, " ", t(`pro.explain.${cap}`))
    }
    document.getElementById(CLOSE_ID)?.setAttribute("aria-label", t("pro.close"))
  })
}

let removeListeners: (() => void) | null = null

/**
 * Opens the explanation of `cap` in the flow right after the anchor's row. At most one is open: a
 * second call closes the first. Focus stays on the anchor and nothing is trapped.
 */
export function openExplanation(anchor: HTMLElement, cap: Capability): void {
  closeExplanation()
  watchLanguage()

  const well = document.createElement("div")
  well.id = EXPLANATION_ID
  well.className = "notice notice-info"
  well.setAttribute("role", "status")
  well.dataset.capability = cap

  const text = document.createElement("p")
  text.className = "notice-body"
  const lead = document.createElement("strong")
  lead.className = "notice-title"
  lead.textContent = t("pro.explain.lead")
  text.append(lead, " ", t(`pro.explain.${cap}`))

  const close = document.createElement("button")
  close.type = "button"
  close.id = CLOSE_ID
  close.className = "pro-explanation-close"
  close.setAttribute("aria-label", t("pro.close"))
  const mark = document.createElement("span")
  mark.setAttribute("aria-hidden", "true")
  mark.textContent = "×"
  close.append(mark)
  close.addEventListener("click", () => closeExplanation())

  well.append(text, close)
  const row = anchor.closest<HTMLElement>(ROW_SELECTOR) ?? anchor
  row.after(well)

  // Capture phase: the click that opened it has already passed the document, so only a later
  // activation of another control closes it.
  // Escape belongs to the open explanation: stopping it here keeps the account menu's window-level
  // Escape (which focuses its trigger) from taking focus off the control that opened it.
  const onKey = (event: KeyboardEvent) => {
    if (event.key !== "Escape") return
    event.stopPropagation()
    closeExplanation()
  }
  const onActivate = (event: Event) => {
    if (event.target instanceof Node && well.contains(event.target)) return
    closeExplanation()
  }
  document.addEventListener("keydown", onKey)
  document.addEventListener("click", onActivate, true)
  removeListeners = () => {
    document.removeEventListener("keydown", onKey)
    document.removeEventListener("click", onActivate, true)
  }
}

export function closeExplanation(): void {
  removeListeners?.()
  removeListeners = null
  document.getElementById(EXPLANATION_ID)?.remove()
}

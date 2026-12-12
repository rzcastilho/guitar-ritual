import {onLanguageChanged, t} from "../i18n/catalog"

export const SAVED_VISIBLE_MS = 3000
export type SaveState = "idle" | "saving" | "saved" | "not_saved"

const SVG_OPEN =
  '<svg viewBox="0 0 16 16" width="100%" height="100%" fill="none" stroke="currentColor" stroke-width="2" ' +
  'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'

const WARNING_ICON = `${SVG_OPEN}<path d="M8 2.2l6.2 11H1.8z"/><path d="M8 6.6v3.2M8 11.8v.2"/></svg>`
const CHECK_ICON = `${SVG_OPEN}<path d="M3 8.5l3.2 3.2L13 4.8"/></svg>`

/** Pure renderer shared with theme.ts: the DOM of contracts/ui-states.md § 3. */
export type SavedOptions = {
  /** Keep "saved" on screen until `clear()`, `saving()` or `notSaved()` (no timer). */
  sticky?: boolean
  /** A link shown beside the label, e.g. "View exercises". */
  link?: {id: string; href: string; label: string}
}

export function renderIndicator(
  state: Exclude<SaveState, "idle">,
  retryId: string,
  saved: SavedOptions = {},
): HTMLElement {
  const wrapper = document.createElement("span")
  wrapper.className = "save-indicator-state"
  wrapper.dataset.state = state === "not_saved" ? "not-saved" : state

  const mark = document.createElement("span")
  mark.setAttribute("aria-hidden", "true")
  if (state === "saving") {
    mark.className = "save-spinner"
  } else {
    mark.className = "save-icon"
    mark.innerHTML = state === "saved" ? CHECK_ICON : WARNING_ICON
  }

  const label = document.createElement("span")
  label.textContent = state === "saved" && saved.link ? t("editor.saved") : t(`state.${state}`)
  wrapper.append(mark, label)

  if (state === "saved" && saved.link) {
    const link = document.createElement("a")
    link.id = saved.link.id
    link.href = saved.link.href
    link.textContent = saved.link.label
    wrapper.append(link)
  }

  if (state === "not_saved") {
    label.setAttribute("role", "alert")
    const retry = document.createElement("button")
    retry.id = retryId
    retry.type = "button"
    retry.className = "outline-button outline-button-danger"
    retry.textContent = t("common.retry")
    wrapper.append(retry)
  }

  return wrapper
}

/** Save state of one host (data-model.md § 1), drawn into an empty `phx-update="ignore"` region. */
export class SaveIndicator {
  state: SaveState = "idle"

  private el: HTMLElement | null = null
  private offLanguage: (() => void) | undefined
  private savedOptions: SavedOptions = {}
  private savedTimer: ReturnType<typeof setTimeout> | undefined
  private readonly retryId: string
  private readonly onRetry: () => void

  constructor(options: {retryId: string; onRetry: () => void; el?: HTMLElement | null}) {
    this.retryId = options.retryId
    this.onRetry = options.onRetry
    if (options.el) this.attach(options.el)
  }

  attach(el: HTMLElement | null): void {
    this.el?.removeEventListener("click", this.onClick)
    this.offLanguage?.()
    this.offLanguage = undefined
    this.el = el
    if (el) {
      el.addEventListener("click", this.onClick)
      this.offLanguage = onLanguageChanged(() => this.render())
    }
    this.render()
  }

  saving(): void {
    this.set("saving")
  }

  saved(options: SavedOptions = {}): void {
    this.savedOptions = options
    this.set("saved")
    if (options.sticky) return
    this.savedTimer = setTimeout(() => {
      this.savedTimer = undefined
      this.set("idle")
    }, SAVED_VISIBLE_MS)
  }

  notSaved(): void {
    this.set("not_saved")
  }

  clear(): void {
    this.set("idle")
  }

  destroy(): void {
    clearTimeout(this.savedTimer)
    this.savedTimer = undefined
    this.el?.removeEventListener("click", this.onClick)
    this.offLanguage?.()
    this.offLanguage = undefined
    this.el = null
  }

  private set(state: SaveState): void {
    clearTimeout(this.savedTimer)
    this.savedTimer = undefined
    this.state = state
    this.render()
  }

  private render(): void {
    if (!this.el) return
    this.el.replaceChildren(...(this.state === "idle" ? [] : [renderIndicator(this.state, this.retryId, this.savedOptions)]))
  }

  private onClick = (event: Event): void => {
    if ((event.target as Element).closest(`#${this.retryId}`)) this.onRetry()
  }
}

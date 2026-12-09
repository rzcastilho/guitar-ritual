import {t} from "../i18n/catalog"

// Fixed widths so the placeholder looks organic without randomness (stable across renders and tests).
const BAR_WIDTHS = [62, 48, 74, 55, 68, 42, 58]
const SMALL_BAR_WIDTHS = [38, 30, 44, 26, 34, 40, 28]

function span(className: string, width?: number): HTMLSpanElement {
  const el = document.createElement("span")
  el.className = className
  if (width !== undefined) el.style.setProperty("--w", `${width}%`)
  return el
}

function shell(): HTMLElement {
  const el = document.createElement("div")
  el.className = "skeleton"
  el.dataset.skeleton = ""
  el.setAttribute("aria-hidden", "true")
  return el
}

export function listSkeleton(rows: number): HTMLElement {
  const root = shell()
  for (let i = 0; i < rows; i++) {
    const row = document.createElement("div")
    row.className = "skeleton-row"
    row.append(
      span("skeleton-dot"),
      span("skeleton-bar", BAR_WIDTHS[i % BAR_WIDTHS.length]),
      span("skeleton-bar skeleton-bar-sm", SMALL_BAR_WIDTHS[i % SMALL_BAR_WIDTHS.length]),
    )
    root.append(row)
  }
  return root
}

export function cardSkeleton(): HTMLElement {
  const root = shell()
  const card = document.createElement("div")
  card.className = "skeleton-card"
  card.append(
    span("skeleton-bar skeleton-heading", 45),
    span("skeleton-bar", 80),
    span("skeleton-field"),
    span("skeleton-field"),
    span("skeleton-field"),
  )
  root.append(card)
  return root
}

export function loadFailed(
  screen: "exercises" | "plan" | "session",
  idPrefix: string,
  onRetry: () => void,
): HTMLElement {
  const root = document.createElement("div")
  root.id = `${idPrefix}-load-failed`
  root.className = "load-failed"

  const title = document.createElement("p")
  title.className = "load-failed-title"
  title.tabIndex = -1
  title.textContent = t(`state.load_failed.${screen}.title`)

  const text = document.createElement("p")
  text.className = "load-failed-text"
  text.textContent = t("state.load_failed.text")

  const retry = document.createElement("button")
  retry.type = "button"
  retry.id = `${idPrefix}-load-retry`
  retry.className = "secondary-button"
  retry.textContent = t("common.retry")
  retry.addEventListener("click", onRetry)

  root.append(title, text, retry)
  return root
}

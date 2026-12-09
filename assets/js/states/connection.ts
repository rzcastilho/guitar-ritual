import {t, tn} from "../i18n/catalog"

type SocketLike = {onOpen(cb: () => void): unknown; onError(cb: () => void): unknown}
type Context = "practice" | "plan" | "general"

let offline = false
const sources = new Map<string, () => number>()

const banner = () => document.getElementById("offline-banner")

function context(el: HTMLElement): Context {
  const value = el.dataset.offlineContext
  return value === "practice" || value === "plan" ? value : "general"
}

function waiting(): number {
  let total = 0
  for (const count of sources.values()) total += count()
  return total
}

// Fills the banner texts from the client catalog (data-model.md § 2); the server renders them empty.
function render(): void {
  const el = banner()
  if (!el) return

  el.hidden = !offline
  if (!offline) return

  const title = el.querySelector<HTMLElement>(".offline-banner-title")
  const detail = el.querySelector<HTMLElement>(".offline-banner-detail")
  const tag = el.querySelector<HTMLElement>("#offline-pending")
  if (title) title.textContent = t("offline.title")
  if (detail) detail.textContent = t(`offline.text.${context(el)}`)
  if (tag) {
    const count = waiting()
    tag.hidden = count === 0
    tag.textContent = count === 0 ? "" : tn("offline.pending", count)
  }
}

function setOffline(value: boolean): void {
  offline = value
  render()
}

/**
 * Shows the banner while the browser is offline or the LiveSocket transport
 * fails while offline, and hides it again on reconnect. The banner is rendered
 * empty by the layouts; the page content is never touched.
 */
export function initConnection(socket?: SocketLike): void {
  offline = false
  window.addEventListener("offline", () => setOffline(true))
  window.addEventListener("online", () => setOffline(false))
  // A live navigation can replace the (ignored) banner element with a fresh empty one.
  window.addEventListener("phx:page-loading-stop", render)

  if (socket) {
    socket.onError(() => {
      if (!navigator.onLine) setOffline(true)
    })
    socket.onOpen(() => setOffline(false))
  }

  if (!navigator.onLine) setOffline(true)
}

export function isOffline(): boolean {
  return offline
}

export function registerPendingSource(id: string, count: () => number): () => void {
  sources.set(id, count)
  render()
  return () => {
    if (sources.get(id) === count) sources.delete(id)
    render()
  }
}

export function pendingChanged(): void {
  render()
}

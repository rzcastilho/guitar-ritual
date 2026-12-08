import {t} from "./i18n/catalog"

type SocketLike = {
  onOpen(callback: () => void): unknown
  onError(callback: () => void): unknown
}

function element(): HTMLElement | null {
  return document.getElementById("offline-indicator")
}

function show() {
  const el = element()
  if (!el) return
  el.textContent = t("offline.indicator")
  el.hidden = false
}

function hide() {
  const el = element()
  if (!el) return
  el.textContent = ""
  el.hidden = true
}

/**
 * Shows the banner while the browser is offline or the LiveSocket transport
 * fails, and hides it again on reconnect. The banner is rendered empty by the
 * root layout; the page content is never touched.
 */
export function initOfflineIndicator(socket?: SocketLike) {
  window.addEventListener("offline", show)
  window.addEventListener("online", hide)

  if (socket) {
    socket.onError(() => {
      if (!navigator.onLine) show()
    })
    socket.onOpen(hide)
  }

  if (!navigator.onLine) show()
}

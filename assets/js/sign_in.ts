// Drives the sign-in screen and the popup outcome page (research R-03,
// contracts/ui-screens.md § 3): a popup runs the provider flow, its outcome page
// reports back over BroadcastChannel and postMessage, and this screen reacts
// without a reload.

export type SignInOutcomeMessage =
  | {type: "sign-in-outcome"; outcome: "success"; destination: string}
  | {type: "sign-in-outcome"; outcome: "canceled" | "failed"}

export type SignInState = "idle" | "waiting" | "canceled" | "failed" | "blocked"

export const CHANNEL_NAME = "fretmonk-auth"
export const POPUP_NAME = "fretmonk-google"
export const POPUP_FEATURES = "popup,width=500,height=640"
const DEFAULT_DESTINATION = "/plan"
const POLL_MS = 1000
const SELF_NAVIGATE_MS = 500

type ChannelLike = {
  postMessage(message: unknown): void
  addEventListener(type: "message", listener: (event: MessageEvent) => void): void
}

export type SignInDeps = {
  navigate: (path: string) => void
  open: (url: string, name: string, features: string) => Window | null
  fetchStatus: () => Promise<boolean>
  createChannel: () => ChannelLike | null
}

const defaultDeps: SignInDeps = {
  navigate: path => window.location.assign(path),
  open: (url, name, features) => window.open(url, name, features),
  fetchStatus: async () => {
    try {
      const response = await fetch("/auth/status", {
        headers: {accept: "application/json"},
        cache: "no-store",
        credentials: "same-origin",
      })
      if (!response.ok) return false
      const body = await response.json()
      return body?.signed_in === true
    } catch {
      return false
    }
  },
  createChannel: () => (typeof BroadcastChannel === "function" ? new BroadcastChannel(CHANNEL_NAME) : null),
}

/** A same-site path the browser may be sent to after signing in (mirrors `ReturnTo.sanitize/1`). */
export function isSafeInternalPath(path: unknown): path is string {
  if (typeof path !== "string" || !path.startsWith("/")) return false
  if (path.startsWith("//") || path.startsWith("/\\")) return false
  if (/[\x00-\x20\x7f\\]/.test(path)) return false

  const pathname = path.split(/[?#]/)[0].replace(/\/+$/, "")
  if (pathname === "" || pathname === "/sign-in" || pathname === "/sign-out" || pathname === "/auth") return false
  return !pathname.startsWith("/auth/")
}

function safeDestination(path: unknown): string {
  return isSafeInternalPath(path) ? path : DEFAULT_DESTINATION
}

/** The message in `data` when it has the exact shape of a sign-in outcome, else `null`. */
export function parseOutcomeMessage(data: unknown): SignInOutcomeMessage | null {
  if (typeof data !== "object" || data === null) return null
  const message = data as Record<string, unknown>
  if (message.type !== "sign-in-outcome") return null

  if (message.outcome === "success" && typeof message.destination === "string") {
    return {type: "sign-in-outcome", outcome: "success", destination: safeDestination(message.destination)}
  }
  if (message.outcome === "canceled" || message.outcome === "failed") {
    return {type: "sign-in-outcome", outcome: message.outcome}
  }
  return null
}

/** Initialises whichever sign-in surface the page has: the screen or the popup outcome page. */
export function initSignIn(deps: Partial<SignInDeps> = {}): void {
  const all = {...defaultDeps, ...deps}
  if (document.getElementById("sign-in-outcome")) initOutcomePage(all)
  else if (document.getElementById("google-sign-in")) initSignInScreen(all)
  else if (document.getElementById("email-send-again")) initSendAgain()
}

/** The popup's last page: tells the opener what happened, then closes itself. */
export function initOutcomePage(deps: SignInDeps): void {
  const root = document.getElementById("sign-in-outcome")
  if (!root) return

  const outcome = root.dataset.outcome
  const destination = safeDestination(root.dataset.destination)
  const message: SignInOutcomeMessage | null =
    outcome === "success"
      ? {type: "sign-in-outcome", outcome, destination}
      : outcome === "canceled" || outcome === "failed"
        ? {type: "sign-in-outcome", outcome}
        : null
  if (!message) return

  deps.createChannel()?.postMessage(message)
  try {
    window.opener?.postMessage(message, window.location.origin)
  } catch {
    // The opener may be cross-origin or gone; the channel and the fallback below still work.
  }
  window.close()

  // Still open: no opener to report to (popup opened as a tab), so nobody is stranded.
  window.setTimeout(() => {
    deps.navigate(message.outcome === "success" ? message.destination : `/sign-in?outcome=${message.outcome}`)
  }, SELF_NAVIGATE_MS)
}

/** Drops the "account deleted" marker from the address, so a reload does not show the notice again. */
function dropDeletedMarker(): void {
  const url = new URL(window.location.href)
  if (!url.searchParams.has("deleted")) return
  url.searchParams.delete("deleted")
  window.history.replaceState(window.history.state, "", url.pathname + url.search + url.hash)
}

/** The sign-in screen state machine (contracts/ui-screens.md § 3). */
export function initSignInScreen(deps: SignInDeps): {state: () => SignInState} {
  dropDeletedMarker()

  const button = document.getElementById("google-sign-in") as HTMLButtonElement
  const label = document.getElementById("google-sign-in-label")
  const returnTo = button.dataset.returnTo
  const afterSignIn = safeDestination(returnTo)

  // The popup that ended up as a tab sends the browser back with the outcome in the address.
  const initial = button.dataset.outcome
  let state: SignInState = initial === "canceled" || initial === "failed" ? initial : "idle"
  let popup: Window | null = null
  let checking = false

  function render() {
    if (label) {
      const next = state === "canceled" || state === "failed" ? button.dataset.labelRetry : button.dataset.labelInitial
      if (next) label.textContent = next
    }
    button.setAttribute("aria-busy", String(state === "waiting"))

    // At most one notice is visible: any attempt state replaces the "restricted" one.
    const restricted = document.getElementById("notice-restricted")
    if (restricted) restricted.hidden = state !== "idle"

    for (const notice of ["canceled", "failed", "blocked"]) {
      const element = document.getElementById(`notice-${notice}`)
      if (element) element.hidden = notice !== state
    }
  }

  function set(next: SignInState) {
    state = next
    render()
  }

  button.addEventListener("click", () => {
    if (state === "waiting" && popup && !popup.closed) {
      popup.focus()
      return
    }

    openPopup(returnTo ? `?return_to=${encodeURIComponent(returnTo)}` : "")
  })

  function openPopup(query: string) {
    const opened = deps.open(`/auth/google${query}`, POPUP_NAME, POPUP_FEATURES)
    if (!opened || opened.closed) {
      popup = null
      set("blocked")
      return
    }
    popup = opened
    set("waiting")
  }

  // "Connect this address to that account" (spec 067, FR-025): the same popup, started with
  // `intent=connect`; the session holds the proof, so nothing else is passed.
  const connect = document.getElementById("email-link-connect")
  connect?.addEventListener("click", () => {
    if (state === "waiting" && popup && !popup.closed) {
      popup.focus()
      return
    }
    const params = new URLSearchParams({intent: "connect"})
    if (returnTo) params.set("return_to", returnTo)
    openPopup(`?${params.toString()}`)
  })

  function onOutcome(message: SignInOutcomeMessage) {
    if (state === "waiting") {
      if (message.outcome === "success") deps.navigate(message.destination)
      else set(message.outcome)
    } else if (message.outcome === "success") {
      // Another tab signed this browser in.
      deps.navigate(afterSignIn)
    }
  }

  const onMessage = (event: MessageEvent) => {
    const message = parseOutcomeMessage(event.data)
    if (message) onOutcome(message)
  }

  window.addEventListener("message", event => {
    if (event.origin !== window.location.origin) return
    onMessage(event)
  })
  // BroadcastChannel is same-origin by construction.
  deps.createChannel()?.addEventListener("message", onMessage)

  // A closed popup is only believed once the session is checked: a late success wins.
  async function check() {
    if (checking) return
    checking = true
    try {
      const signedIn = await deps.fetchStatus()
      if (signedIn) deps.navigate(afterSignIn)
      else if (state === "waiting" && popup?.closed) set("canceled")
    } finally {
      checking = false
    }
  }

  window.addEventListener("focus", () => void check())
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") void check()
  })
  window.setInterval(() => {
    if (state === "waiting" && popup?.closed && document.hasFocus()) void check()
  }, POLL_MS)

  initEmailForm()
  render()
  return {state: () => state}
}

/**
 * The email option (spec 066, FR-002): while the browser is offline the post is cancelled, the
 * offline notice is shown and the typed address stays in the field. Online, the form posts as a
 * plain form and this does nothing.
 */
export function initEmailForm(isOnline: () => boolean = () => navigator.onLine): void {
  const form = document.getElementById("email-sign-in-form")
  if (!(form instanceof HTMLFormElement)) return

  const notice = document.getElementById("notice-email-offline")
  const field = document.getElementById("email-sign-in-address")

  form.addEventListener("submit", event => {
    if (isOnline()) {
      if (notice) notice.hidden = true
      return
    }
    event.preventDefault()
    if (notice) notice.hidden = false
    if (field instanceof HTMLElement) field.focus()
  })
}

export type SendAgainDeps = {
  /** Runs `tick` once a second; returns a function that stops it. */
  every: (tick: () => void, ms: number) => () => void
}

const defaultSendAgainDeps: SendAgainDeps = {
  every: (tick, ms) => {
    const id = window.setInterval(tick, ms)
    return () => window.clearInterval(id)
  },
}

/**
 * The "Send again" button of the "check your email" screen (spec 066, FR-025): while the 60-second
 * rule applies the server renders it disabled with `data-wait-seconds`; this counts the seconds
 * down in the label, enables the button at 0 and announces that in the `role="status"` region.
 * Focus never moves. With reduced motion the label is not updated every second: it keeps the first
 * count and the button is enabled when the wait ends. The server enforces the rule either way.
 */
export function initSendAgain(deps: SendAgainDeps = defaultSendAgainDeps): void {
  const form = document.getElementById("email-send-again")
  const button = document.getElementById("email-send-again-submit")
  const status = document.getElementById("email-send-again-status")
  if (!(form instanceof HTMLFormElement) || !(button instanceof HTMLButtonElement)) return

  let remaining = Number.parseInt(form.dataset.waitSeconds ?? "", 10)
  if (!Number.isFinite(remaining) || remaining <= 0) return

  const waitLabel = form.dataset.waitLabel ?? ""
  const reduced = typeof window.matchMedia === "function" && window.matchMedia("(prefers-reduced-motion: reduce)").matches

  const stop = deps.every(() => {
    remaining -= 1
    if (remaining > 0) {
      if (!reduced) button.textContent = waitLabel.replace("%{count}", String(remaining))
      return
    }

    stop()
    delete form.dataset.waitSeconds
    button.disabled = false
    button.removeAttribute("aria-disabled")
    button.textContent = form.dataset.readyLabel ?? button.textContent
    if (status) status.textContent = form.dataset.readyText ?? ""
  }, 1000)
}

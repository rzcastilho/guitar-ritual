// The "Add Google" control of the Sign-in methods screen (spec 067, FR-007, research R-07): the
// same popup flow as the sign-in screen, started with `intent=add`. The link is a real anchor, so
// without script it still opens the flow in its own tab; the popup's outcome page reports back as
// on the sign-in screen and the screen is reloaded so the server shows the result.

import {CHANNEL_NAME, POPUP_FEATURES, POPUP_NAME, parseOutcomeMessage} from "./sign_in"

type ChannelLike = {
  addEventListener(type: "message", listener: (event: MessageEvent) => void): void
  close?(): void
}

export type AddGoogleDeps = {
  open: (url: string, name: string, features: string) => Window | null
  navigate: (path: string) => void
  createChannel: () => ChannelLike | null
}

const defaultDeps: AddGoogleDeps = {
  open: (url, name, features) => window.open(url, name, features),
  navigate: path => window.location.assign(path),
  createChannel: () => (typeof BroadcastChannel === "function" ? new BroadcastChannel(CHANNEL_NAME) : null),
}

/** Wires `link`; returns a function that removes everything it added. */
export function bindAddGoogle(link: HTMLAnchorElement, deps: AddGoogleDeps = defaultDeps): () => void {
  let popup: Window | null = null

  const onMessage = (event: MessageEvent) => {
    const message = parseOutcomeMessage(event.data)
    if (message?.outcome === "success") deps.navigate(message.destination)
  }

  const onWindowMessage = (event: MessageEvent) => {
    if (event.origin === window.location.origin) onMessage(event)
  }

  const onClick = (event: MouseEvent) => {
    if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey) return
    event.preventDefault()

    if (popup && !popup.closed) {
      popup.focus()
      return
    }

    popup = deps.open(link.href, POPUP_NAME, POPUP_FEATURES)
    // Blocked: the whole window goes through the flow; its outcome page brings it back here.
    if (!popup || popup.closed) {
      popup = null
      deps.navigate(link.getAttribute("href") ?? "/")
    }
  }

  const channel = deps.createChannel()
  link.addEventListener("click", onClick)
  window.addEventListener("message", onWindowMessage)
  channel?.addEventListener("message", onMessage)

  return () => {
    link.removeEventListener("click", onClick)
    window.removeEventListener("message", onWindowMessage)
    channel?.close?.()
  }
}

type AddGoogleHook = {el: HTMLAnchorElement; unbind?: () => void; mounted: () => void; destroyed: () => void}

export const AddGoogle = {
  mounted(this: AddGoogleHook) {
    this.unbind = bindAddGoogle(this.el)
  },
  destroyed(this: AddGoogleHook) {
    this.unbind?.()
  },
}

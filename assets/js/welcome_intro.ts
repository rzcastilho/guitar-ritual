// First-sign-in welcome (026, docs/system-design/05-brand.md § 3). The server renders
// #welcome-intro only while the account's `welcomed_at` is unset; this hook tells the server the
// welcome was shown as soon as it starts (so a reload or a second device does not replay it),
// plays the full logo animation, and on its end, Skip or Escape hides the welcome and moves focus
// to the page's main heading. With reduced motion the still lockup is shown and the button reads
// "Continue": nothing moves, and the person leaves when ready.

import {mountLogoAnimation, prefersReducedMotion, type Handle} from "./logo_animation"

type WelcomeHook = {
  el: HTMLElement
  pushEvent: (event: string, payload: object, onReply?: (reply: unknown) => void) => unknown
  handle?: Handle
  onKey?: (event: KeyboardEvent) => void
}

export function focusMainHeading(doc: Document) {
  const heading = doc.querySelector<HTMLElement>("#main h1")
  if (!heading) return doc.getElementById("main")?.focus()
  if (!heading.hasAttribute("tabindex")) heading.setAttribute("tabindex", "-1")
  heading.focus()
}

export const WelcomeIntro = {
  mounted(this: WelcomeHook) {
    const hook = this
    const el = hook.el
    const doc = el.ownerDocument
    const win = doc.defaultView as Window
    const stage = el.querySelector<HTMLElement>("#welcome-intro-stage")
    const button = el.querySelector<HTMLButtonElement>("#welcome-intro-skip")

    try {
      const result = hook.pushEvent("welcome:seen", {})
      // `data-seen` marks that the server has stored it: until then, leaving the page can show the
      // welcome again on the next one.
      if (result instanceof Promise) result.then(() => (el.dataset.seen = "true")).catch(() => {})
    } catch {
      // Not connected: the next mount shows the welcome again, which is harmless.
    }

    let ended = false
    const end = (moveFocus: boolean) => {
      if (ended) return
      ended = true
      if (hook.onKey) doc.removeEventListener("keydown", hook.onKey)
      const focusInside = el.contains(doc.activeElement)
      hook.handle?.destroy()
      el.hidden = true
      if (moveFocus || focusInside) focusMainHeading(doc)
    }

    // While the welcome shows, Escape belongs to it: stopping it here keeps the account menu's
    // window-level Escape (which focuses its trigger) from taking focus off the heading.
    hook.onKey = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return
      event.stopPropagation()
      end(true)
    }
    doc.addEventListener("keydown", hook.onKey)
    button?.addEventListener("click", () => end(true))

    if (!stage) return end(false)

    if (prefersReducedMotion(win)) {
      // The end frame only; the welcome stays until the person continues.
      if (button && el.dataset.continueLabel) button.textContent = el.dataset.continueLabel
      hook.handle = mountLogoAnimation(stage, {variant: "full", label: "Fretmonk"})
      button?.focus()
      return
    }

    hook.handle = mountLogoAnimation(stage, {variant: "full", label: "Fretmonk", onDone: () => end(true)})
    // Focus starts on Skip, so a screen reader announces the welcome and how to leave it; the
    // end, Skip or Escape then moves focus to the page's heading.
    button?.focus()
  },

  destroyed(this: WelcomeHook) {
    if (this.onKey) this.el.ownerDocument.removeEventListener("keydown", this.onKey)
    this.handle?.destroy()
  },
}

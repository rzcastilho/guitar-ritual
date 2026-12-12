// Account menu language control (contracts/ui-language-control.md, live-events.md). The choice is
// applied at once (`<html lang>` plus `fm:language-changed`), saved as `language:set`, and on
// success the LiveView is rejoined so server text renders in the new language. A refusal, an
// error or no reply puts the previous language back and announces that it was not saved.

import {LANGUAGE_CHANGED, onLanguageChanged, t} from "./catalog"
import {beginLanguageRejoin} from "../states/connection"
import {renderIndicator, SAVED_VISIBLE_MS} from "../states/save_indicator"

const SAVING_DELAY_MS = 300
const REPLY_TIMEOUT_MS = 5000

type Reply = {ok: boolean; language?: string; seq?: number}

type LiveSocketLike = {disconnect: (callback?: () => void) => void; connect: () => void}

export type LanguageControlHook = {
  el: HTMLElement
  pushEvent: (event: string, payload: object, onReply?: (reply: Reply) => void) => unknown
  seq?: number
  confirmed?: string
  selected?: string
  refocus?: string
  savingTimer?: ReturnType<typeof setTimeout>
  savedTimer?: ReturnType<typeof setTimeout>
  timeoutTimer?: ReturnType<typeof setTimeout>
  cleanup?: () => void
  mounted: () => void
  reconnected: () => void
  destroyed: () => void
}

const root = () => document.documentElement

/** Sets `<html lang>` and tells every client renderer to redraw its labels. */
export function applyLanguage(language: string): void {
  const previous = root().lang
  root().lang = language
  window.dispatchEvent(new CustomEvent(LANGUAGE_CHANGED, {detail: {language, previous}}))
}

function rejoin(): void {
  const liveSocket = window.liveSocket as LiveSocketLike | undefined
  if (!liveSocket) return
  beginLanguageRejoin()
  liveSocket.disconnect(() => liveSocket.connect())
}

function notifyServiceWorker(): void {
  if (!("serviceWorker" in navigator)) return
  navigator.serviceWorker.ready.then(registration => registration.active?.postMessage({type: "language-changed"})).catch(() => {})
}

// LiveView supplies `el` and `pushEvent` on the hook instance.
export const LanguageControl = {
  mounted(this: LanguageControlHook) {
    const hook = this
    const items = Array.from(hook.el.querySelectorAll<HTMLButtonElement>("[data-language-value]"))
    const status = hook.el.querySelector<HTMLElement>("#language-save-status")
    const announcement = hook.el.querySelector<HTMLElement>("#language-announcement")
    const label = hook.el.querySelector<HTMLElement>("#language-control-label")
    const start = Number(hook.el.dataset.seqStart ?? 0)

    hook.seq = Number.isFinite(start) ? start : 0
    hook.selected = items.find(item => item.getAttribute("aria-pressed") === "true")?.dataset.languageValue
    hook.confirmed = hook.selected

    const press = (language?: string) => {
      for (const item of items) item.setAttribute("aria-pressed", String(item.dataset.languageValue === language))
    }

    const show = (node: HTMLElement | null) => status?.replaceChildren(...(node ? [node] : []))

    const clearTimers = () => {
      clearTimeout(hook.savingTimer)
      clearTimeout(hook.savedTimer)
      clearTimeout(hook.timeoutTimer)
    }

    const renderLabel = () => {
      if (label) label.textContent = t("account.language.label")
    }

    // Restores the last confirmed language and says the change was not saved, in that language.
    const fail = (seq: number) => {
      if (hook.seq !== seq) return
      clearTimers()
      show(null)
      const previous = hook.confirmed
      hook.selected = previous
      if (previous) applyLanguage(previous)
      press(previous)
      if (announcement) announcement.textContent = t("account.language.not_saved")
    }

    const save = (language: string) => {
      const seq = (hook.seq = (hook.seq ?? 0) + 1)
      clearTimers()
      hook.savingTimer = setTimeout(() => {
        if (hook.seq === seq) show(renderIndicator("saving", "language-save-retry"))
      }, SAVING_DELAY_MS)
      hook.timeoutTimer = setTimeout(() => fail(seq), REPLY_TIMEOUT_MS)

      const onReply = (reply: Reply) => {
        // Only the reply of the latest request may change anything.
        if (reply.seq !== hook.seq) return
        if (!reply.ok) return fail(seq)
        clearTimers()
        hook.confirmed = language
        show(renderIndicator("saved", "language-save-retry"))
        hook.savedTimer = setTimeout(() => show(null), SAVED_VISIBLE_MS)
        notifyServiceWorker()
        hook.refocus = language
        rejoin()
      }

      // A LiveView that is not connected throws or rejects instead of replying.
      try {
        const result = hook.pushEvent("language:set", {language, seq}, onReply)
        if (result instanceof Promise) result.catch(() => fail(seq))
      } catch {
        fail(seq)
      }
    }

    const onClick = (event: Event) => {
      const item = (event.target as Element).closest<HTMLElement>("[data-language-value]")
      const value = item?.dataset.languageValue
      if (!value || value === hook.selected) return
      hook.selected = value
      applyLanguage(value)
      press(value)
      if (announcement) announcement.textContent = t("account.language.announce")
      save(value)
    }

    const unsubscribe = onLanguageChanged(renderLabel)

    press(hook.selected)
    hook.el.addEventListener("click", onClick)
    hook.cleanup = () => {
      hook.el.removeEventListener("click", onClick)
      unsubscribe()
      clearTimers()
    }
  },

  // After the rejoin the menu stays open with focus on the chosen option.
  reconnected(this: LanguageControlHook) {
    if (!this.refocus) return
    this.el.querySelector<HTMLElement>(`[data-language-value="${this.refocus}"]`)?.focus()
    this.refocus = undefined
  },

  destroyed(this: LanguageControlHook) {
    this.cleanup?.()
  },
} as unknown as LanguageControlHook

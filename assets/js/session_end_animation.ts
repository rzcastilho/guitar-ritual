// Account menu On / Off control for the session-end logo animation (026). The choice is pressed
// at once and sent as `session_end_animation:set`; a refusal, an error or no reply puts the
// previous choice back and announces that it was not saved.

import {onLanguageChanged, t} from "./i18n/catalog"

type Reply = {ok: boolean; enabled?: boolean; seq: number}

type ControlHook = {
  el: HTMLElement
  pushEvent: (event: string, payload: object, onReply?: (reply: Reply) => void) => unknown
  seq?: number
  timer?: ReturnType<typeof setTimeout>
  onClick?: (event: Event) => void
  offLanguage?: () => void
}

export const REPLY_TIMEOUT_MS = 8000

function press(el: HTMLElement, enabled: boolean) {
  for (const button of el.querySelectorAll<HTMLElement>("[data-enabled]")) {
    button.setAttribute("aria-pressed", String(button.dataset.enabled === String(enabled)))
  }
}

function current(el: HTMLElement): boolean {
  return el.querySelector('[data-enabled][aria-pressed="true"]')?.getAttribute("data-enabled") === "true"
}

export const SessionEndAnimationControl = {
  mounted(this: ControlHook) {
    const hook = this
    const el = hook.el
    const status = el.querySelector<HTMLElement>("#session-end-animation-status")

    let announced: string | null = null
    const announce = (key: string) => {
      announced = key
      if (status) status.textContent = t(key)
    }
    hook.offLanguage = onLanguageChanged(() => {
      if (announced && status) status.textContent = t(announced)
    })

    hook.onClick = (event: Event) => {
      const button = (event.target as Element).closest<HTMLElement>("[data-enabled]")
      if (!button) return
      const enabled = button.dataset.enabled === "true"
      const previous = current(el)
      if (enabled === previous) return

      press(el, enabled)
      const seq = (hook.seq = (hook.seq ?? 0) + 1)
      if (hook.timer) clearTimeout(hook.timer)

      const fail = () => {
        if (hook.seq !== seq) return
        if (hook.timer) clearTimeout(hook.timer)
        press(el, previous)
        announce("state.not_saved")
      }

      hook.timer = setTimeout(fail, REPLY_TIMEOUT_MS)
      const onReply = (reply: Reply) => {
        if (reply.seq !== hook.seq) return
        if (hook.timer) clearTimeout(hook.timer)
        if (!reply.ok) return fail()
        announce(enabled ? "session_end_animation.announce.on" : "session_end_animation.announce.off")
      }

      try {
        const result = hook.pushEvent("session_end_animation:set", {enabled, seq}, onReply)
        if (result instanceof Promise) result.catch(fail)
      } catch {
        fail()
      }
    }

    el.addEventListener("click", hook.onClick)
  },

  destroyed(this: ControlHook) {
    this.offLanguage?.()
    if (this.timer) clearTimeout(this.timer)
    if (this.onClick) this.el.removeEventListener("click", this.onClick)
  },
}

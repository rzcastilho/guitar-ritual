// The two-press delete button of the exercise list and editor (data-model.md § 3, research R-03)
// and of the plans list (research R-14).
//
// The server renders `button[data-two-press-delete]` plus an impact element and an alert element
// per row. This module owns the button's `data-state`, label and `aria-describedby`:
//
//   idle ─press→ armed(wait impact) ─reply→ armed(ready) ─press→ deleting ─reply→ gone | idle
//
// An exercise button (`data-exercise-id`) asks `delete_impact` first and pushes `delete_exercise`.
// Any button may name its own event with `data-delete-event`: a plan button (`data-plan-id`,
// `data-request-id`) pushes that event with `plan_id` and `request_id`, has no impact to fetch
// (it is ready at once) and shows `data-hint` in the element `data-hint-id` while armed.
//
// An armed button returns to idle, deleting nothing, on Escape, focus leaving it, a pointer press
// elsewhere, or another button being armed. There is no timeout on arming. Deletes are never
// queued: offline, a refused or failed reply, or no reply within 10 s ends in idle with the alert.

/** Without a reply to `delete_impact` / `delete_exercise` after this long, the press failed. */
export const DELETE_REPLY_TIMEOUT_MS = 10_000

const BUTTON = "[data-two-press-delete]"
const EXERCISE_EVENT = "delete_exercise"

type Reply = (payload: Record<string, unknown>) => void

export type TwoPressDeleteDeps = {
  pushEvent: (event: string, payload: Record<string, unknown>, reply: Reply) => void
  /** Writes to the screen's polite region. */
  announce: (text: string) => void
  /** Shown in the in-row alert when the delete could not be sent or got no reply. */
  failedMessage: string
  /** Called once the server confirmed the deletion; the caller moves focus and updates the page. */
  onDeleted: (button: HTMLButtonElement) => void
  isOffline?: () => boolean
}

type Phase = "waiting" | "ready" | "deleting"

export function bindTwoPressDelete(root: HTMLElement, deps: TwoPressDeleteDeps): () => void {
  const isOffline = deps.isOffline ?? (() => !navigator.onLine)
  let armed: {button: HTMLButtonElement; phase: Phase; token: number; timer?: ReturnType<typeof setTimeout>} | null = null
  let tokens = 0

  const rowKey = (button: HTMLButtonElement) => button.dataset.exerciseId ?? button.dataset.planId ?? ""
  const slot = (button: HTMLButtonElement, prefix: string) => document.getElementById(`${prefix}-${rowKey(button)}`)
  const hintOf = (button: HTMLButtonElement) =>
    button.dataset.hintId ? document.getElementById(button.dataset.hintId) : slot(button, "delete-impact")

  const setError = (button: HTMLButtonElement, text: string) => {
    const el = slot(button, "delete-error")
    if (el) el.textContent = text
  }

  const reset = (button: HTMLButtonElement) => {
    button.dataset.state = "idle"
    delete button.dataset.ready
    button.setAttribute("aria-label", button.dataset.idleLabel ?? button.getAttribute("aria-label") ?? "")
    button.removeAttribute("aria-describedby")
    button.removeAttribute("aria-disabled")
    const impact = hintOf(button)
    if (impact) impact.textContent = ""
  }

  const disarm = () => {
    if (!armed) return
    clearTimeout(armed.timer)
    reset(armed.button)
    armed = null
  }

  const fail = (text: string) => {
    const button = armed?.button
    disarm()
    if (button) setError(button, text)
  }

  // A reply only counts while the press that asked for it is still the armed one.
  const guarded = (token: number, handler: Reply): Reply => (payload) => {
    if (armed?.token === token) handler(payload)
  }

  const startTimer = (token: number) => {
    if (armed) {
      clearTimeout(armed.timer)
      armed.timer = setTimeout(() => {
        if (armed?.token === token) fail(deps.failedMessage)
      }, DELETE_REPLY_TIMEOUT_MS)
    }
  }

  const arm = (button: HTMLButtonElement) => {
    disarm()
    setError(button, "")
    if (isOffline()) return setError(button, deps.failedMessage)

    const token = ++tokens
    armed = {button, phase: "waiting", token}
    button.dataset.state = "armed"
    const confirmLabel = button.dataset.confirmLabel ?? ""
    button.setAttribute("aria-label", confirmLabel)
    deps.announce(confirmLabel)
    if (button.dataset.deleteEvent) {
      const hint = hintOf(button)
      if (hint) {
        hint.textContent = button.dataset.hint ?? ""
        button.setAttribute("aria-describedby", hint.id)
      }
      armed.phase = "ready"
      button.dataset.ready = "true"
      return
    }
    startTimer(token)
    deps.pushEvent("delete_impact", {id: button.dataset.exerciseId ?? ""}, guarded(token, (payload) => {
      const impact = typeof payload.impact === "string" ? payload.impact : null
      const el = slot(button, "delete-impact")
      if (impact && el) {
        el.textContent = impact
        button.setAttribute("aria-describedby", el.id)
      }
      if (armed) {
        clearTimeout(armed.timer)
        armed.phase = "ready"
        // A second press counts only from here on; tests wait for this before confirming.
        armed.button.dataset.ready = "true"
      }
    }))
  }

  const confirm = (button: HTMLButtonElement) => {
    if (!armed || armed.button !== button || armed.phase !== "ready") return
    if (isOffline()) return fail(deps.failedMessage)

    const token = armed.token
    armed.phase = "deleting"
    button.dataset.state = "deleting"
    delete button.dataset.ready
    button.setAttribute("aria-disabled", "true")
    startTimer(token)
    const event = button.dataset.deleteEvent ?? EXERCISE_EVENT
    const payload = button.dataset.deleteEvent
      ? {plan_id: button.dataset.planId ?? "", request_id: button.dataset.requestId ?? ""}
      : {id: button.dataset.exerciseId ?? ""}
    deps.pushEvent(event, payload, guarded(token, (payload) => {
      if (payload.status === "deleted") {
        if (typeof payload.message === "string") deps.announce(payload.message)
        disarm()
        deps.onDeleted(button)
      } else if (payload.status === "failed") {
        fail(typeof payload.message === "string" ? payload.message : deps.failedMessage)
      } else {
        disarm()
      }
    }))
  }

  const onClick = (event: Event) => {
    const button = event.target instanceof Element ? event.target.closest<HTMLButtonElement>(BUTTON) : null
    if (!button || !root.contains(button)) return
    if (button.dataset.state === "idle") arm(button)
    else confirm(button)
  }

  const onKeydown = (event: Event) => {
    if ((event as KeyboardEvent).key === "Escape" && armed?.phase !== "deleting") disarm()
  }

  const onFocusout = (event: Event) => {
    if (armed && armed.phase !== "deleting" && event.target === armed.button) disarm()
  }

  // Safari does not focus a button on click, so focusout alone would miss mouse users.
  const onPointerdown = (event: Event) => {
    if (!armed || armed.phase === "deleting") return
    if (!(event.target instanceof Node) || !armed.button.contains(event.target)) disarm()
  }

  root.addEventListener("click", onClick)
  root.addEventListener("keydown", onKeydown)
  root.addEventListener("focusout", onFocusout)
  document.addEventListener("pointerdown", onPointerdown)

  return () => {
    disarm()
    root.removeEventListener("click", onClick)
    root.removeEventListener("keydown", onKeydown)
    root.removeEventListener("focusout", onFocusout)
    document.removeEventListener("pointerdown", onPointerdown)
  }
}

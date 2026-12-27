// Delete-account screen hook (contracts/ui-delete-screen.md § 3). It arms the button when the
// typed word matches, posts the real form with `fetch`, discards the owner's device data after
// the server erased the account, and owns the state attributes of the controls. Texts stay
// server-rendered: the hook only reads announcements from `data-*` attributes.

import {discardFeatureUse} from "./feature_use"
import {getOutbox} from "./practice/outbox"
import {sharedStore} from "./practice/store"
import {currentOwnerId, storedOwnerId} from "./session_owner"

export type DeleteState = "idle" | "armed" | "busy" | "failed" | "offline"
export type Outcome = "deleted" | "signed_out" | "mismatch" | "failed"

const OWNER_KEY = "fretmonk-owner"

// Whether the typed text is the confirmation word: surrounding space and case are ignored.
export const matches = (input: string, word: string): boolean =>
  word !== "" && input.trim().toLowerCase() === word.toLowerCase()

// The state after the field changed: idle and armed follow the match; a failure stays while
// the word still matches and goes back to idle when not; busy and offline are unchanged.
export function inputChanged(state: DeleteState, matched: boolean): DeleteState {
  if (state === "idle" || state === "armed") return matched ? "armed" : "idle"
  if (state === "failed") return matched ? "failed" : "idle"
  return state
}

// A submit starts the deletion only when armed (or retrying after a failure) with a match.
export const canSubmit = (state: DeleteState, matched: boolean): boolean =>
  (state === "armed" || state === "failed") && matched

// The state after the connection changes; `previous` is what comes back when it returns.
export function connectionChanged(state: DeleteState, previous: DeleteState, online: boolean): {state: DeleteState; previous: DeleteState} {
  if (!online) return state === "offline" ? {state, previous} : {state: "offline", previous: state === "busy" ? "failed" : state}
  return state === "offline" ? {state: previous, previous} : {state, previous}
}

// What a response means: anything but 200, 401 and 422 (or a network error) is a failure.
export function outcome(status: number): Outcome {
  if (status === 200) return "deleted"
  if (status === 401) return "signed_out"
  if (status === 422) return "mismatch"
  return "failed"
}

export type DiscardDeps = {
  discardOutbox: (ownerId: string) => Promise<void>
  removeOwner: (ownerId: string) => Promise<void>
  discardFeatureUse: (ownerId: string) => Promise<void>
  storage: Pick<Storage, "getItem" | "removeItem">
}

function defaultDeps(): DiscardDeps {
  return {
    discardOutbox: async ownerId => (await getOutbox()).discardOwner(ownerId),
    removeOwner: async ownerId => (await sharedStore()).store.removeOwner(ownerId),
    discardFeatureUse,
    storage: window.localStorage,
  }
}

// Removes the deleted owner's queued facts, mirrored day states, feature-use records and device-owner marker. Other
// owners' data and recordings stay. Never throws: the account is already gone.
export async function discardOwnerData(ownerId: string | null, deps: DiscardDeps = defaultDeps()): Promise<void> {
  if (!ownerId) return
  for (const step of [() => deps.discardOutbox(ownerId), () => deps.removeOwner(ownerId), () => deps.discardFeatureUse(ownerId)]) {
    try {
      await step()
    } catch {
      // Best effort: a failure here must not keep the user on the page.
    }
  }
  try {
    if (storedOwnerId(deps.storage as Storage) === ownerId) deps.storage.removeItem(OWNER_KEY)
  } catch {
    // Storage can be unavailable (private mode).
  }
}

export type AccountDeleteHook = {
  el: HTMLElement
  state?: DeleteState
  previous?: DeleteState
  word?: string
  onInput?: () => void
  onSubmit?: (event: Event) => void
  onRetry?: () => void
  onOnline?: () => void
  onOffline?: () => void
  mounted: () => void
  updated: () => void
  destroyed: () => void
  disconnected: () => void
  reconnected: () => void
}

const part = <T extends HTMLElement = HTMLElement>(hook: AccountDeleteHook, id: string) => hook.el.querySelector<T>(`#${id}`)

const typed = (hook: AccountDeleteHook): string => part<HTMLInputElement>(hook, "account-delete-confirmation")?.value ?? ""

const isMatched = (hook: AccountDeleteHook): boolean => matches(typed(hook), hook.word ?? "")

function announce(hook: AccountDeleteHook, state: DeleteState): void {
  const status = part(hook, "account-delete-status")
  if (!status) return
  const key = {armed: "armedText", busy: "busyText", offline: "offlineText"}[state as "armed" | "busy" | "offline"]
  status.textContent = key ? (status.dataset[key] ?? "") : ""
}

function render(hook: AccountDeleteHook): void {
  const state = hook.state ?? "idle"
  const locked = !canSubmit(state, isMatched(hook))
  hook.el.setAttribute("data-delete-state", state)

  const submit = part<HTMLButtonElement>(hook, "account-delete-submit")
  if (submit) {
    submit.disabled = locked
    submit.setAttribute("aria-disabled", String(locked))
    submit.setAttribute("aria-busy", String(state === "busy"))
    submit.setAttribute("data-armed", String(!locked))
  }

  const visible: Record<string, DeleteState> = {"account-delete-busy": "busy", "account-delete-error": "failed", "account-delete-offline": "offline"}
  for (const [id, shownIn] of Object.entries(visible)) {
    const el = part(hook, id)
    if (el) el.hidden = state !== shownIn
  }
}

function setState(hook: AccountDeleteHook, state: DeleteState): void {
  const changed = hook.state !== state
  hook.state = state
  render(hook)
  if (changed) announce(hook, state)
}

function setInvalid(hook: AccountDeleteHook, invalid: boolean): void {
  const field = part<HTMLInputElement>(hook, "account-delete-confirmation")
  if (invalid) field?.setAttribute("aria-invalid", "true")
  else field?.removeAttribute("aria-invalid")
  const message = part(hook, "account-delete-mismatch")
  if (message) message.textContent = invalid ? (message.dataset.mismatchText ?? "") : ""
}

async function run(hook: AccountDeleteHook): Promise<void> {
  if (!canSubmit(hook.state ?? "idle", isMatched(hook))) return
  setInvalid(hook, false)
  setState(hook, "busy")

  const ownerId = currentOwnerId()
  const token = document.querySelector("meta[name='csrf-token']")?.getAttribute("content") ?? ""
  const form = hook.el as HTMLFormElement

  try {
    const response = await fetch(form.getAttribute("action") ?? "/account/delete", {
      method: "POST",
      body: new URLSearchParams(new FormData(form) as unknown as Record<string, string>),
      headers: {"x-csrf-token": token, accept: "application/json"},
      credentials: "same-origin",
    })

    switch (outcome(response.status)) {
      case "deleted": {
        const body = (await response.json().catch(() => ({}))) as {redirect?: string}
        await discardOwnerData(ownerId)
        try {
          ;(await getOutbox()).stop()
        } catch {
          // The page is about to navigate away.
        }
        window.location.assign(body.redirect ?? "/sign-in")
        return
      }
      case "signed_out":
        window.location.assign(hook.el.dataset.signinUrl ?? "/sign-in")
        return
      case "mismatch":
        setState(hook, "idle")
        setInvalid(hook, true)
        setState(hook, inputChanged("idle", isMatched(hook)))
        return
      default:
        throw new Error(`delete ${response.status}`)
    }
  } catch {
    if (navigator.onLine) {
      setState(hook, "failed")
      part(hook, "account-delete-retry")?.focus()
    } else {
      hook.previous = "failed"
      setState(hook, "offline")
    }
  }
}

function connection(hook: AccountDeleteHook, online: boolean): void {
  const next = connectionChanged(hook.state ?? "idle", hook.previous ?? "idle", online)
  hook.previous = next.previous
  // The field may have changed while offline: the restored state follows the match.
  setState(hook, next.state === "offline" ? next.state : inputChanged(next.state, isMatched(hook)))
}

export const AccountDelete = {
  mounted(this: AccountDeleteHook) {
    const hook = this
    hook.word = hook.el.dataset.confirmWord ?? ""
    hook.previous = "idle"
    hook.state = navigator.onLine ? inputChanged("idle", isMatched(hook)) : "offline"
    render(hook)
    announce(hook, hook.state)

    hook.onInput = () => {
      setInvalid(hook, false)
      if (hook.state === "offline") return render(hook)
      setState(hook, inputChanged(hook.state ?? "idle", isMatched(hook)))
    }
    hook.onSubmit = event => {
      event.preventDefault()
      void run(hook)
    }
    hook.onRetry = () => void run(hook)
    hook.onOnline = () => connection(hook, true)
    hook.onOffline = () => connection(hook, false)

    part(hook, "account-delete-confirmation")?.addEventListener("input", hook.onInput)
    hook.el.addEventListener("submit", hook.onSubmit)
    part(hook, "account-delete-retry")?.addEventListener("click", hook.onRetry)
    window.addEventListener("online", hook.onOnline)
    window.addEventListener("offline", hook.onOffline)
  },

  updated(this: AccountDeleteHook) {
    this.word = this.el.dataset.confirmWord ?? ""
    if (this.state && this.state !== "offline" && this.state !== "busy") this.state = inputChanged(this.state, isMatched(this))
    render(this)
  },

  disconnected(this: AccountDeleteHook) {
    connection(this, false)
  },

  reconnected(this: AccountDeleteHook) {
    connection(this, navigator.onLine)
  },

  destroyed(this: AccountDeleteHook) {
    part(this, "account-delete-confirmation")?.removeEventListener("input", this.onInput!)
    if (this.onSubmit) this.el.removeEventListener("submit", this.onSubmit)
    if (this.onOnline) window.removeEventListener("online", this.onOnline)
    if (this.onOffline) window.removeEventListener("offline", this.onOffline)
  },
}

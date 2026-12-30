// The sign-out button of the account menu (065, US4, research R-09). A sign-out with facts that
// wait on this device asks first; a confirmed sign-out removes everything of the account from the
// device (recorder takes stay: they are in their own store); offline it is kept as an owed
// marker that the service worker finishes at the server on the next navigation.
//
//   idle ─submit, N = 0─→ proceed
//   idle ─submit, N > 0─→ warning ─#sign-out-confirm─→ proceed
//   warning ─#sign-out-cancel | Escape | menu closed─→ idle
//
// The server renders the form `#sign-out-form` with the button `#sign-out` and the hidden slot
// `#sign-out-warning` (`#sign-out-warning-text`, `#sign-out-confirm`, `#sign-out-cancel`). This
// module owns their visibility and the warning text, written as plain text.

import {discardFeatureUse} from "./feature_use"
import {tn} from "./i18n/catalog"
import {getOutbox} from "./practice/outbox"
import {SIGN_OUT_OWED, sealKeptWeek} from "./practice/kept_week"
import {sharedStore} from "./practice/store"
import {clearOwner, currentOwnerId} from "./session_owner"

/** Where an offline sign-out lands: the cached shell, which shows the signed-out notice. */
export const SIGNED_OUT_SHELL_URL = "/offline"

export type SignOutDeps = {
  /** Pending facts of `ownerId` on this device. */
  countPending: (ownerId: string) => Promise<number>
  /** Removes the account's facts, day states, streak, kept week and feature-use records. */
  discard: (ownerId: string) => Promise<void>
  /** Writes `device.sign_out_owed` for `ownerId`. */
  markOwed: (ownerId: string) => Promise<void>
  /** Forgets the device owner (confirmed sign-out only, never expiry). */
  clearOwner: () => void
  ownerId: () => string | null
  isOffline: () => boolean
  /** Sends the real form (online) or moves to the signed-out shell (offline). */
  submit: (form: HTMLFormElement) => void
  navigate: (url: string) => void
}

function defaultDeps(): SignOutDeps {
  return {
    countPending: async ownerId => (await (await sharedStore()).store.listFacts()).filter(r => r.owner_id === ownerId).length,
    discard: async ownerId => {
      // A refresh of the plan still in flight must not write it back after the removal.
      sealKeptWeek()
      const steps = [
        async () => {
          try {
            await (await getOutbox()).discardOwner(ownerId)
          } catch {
            await (await sharedStore()).store.removeOwner(ownerId)
          }
        },
        async () => (await sharedStore()).store.removeOwner(ownerId),
        () => discardFeatureUse(ownerId),
      ]
      for (const step of steps) {
        try {
          await step()
        } catch {
          // Best effort: one failing store must not keep the account's other data on the device.
        }
      }
    },
    markOwed: async ownerId => {
      await (await sharedStore()).store.putDevice({name: SIGN_OUT_OWED, owner_id: ownerId, at: new Date().toISOString()})
    },
    clearOwner: () => clearOwner(),
    ownerId: () => currentOwnerId(),
    isOffline: () => !navigator.onLine,
    submit: form => HTMLFormElement.prototype.submit.call(form),
    navigate: url => window.location.assign(url),
  }
}

function part<T extends HTMLElement>(form: HTMLElement, id: string): T | null {
  return form.querySelector<T>(`#${id}`)
}

/** Binds the guard to `form`; returns the function that unbinds it. */
export function bindSignOutGuard(form: HTMLFormElement, deps: SignOutDeps = defaultDeps()): () => void {
  const button = part<HTMLButtonElement>(form, "sign-out")
  const warning = part<HTMLElement>(form, "sign-out-warning")
  const text = part<HTMLElement>(form, "sign-out-warning-text")
  const confirm = part<HTMLButtonElement>(form, "sign-out-confirm")
  const cancel = part<HTMLButtonElement>(form, "sign-out-cancel")
  let armed = false
  let busy = false

  const disarm = (focusButton: boolean) => {
    if (!armed) return
    armed = false
    if (warning) warning.hidden = true
    if (button) button.hidden = false
    if (focusButton) button?.focus()
  }

  const arm = (count: number) => {
    armed = true
    if (text) text.textContent = tn("account.sign_out.pending_warning", count, {count})
    if (button) button.hidden = true
    if (warning) warning.hidden = false
    text?.focus()
  }

  const proceed = async () => {
    if (busy) return
    busy = true
    try {
      const ownerId = deps.ownerId()
      const offline = deps.isOffline()
      if (ownerId) {
        await deps.discard(ownerId)
        if (offline) await deps.markOwed(ownerId).catch(() => {})
      }
      deps.clearOwner()
      if (offline) deps.navigate(SIGNED_OUT_SHELL_URL)
      else deps.submit(form)
    } finally {
      busy = false
    }
  }

  const onSubmit = (event: Event) => {
    event.preventDefault()
    if (armed || busy) return
    const ownerId = deps.ownerId()
    void (ownerId ? deps.countPending(ownerId).catch(() => 0) : Promise.resolve(0)).then(count => {
      if (count > 0) arm(count)
      else void proceed()
    })
  }

  const onConfirm = () => void proceed()
  const onCancel = () => disarm(true)
  const onKeydown = (event: KeyboardEvent) => {
    if (event.key === "Escape") disarm(true)
  }

  // Closing the menu disarms the warning: the panel is hidden by the menu, not by this module.
  const panel = form.closest<HTMLElement>("#account-menu-panel")
  const observer = panel ? new MutationObserver(() => panel.hidden && disarm(false)) : null
  if (panel) observer?.observe(panel, {attributes: true, attributeFilter: ["hidden"]})

  form.addEventListener("submit", onSubmit)
  form.addEventListener("keydown", onKeydown)
  confirm?.addEventListener("click", onConfirm)
  cancel?.addEventListener("click", onCancel)

  return () => {
    observer?.disconnect()
    form.removeEventListener("submit", onSubmit)
    form.removeEventListener("keydown", onKeydown)
    confirm?.removeEventListener("click", onConfirm)
    cancel?.removeEventListener("click", onCancel)
  }
}

type SignOutGuardHook = {el: HTMLFormElement; unbind?: () => void; mounted: () => void; destroyed: () => void}

export const SignOutGuard = {
  mounted(this: SignOutGuardHook) {
    this.unbind = bindSignOutGuard(this.el)
  },
  destroyed(this: SignOutGuardHook) {
    this.unbind?.()
  },
}

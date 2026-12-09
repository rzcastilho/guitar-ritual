import {closeDialog, openDialog} from "./dialog"

export type LeaveGuardOptions = {
  /** True while there are unsaved changes the visitor would lose by leaving. */
  isDirty: () => boolean
  /** Id of the catalog `<dialog>` offering Stay / Leave anyway. */
  dialogId: string
  /** Ids of the dialog's buttons. */
  stayId?: string
  discardId?: string
  /** A form of the screen itself whose submit buttons are not exits. */
  ignoreForm?: Element
  /** Called when the visitor chose Leave anyway, before the exit proceeds. */
  onDiscard?: () => void
  /**
   * Follows a LiveView link without a full page load: `"patch"` for `data-phx-link="patch"`
   * (`this.js().patch`), `"redirect"` otherwise (`this.js().navigate`).
   */
  navigate?: (href: string, kind: "patch" | "redirect") => void
}

/**
 * Intercepts every way out of a screen with unsaved changes: clicks on links and on the
 * sign-out form (capture phase, so LiveView never sees them) and `beforeunload`.
 * Returns the function that removes every listener (R-13).
 */
export function installLeaveGuard(options: LeaveGuardOptions): () => void {
  const {isDirty, dialogId, navigate, ignoreForm, onDiscard: discarding} = options
  const stayId = options.stayId ?? "unsaved-stay"
  const discardId = options.discardId ?? "unsaved-discard"

  let pending: {href: string; trigger: Element} | null = null
  let bypass = false

  const dialog = () => {
    const el = document.getElementById(dialogId)
    return el instanceof HTMLDialogElement ? el : null
  }

  const onClick = (event: MouseEvent) => {
    if (bypass || !isDirty() || event.defaultPrevented || event.button !== 0) return
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
    const origin = event.target instanceof Element ? event.target : null
    const link = origin?.closest("a[href]") as HTMLAnchorElement | null
    const form = origin?.closest("form")
    const submit = origin?.closest("button, input[type=submit]")
    const leavingForm =
      form && form !== ignoreForm && submit && form.method.toLowerCase() === "post"
    const leavingLink =
      link &&
      link.target !== "_blank" &&
      !link.getAttribute("href")?.startsWith("#") &&
      !link.hasAttribute("download")
    const dlg = dialog()
    if (!dlg || (!leavingLink && !leavingForm)) return

    event.preventDefault()
    event.stopImmediatePropagation()
    pending = leavingForm
      ? {href: "", trigger: submit as Element}
      : {href: link?.href ?? "", trigger: link as Element}
    openDialog(dlg, pending.trigger)
  }

  const onStay = () => {
    const dlg = dialog()
    if (dlg) closeDialog(dlg)
    pending = null
  }

  const onDiscard = () => {
    const dlg = dialog()
    const leave = pending
    pending = null
    discarding?.()
    if (dlg) dlg.close()
    if (!leave) return
    bypass = true
    try {
      if (leave.trigger instanceof HTMLAnchorElement) {
        const href = leave.trigger.getAttribute("href") ?? leave.href
        const kind = leave.trigger.getAttribute("data-phx-link") === "patch" ? "patch" : "redirect"
        if (leave.trigger.hasAttribute("data-phx-link") && navigate) navigate(href, kind)
        else leave.trigger.click()
      } else if (leave.trigger instanceof HTMLElement) {
        leave.trigger.click()
      }
    } finally {
      bypass = false
    }
  }

  const onBeforeUnload = (event: BeforeUnloadEvent) => {
    if (!isDirty()) return
    event.preventDefault()
    event.returnValue = ""
  }

  document.addEventListener("click", onClick, true)
  window.addEventListener("beforeunload", onBeforeUnload)
  const stay = document.getElementById(stayId)
  const discard = document.getElementById(discardId)
  stay?.addEventListener("click", onStay)
  discard?.addEventListener("click", onDiscard)

  return () => {
    document.removeEventListener("click", onClick, true)
    window.removeEventListener("beforeunload", onBeforeUnload)
    stay?.removeEventListener("click", onStay)
    discard?.removeEventListener("click", onDiscard)
  }
}

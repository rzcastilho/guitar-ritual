const opener = new WeakMap<HTMLDialogElement, Element | null>()

/** Opens `dialog` as a modal and remembers the element to give focus back to. */
export function openDialog(dialog: HTMLDialogElement, trigger?: Element | null): void {
  opener.set(dialog, trigger ?? document.activeElement)
  if (!dialog.open) dialog.showModal()
}

/** Closes `dialog` (also what `Esc` does) and returns focus to where it was opened. */
export function closeDialog(dialog: HTMLDialogElement): void {
  if (dialog.open) dialog.close()
  restoreFocus(dialog)
}

function restoreFocus(dialog: HTMLDialogElement): void {
  const el = opener.get(dialog)
  opener.delete(dialog)
  if (el instanceof HTMLElement && el.isConnected) el.focus()
}

function target(event: Event): HTMLDialogElement | null {
  const el = event.target
  return el instanceof HTMLDialogElement ? el : null
}

/** Wires `gr:open-dialog` / `gr:close-dialog` events (dispatched with `JS.dispatch`). */
export function initDialogs(): void {
  window.addEventListener("gr:open-dialog", event => {
    const dialog = target(event)
    if (dialog) openDialog(dialog)
  })
  window.addEventListener("gr:close-dialog", event => {
    const dialog = target(event)
    if (dialog) closeDialog(dialog)
  })
  // `close` does not bubble; capture it so Esc also returns focus.
  document.addEventListener(
    "close",
    event => {
      const dialog = target(event)
      if (!dialog) return
      restoreFocus(dialog)
      // Dismissing (Esc) counts as the dialog's "no" answer when it names one.
      const answer = dialog.dataset.closeClick
      if (answer) document.querySelector<HTMLElement>(answer)?.click()
    },
    true,
  )
}

type Payload = {id?: string} | undefined

type ClipHook = {
  el: HTMLElement
  handleEvent?: (event: string, cb: (payload?: unknown) => void) => void
}

/**
 * Focuses the element named by `clip:focus`, on the next frame so the patch that
 * adds or removes it has landed.
 */
export function focusById(id: string | undefined): void {
  if (!id) return
  requestAnimationFrame(() => document.getElementById(id)?.focus())
}

/** Focuses the first invalid field of the add-clip fields. */
export function focusFirstInvalid(): void {
  requestAnimationFrame(() =>
    document.querySelector<HTMLElement>('#clip-fields [aria-invalid="true"]')?.focus(),
  )
}

/** Registers the clip focus events on an editor hook (contracts/http-routes.md). */
export function bindClipEvents(hook: ClipHook): void {
  hook.handleEvent?.("clip:focus", payload => focusById((payload as Payload)?.id))
  hook.handleEvent?.("clip:focus_invalid", () => focusFirstInvalid())
}

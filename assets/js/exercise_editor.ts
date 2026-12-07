import {closeDialog, openDialog} from "./dialog"

type CategoryInfo = {label: string; token: string}

function field(form: HTMLFormElement, name: string): string {
  const el = form.elements.namedItem(`exercise[${name}]`)
  if (el instanceof RadioNodeList) return el.value
  return el instanceof HTMLInputElement || el instanceof HTMLTextAreaElement ? el.value : ""
}

function fill(template: string, bindings: Record<string, string>): string {
  return template.replace(/\{(\w+)\}/g, (_, key: string) => bindings[key] ?? "")
}

/**
 * Writes the summary panel from the form values alone, so it follows typing
 * without a server round trip (works offline). Text comes from `data-*` templates.
 */
export function renderSummary(form: HTMLFormElement, panel: HTMLElement): void {
  const categories = JSON.parse(panel.dataset.categories ?? "{}") as Record<string, CategoryInfo>
  const set = (id: string, value: string) => {
    const el = panel.querySelector(`#${id}`)
    if (el) el.textContent = value
  }

  const info = categories[field(form, "category")]
  const badge = panel.querySelector("#summary-category")
  if (info && badge) {
    const marker = badge.querySelector<HTMLElement>(".category-marker")
    const name = badge.querySelector(".category-name")
    if (marker) marker.style.background = `var(${info.token})`
    if (name) name.textContent = info.label
  }

  set("summary-name", field(form, "name").trim() || (panel.dataset.untitled ?? ""))
  set(
    "summary-duration",
    fill(panel.dataset.durationTemplate ?? "", {count: field(form, "default_duration_minutes")}),
  )
  set(
    "summary-tempo",
    fill(panel.dataset.tempoTemplate ?? "", {
      start: field(form, "default_start_bpm"),
      target: field(form, "default_target_bpm"),
    }),
  )
}

const FIELDS = [
  "name",
  "category",
  "default_duration_minutes",
  "default_start_bpm",
  "default_target_bpm",
  "instructions",
] as const

/** Current form values, normalised like the server does (trimmed name). */
export function formValues(form: HTMLFormElement): Record<string, string> {
  const values: Record<string, string> = {}
  for (const name of FIELDS) values[name] = field(form, name)
  values.name = values.name.trim()
  return values
}

/** True when the form differs from the stored values in `data-baseline`. */
export function isDirty(form: HTMLFormElement): boolean {
  if (!form.dataset.baseline) return false
  let baseline: Record<string, string>
  try {
    baseline = JSON.parse(form.dataset.baseline ?? "{}") as Record<string, string>
  } catch {
    return false
  }
  const current = formValues(form)
  return FIELDS.some(name => current[name] !== (name === "name" ? (baseline[name] ?? "").trim() : (baseline[name] ?? "")))
}

type HookContext = {
  el: HTMLFormElement
  handleEvent?: (event: string, cb: (payload?: unknown) => void) => void
  js?: () => {navigate(href: string): void}
  dirty?: boolean
  offline?: boolean
  cleanup?: () => void
}

/**
 * Shows the server-rendered failed-save message (from a `<template>`) in the alert
 * region without touching the form values (R-06).
 */
export function showOfflineMessage(form: HTMLFormElement): void {
  const template = form.querySelector<HTMLTemplateElement>("#exercise-offline-message")
  const alert = document.getElementById("exercise-alert")
  if (!template || !alert) return
  const message = document.createElement("p")
  message.textContent = template.content.textContent?.trim() ?? ""
  alert.replaceChildren(message)
}

function dialog(): HTMLDialogElement | null {
  const el = document.getElementById("unsaved-changes-dialog")
  return el instanceof HTMLDialogElement ? el : null
}

/** LiveView hook of the exercise form (contracts/ui-screens.md § 2). */
export const ExerciseEditor = {
  mounted(this: HookContext & {updated(): void}) {
    const update = () => this.updated()
    this.el.addEventListener("input", update)
    this.el.addEventListener("change", update)
    this.dirty = false
    this.updated()

    // The event may arrive before or after the patch that adds `aria-invalid`, so focus on
    // the next frame, once the DOM has settled.
    this.handleEvent?.("exercise:focus_invalid", () => {
      requestAnimationFrame(() =>
        this.el.querySelector<HTMLElement>('[aria-invalid="true"]')?.focus(),
      )
    })

    this.handleEvent?.("exercise:open_dialog", (payload?: unknown) => {
      const id = (payload as {id?: string} | undefined)?.id
      requestAnimationFrame(() => {
        const dlg = id ? document.getElementById(id) : null
        if (dlg instanceof HTMLDialogElement) openDialog(dlg)
      })
    })

    const onSubmit = (event: Event) => {
      // The socket can stay open for a while after the network drops, so the browser's own
      // online state counts too.
      if (!(this.offline || !navigator.onLine) || event.target !== this.el) return
      event.preventDefault()
      event.stopImmediatePropagation()
      showOfflineMessage(this.el)
    }
    window.addEventListener("submit", onSubmit, true)

    let pending: {href: string; trigger: Element} | null = null
    let bypass = false

    const onClick = (event: MouseEvent) => {
      if (bypass || !this.dirty || event.defaultPrevented || event.button !== 0) return
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
      const origin = event.target instanceof Element ? event.target : null
      const link = origin?.closest("a[href]") as HTMLAnchorElement | null
      const signOut = origin?.closest("form")
      const submit = origin?.closest("button, input[type=submit]")
      const leavingForm =
        signOut && signOut !== this.el && submit && signOut.method.toLowerCase() === "post"
      const leavingLink =
        link && link.target !== "_blank" && !link.getAttribute("href")?.startsWith("#") && !link.hasAttribute("download")
      const dlg = dialog()
      if (!dlg || (!leavingLink && !leavingForm)) return

      event.preventDefault()
      event.stopImmediatePropagation()
      pending = {href: link?.href ?? "", trigger: (leavingLink ? link : submit) as Element}
      if (leavingForm) pending = {href: "", trigger: submit as Element}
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
      this.dirty = false
      if (dlg) dlg.close()
      if (!leave) return
      bypass = true
      try {
        if (leave.trigger instanceof HTMLAnchorElement) {
          const href = leave.trigger.getAttribute("href") ?? leave.href
          if (leave.trigger.hasAttribute("data-phx-link") && this.js) this.js().navigate(href)
          else leave.trigger.click()
        } else if (leave.trigger instanceof HTMLElement) {
          leave.trigger.click()
        }
      } finally {
        bypass = false
      }
    }

    const onBeforeUnload = (event: BeforeUnloadEvent) => {
      if (!this.dirty) return
      event.preventDefault()
      event.returnValue = ""
    }

    document.addEventListener("click", onClick, true)
    window.addEventListener("beforeunload", onBeforeUnload)
    const stay = document.getElementById("unsaved-stay")
    const discard = document.getElementById("unsaved-discard")
    stay?.addEventListener("click", onStay)
    discard?.addEventListener("click", onDiscard)

    this.cleanup = () => {
      document.removeEventListener("click", onClick, true)
      window.removeEventListener("beforeunload", onBeforeUnload)
      window.removeEventListener("submit", onSubmit, true)
      stay?.removeEventListener("click", onStay)
      discard?.removeEventListener("click", onDiscard)
    }
  },

  disconnected(this: HookContext) {
    this.offline = true
  },

  reconnected(this: HookContext) {
    this.offline = false
    const alert = document.getElementById("exercise-alert")
    if (alert) alert.textContent = ""
  },

  updated(this: HookContext) {
    const panel = document.getElementById("exercise-summary")
    if (panel) renderSummary(this.el, panel)
    this.dirty = isDirty(this.el)
  },

  destroyed(this: HookContext) {
    this.cleanup?.()
  },
}

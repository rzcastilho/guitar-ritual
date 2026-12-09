import {t} from "./i18n/catalog"
import {openDialog} from "./dialog"
import {installLeaveGuard} from "./leave_guard"
import {SaveIndicator} from "./states/save_indicator"
import {bindTwoPressDelete} from "./two_press_delete"

/** Without an `exercise:save_result` after this long, the save counts as failed. */
export const SAVE_RESULT_TIMEOUT_MS = 10_000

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

  const counts = JSON.parse(panel.dataset.materialCounts ?? "{}") as Record<string, string>
  const clipCount = form.querySelectorAll(".clip-row").length
  const material = counts[String(clipCount)]
  if (material !== undefined && clipCount > 0) set("summary-videos", material)
  const list = panel.querySelector<HTMLElement>("#summary-material")
  const instructionsOnly = panel.querySelector<HTMLElement>("#summary-instructions-only")
  if (list) list.hidden = clipCount === 0
  if (instructionsOnly) instructionsOnly.hidden = clipCount > 0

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

/**
 * The value after pressing − (`direction` -1) or + (1) on a stepper: the next multiple of `step`
 * counted from `min`, kept inside `[min, max]`. An empty or unreadable value starts at `min`.
 */
export function stepValue(current: string, direction: -1 | 1, min: number, max: number, step: number): number {
  const value = Number.parseFloat(current)
  if (!Number.isFinite(value)) return min
  const clamped = Math.min(Math.max(value, min), max)
  const steps = (clamped - min) / step
  const next = direction > 0 ? Math.floor(steps + 1e-9) + 1 : Math.ceil(steps - 1e-9) - 1
  return Math.min(Math.max(min + next * step, min), max)
}

function stepperInput(button: HTMLElement): HTMLInputElement | null {
  const input = document.getElementById(button.getAttribute("aria-controls") ?? "")
  return input instanceof HTMLInputElement ? input : null
}

/** Disables − at the minimum and + at the maximum of every stepper in the form. */
export function syncSteppers(form: HTMLElement): void {
  for (const button of form.querySelectorAll<HTMLButtonElement>("[data-stepper-step]")) {
    const input = stepperInput(button)
    if (!input) continue
    const value = Number.parseFloat(input.value)
    const atLimit =
      Number.isFinite(value) &&
      (Number(button.dataset.stepperStep) < 0 ? value <= Number(input.min) : value >= Number(input.max))
    if (atLimit && document.activeElement === button) {
      const other = form.querySelector<HTMLElement>(`[data-stepper-step][aria-controls="${input.id}"]:not(#${button.id})`)
      other?.focus()
    }
    button.disabled = atLimit
  }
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

type ClipTuple = [string, number, number, string, boolean]

/** The clips of the list as `[video_id, start, end, name, loop]`, in order (R-05). */
export function clipTuples(form: HTMLFormElement): ClipTuple[] {
  return Array.from(form.querySelectorAll<HTMLElement>(".clip-row")).map(row => {
    const value = (key: string) =>
      row.querySelector<HTMLInputElement>(`input[name$="[${key}]"]`)?.value ?? ""
    const toggle = row.querySelector<HTMLInputElement>('input[type="checkbox"][name$="[loop]"]')
    const loop = toggle ? toggle.checked : value("loop") === "true"
    return [value("video_id"), Number(value("start_seconds")), Number(value("end_seconds")), value("name"), loop]
  })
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
  const stored = (baseline as unknown as {clips?: unknown}).clips ?? []
  if (JSON.stringify(clipTuples(form)) !== JSON.stringify(stored)) return true
  return FIELDS.some(name => current[name] !== (name === "name" ? (baseline[name] ?? "").trim() : (baseline[name] ?? "")))
}

type HookContext = {
  el: HTMLFormElement
  pushEvent?: (event: string, payload: Record<string, unknown>, reply: (payload: Record<string, unknown>) => void) => void
  handleEvent?: (event: string, cb: (payload?: unknown) => void) => void
  js?: () => {navigate(href: string): void}
  dirty?: boolean
  offline?: boolean
  indicator?: SaveIndicator
  saveTimer?: ReturnType<typeof setTimeout>
  cleanup?: () => void
}

/**
 * Shows the server-rendered "clip not added" message in `#clip-alert`; the typed values
 * stay where they are (R-16).
 */
export function showClipOfflineMessage(): void {
  const template = document.getElementById("clip-offline-message")
  const alert = document.getElementById("clip-alert")
  if (!(template instanceof HTMLTemplateElement) || !alert) return
  const message = document.createElement("p")
  message.textContent = template.content.textContent?.trim() ?? ""
  alert.replaceChildren(message)
}

/** LiveView hook of the exercise form (contracts/ui-screens.md § 2). */
export const ExerciseEditor = {
  mounted(this: HookContext & {updated(): void}) {
    const update = () => this.updated()
    // Typing in the form ends the sticky "Saved. View exercises" (the clip fields do not count).
    const edited = (event: Event) => {
      const target = event.target
      const inForm = target instanceof HTMLInputElement || target instanceof HTMLTextAreaElement
      if (inForm && target.form === this.el && this.indicator?.state === "saved") this.indicator.clear()
    }
    const onStep = (event: Event) => {
      const button = event.target instanceof Element ? event.target.closest<HTMLButtonElement>("[data-stepper-step]") : null
      const input = button && stepperInput(button)
      if (!button || !input || button.disabled) return
      const direction = Number(button.dataset.stepperStep) < 0 ? -1 : 1
      input.value = String(stepValue(input.value, direction, Number(input.min), Number(input.max), Number(input.step) || 1))
      input.dispatchEvent(new Event("input", {bubbles: true}))
    }
    this.el.addEventListener("input", edited)
    this.el.addEventListener("input", update)
    this.el.addEventListener("change", update)
    this.el.addEventListener("click", onStep)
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

    const indicator = new SaveIndicator({
      retryId: "exercise-save-retry",
      onRetry: () => this.el.requestSubmit(),
      el: document.getElementById("exercise-save-indicator"),
    })
    this.indicator = indicator

    const stopTimer = () => {
      clearTimeout(this.saveTimer)
      this.saveTimer = undefined
    }

    this.handleEvent?.("exercise:save_result", (payload?: unknown) => {
      stopTimer()
      const status = (payload as {status?: string} | undefined)?.status
      if (status === "saved") {
        const href = document.getElementById("exercise-save-indicator")?.dataset.viewHref
        indicator.saved({
          sticky: true,
          link: href ? {id: "exercise-saved-view", href, label: t("editor.view_exercises")} : undefined,
        })
      }
      else if (status === "failed") indicator.notSaved()
      else indicator.clear()
    })

    const onSubmit = (event: Event) => {
      const clipForm = event.target instanceof HTMLFormElement && event.target.id === "clip-form"
      if (event.target !== this.el && !clipForm) return
      // The socket can stay open for a while after the network drops, so the browser's own
      // online state counts too.
      if (this.offline || !navigator.onLine) {
        event.preventDefault()
        event.stopImmediatePropagation()
        if (clipForm) showClipOfflineMessage()
        else indicator.notSaved()
        return
      }
      if (clipForm) return
      indicator.saving()
      stopTimer()
      this.saveTimer = setTimeout(() => indicator.notSaved(), SAVE_RESULT_TIMEOUT_MS)
    }
    window.addEventListener("submit", onSubmit, true)

    const announcer = () => document.getElementById("exercise-announcer")
    const unbindDelete = bindTwoPressDelete(this.el, {
      pushEvent: (event, payload, reply) => this.pushEvent?.(event, payload, reply),
      announce: text => {
        const el = announcer()
        if (el) el.textContent = text
      },
      failedMessage: this.el.dataset.failedMessage ?? "",
      onDeleted: () => {
        this.dirty = false
      },
      isOffline: () => Boolean(this.offline) || !navigator.onLine,
    })

    const uninstallGuard = installLeaveGuard({
      isDirty: () => Boolean(this.dirty),
      dialogId: "unsaved-changes-dialog",
      ignoreForm: this.el,
      onDiscard: () => {
        this.dirty = false
      },
      navigate: href => this.js?.().navigate(href),
    })

    this.cleanup = () => {
      unbindDelete()
      this.el.removeEventListener("input", edited)
      this.el.removeEventListener("click", onStep)
      uninstallGuard()
      stopTimer()
      indicator.destroy()
      window.removeEventListener("submit", onSubmit, true)
    }
  },

  disconnected(this: HookContext) {
    this.offline = true
  },

  reconnected(this: HookContext) {
    this.offline = false
    for (const id of ["exercise-alert", "clip-alert"]) {
      const alert = document.getElementById(id)
      if (alert) alert.textContent = ""
    }
  },

  updated(this: HookContext) {
    const panel = document.getElementById("exercise-summary")
    if (panel) renderSummary(this.el, panel)
    syncSteppers(this.el)
    this.dirty = isDirty(this.el)
  },

  destroyed(this: HookContext) {
    this.cleanup?.()
  },
}

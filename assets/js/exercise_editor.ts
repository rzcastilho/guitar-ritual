import {onLanguageChanged, t, tn} from "./i18n/catalog"
import {formatBlock} from "./i18n/format"
import {openDialog} from "./dialog"
import {installLeaveGuard} from "./leave_guard"
import {SaveIndicator} from "./states/save_indicator"
import {bindTwoPressDelete} from "./two_press_delete"
import {stepValue, stepperInput, syncSteppers} from "./stepper"
import type {Variation} from "./tablature/model"
import {sameVariations} from "./tablature/variations"
import {sameFretboard, type FretboardConfig} from "./fretboard/model"
import {diagramName} from "./music/theory"
import {parseList as parseChords, sameChords} from "./chords/model"
import {focusById} from "./video_clips"

export {stepValue, syncSteppers}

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

  // One row per kind of material (#52): counts, the tablature state and the fretboard name.
  const clipRows = form.querySelectorAll(".clip-row").length
  const audioRows = form.querySelectorAll(".audio-row").length
  set("summary-clips-count", String(clipRows))
  set("summary-audio-count", String(audioRows))

  const tablatures = parseTablatures(form)
  const tablatureWritten = !!tablatures && tablatures.some(v => v.notes.length > 0)
  set("summary-tablature-state", t(tablatureWritten ? "tablature.summary.written" : "tablature.summary.blank"))

  const fretboard = parseFretboard(form)
  set(
    "summary-fretboard-state",
    fretboard ? diagramName(fretboard, t) : (panel.dataset.fretboardBlank ?? ""),
  )

  const chords = parseChordsInput(form)
  set("summary-chords-state", chords.length > 0 ? tn("editor.summary.chords.count", chords.length) : t("editor.summary.chords.none"))

  set("summary-name", field(form, "name").trim() || (panel.dataset.untitled ?? ""))
  set(
    "summary-duration",
    formatBlock(Number(field(form, "default_duration_minutes")) || 0),
  )
  set(
    "summary-tempo",
    fill(panel.dataset.tempoTemplate ?? "", {
      start: field(form, "default_start_bpm"),
      target: field(form, "default_target_bpm"),
    }),
  )
}

/** The parts of the material line, in the fixed order videos · audio · tablature · chords · fretboard. */
export function materialParts(clips: number, audio: number, tablature: boolean, chords: number, fretboard: boolean): string[] {
  const parts: string[] = []
  if (clips > 0) parts.push(tn("exercise.material.part.videos", clips))
  if (audio > 0) parts.push(tn("exercise.material.part.audio", audio))
  if (tablature) parts.push(t("exercise.material.part.tablature"))
  if (chords > 0) parts.push(tn("exercise.material.part.chords", chords))
  if (fretboard) parts.push(t("exercise.material.part.fretboard"))
  return parts
}

/** The tablatures in the hidden input of the form; `null` when absent or unreadable. */
function parseTablatures(form: HTMLFormElement): Variation[] | null {
  const input = form.querySelector<HTMLInputElement>("#exercise_tablatures")
  if (!input) return null
  try {
    const list = JSON.parse(input.value) as unknown
    return Array.isArray(list) ? (list as Variation[]) : null
  } catch {
    return null
  }
}

/** The fretboard in the hidden input; `null` for Blank, absent or unreadable. */
function parseFretboard(form: HTMLFormElement): FretboardConfig | null {
  const input = form.querySelector<HTMLInputElement>("#exercise_fretboard")
  if (!input || input.value === "blank") return null
  try {
    return JSON.parse(input.value) as FretboardConfig
  } catch {
    return null
  }
}

/** The chord list in the hidden input; `[]` when absent or unreadable. */
function parseChordsInput(form: HTMLFormElement): ReturnType<typeof parseChords> {
  return parseChords(form.querySelector<HTMLInputElement>("#exercise_chords")?.value)
}

/**
 * The chord list differs from the baseline, or the draft being drawn was touched (C-9): a draft
 * never added is not stored, but it still marks the exercise unsaved.
 */
function chordsDirty(form: HTMLFormElement, baseline: {chords?: unknown}): boolean {
  const input = form.querySelector<HTMLInputElement>("#exercise_chords")
  if (!input) return false
  if (form.querySelector<HTMLElement>("#chord-editor")?.dataset.draftTouched === "true") return true
  if (baseline.chords === undefined) return false
  const stored = typeof baseline.chords === "string" ? parseChords(baseline.chords) : (baseline.chords as ReturnType<typeof parseChords>)
  return !sameChords(parseChordsInput(form), stored)
}

/** The chord label mode in the hidden input differs from the baseline (R-10). */
function chordModeDirty(form: HTMLFormElement, baseline: {chord_label_mode?: string}): boolean {
  const input = form.querySelector<HTMLInputElement>("#exercise_chord_label_mode")
  if (!input || baseline.chord_label_mode === undefined) return false
  return input.value !== baseline.chord_label_mode
}

/** The diagram differs from the baseline value (`"blank"` or JSON), compared by value. */
function fretboardDirty(form: HTMLFormElement, baseline: {fretboard?: string}): boolean {
  const input = form.querySelector<HTMLInputElement>("#exercise_fretboard")
  if (!input || baseline.fretboard === undefined) return false
  const parse = (value: string): FretboardConfig | null | undefined => {
    if (value === "blank") return null
    try {
      return JSON.parse(value) as FretboardConfig
    } catch {
      return undefined
    }
  }
  const current = parse(input.value)
  const stored = parse(baseline.fretboard)
  if (current === undefined || stored === undefined) return current !== stored
  return !sameFretboard(current, stored)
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

type ClipTuple = [string, number | null, number | null, string | null, boolean]

/** The clips of the list as `[video_id, start|null, end|null, name|null, loop]`, in order (R-05). */
export function clipTuples(form: HTMLFormElement): ClipTuple[] {
  return Array.from(form.querySelectorAll<HTMLElement>(".clip-row")).map(row => {
    const value = (key: string) =>
      row.querySelector<HTMLInputElement>(`input[name$="[${key}]"]`)?.value ?? ""
    const seconds = (key: string) => (value(key) === "" ? null : Number(value(key)))
    const toggle = row.querySelector<HTMLInputElement>('input[type="checkbox"][name$="[loop]"]')
    const loop = toggle ? toggle.checked : value("loop") === "true"
    return [value("video_id"), seconds("start_seconds"), seconds("end_seconds"), value("name") || null, loop]
  })
}

type AudioTuple = [string, number | null, number | null, string | null, string, boolean]

/** The audio items of the list as `[url, start|null, end|null, name|null, kind, loop]`, in order. */
export function audioTuples(form: HTMLFormElement): AudioTuple[] {
  return Array.from(form.querySelectorAll<HTMLElement>(".audio-row")).map(row => {
    const value = (key: string) =>
      row.querySelector<HTMLInputElement>(`input[name$="[${key}]"]`)?.value ?? ""
    const seconds = (key: string) => (value(key) === "" ? null : Number(value(key)))
    return [
      value("url"),
      seconds("start_seconds"),
      seconds("end_seconds"),
      value("name") || null,
      value("kind"),
      value("loop") === "true",
    ]
  })
}

/**
 * Tuning and tablatures differ from the baseline, compared by value (editor-form.md § 6): a label,
 * the order, an added or removed tablature, a tempo hint or a note all count.
 */
function tablatureDirty(form: HTMLFormElement, baseline: {tablatures?: Variation[]; tuning?: string}): boolean {
  const input = form.querySelector<HTMLInputElement>("#exercise_tablatures")
  if (!input || !baseline.tablatures) return false
  const tuning = form.querySelector<HTMLInputElement>("#exercise_tuning")
  if (tuning && baseline.tuning !== undefined && tuning.value !== baseline.tuning) return true
  const current = parseTablatures(form)
  return current === null || !sameVariations(current, baseline.tablatures)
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
  const storedAudio = (baseline as unknown as {audio_items?: unknown}).audio_items ?? []
  if (JSON.stringify(audioTuples(form)) !== JSON.stringify(storedAudio)) return true
  if (tablatureDirty(form, baseline as unknown as {tablatures?: Variation[]; tuning?: string})) return true
  if (fretboardDirty(form, baseline as unknown as {fretboard?: string})) return true
  if (chordsDirty(form, baseline as unknown as {chords?: unknown})) return true
  if (chordModeDirty(form, baseline as unknown as {chord_label_mode?: string})) return true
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

/**
 * One primary button per visible area (02 § 1.4): while the page header's Save is on screen, the
 * bottom action bar stays in the flow; it sticks (`data-sticky`) only once that Save has scrolled out
 * of view, so the two "Save exercise" buttons are never in view together.
 */
export function watchHeaderActions(): () => void {
  const header = document.querySelector("#exercise-editor-header .page-header-aside")
  const bar = document.getElementById("exercise-editor-actions")
  if (!header || !bar || typeof IntersectionObserver === "undefined") return () => {}
  const observer = new IntersectionObserver(entries => {
    for (const entry of entries) bar.toggleAttribute("data-sticky", !entry.isIntersecting)
  })
  observer.observe(header)
  return () => observer.disconnect()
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
    // A tablature or fretboard edit counts as typing in the form, and moves the dirty check.
    const onTablature = () => {
      if (this.indicator?.state === "saved") this.indicator.clear()
      update()
    }
    this.el.addEventListener("fm:tablature-change", onTablature)
    this.el.addEventListener("fm:fretboard-change", onTablature)
    this.el.addEventListener("fm:chords-change", onTablature)
    this.dirty = false
    this.updated()

    // The event may arrive before or after the patch that adds `aria-invalid`, so focus on
    // the next frame, once the DOM has settled.
    this.handleEvent?.("exercise:focus_invalid", () => {
      requestAnimationFrame(() =>
        this.el.querySelector<HTMLElement>('[aria-invalid="true"]')?.focus(),
      )
    })

    // A refusal notice (feature 068) takes focus after the patch, which would otherwise hand
    // focus back to the Save button.
    this.handleEvent?.("exercise:focus_notice", (payload?: unknown) => {
      requestAnimationFrame(() => focusById((payload as {id?: string} | undefined)?.id))
    })

    this.handleEvent?.("audio:focus", (payload?: unknown) =>
      focusById((payload as {id?: string} | undefined)?.id),
    )
    this.handleEvent?.("audio:focus_invalid", () => {
      requestAnimationFrame(() =>
        document.querySelector<HTMLElement>('#audio-fields [aria-invalid="true"]')?.focus(),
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

    // A language change redraws catalog text only: the summary panel and the "View exercises" link.
    const offLanguage = onLanguageChanged(() => {
      const panel = document.getElementById("exercise-summary")
      if (panel) renderSummary(this.el, panel)
      const link = document.getElementById("exercise-saved-view")
      if (link) link.textContent = t("editor.view_exercises")
    })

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

    const stopBarWatch = watchHeaderActions()

    this.cleanup = () => {
      offLanguage()
      stopBarWatch()
      unbindDelete()
      this.el.removeEventListener("input", edited)
      this.el.removeEventListener("click", onStep)
      this.el.removeEventListener("fm:tablature-change", onTablature)
      this.el.removeEventListener("fm:fretboard-change", onTablature)
      this.el.removeEventListener("fm:chords-change", onTablature)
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
    for (const id of ["exercise-alert", "clip-alert", "audio-alert"]) {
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

// LiveView hook of the tablature editor (contracts/ui-tablature.md § 1, editor-form.md).
// The hook owns `#tablature-editor` (`phx-update="ignore"`): it builds the controls and the
// staff, keeps the two hidden inputs in step with the state and never sends a server event,
// so typing never waits for the network.
import {onLanguageChanged, t, tn} from "../i18n/catalog"
import {closeDialog, openDialog} from "../dialog"
import {stringNames, TUNINGS} from "../music/theory"
import {affectsTuning} from "../fretboard/model"
import {
  addMeasure,
  canAddMeasure,
  canRemoveMeasure,
  capacity,
  clear,
  defaultState,
  describe,
  digit,
  erase,
  fromPayload,
  hiddenAfter,
  MAX_MEASURES,
  move,
  needsClearConfirm,
  needsTuningConfirm,
  tuningWarningKey,
  noteAt,
  removeMeasure,
  select,
  serialize,
  setSignature,
  setTuning,
  SIGNATURES,
  techniquesEnabled,
  toggleMuted,
  toggleTechnique,
  type Mark,
  type Signature,
  type Direction,
  type TabState,
  type Tablature,
} from "./model"
import {cellId, patchCell, patchSelection, renderEditor} from "./staff"

type Payload = Tablature & {tuning: TabState["tuning"]}

const TECHNIQUES: ReadonlyArray<{id: string; mark: Mark; key: string}> = [
  {id: "h", mark: "h", key: "tablature.technique.h"},
  {id: "p", mark: "p", key: "tablature.technique.p"},
  {id: "slide", mark: "/", key: "tablature.technique.slide"},
  {id: "b", mark: "b", key: "tablature.technique.b"},
  {id: "vibrato", mark: "~", key: "tablature.technique.vibrato"},
]

const ARROWS: Record<string, Direction> = {
  ArrowLeft: "left",
  ArrowRight: "right",
  ArrowUp: "up",
  ArrowDown: "down",
}

function button(id: string, className: string, text: string, label?: string): HTMLButtonElement {
  const el = document.createElement("button")
  el.type = "button"
  el.id = id
  el.className = className
  el.textContent = text
  if (label) el.setAttribute("aria-label", label)
  return el
}

function readInitial(el: HTMLElement): TabState {
  try {
    return fromPayload(JSON.parse(el.dataset.initial ?? "") as Payload)
  } catch {
    return defaultState()
  }
}

export type EditorHandle = {
  /** Replaces the whole state (server-stored value). */
  replace(payload: Payload): void
  state(): TabState
  destroy(): void
}

/** Builds the editor inside `el` (the `#tablature-editor` container). */
export function mountEditor(el: HTMLElement): EditorHandle {
  let state = readInitial(el)
  const tuningInput = el.querySelector<HTMLInputElement>("#exercise_tuning")
  const tablatureInput = el.querySelector<HTMLInputElement>("#exercise_tablature")

  const meta = document.createElement("p")
  meta.id = "tablature-meta"
  meta.className = "tab-meta"

  /** A visible label over a control group, the group named by it (#52). */
  const captions: Array<{caption: HTMLElement; key: string}> = []
  const labelled = (id: string, labelKey: string, group: HTMLElement): HTMLElement => {
    const wrap = document.createElement("div")
    wrap.className = "tab-control"
    const caption = document.createElement("span")
    caption.id = `${id}-label`
    caption.className = "field-label"
    caption.textContent = t(labelKey)
    group.removeAttribute("aria-label")
    group.setAttribute("aria-labelledby", caption.id)
    wrap.append(caption, group)
    captions.push({caption, key: labelKey})
    return wrap
  }

  const segmented = <V extends string>(
    id: string,
    label: string,
    values: readonly V[],
    text: (value: V) => string,
  ) => {
    const group = document.createElement("div")
    group.id = `tablature-${id}`
    group.className = "segmented tab-segmented"
    group.setAttribute("role", "group")
    group.setAttribute("aria-label", label)
    const buttons = values.map((value) => {
      const b = button(`tablature-${id}-${value.replace("/", "-")}`, "segmented-option", text(value))
      b.dataset.value = value
      b.setAttribute("aria-pressed", "false")
      return b
    })
    group.append(...buttons)
    return {group, buttons}
  }
  const signatureGroup = segmented("signature", t("tablature.signature.label"), SIGNATURES, (v) => v)
  const tuningGroup = segmented("tuning", t("tablature.tuning.label"), TUNINGS, (v) =>
    t(`tablature.tuning.${v}`),
  )

  // Measure actions share the standard outline button (#52).
  const addButton = button("tablature-add-measure", "outline-button button-compact", t("tablature.button.add_measure"))
  const removeButton = button("tablature-remove-measure", "outline-button button-compact", t("tablature.button.remove_measure"))
  const clearButton = button("tablature-clear", "outline-button button-compact", t("tablature.button.clear"))
  const limit = document.createElement("p")
  limit.id = "tablature-limit"
  limit.className = "tab-limit"
  limit.textContent = t("tablature.limit")
  const toolbar = document.createElement("div")
  toolbar.className = "tab-toolbar"
  toolbar.append(addButton, removeButton, clearButton)

  const well = document.createElement("div")
  well.id = "tablature-well"
  well.className = "tab-well"

  const status = document.createElement("p")
  status.id = "tablature-status"
  status.className = "tab-status"
  status.setAttribute("role", "status")

  // Keypad (#52): the digits and a worded "Apagar" key, and the position arrows as their own group.
  const pad = document.createElement("div")
  pad.id = "tablature-pad"
  pad.className = "tab-pad"
  pad.setAttribute("role", "group")
  pad.setAttribute("aria-label", t("tablature.pad.label"))
  const prev = button("tablature-prev", "tab-key", "←", t("tablature.nav.prev"))
  const next = button("tablature-next", "tab-key", "→", t("tablature.nav.next"))
  const erase_ = button("tablature-erase", "tab-key tab-key--erase", t("tablature.pad.erase"))
  for (let d = 0; d <= 9; d += 1) pad.append(button(`tablature-digit-${d}`, "tab-key", String(d)))
  pad.append(erase_)
  const nav = document.createElement("div")
  nav.id = "tablature-nav"
  nav.className = "tab-pad"
  nav.setAttribute("role", "group")
  nav.setAttribute("aria-label", t("tablature.nav.label"))
  nav.append(prev, next)
  const keypad = document.createElement("div")
  keypad.className = "tab-keypad"
  keypad.append(labelled("tablature-pad", "tablature.pad.label", pad), labelled("tablature-nav", "tablature.nav.label", nav))

  // Techniques: worded chips (no letter prefixes) and a hint while no note is selected (#52).
  const techniques = document.createElement("div")
  techniques.id = "tablature-techniques"
  techniques.className = "tab-pad tab-techniques"
  techniques.setAttribute("role", "group")
  techniques.setAttribute("aria-label", t("tablature.techniques.label"))
  const techniqueButtons = TECHNIQUES.map(({id, mark, key}) => {
    const chip = button(`tablature-technique-${id}`, "tab-key tab-chip", t(key))
    chip.dataset.mark = mark
    chip.setAttribute("aria-pressed", "false")
    return chip
  })
  const mutedButton = button("tablature-muted", "tab-key tab-chip", t("tablature.muted"))
  mutedButton.setAttribute("aria-pressed", "false")
  techniques.append(...techniqueButtons, mutedButton)
  const techniquesHint = document.createElement("p")
  techniquesHint.id = "tablature-techniques-hint"
  techniquesHint.className = "field-hint tab-techniques-hint"
  techniquesHint.textContent = t("tablature.techniques.hint")
  techniques.setAttribute("aria-describedby", techniquesHint.id)
  const techniquesControl = labelled("tablature-techniques", "tablature.techniques.label", techniques)
  techniquesControl.append(techniquesHint)

  const controls = document.createElement("div")
  controls.className = "tab-controls"
  controls.append(
    labelled("tablature-signature", "tablature.signature.label", signatureGroup.group),
    labelled("tablature-tuning", "tablature.tuning.label", tuningGroup.group),
  )

  // The meta line and the measure actions go to the section header when the page has slots for
  // them (title row, as in the design); otherwise they stay at the top of the editor.
  const metaSlot = document.getElementById("tablature-meta-slot")
  const actionsSlot = document.getElementById("tablature-actions")
  if (metaSlot) metaSlot.replaceChildren(meta)
  if (actionsSlot) actionsSlot.replaceChildren(toolbar)
  el.append(
    ...(metaSlot ? [] : [meta]),
    controls,
    ...(actionsSlot ? [] : [toolbar]),
    limit,
    well,
    status,
    keypad,
    techniquesControl,
  )

  let staff: HTMLElement | null = null

  const staffFocused = (): boolean => Boolean(staff && staff.contains(document.activeElement))

  const writeInputs = () => {
    if (tuningInput) tuningInput.value = state.tuning
    if (tablatureInput) tablatureInput.value = serialize(state)
  }

  type Pending = {dialog: string; apply: () => TabState; text: () => string}
  let pending: Pending | null = null

  const syncControls = () => {
    meta.textContent = t("tablature.meta", {
      signature: state.signature,
      tuning: t(`tablature.tuning.${state.tuning}`),
      strings: [...stringNames(state.tuning)].reverse().join(" "),
    })
    for (const b of signatureGroup.buttons) {
      b.setAttribute("aria-pressed", String(b.dataset.value === state.signature))
    }
    for (const b of tuningGroup.buttons) {
      b.setAttribute("aria-pressed", String(b.dataset.value === state.tuning))
    }
    addButton.disabled = !canAddMeasure(state)
    removeButton.disabled = !canRemoveMeasure(state)
    limit.hidden = state.measures < MAX_MEASURES
  }

  const syncTechniques = () => {
    const sel = state.selection
    const note = sel ? noteAt(state, sel.string, sel.position) : undefined
    const enabled = techniquesEnabled(state)
    for (const chip of techniqueButtons) {
      chip.disabled = !enabled
      chip.setAttribute("aria-pressed", String(Boolean(note && note.technique === chip.dataset.mark)))
    }
    mutedButton.disabled = !sel
    mutedButton.setAttribute("aria-pressed", String(Boolean(note?.muted)))
    techniquesHint.hidden = enabled
  }

  /** Re-reads every catalog label from the current state; no state is touched. */
  const relabel = () => {
    for (const {caption, key} of captions) caption.textContent = t(key)
    for (const b of tuningGroup.buttons) b.textContent = t(`tablature.tuning.${b.dataset.value}`)
    addButton.textContent = t("tablature.button.add_measure")
    removeButton.textContent = t("tablature.button.remove_measure")
    clearButton.textContent = t("tablature.button.clear")
    limit.textContent = t("tablature.limit")
    prev.setAttribute("aria-label", t("tablature.nav.prev"))
    next.setAttribute("aria-label", t("tablature.nav.next"))
    erase_.textContent = t("tablature.pad.erase")
    TECHNIQUES.forEach(({key}, i) => (techniqueButtons[i].textContent = t(key)))
    mutedButton.textContent = t("tablature.muted")
    techniquesHint.textContent = t("tablature.techniques.hint")
    syncControls()
    redraw()
    announceSelection()
    if (pending) {
      const body = document.querySelector(`#tablature-${pending.dialog}-dialog-body`)
      if (body) body.textContent = pending.text()
    }
  }

  const redraw = () => {
    const keepFocus = staffFocused()
    staff = renderEditor(state)
    well.replaceChildren(staff)
    if (keepFocus && state.selection) focusCell(state.selection.string, state.selection.position)
  }

  const announceSelection = () => {
    status.textContent = state.selection
      ? t("tablature.status.selected", {description: describe(state)})
      : t("tablature.status.none")
  }

  const notify = () => {
    writeInputs()
    el.dispatchEvent(new CustomEvent("fm:tablature-change", {bubbles: true}))
  }

  const focusCell = (string: number, position: number) => {
    const cell = staff?.querySelector<HTMLElement>(`#${cellId(string, position)}`)
    if (!cell) return
    cell.focus({preventScroll: true})
    cell.scrollIntoView?.({block: "nearest", inline: "nearest"})
  }

  /** Applies a cell-level change: only the touched cells are patched. */
  const apply = (next: TabState, opts: {focus?: boolean} = {}) => {
    const before = state
    state = next
    if (staff) {
      for (const sel of [before.selection, next.selection]) {
        if (sel) patchCell(staff, next, sel.string, sel.position)
      }
      patchSelection(staff, next)
    }
    if (opts.focus && next.selection) focusCell(next.selection.string, next.selection.position)
    announceSelection()
    syncTechniques()
    if (next.notes !== before.notes) notify()
  }

  /** Applies a structural change: measures changed, so the staff is rebuilt. */
  const applyStructure = (next: TabState) => {
    state = next
    syncControls()
    redraw()
    announceSelection()
    syncTechniques()
    notify()
  }

  const typeDigit = (d: number) => {
    if (!state.selection) {
      status.textContent = t("tablature.status.select_first")
      return
    }
    apply(digit(state, d))
  }

  const onStaffKey = (event: KeyboardEvent) => {
    if (event.ctrlKey || event.metaKey || event.altKey) return
    const direction = ARROWS[event.key]
    if (direction) {
      event.preventDefault()
      apply(move(state, direction), {focus: true})
    } else if (/^[0-9]$/.test(event.key)) {
      event.preventDefault()
      typeDigit(Number(event.key))
    } else if (event.key === "Backspace" || event.key === "Delete") {
      event.preventDefault()
      apply(erase(state))
    }
  }

  const cellOf = (event: Event): HTMLElement | null =>
    event.target instanceof Element ? event.target.closest<HTMLElement>(".tab-cell") : null

  const selectCell = (cell: HTMLElement | null) => {
    if (!cell) return
    const string = Number(cell.dataset.string)
    const position = Number(cell.dataset.position)
    const sel = state.selection
    if (sel && sel.string === string && sel.position === position) return
    apply(select(state, string, position))
  }

  const onClick = (event: Event) => {
    const cell = cellOf(event)
    if (cell) {
      selectCell(cell)
      cell.focus({preventScroll: true})
    }
  }

  // Tabbing into the staff selects the focused cell, so typing works at once.
  const onFocusIn = (event: Event) => selectCell(cellOf(event))

  

  /** Opens a confirmation dialog; its Continue applies `next`, Cancel leaves the state alone. */
  const confirm = (name: string, text: () => string, trigger: HTMLElement, next: () => TabState) => {
    const dialog = document.getElementById(`tablature-${name}-dialog`)
    if (!(dialog instanceof HTMLDialogElement)) {
      applyStructure(next())
      return
    }
    const body = dialog.querySelector(`#tablature-${name}-dialog-body`)
    if (body) body.textContent = text()
    pending = {dialog: name, apply: next, text}
    openDialog(dialog, trigger)
  }

  const onClear = () => {
    if (!needsClearConfirm(state)) return
    confirm("clear", () => t("tablature.warning.clear"), clearButton, () => clear(state))
  }

  const onSignature = (target: HTMLElement) => {
    const signature = target.dataset.value as Signature
    if (signature === state.signature) return
    const hidden = hiddenAfter(state, signature)
    if (hidden === 0) applyStructure(setSignature(state, signature))
    else
      confirm("signature", () => tn("tablature.warning.signature", hidden), target, () =>
        setSignature(state, signature),
      )
  }

  const form = (): HTMLElement | null => el.closest("form") ?? document.getElementById("exercise-form")

  const fretboardAffected = (): boolean => {
    const input = form()?.querySelector<HTMLInputElement>("#exercise_fretboard")
    return input !== null && input !== undefined && affectsTuning(input.value)
  }

  const notifyTuning = (tuning: TabState["tuning"]) =>
    form()?.dispatchEvent(new CustomEvent("fm:tuning-change", {bubbles: true, detail: {tuning}}))

  const onTuning = (target: HTMLElement) => {
    const tuning = target.dataset.value as TabState["tuning"]
    if (tuning === state.tuning) return
    const fretboardActive = fretboardAffected()
    const change = () => {
      const next = setTuning(state, tuning)
      // The fretboard recomputes once the change is applied, never on Cancel.
      notifyTuning(tuning)
      return next
    }
    if (!needsTuningConfirm(state, fretboardActive)) applyStructure(change())
    else confirm("tuning", () => t(tuningWarningKey(state, fretboardActive)), target, change)
  }

  const dialogClick = (event: Event) => {
    const target = event.target instanceof Element ? event.target.closest("button") : null
    if (!target || !pending) return
    const dialog = document.getElementById(`tablature-${pending.dialog}-dialog`)
    if (!(dialog instanceof HTMLDialogElement) || !dialog.contains(target)) return
    const name = pending.dialog
    if (target.id === `tablature-${name}-continue`) {
      const next = pending.apply
      pending = null
      applyStructure(next())
      closeDialog(dialog)
    } else if (target.id === `tablature-${name}-cancel`) {
      pending = null
      closeDialog(dialog)
    }
  }

  const onControl = (event: Event) => {
    const target = event.target instanceof Element ? event.target.closest("button") : null
    if (!target || !(el.contains(target) || actionsSlot?.contains(target))) return
    const digitMatch = /^tablature-digit-(\d)$/.exec(target.id)
    if (digitMatch) typeDigit(Number(digitMatch[1]))
    else if (target.id === "tablature-muted") {
      if (state.selection) apply(toggleMuted(state))
      else status.textContent = t("tablature.status.select_first")
    } else if (target.dataset.mark && target.closest("#tablature-techniques")) {
      apply(toggleTechnique(state, target.dataset.mark as Mark))
    } else if (target.id === "tablature-erase") {
      if (state.selection) apply(erase(state))
      else status.textContent = t("tablature.status.select_first")
    } else if (target.id === "tablature-prev" || target.id === "tablature-next") {
      if (!state.selection) status.textContent = t("tablature.status.select_first")
      else apply(move(state, target.id === "tablature-prev" ? "left" : "right"))
      if (state.selection) {
        const cell = staff?.querySelector<HTMLElement>(`#${cellId(state.selection.string, state.selection.position)}`)
        cell?.scrollIntoView?.({block: "nearest", inline: "nearest"})
      }
    } else if (target.id === "tablature-add-measure") applyStructure(addMeasure(state))
    else if (target.id === "tablature-remove-measure") applyStructure(removeMeasure(state))
    else if (target.id === "tablature-clear") onClear()
    else if (target.closest("#tablature-signature")) onSignature(target)
    else if (target.closest("#tablature-tuning")) onTuning(target)
  }

  syncControls()
  redraw()
  syncTechniques()
  announceSelection()
  writeInputs()

  well.addEventListener("keydown", onStaffKey)
  well.addEventListener("click", onClick)
  well.addEventListener("focusin", onFocusIn)
  el.addEventListener("click", onControl)
  actionsSlot?.addEventListener("click", onControl)
  document.addEventListener("click", dialogClick)
  const offLanguage = onLanguageChanged(relabel)

  return {
    replace(payload) {
      const stored = fromPayload(payload)
      const sel = state.selection
      state = {...stored, selection: sel && sel.position <= capacity(stored) ? sel : null}
      syncControls()
      redraw()
      syncTechniques()
      writeInputs()
    },
    state: () => state,
    destroy() {
      offLanguage()
      well.removeEventListener("keydown", onStaffKey)
      well.removeEventListener("click", onClick)
      well.removeEventListener("focusin", onFocusIn)
      el.removeEventListener("click", onControl)
      actionsSlot?.removeEventListener("click", onControl)
      document.removeEventListener("click", dialogClick)
    },
  }
}

type HookContext = {
  el: HTMLElement
  handleEvent?: (event: string, cb: (payload: never) => void) => void
  editor?: EditorHandle
}

export const TablatureEditor = {
  mounted(this: HookContext) {
    this.editor = mountEditor(this.el)
    this.handleEvent?.("tablature:stored", (payload: Payload) => this.editor?.replace(payload))
  },

  destroyed(this: HookContext) {
    this.editor?.destroy()
  },
}

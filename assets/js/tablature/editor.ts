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
  describe,
  digit,
  erase,
  hiddenAfter,
  MAX_MEASURES,
  move,
  needsClearConfirm,
  noteAt,
  removeMeasure,
  select,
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
  type Variation,
} from "./model"
import {cellId, patchCell, patchSelection, renderEditor} from "./staff"
import {announcement, renderSwitcher, type Switcher} from "./switcher"
import * as V from "./variations"

type Payload = {tuning: TabState["tuning"]; tablatures: Variation[]}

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

/** The server's `data-max-tablatures`; a missing or invalid value leaves the device with no cut-off. */
export function readMax(el: HTMLElement): number {
  const max = Number.parseInt(el.dataset.maxTablatures ?? "", 10)
  return Number.isInteger(max) && max >= 1 ? max : Number.POSITIVE_INFINITY
}

function readInitial(el: HTMLElement): V.VariationsState {
  const max = readMax(el)
  try {
    return V.fromPayload(JSON.parse(el.dataset.initial ?? "") as Payload, max)
  } catch {
    return V.fromPayload(
      {tablatures: [{label: null, signature: "4/4", measures: 2, tempo_hint: null, notes: []}]},
      max,
    )
  }
}

export type EditorHandle = {
  /** Replaces the whole state (server-stored value). */
  replace(payload: Payload): void
  /** The staff state of the selected tablature. */
  state(): TabState
  /** The state of the whole list. */
  variations(): V.VariationsState
  destroy(): void
}

/** Builds the editor inside `el` (the `#tablature-editor` container). */
export function mountEditor(el: HTMLElement): EditorHandle {
  let vars = readInitial(el)
  let state = V.current(vars).tab
  const tuningInput = el.querySelector<HTMLInputElement>("#exercise_tuning")
  const tablatureInput = el.querySelector<HTMLInputElement>("#exercise_tablatures")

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

  // Tab strip (contracts/ui-tablature-variations.md § 1): one tab per tablature, the controls of
  // the selected one, and a polite live region. Typing here never leaves the client.
  const variationAdd = button("tablature-add", "outline-button button-compact", t("tablature.variations.add"))
  const variationLimit = document.createElement("p")
  variationLimit.id = "tablature-variation-limit"
  variationLimit.className = "tab-limit"
  const variationAnnounce = document.createElement("p")
  variationAnnounce.id = "tablature-variations-announce"
  variationAnnounce.className = "practice-visually-hidden"
  variationAnnounce.setAttribute("role", "status")
  variationAnnounce.setAttribute("aria-live", "polite")
  const tabsRow = document.createElement("div")
  tabsRow.className = "tab-strip-row"
  const tabsHost = document.createElement("div")
  tabsHost.className = "tab-strip-tabs"
  tabsRow.append(tabsHost, variationAdd)

  const textField = (id: string, labelKey: string, mode?: "numeric") => {
    const wrap = document.createElement("div")
    wrap.className = "tab-control tab-variation-field"
    const caption = document.createElement("label")
    caption.className = "field-label"
    caption.htmlFor = id
    caption.textContent = t(labelKey)
    const input = document.createElement("input")
    input.type = "text"
    input.id = id
    input.autocomplete = "off"
    if (mode) input.inputMode = mode
    const error = document.createElement("p")
    error.id = `${id}-error`
    error.className = "field-error"
    error.hidden = true
    wrap.append(caption, input, error)
    captions.push({caption, key: labelKey})
    return {wrap, input, error}
  }
  const labelField = textField("tablature-label", "tablature.variations.label")
  const tempoField = textField("tablature-tempo-hint", "tablature.variations.tempo", "numeric")
  const earlierButton = button("tablature-move-earlier", "outline-button button-compact tab-variation-action", "←")
  const laterButton = button("tablature-move-later", "outline-button button-compact tab-variation-action", "→")
  const duplicateButton = button("tablature-duplicate", "outline-button button-compact tab-variation-action", "⧉")
  const removeVariation = button("tablature-remove", "outline-button button-compact tab-variation-action", "×")
  const variationActions = document.createElement("div")
  variationActions.className = "tab-variation-actions"
  variationActions.append(earlierButton, laterButton, duplicateButton, removeVariation)
  const variationControls = document.createElement("div")
  variationControls.id = "tablature-variation"
  variationControls.className = "tab-controls tab-variation"
  variationControls.append(labelField.wrap, tempoField.wrap, variationActions)
  const strip = document.createElement("div")
  strip.id = "tablature-strip"
  strip.className = "tab-strip"
  strip.append(tabsRow, variationLimit, variationAnnounce, variationControls)
  // The fields are not form fields: no server round trip while typing.
  strip.addEventListener("input", (event) => event.stopPropagation())
  strip.addEventListener("change", (event) => event.stopPropagation())

  // The meta line and the measure actions go to the section header when the page has slots for
  // them (title row, as in the design); otherwise they stay at the top of the editor.
  const metaSlot = document.getElementById("tablature-meta-slot")
  const actionsSlot = document.getElementById("tablature-actions")
  if (metaSlot) metaSlot.replaceChildren(meta)
  if (actionsSlot) actionsSlot.replaceChildren(toolbar)
  el.append(
    strip,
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
    if (tablatureInput) tablatureInput.value = V.serialize(vars)
  }

  /** The staff state of the selected tablature changed: keep the list in step with it. */
  const commit = (next: TabState) => {
    state = next
    vars = V.updateTab(vars, next)
  }

  type Pending = {dialog: string; apply: () => void; text: () => string}
  let pending: Pending | null = null

  // ---- Tab strip ----

  let switcher: Switcher | null = null
  let dragFrom: number | null = null

  const tabText = (item: V.VariationItem): string => item.label.trim() || t("tablature.variations.placeholder")
  const tabTexts = (): string[] => vars.items.map(tabText)

  const announceVariation = () => {
    variationAnnounce.textContent = announcement(tabText(V.current(vars)), vars.selected, vars.items.length)
  }

  /** Rebuilds the tablist (after add, remove, move, drop and a language change). */
  const rebuildTabs = () => {
    switcher = renderSwitcher({
      idPrefix: "tablature",
      listId: "tablature-tabs",
      labels: tabTexts(),
      selected: vars.selected,
      controls: "tablature-well",
      name: t("tablature.variations.tablist"),
      onSelect: (index) => selectVariation(index),
    })
    switcher.tabs.forEach((tab, index) => {
      tab.draggable = true
      tab.addEventListener("dragstart", (event) => {
        dragFrom = index
        event.dataTransfer?.setData("text/plain", String(index))
      })
      tab.addEventListener("dragover", (event) => {
        if (dragFrom !== null) event.preventDefault()
      })
      tab.addEventListener("drop", (event) => {
        event.preventDefault()
        const from = dragFrom
        dragFrom = null
        if (from !== null) reorder(from, index)
      })
      tab.addEventListener("dragend", () => {
        dragFrom = null
      })
    })
    tabsHost.replaceChildren(switcher.el)
  }

  const showError = (field: {input: HTMLInputElement; error: HTMLElement}, key: string | null) => {
    field.error.hidden = key === null
    field.error.textContent = key === null ? "" : t(`tablature.variations.error.${key}`)
    if (key === null) {
      field.input.removeAttribute("aria-invalid")
      field.input.removeAttribute("aria-describedby")
    } else {
      field.input.setAttribute("aria-invalid", "true")
      field.input.setAttribute("aria-describedby", field.error.id)
    }
  }

  /** Re-reads the strip and the controls of the selected tablature from `vars`. */
  const refreshVariations = (opts: {fields?: boolean} = {}) => {
    const {items, selected} = vars
    const item = V.current(vars)
    const name = tabText(item)
    switcher?.setLabels(tabTexts())
    switcher?.select(selected)
    if (opts.fields !== false) {
      labelField.input.value = item.label
      tempoField.input.value = V.tempoText(item.tempoHint)
    }
    const problems = V.validate(vars).filter((p) => p.index === selected)
    showError(labelField, problems.find((p) => p.field === "label")?.key ?? null)
    showError(tempoField, problems.find((p) => p.field === "tempo")?.key ?? null)
    variationAdd.textContent = t("tablature.variations.add")
    variationAdd.disabled = !V.canAdd(vars)
    variationLimit.textContent = tn("tablature.variations.limit", vars.max)
    variationLimit.hidden = V.canAdd(vars)
    earlierButton.disabled = selected === 0
    laterButton.disabled = selected === items.length - 1
    duplicateButton.disabled = !V.canAdd(vars)
    removeVariation.disabled = !V.canRemove(vars)
    for (const [b, key] of [
      [earlierButton, "tablature.variations.move_earlier"],
      [laterButton, "tablature.variations.move_later"],
      [duplicateButton, "tablature.variations.duplicate"],
      [removeVariation, "tablature.variations.remove"],
    ] as const) {
      const text = t(key, {label: name})
      b.setAttribute("aria-label", text)
      b.title = text
    }
  }

  /** Shows tablature `index` in the staff; the edits of the others stay in `vars`. */
  const selectVariation = (index: number) => {
    const next = V.select(vars, index)
    if (next === vars) return
    vars = next
    state = V.current(vars).tab
    syncControls()
    redraw()
    syncTechniques()
    announceSelection()
    refreshVariations()
    announceVariation()
  }

  /** A list-level change: the staff, the strip and the hidden inputs follow `vars`. */
  const applyVariations = (next: V.VariationsState, opts: {announce?: boolean} = {}) => {
    vars = next
    state = V.current(vars).tab
    syncControls()
    redraw()
    syncTechniques()
    announceSelection()
    rebuildTabs()
    refreshVariations()
    if (opts.announce !== false) announceVariation()
    notify()
  }

  const reorder = (from: number, to: number) => {
    const next = V.move(vars, from, to)
    if (next !== vars) applyVariations(next)
  }

  const addVariation = (kind: "blank" | "copy") => {
    const next = kind === "copy" ? V.addCopy(vars) : V.addBlank(vars)
    if (next !== vars) applyVariations(next)
  }

  const moveSelected = (delta: -1 | 1, pressed: HTMLButtonElement) => {
    reorder(vars.selected, vars.selected + delta)
    // At an end the pressed button is now disabled: keep the focus on a usable control.
    const target = pressed.disabled ? (pressed === earlierButton ? laterButton : earlierButton) : pressed
    ;(target.disabled ? switcher?.tabs[vars.selected] : target)?.focus()
  }

  const removeSelected = () => {
    const doRemove = () => {
      applyVariations(V.remove(vars, vars.selected))
      switcher?.tabs[vars.selected]?.focus()
    }
    if (!V.canRemove(vars)) return
    if (V.hasNotes(V.current(vars)))
      confirm("remove", () => t("tablature.variations.remove_confirm"), removeVariation, doRemove)
    else doRemove()
  }

  const openAddDialog = () => {
    if (!V.canAdd(vars)) return
    const dialog = document.getElementById("tablature-add-dialog")
    if (dialog instanceof HTMLDialogElement) openDialog(dialog, variationAdd)
    else addVariation("blank")
  }

  const onVariationInput = (field: "label" | "tempo") => (event: Event) => {
    const value = (event.target as HTMLInputElement).value
    vars =
      field === "label"
        ? V.rename(vars, vars.selected, value)
        : V.setTempoHint(vars, vars.selected, value)
    refreshVariations({fields: false})
    notify()
  }
  labelField.input.addEventListener("input", onVariationInput("label"))
  tempoField.input.addEventListener("input", onVariationInput("tempo"))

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
    rebuildTabs()
    refreshVariations({fields: false})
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
    commit(next)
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
    commit(next)
    syncControls()
    redraw()
    announceSelection()
    syncTechniques()
    refreshVariations()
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
  const confirm = (name: string, text: () => string, trigger: HTMLElement, run: () => void) => {
    const dialog = document.getElementById(`tablature-${name}-dialog`)
    if (!(dialog instanceof HTMLDialogElement)) {
      run()
      return
    }
    const body = dialog.querySelector(`#tablature-${name}-dialog-body`)
    if (body) body.textContent = text()
    pending = {dialog: name, apply: run, text}
    openDialog(dialog, trigger)
  }

  const onClear = () => {
    if (!needsClearConfirm(state)) return
    confirm("clear", () => t("tablature.warning.clear"), clearButton, () => applyStructure(clear(state)))
  }

  const onSignature = (target: HTMLElement) => {
    const signature = target.dataset.value as Signature
    if (signature === state.signature) return
    const hidden = hiddenAfter(state, signature)
    if (hidden === 0) applyStructure(setSignature(state, signature))
    else
      confirm("signature", () => tn("tablature.warning.signature", hidden), target, () =>
        applyStructure(setSignature(state, signature)),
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
      // The tuning is shared by every tablature of the exercise.
      vars = V.setTuning(vars, tuning)
      // The fretboard recomputes once the change is applied, never on Cancel.
      notifyTuning(tuning)
      applyStructure(V.current(vars).tab)
    }
    if (!V.anyNotes(vars) && !fretboardActive) change()
    else confirm("tuning", () => t(V.tuningWarningKey(vars, fretboardActive)), target, change)
  }

  /** The "Add tablature" choice dialog: Blank, Copy of current or Cancel. */
  const addDialogClick = (target: Element): boolean => {
    const dialog = document.getElementById("tablature-add-dialog")
    if (!(dialog instanceof HTMLDialogElement) || !dialog.contains(target)) return false
    const choice = {"tablature-add-blank": "blank", "tablature-add-copy": "copy"}[target.id] as
      | "blank"
      | "copy"
      | undefined
    if (!choice && target.id !== "tablature-add-cancel") return false
    closeDialog(dialog)
    if (choice) addVariation(choice)
    return true
  }

  const dialogClick = (event: Event) => {
    const target = event.target instanceof Element ? event.target.closest("button") : null
    if (!target) return
    if (addDialogClick(target) || !pending) return
    const dialog = document.getElementById(`tablature-${pending.dialog}-dialog`)
    if (!(dialog instanceof HTMLDialogElement) || !dialog.contains(target)) return
    const name = pending.dialog
    if (target.id === `tablature-${name}-continue`) {
      const run = pending.apply
      pending = null
      closeDialog(dialog)
      run()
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
    else if (target.id === "tablature-add") openAddDialog()
    else if (target.id === "tablature-duplicate") addVariation("copy")
    else if (target.id === "tablature-move-earlier") moveSelected(-1, earlierButton)
    else if (target.id === "tablature-move-later") moveSelected(1, laterButton)
    else if (target.id === "tablature-remove") removeSelected()
    else if (target.closest("#tablature-signature")) onSignature(target)
    else if (target.closest("#tablature-tuning")) onTuning(target)
  }

  syncControls()
  redraw()
  syncTechniques()
  announceSelection()
  rebuildTabs()
  refreshVariations()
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
      const stored = V.fromPayload(payload, vars.max)
      const keep = vars.selected < stored.items.length ? vars.selected : 0
      const sel = state.selection
      vars = V.select(stored, keep)
      const tab = V.current(vars).tab
      state = {...tab, selection: sel && sel.position <= capacity(tab) ? sel : null}
      vars = V.updateTab(vars, state)
      syncControls()
      redraw()
      syncTechniques()
      rebuildTabs()
      refreshVariations()
      writeInputs()
    },
    state: () => state,
    variations: () => vars,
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

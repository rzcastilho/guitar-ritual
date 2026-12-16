// LiveView hook of the chord editor (contracts/ui.md § 1). The hook owns `#chord-editor`
// (`phx-update="ignore"`): it builds the controls, keeps the hidden `#exercise_chords` input in
// step with the list (never the draft) and never sends a server event, so a click never waits
// for the network. The exercise form's Save stores the list.
import {onLanguageChanged, t} from "../i18n/catalog"
import {formatOrdinal} from "../i18n/format"
import {autoName, heardNotes, noteName, ROOT_IDS, sameShape, suggestShapes, VARIATIONS, type RootId, type VariationId} from "../music/chords"
import {
  adoptRecognized,
  applyShape,
  canAdopt,
  atLimit,
  customName,
  edit,
  initial,
  MAX_FRET,
  MAX_NAME,
  MIN_FRET,
  move,
  parseLabelMode,
  parseList,
  pressCell,
  pressMarker,
  realFret,
  remove,
  reset,
  recognizedChord,
  restoreAutoName,
  ROWS,
  serialize,
  setBarreFrom,
  setBarreRow,
  setFinger,
  setLabelMode,
  setName,
  setRoot,
  setStartingFret,
  setVariation,
  stored,
  stringNumber,
  submit,
  toStored,
  toggleBarre,
  isFretted,
  type Chord,
  type ChordState,
} from "./model"
import {renderChordBox, renderEditorBox, renderMiniBox} from "./view"

function el<K extends keyof HTMLElementTagNameMap>(tag: K, attrs: Record<string, string> = {}, text?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag)
  for (const [name, value] of Object.entries(attrs)) node.setAttribute(name, value)
  if (text !== undefined) node.textContent = text
  return node
}

export type EditorHandle = {
  state(): ChordState
  /** Takes the server's stored value (a JSON list) and starts from a blank draft. */
  adopt(value: string, labelMode?: string): void
  destroy(): void
}

const FINGERS = [1, 2, 3, 4, "T"] as const

/** Builds the editor inside `host` (the `#chord-editor` container). */
export function mountEditor(host: HTMLElement): EditorHandle {
  let state = initial(parseList(host.dataset.initial), parseLabelMode(host.dataset.labelMode))
  let input = host.querySelector<HTMLInputElement>("#exercise_chords")
  if (!input) {
    input = el("input", {type: "hidden", id: "exercise_chords", name: "exercise[chords]"})
    host.append(input)
  }
  const hidden = input
  hidden.value = serialize(state.chords)
  let modeInput = host.querySelector<HTMLInputElement>("#exercise_chord_label_mode")
  if (!modeInput) {
    modeInput = el("input", {type: "hidden", id: "exercise_chord_label_mode", name: "exercise[chord_label_mode]"})
    host.append(modeInput)
  }
  const hiddenMode = modeInput
  hiddenMode.value = state.labelMode

  const nameOf = (chord: Chord | undefined) => chord?.name ?? ""

  // The shell holds every static label; `sync` fills in what depends on the state.
  type Shell = ReturnType<typeof buildShell>
  const buildShell = () => {
    const draw = el("section", {id: "chord-draw", class: "chord-draw", "aria-labelledby": "chord-draft-heading"})
    const heading = el("h3", {id: "chord-draft-heading", class: "chord-heading"})

    const rootLabel = el("label", {for: "chord-root", class: "chord-field-label"}, t("editor.chords.root"))
    const rootSelect = el("select", {id: "chord-root", class: "chord-select"})
    for (const id of ROOT_IDS) rootSelect.append(el("option", {value: id}, noteName(ROOT_IDS.indexOf(id))))
    rootSelect.addEventListener("change", () => apply(setRoot(state, rootSelect.value as RootId)))
    const variationLabel = el("label", {for: "chord-variation", class: "chord-field-label"}, t("editor.chords.quality"))
    const variationSelect = el("select", {id: "chord-variation", class: "chord-select"})
    for (const v of VARIATIONS) {
      const name = t(v.nameKey)
      const text = v.symbol === "" ? name : t("editor.chords.quality.option", {name, symbol: v.symbol})
      variationSelect.append(el("option", {value: v.id}, text))
    }
    variationSelect.addEventListener("change", () => apply(setVariation(state, variationSelect.value as VariationId)))
    const rootField = el("div", {class: "chord-field"})
    rootField.append(rootLabel, rootSelect)
    const variationField = el("div", {class: "chord-field"})
    variationField.append(variationLabel, variationSelect)
    const selects = el("div", {class: "chord-selects"})
    selects.append(rootField, variationField)

    const shapesLabel = el("span", {id: "chord-shapes-label", class: "chord-field-label"})
    const shapes = el("div", {id: "chord-shapes", class: "chord-shapes", role: "group", "aria-labelledby": "chord-shapes-label"})
    const shapesEmpty = el("p", {id: "chord-shapes-empty", class: "chord-help"}, t("editor.chords.shapes.empty"))
    const shapesField = el("div", {class: "chord-field"})
    shapesField.append(shapesLabel, shapes, shapesEmpty)

    const nameField = el("div", {class: "chord-field"})
    const nameLabel = el("label", {for: "chord-name", class: "chord-field-label"}, t("editor.chords.name"))
    const nameInput = el("input", {
      type: "text",
      id: "chord-name",
      class: "chord-name-input",
      maxlength: String(MAX_NAME),
      autocomplete: "off",
      placeholder: t("editor.chords.name_placeholder"),
    })
    nameInput.addEventListener("input", () => {
      const cut = Array.from(nameInput.value).slice(0, MAX_NAME).join("")
      if (cut !== nameInput.value) nameInput.value = cut
      apply(setName(state, cut))
    })
    const nameAuto = el("button", {type: "button", id: "chord-name-auto", class: "chord-link"})
    nameAuto.addEventListener("click", () => apply(restoreAutoName(state)))
    nameField.append(nameLabel, nameInput, nameAuto)

    const fretField = el("div", {id: "chord-fret", class: "chord-field chord-fret", role: "group", "aria-labelledby": "chord-fret-label"})
    const fretLabel = el("span", {id: "chord-fret-label", class: "chord-field-label"}, t("editor.chords.base_fret"))
    const fretRow = el("div", {class: "chord-fret-row"})
    const down = el("button", {type: "button", id: "chord-fret-down", class: "icon-button-circular-outline chord-fret-button", "aria-label": `${t("editor.chords.base_fret")} −`}, "−")
    const value = el("span", {id: "chord-fret-value", class: "chord-fret-value", "aria-live": "polite"})
    const up = el("button", {type: "button", id: "chord-fret-up", class: "icon-button-circular-outline chord-fret-button", "aria-label": `${t("editor.chords.base_fret")} +`}, "+")
    down.addEventListener("click", () => apply(setStartingFret(state, state.startingFret - 1)))
    up.addEventListener("click", () => apply(setStartingFret(state, state.startingFret + 1)))
    fretRow.append(down, value, up)
    fretField.append(fretLabel, fretRow)

    const help = el("p", {id: "chord-help", class: "chord-help"}, t("editor.chords.help"))
    const boxHost = el("div", {id: "chord-box-host", class: "chord-box-host"})

    const heard = el("p", {id: "chord-heard", class: "chord-status", role: "status", "aria-live": "polite"})
    const heardUse = el("button", {type: "button", id: "chord-heard-use", class: "chord-link"})
    heardUse.addEventListener("click", () => {
      const guess = recognizedChord(state)
      if (guess && canAdopt(state, guess)) apply(adoptRecognized(state, guess))
    })
    const heardField = el("div", {class: "chord-field"})
    heardField.append(heard, heardUse)

    const fingerLabel = el("span", {id: "chord-fingers-label", class: "chord-field-label"})
    const fingers = el("div", {id: "chord-fingers", class: "chord-chips", role: "group", "aria-labelledby": "chord-fingers-label"})
    const fingerButtons = [null, ...FINGERS].map((f) => {
      const b = el(
        "button",
        {type: "button", id: f === null ? "chord-finger-none" : `chord-finger-${f}`, class: "outline-button chord-chip", "aria-pressed": "false"},
        f === null ? t("editor.chords.finger.none") : String(f),
      )
      if (f === "T") b.setAttribute("aria-label", t("editor.chords.finger.thumb"))
      else if (f !== null) b.setAttribute("aria-label", t("editor.chords.finger.number", {finger: String(f)}))
      b.addEventListener("click", () => apply(setFinger(state, f)))
      return {finger: f, button: b}
    })
    fingers.append(...fingerButtons.map((f) => f.button))
    const fingerHint = el("p", {id: "chord-finger-hint", class: "chord-help"}, t("editor.chords.finger.hint"))

    const barre = el("button", {type: "button", id: "chord-barre", class: "outline-button chord-chip", "aria-pressed": "false"}, t("editor.chords.barre"))
    barre.addEventListener("click", () => apply(toggleBarre(state)))
    const barreFretLabel = el("span", {id: "chord-barre-fret-label", class: "chord-field-label"}, t("editor.chords.barre.fret"))
    const barreFret = el("div", {id: "chord-barre-fret", class: "segmented chord-segmented", role: "group", "aria-labelledby": "chord-barre-fret-label"})
    const barreFretButtons = Array.from({length: ROWS}, (_, i) => {
      const row = i + 1
      const b = el("button", {type: "button", id: `chord-barre-fret-${row}`, class: "segmented-option", "aria-pressed": "false"})
      b.addEventListener("click", () => apply(setBarreRow(state, row)))
      return b
    })
    barreFret.append(...barreFretButtons)
    const barreFromLabel = el("span", {id: "chord-barre-from-label", class: "chord-field-label"}, t("editor.chords.barre.from"))
    const barreFrom = el("div", {id: "chord-barre-from", class: "segmented chord-segmented", role: "group", "aria-labelledby": "chord-barre-from-label"})
    const barreFromButtons = [6, 5, 4, 3, 2].map((from) => {
      const b = el("button", {type: "button", id: `chord-barre-from-${from}`, class: "segmented-option", "aria-pressed": "false"}, formatOrdinal(from))
      b.addEventListener("click", () => apply(setBarreFrom(state, from)))
      return {from, button: b}
    })
    barreFrom.append(...barreFromButtons.map((b) => b.button))
    const barreFretField = el("div", {class: "chord-field"})
    barreFretField.append(barreFretLabel, barreFret)
    const barreFromField = el("div", {class: "chord-field"})
    barreFromField.append(barreFromLabel, barreFrom)

    const error = el("p", {id: "chord-error", class: "chord-error", role: "alert"})
    const added = el("p", {id: "chord-added", class: "inline-confirmation", role: "status"})
    added.hidden = true
    const add = el("button", {type: "button", id: "chord-add", class: "secondary-button"})
    add.addEventListener("click", () => {
      const before = state.chords.length
      const next = submit(state)
      apply(next)
      announceAdded(next.chords.length > before)
    })
    const limit = el("p", {id: "chord-limit", class: "chord-help"}, t("editor.chords.limit"))
    const clear = el("button", {type: "button", id: "chord-reset", class: "outline-button"})
    clear.addEventListener("click", () => apply(reset(state)))
    const actions = el("div", {class: "chord-actions"})
    actions.append(add, clear)

    const fingerField = el("div", {class: "chord-field"})
    fingerField.append(fingerLabel, fingers, fingerHint)
    draw.append(heading, selects, shapesField, nameField, fretField, help, boxHost, heardField, fingerField, barre, barreFretField, barreFromField, error, added, actions, limit)

    const labelsLabel = el("span", {id: "chord-labels-label", class: "chord-field-label"}, t("editor.chords.labels.title"))
    const labels = el("div", {id: "chord-labels", class: "segmented chord-segmented", role: "group", "aria-labelledby": "chord-labels-label"})
    const labelButtons = (["notes", "intervals"] as const).map((mode) => {
      const b = el("button", {type: "button", id: `chord-labels-${mode}`, class: "segmented-option", "aria-pressed": "false"}, t(mode === "notes" ? "editor.chords.labels.note" : "editor.chords.labels.interval"))
      b.addEventListener("click", () => apply(setLabelMode(state, mode)))
      return {mode, button: b}
    })
    labels.append(...labelButtons.map((b) => b.button))
    const labelsField = el("div", {class: "chord-field chord-labels-field"})
    labelsField.append(labelsLabel, labels)

    const list = el("section", {id: "chord-list", class: "chord-list", "aria-labelledby": "chord-list-heading"})
    const listHeading = el("h3", {id: "chord-list-heading", class: "chord-heading"}, t("editor.chords.list"))
    const listEmpty = el("p", {id: "chord-list-empty", class: "chord-list-empty"}, t("editor.chords.list.empty"))
    const cards = el("div", {id: "chord-cards", class: "chord-cards"})
    list.append(listHeading, listEmpty, cards)

    return {
      labelsField, labelButtons, draw, heading, rootLabel, rootSelect, variationLabel, variationSelect, shapesLabel, shapes, shapesEmpty, nameAuto,
      nameLabel, nameInput, fretLabel, down, up, value, help, boxHost, heard, heardUse,
      fingerLabel, fingers, fingerButtons, fingerHint, barre, barreFretLabel, barreFret, barreFretButtons,
      barreFromLabel, barreFrom, barreFromButtons, barreFretField, barreFromField, error, added, add, limit, clear,
      listHeading, listEmpty, cards, list,
    }
  }

  let shell: Shell

  const focusedId = () => (host.contains(document.activeElement) ? document.activeElement?.id : "")
  const refocus = (id: string | undefined) => {
    if (!id) return
    const again = document.getElementById(id) as HTMLButtonElement | null
    if (again && !again.disabled && again !== document.activeElement) again.focus()
  }

  const sync = () => {
    const s = shell
    const focused = focusedId()

    const editingName = state.editing === null ? "" : nameOf(state.chords[state.editing])
    s.heading.textContent = state.editing === null ? t("editor.chords.new") : t("editor.chords.editing", {name: editingName})

    if (s.nameInput.value !== state.name) s.nameInput.value = state.name
    s.rootSelect.value = state.root
    s.variationSelect.value = state.variation
    const auto = autoName(state.root, state.variation)
    s.nameAuto.textContent = t("editor.chords.name.auto", {name: auto})
    s.nameAuto.hidden = !customName(state)

    const shapes = suggestShapes(state.root, state.variation)
    s.shapesLabel.textContent = t("editor.chords.shapes", {chord: auto})
    s.shapesEmpty.hidden = shapes.length > 0
    s.shapes.hidden = shapes.length === 0
    s.shapes.replaceChildren(
      ...shapes.map((shape, i) => {
        const caption = t(`editor.chords.shape.${shape.caption.kind}`, {fret: shape.caption.kind === "open" ? 0 : shape.caption.fret})
        const pressed = sameShape({starting_fret: state.startingFret, strings: state.strings}, shape)
        const b = el("button", {
          type: "button",
          id: `chord-shape-${i}`,
          class: "chord-shape",
          "aria-pressed": String(pressed),
          "aria-label": `${auto}, ${caption}`,
        })
        b.append(renderMiniBox(shape), el("span", {class: "chord-shape__caption", "aria-hidden": "true"}, caption))
        b.addEventListener("click", () => apply(applyShape(state, shape)))
        return b
      }),
    )
    for (const {mode, button} of s.labelButtons) button.setAttribute("aria-pressed", String(state.labelMode === mode))
    s.value.textContent = String(state.startingFret)
    s.down.disabled = state.startingFret <= MIN_FRET
    s.up.disabled = state.startingFret >= MAX_FRET

    s.boxHost.replaceChildren(
      renderEditorBox(
        {root: state.root, variation: state.variation, mode: state.labelMode, name: state.name, startingFret: state.startingFret, strings: state.strings, barre: state.barre, selected: state.selected},
        {marker: (i) => apply(pressMarker(state, i)), cell: (i, row) => apply(pressCell(state, i, row))},
      ),
    )

    const notes = heardNotes(toStored(state))
    const guess = recognizedChord(state)
    const joined = notes.join(" · ")
    s.heard.textContent =
      notes.length === 0
        ? t("editor.chords.heard.none")
        : guess
          ? t("editor.chords.heard", {notes: joined, name: guess.name})
          : t("editor.chords.heard.unknown", {notes: joined})
    s.heardUse.hidden = !canAdopt(state, guess)
    if (guess) s.heardUse.textContent = t("editor.chords.heard.use", {name: guess.name})

    const selected = state.selected === null ? undefined : state.strings[state.selected]
    const fingerOk = isFretted(selected)
    // Without a marked fret the hint under the chips is the only text; the group keeps its name.
    s.fingerLabel.textContent = fingerOk && state.selected !== null ? t("editor.chords.finger", {string: formatOrdinal(stringNumber(state.selected))}) : ""
    s.fingerLabel.hidden = !fingerOk
    if (fingerOk) {
      s.fingers.setAttribute("aria-labelledby", "chord-fingers-label")
      s.fingers.removeAttribute("aria-label")
    } else {
      s.fingers.removeAttribute("aria-labelledby")
      s.fingers.setAttribute("aria-label", t("editor.chords.finger.hint"))
    }
    for (const {finger, button} of s.fingerButtons) {
      button.disabled = !fingerOk
      const on = fingerOk && (finger === null ? selected.finger === undefined : selected.finger === finger)
      button.setAttribute("aria-pressed", String(on))
    }
    if (fingerOk) s.fingers.removeAttribute("aria-describedby")
    else s.fingers.setAttribute("aria-describedby", "chord-finger-hint")
    s.fingerHint.hidden = fingerOk

    const barre = state.barre
    s.barre.setAttribute("aria-pressed", String(barre !== null))
    s.barreFretField.hidden = barre === null
    s.barreFromField.hidden = barre === null
    s.barreFretButtons.forEach((b, i) => {
      b.textContent = String(realFret(state.startingFret, i + 1))
      b.setAttribute("aria-pressed", String(barre?.row === i + 1))
    })
    for (const {from, button} of s.barreFromButtons) button.setAttribute("aria-pressed", String(barre?.from === from))

    s.error.textContent = state.error === "name" ? t("editor.chords.error.name") : state.error === "empty" ? t("editor.chords.error.empty") : ""
    s.error.hidden = state.error === null

    const full = atLimit(state) && state.editing === null
    s.add.textContent = state.editing === null ? t("editor.chords.add") : t("editor.chords.save")
    s.add.disabled = full
    s.limit.hidden = !full
    s.clear.textContent = state.editing === null ? t("editor.chords.clear") : t("editor.chords.cancel_edit")

    s.listEmpty.hidden = state.chords.length > 0
    s.cards.replaceChildren(...state.chords.map((chord, i) => card(chord, i)))
    host.dataset.draftTouched = String(state.touched)
    refocus(focused)
  }

  const card = (chord: Chord, i: number): HTMLElement => {
    const last = state.chords.length - 1
    const node = el("div", {id: `chord-card-${i}`, class: "chord-card", ...(state.editing === i ? {"data-editing": "true"} : {})})
    const controls = el("div", {class: "chord-card-controls"})
    const before = el("button", {type: "button", id: `chord-card-${i}-before`, class: "icon-button-circular-outline chord-move", "aria-label": t("editor.chords.move_before", {name: chord.name})}, "←")
    const after = el("button", {type: "button", id: `chord-card-${i}-after`, class: "icon-button-circular-outline chord-move", "aria-label": t("editor.chords.move_after", {name: chord.name})}, "→")
    before.disabled = i === 0
    after.disabled = i === last
    before.addEventListener("click", () => apply(move(state, i, -1)))
    after.addEventListener("click", () => apply(move(state, i, 1)))
    const editButton = el("button", {type: "button", id: `chord-card-${i}-edit`, class: "outline-button chord-card-button", "aria-label": `${t("common.edit")} ${chord.name}`}, t("common.edit"))
    const removeButton = el("button", {type: "button", id: `chord-card-${i}-remove`, class: "outline-button chord-card-button", "aria-label": t("editor.chords.remove", {name: chord.name})}, t("common.remove"))
    editButton.addEventListener("click", () => apply(edit(state, i)))
    removeButton.addEventListener("click", () => apply(remove(state, i)))
    controls.append(before, after, editButton, removeButton)
    node.append(renderChordBox(chord, "small", state.labelMode), controls)
    return node
  }

  const slot = host.closest("#exercise-chords")?.querySelector<HTMLElement>("#chord-labels-slot") ?? null

  const mountShell = () => {
    shell = buildShell()
    host.classList.add("chord-editor")
    for (const child of Array.from(host.children)) if (child !== hidden && child !== hiddenMode) child.remove()
    // The label mode sits at the right of the section head (R-12); without the slot it leads the row.
    if (slot) {
      slot.replaceChildren(shell.labelsField)
      host.append(shell.draw, shell.list)
    } else host.append(shell.labelsField, shell.draw, shell.list)
    sync()
  }

  // The "Chord added." line (045, L12) stays until the next change of the draft or the list.
  const announceAdded = (added: boolean) => {
    shell.added.textContent = added ? t("editor.chords.added") : ""
    shell.added.hidden = !added
  }

  const apply = (next: ChordState) => {
    if (next === state) return
    if (shell.added.textContent) announceAdded(false)
    state = next
    hidden.value = serialize(state.chords)
    hiddenMode.value = state.labelMode
    sync()
    host.dispatchEvent(new CustomEvent("fm:chords-change", {bubbles: true, detail: {draftTouched: state.touched}}))
  }

  mountShell()

  const offLanguage = onLanguageChanged(() => mountShell())

  return {
    state: () => state,
    adopt(value: string, labelMode?: string) {
      state = stored(state, parseList(value), labelMode === undefined ? state.labelMode : parseLabelMode(labelMode))
      hidden.value = serialize(state.chords)
      hiddenMode.value = state.labelMode
      sync()
    },
    destroy() {
      offLanguage()
      slot?.replaceChildren()
      host.replaceChildren(hidden, hiddenMode)
    },
  }
}

type HookContext = {
  el: HTMLElement
  editor?: EditorHandle
  handleEvent?: (event: string, cb: (payload?: unknown) => void) => void
}

export const ChordEditor = {
  mounted(this: HookContext) {
    this.editor = mountEditor(this.el)
    this.handleEvent?.("chords:stored", (payload?: unknown) => {
      const {value, label_mode: labelMode} = (payload ?? {}) as {value?: unknown; label_mode?: unknown}
      if (typeof value === "string") this.editor?.adopt(value, typeof labelMode === "string" ? labelMode : undefined)
    })
  },

  destroyed(this: HookContext) {
    this.editor?.destroy()
  },
}

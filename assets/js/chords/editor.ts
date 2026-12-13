// LiveView hook of the chord editor (contracts/ui.md § 1). The hook owns `#chord-editor`
// (`phx-update="ignore"`): it builds the controls, keeps the hidden `#exercise_chords` input in
// step with the list (never the draft) and never sends a server event, so a click never waits
// for the network. The exercise form's Save stores the list.
import {onLanguageChanged, t} from "../i18n/catalog"
import {formatOrdinal} from "../i18n/format"
import {
  applyPreset,
  atLimit,
  edit,
  initial,
  MAX_FRET,
  MAX_NAME,
  MIN_FRET,
  move,
  parseList,
  pressCell,
  pressMarker,
  realFret,
  remove,
  reset,
  ROWS,
  serialize,
  setBarreFrom,
  setBarreRow,
  setFinger,
  setName,
  setStartingFret,
  stored,
  stringNumber,
  submit,
  toggleBarre,
  isFretted,
  type Chord,
  type ChordState,
} from "./model"
import {PRESET_NAMES, PRESETS} from "./presets"
import {renderChordBox, renderEditorBox} from "./view"

function el<K extends keyof HTMLElementTagNameMap>(tag: K, attrs: Record<string, string> = {}, text?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag)
  for (const [name, value] of Object.entries(attrs)) node.setAttribute(name, value)
  if (text !== undefined) node.textContent = text
  return node
}

export type EditorHandle = {
  state(): ChordState
  /** Takes the server's stored value (a JSON list) and starts from a blank draft. */
  adopt(value: string): void
  destroy(): void
}

const FINGERS = [1, 2, 3, 4] as const

/** Builds the editor inside `host` (the `#chord-editor` container). */
export function mountEditor(host: HTMLElement): EditorHandle {
  let state = initial(parseList(host.dataset.initial))
  let input = host.querySelector<HTMLInputElement>("#exercise_chords")
  if (!input) {
    input = el("input", {type: "hidden", id: "exercise_chords", name: "exercise[chords]"})
    host.append(input)
  }
  const hidden = input
  hidden.value = serialize(state.chords)

  const nameOf = (chord: Chord | undefined) => chord?.name ?? ""

  // The shell holds every static label; `sync` fills in what depends on the state.
  type Shell = ReturnType<typeof buildShell>
  const buildShell = () => {
    const draw = el("section", {id: "chord-draw", class: "chord-draw", "aria-labelledby": "chord-draft-heading"})
    const heading = el("h3", {id: "chord-draft-heading", class: "chord-heading"})

    const presetLabel = el("span", {id: "chord-presets-label", class: "chord-field-label"}, t("editor.chords.presets"))
    const presets = el("div", {id: "chord-presets", class: "chord-chips", role: "group", "aria-labelledby": "chord-presets-label"})
    for (const name of PRESET_NAMES) {
      const b = el("button", {type: "button", id: `chord-preset-${name}`, class: "outline-button chord-chip"}, name)
      b.addEventListener("click", () => apply(applyPreset(state, PRESETS[name])))
      presets.append(b)
    }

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
    nameField.append(nameLabel, nameInput)

    const fretField = el("div", {id: "chord-fret", class: "chord-fret", role: "group", "aria-labelledby": "chord-fret-label"})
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

    const fingerLabel = el("span", {id: "chord-fingers-label", class: "chord-field-label"})
    const fingers = el("div", {id: "chord-fingers", class: "chord-chips", role: "group", "aria-labelledby": "chord-fingers-label"})
    const fingerButtons = [null, ...FINGERS].map((f) => {
      const b = el(
        "button",
        {type: "button", id: f === null ? "chord-finger-none" : `chord-finger-${f}`, class: "outline-button chord-chip", "aria-pressed": "false"},
        f === null ? t("editor.chords.finger.none") : String(f),
      )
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
    const add = el("button", {type: "button", id: "chord-add", class: "secondary-button"})
    add.addEventListener("click", () => apply(submit(state)))
    const limit = el("p", {id: "chord-limit", class: "chord-help"}, t("editor.chords.limit"))
    const clear = el("button", {type: "button", id: "chord-reset", class: "outline-button"})
    clear.addEventListener("click", () => apply(reset(state)))
    const actions = el("div", {class: "chord-actions"})
    actions.append(add, clear)

    const presetField = el("div", {class: "chord-field"})
    presetField.append(presetLabel, presets)
    const fingerField = el("div", {class: "chord-field"})
    fingerField.append(fingerLabel, fingers, fingerHint)
    draw.append(heading, presetField, nameField, fretField, help, boxHost, fingerField, barre, barreFretField, barreFromField, error, actions, limit)

    const list = el("section", {id: "chord-list", class: "chord-list", "aria-labelledby": "chord-list-heading"})
    const listHeading = el("h3", {id: "chord-list-heading", class: "chord-heading"}, t("editor.chords.list"))
    const listEmpty = el("p", {id: "chord-list-empty", class: "chord-list-empty"}, t("editor.chords.list.empty"))
    const cards = el("div", {id: "chord-cards", class: "chord-cards"})
    list.append(listHeading, listEmpty, cards)

    return {
      draw, heading, presetLabel, nameLabel, nameInput, fretLabel, down, up, value, help, boxHost,
      fingerLabel, fingers, fingerButtons, fingerHint, barre, barreFretLabel, barreFret, barreFretButtons,
      barreFromLabel, barreFrom, barreFromButtons, barreFretField, barreFromField, error, add, limit, clear,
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
    s.value.textContent = String(state.startingFret)
    s.down.disabled = state.startingFret <= MIN_FRET
    s.up.disabled = state.startingFret >= MAX_FRET

    s.boxHost.replaceChildren(
      renderEditorBox(
        {name: state.name, startingFret: state.startingFret, strings: state.strings, barre: state.barre, selected: state.selected},
        {marker: (i) => apply(pressMarker(state, i)), cell: (i, row) => apply(pressCell(state, i, row))},
      ),
    )

    const selected = state.selected === null ? undefined : state.strings[state.selected]
    const fingerOk = isFretted(selected)
    s.fingerLabel.textContent = fingerOk && state.selected !== null ? t("editor.chords.finger", {string: formatOrdinal(stringNumber(state.selected))}) : t("editor.chords.finger.hint")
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
    node.append(renderChordBox(chord, "small"), controls)
    return node
  }

  const mountShell = () => {
    shell = buildShell()
    host.classList.add("chord-editor")
    for (const child of Array.from(host.children)) if (child !== hidden) child.remove()
    host.append(shell.draw, shell.list)
    sync()
  }

  const apply = (next: ChordState) => {
    if (next === state) return
    state = next
    hidden.value = serialize(state.chords)
    sync()
    host.dispatchEvent(new CustomEvent("fm:chords-change", {bubbles: true, detail: {draftTouched: state.touched}}))
  }

  mountShell()

  const offLanguage = onLanguageChanged(() => mountShell())

  return {
    state: () => state,
    adopt(value: string) {
      state = stored(state, parseList(value))
      hidden.value = serialize(state.chords)
      sync()
    },
    destroy() {
      offLanguage()
      host.replaceChildren(hidden)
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
      const value = (payload as {value?: unknown} | undefined)?.value
      if (typeof value === "string") this.editor?.adopt(value)
    })
  },

  destroyed(this: HookContext) {
    this.editor?.destroy()
  },
}

// LiveView hook of the fretboard editor (contracts/ui-fretboard.md § 1, editor-form.md § 1).
// The hook owns `#fretboard-editor` (`phx-update="ignore"`): it builds the controls and the
// board, keeps the hidden input in step with the state and never sends a server event, so
// a click never waits for the network.
import {onLanguageChanged, t, tn} from "../i18n/catalog"
import {closeDialog, openDialog} from "../dialog"
import {recordFeatureUse} from "../feature_use"
import {closeExplanation, isLocked, openExplanation, parseLockedTools, proTag, type Capability} from "../pro_tools"
import {CHORDS, diagramName, MARK_TYPES, noteKey, SCALES, SHAPES, stringNames, TUNINGS, type MarkType, type Shape, type Tuning} from "../music/theory"
import {
  addSeventh,
  canStart,
  clearMarks,
  startFromAuto,
  clearExtras,
  fromPayload,
  highlightAll,
  highlightFamily,
  moveFocus,
  serialize,
  setChord,
  setChordRoot,
  setMode,
  setLabel,
  setMarkType,
  setName,
  setFretFrom,
  setFretTo,
  setRegionKind,
  setRoot,
  setScale,
  setShape,
  setTuning,
  stepPosition,
  toggleMirror,
  toggleMark,
  toggleString,
  toggleExtra,
  toggleHighlight,
  type FretboardConfig,
  type FretboardPayload,
  type FocusKey,
  type FretboardState,
  type Label,
  type MarkOutcome,
  type Mode,
} from "./model"
import {el, noticeText, positionId, regionHint, relabelManual, renderBoard, renderDegrees, renderLegend, renderManual, renderQuick, renderRegion, setMusicText, statusText} from "./view"

const FOCUS_KEYS: readonly FocusKey[] = ["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight"]
const MODES = ["blank", "scale", "chord", "both", "manual"] as const

const NAME_MAX = 60

/** The first `max` user-perceived characters of `text` (emoji and combining marks stay whole). */
function cutGraphemes(text: string, max: number): string {
  const parts = Array.from(new Intl.Segmenter(undefined, {granularity: "grapheme"}).segment(text), (s) => s.segment)
  return parts.length <= max ? text : parts.slice(0, max).join("")
}

function readInitial(host: HTMLElement): FretboardState {
  const tuning = TUNINGS.includes(host.dataset.tuning as Tuning)
    ? (host.dataset.tuning as Tuning)
    : "standard"
  try {
    const parsed = JSON.parse(host.dataset.initial ?? "blank") as FretboardPayload | null
    return fromPayload(parsed && typeof parsed === "object" ? parsed : null, tuning)
  } catch {
    return fromPayload(null, tuning)
  }
}

function button(id: string, className: string, text: string, value: string): HTMLButtonElement {
  const b = el("button", {type: "button", id, class: className, "aria-pressed": "false"}, text)
  b.dataset.value = value
  return b
}

export type EditorHandle = {
  state(): FretboardState
  /** Takes the server's stored value (`"blank"` or JSON) without moving the user's view. */
  adopt(value: string): void
  destroy(): void
}

/** Builds the editor inside `host` (the `#fretboard-editor` container). */
export function mountEditor(host: HTMLElement): EditorHandle {
  let state = readInitial(host)
  let input = host.querySelector<HTMLInputElement>("#exercise_fretboard")
  if (!input) {
    input = el("input", {type: "hidden", id: "exercise_fretboard", name: "exercise[fretboard]"})
    host.append(input)
  }
  const hidden = input

  // The Pro tools this account lacks (069, R-08): the region kinds other than Whole neck, the
  // stored region's controls and the Manual drawing tools carry the Pro tag and explain instead of
  // changing the diagram. Removing a region (Whole neck) or a mark (clicking it, Clear) stays free.
  const locked = parseLockedTools(host.dataset.lockedTools)
  const lockedCap = (cap: Capability): Capability | null => (isLocked(locked, cap) ? cap : null)
  const hasMarks = () => (state.config?.marks.length ?? 0) > 0

  /** The Pro capability a click, key or change on `target` would use, when the account lacks it. */
  const proFor = (target: Element): Capability | null => {
    if (locked.size === 0) return null
    if (target.closest("#fretboard-region-caged, #fretboard-shape")) return lockedCap("edit_caged")
    if (target.closest("#fretboard-region-frets, #fretboard-region-nps, #fretboard-fret-from, #fretboard-fret-to, #fretboard-position")) {
      return lockedCap("edit_fretboard_regions")
    }
    if (target.closest("#fretboard-mode-manual")) {
      return state.config?.mode !== "manual" && !hasMarks() ? lockedCap("edit_drawings") : null
    }
    if (target.closest("#fretboard-marks, #fretboard-start")) return lockedCap("edit_drawings")
    return null
  }

  const explain = (anchor: Element, cap: Capability) => {
    openExplanation(anchor as HTMLElement, cap)
  }

  /** Puts the Pro tag on every control `proFor` guards; run after each draw, the draw rebuilds controls. */
  const tagLocked = () => {
    if (locked.size === 0) return
    const targets = [
      "#fretboard-region-frets",
      "#fretboard-region-nps",
      "#fretboard-region-caged",
      "#fretboard-fret-from",
      "#fretboard-fret-to",
      "#fretboard-shape",
      "#fretboard-position",
      "#fretboard-mode-manual",
      "#fretboard-marks",
      "#fretboard-start",
    ]
    for (const selector of targets) {
      const control = host.querySelector<HTMLElement>(selector)
      if (!control) continue
      const id = `${control.id}-pro-tag`
      const wanted = proFor(control) !== null
      const present = document.getElementById(id)
      if (wanted && !present) control.append(" ", proTag(id))
      if (!wanted && present) present.remove()
    }
  }

  const chips = (id: string, label: string, onPick: (pc: number) => void) => {
    const group = el("div", {id, class: "fb-chips", role: "group", "aria-label": label})
    const buttons = Array.from({length: 12}, (_, pc) => {
      const b = button(`${id}-${pc}`, "fb-chip", t(noteKey(pc)), String(pc))
      setMusicText(b, t(noteKey(pc)))
      b.addEventListener("click", () => onPick(pc))
      return b
    })
    group.append(...buttons)
    return {group, buttons}
  }

  const field = (id: string, labelText: HTMLElement | string, control: HTMLElement) => {
    const wrap = el("div", {id: `${id}-field`, class: "fb-field"})
    const label = typeof labelText === "string" ? el("span", {class: "fb-field-label"}, labelText) : labelText
    wrap.append(label, control)
    return {wrap, label}
  }

  // The modes exclude each other: one labelled segmented control (#52).
  const modeLabel = el("span", {id: "fretboard-mode-label", class: "fb-field-label"}, t("fretboard.mode.label"))
  const modeGroup = el("div", {
    id: "fretboard-mode",
    class: "segmented fb-segmented",
    role: "group",
    "aria-labelledby": "fretboard-mode-label",
  })
  const modeButtons = MODES.map((mode) => {
    const b = button(`fretboard-mode-${mode}`, "segmented-option", t(`fretboard.mode.${mode}`), mode)
    b.addEventListener("click", () => apply(setMode(state, mode)))
    return b
  })
  modeGroup.append(...modeButtons)
  const modeField = el("div", {id: "fretboard-mode-field", class: "fb-field"})
  modeField.append(modeLabel, modeGroup)

  const root = chips("fretboard-root", t("fretboard.root"), (pc) => apply(setRoot(state, pc)))
  const rootField = field("fretboard-root", t("fretboard.root"), root.group)
  const chordRoot = chips("fretboard-chord-root", t("fretboard.chord_root"), (pc) =>
    apply(setChordRoot(state, pc)),
  )
  const chordRootField = field("fretboard-chord-root", t("fretboard.chord_root"), chordRoot.group)

  const select = <V extends string>(
    id: string,
    label: string,
    values: readonly V[],
    key: string,
    onPick: (value: V) => void,
  ) => {
    const control = el("select", {id, class: "fb-select"})
    for (const value of values) control.append(el("option", {value}, t(`${key}.${value}`)))
    control.addEventListener("change", () => onPick(control.value as V))
    const labelEl = el("label", {for: id, class: "fb-field-label"}, label)
    return {control, ...field(id, labelEl, control)}
  }
  const scale = select("fretboard-scale", t("fretboard.scale_label"), SCALES, "fretboard.scale", (v) =>
    apply(setScale(state, v)),
  )
  const chord = select("fretboard-chord", t("fretboard.chord_label"), CHORDS, "fretboard.chord", (v) =>
    apply(setChord(state, v)),
  )

  const degreesBox = el("div", {id: "fretboard-degrees-field", class: "fb-field"})
  const quickActions: Record<string, (s: FretboardState) => FretboardState> = {
    thirds: (s) => highlightFamily(s, "third"),
    fifths: (s) => highlightFamily(s, "fifth"),
    sevenths: (s) => highlightFamily(s, "seventh"),
    "add-seventh": addSeventh,
    all: highlightAll,
    reset: clearExtras,
  }
  const target = (event: Event) =>
    (event.target as HTMLElement).closest<HTMLButtonElement>("button[data-action]:not(:disabled)")
  // The degree box holds the grid and, above it, the shortcut chips (#52).
  degreesBox.addEventListener("click", (event) => {
    const b = target(event)
    if (!b) return
    const quick = quickActions[b.dataset.action ?? ""]
    if (quick) return void apply(quick(state))
    const interval = Number(b.dataset.interval)
    apply(b.dataset.action === "show" ? toggleExtra(state, interval) : toggleHighlight(state, interval))
  })

  const stringChips = el("div", {id: "fretboard-strings", class: "fb-chips", role: "group", "aria-label": t("fretboard.strings")})
  // Players think in string names: "1ª E … 6ª E" (#52); the names follow the tuning in sync().
  const stringButtons = Array.from({length: 6}, (_, i) => {
    const b = button(`fretboard-string-${i + 1}`, "fb-chip", String(i + 1), String(i + 1))
    b.addEventListener("click", () => apply(toggleString(state, i + 1)))
    return b
  })
  stringChips.append(...stringButtons)
  const stringsField = field("fretboard-strings", t("fretboard.strings"), stringChips)

  const labelGroup = el("div", {id: "fretboard-label", class: "segmented fb-segmented", role: "group", "aria-label": t("fretboard.label.title")})
  const labelButtons = (["interval", "note"] as Label[]).map((value) => {
    const b = button(`fretboard-label-${value}`, "segmented-option", t(`fretboard.label.${value}`), value)
    b.addEventListener("click", () => apply(setLabel(state, value)))
    return b
  })
  labelGroup.append(...labelButtons)
  const labelField = field("fretboard-label", t("fretboard.label.title"), labelGroup)

  // "Orientação": the mirror toggle keeps its natural width beside the label choice (#52).
  const mirrorButton = button("fretboard-mirror", "outline-button", t("fretboard.mirror"), "mirror")
  mirrorButton.addEventListener("click", () => apply(toggleMirror(state)))
  const mirrorField = el("div", {id: "fretboard-mirror-field", class: "fb-field"})
  mirrorField.append(el("span", {class: "fb-field-label"}, t("fretboard.orientation")), mirrorButton)
  const displayRow = el("div", {class: "fb-field-row"})
  displayRow.append(labelField.wrap, mirrorField)

  const regionControls = el("div", {id: "fretboard-region-slot"})
  const regionHintText = el("p", {id: "fretboard-region-hint", class: "fb-field-label", "aria-live": "polite"})
  const regionField = el("div", {id: "fretboard-region-field", class: "fb-field"})
  const regionNotice = el("p", {id: "fretboard-region-notice", class: "fb-region-notice", role: "status"})
  regionNotice.hidden = true
  regionField.append(regionControls, regionHintText, regionNotice)

  const setFret = (which: "from" | "to", value: number) =>
    apply((which === "from" ? setFretFrom : setFretTo)(state, value))
  regionControls.addEventListener("click", (event) => {
    const target = event.target as HTMLElement
    const kind = target.closest<HTMLButtonElement>("#fretboard-region button")?.dataset.value
    if (kind === "whole" || kind === "frets" || kind === "caged" || kind === "nps") return void apply(setRegionKind(state, kind))
    const position = target.closest<HTMLButtonElement>("#fretboard-position .fb-step:not(:disabled)")
    if (position) return void apply(stepPosition(state, position.dataset.action === "inc" ? 1 : -1))
    const shape = target.closest<HTMLButtonElement>("#fretboard-shape button")?.dataset.value as Shape | undefined
    if (shape && SHAPES.includes(shape)) return void apply(setShape(state, shape))
    const stepButton = target.closest<HTMLButtonElement>("#fretboard-fret-from .fb-step:not(:disabled), #fretboard-fret-to .fb-step:not(:disabled)")
    const which = stepButton?.closest(".fb-stepper")?.id.endsWith("from") ? "from" : "to"
    if (!stepButton || state.config === null) return
    setFret(which, state.config.region[which] + (stepButton.dataset.action === "inc" ? 1 : -1))
  })
  // Typed values apply on change (blur or Enter); anything that is not a whole number reverts.
  const commitTyped = (input: HTMLInputElement) => {
    const which = input.id === "fretboard-fret-from-input" ? "from" : "to"
    if (/^-?\d+$/.test(input.value.trim())) setFret(which, Number(input.value))
    else sync()
  }
  regionControls.addEventListener("change", (event) => {
    const input = event.target as HTMLInputElement
    if (input.classList?.contains("fb-step-input")) commitTyped(input)
  })
  regionControls.addEventListener("keydown", (event) => {
    const input = event.target as HTMLInputElement
    if (!input.classList?.contains("fb-step-input") || state.config === null) return
    const which = input.id === "fretboard-fret-from-input" ? "from" : "to"
    if (event.key === "Enter") {
      event.preventDefault()
      commitTyped(input)
    } else if (event.key === "ArrowUp" || event.key === "ArrowDown") {
      event.preventDefault()
      setFret(which, state.config.region[which] + (event.key === "ArrowUp" ? 1 : -1))
    }
  })

  // Capture: the explanation runs before the control's own handler, which never sees the event.
  const guard = (event: Event) => {
    const target = event.target instanceof Element ? event.target : null
    const cap = target ? proFor(target) : null
    if (!target || cap === null) return false
    event.preventDefault()
    event.stopPropagation()
    explain(target, cap)
    return true
  }
  host.addEventListener("click", guard, true)
  host.addEventListener(
    "keydown",
    (event) => {
      const input = event.target as HTMLInputElement
      if (!input.classList?.contains("fb-step-input")) return
      if (["Enter", "ArrowUp", "ArrowDown"].includes(event.key)) guard(event)
    },
    true,
  )
  // A typed fret value is reverted: the stored region stays as it was.
  host.addEventListener(
    "change",
    (event) => {
      const input = event.target as HTMLInputElement
      if (!input.classList?.contains("fb-step-input")) return
      if (guard(event)) sync()
    },
    true,
  )

  const manualBox = renderManual(state.mark)
  const announce = manualBox.querySelector<HTMLElement>("#fretboard-manual-announce") as HTMLElement
  const markButtons = MARK_TYPES.map((type) => manualBox.querySelector<HTMLButtonElement>(`#fretboard-mark-${type}`) as HTMLButtonElement)
  const nameInput = manualBox.querySelector<HTMLInputElement>("#fretboard-name") as HTMLInputElement
  nameInput.addEventListener("input", () => {
    const cut = cutGraphemes(nameInput.value, NAME_MAX)
    if (cut !== nameInput.value) nameInput.value = cut
    apply(setName(state, cut))
  })
  manualBox.querySelector("#fretboard-marks")?.addEventListener("click", (event) => {
    const type = (event.target as HTMLElement).closest<HTMLButtonElement>("button[data-value]")?.dataset.value
    if (!type || !MARK_TYPES.includes(type as MarkType)) return
    state = setMarkType(state, type as MarkType)
    pressed(markButtons, type)
  })

  const startButton = manualBox.querySelector<HTMLButtonElement>("#fretboard-start") as HTMLButtonElement
  const startHint = manualBox.querySelector<HTMLElement>("#fretboard-start-hint") as HTMLElement
  const startDialog = manualBox.querySelector<HTMLDialogElement>("#fretboard-start-dialog") as HTMLDialogElement
  const startSource = (): string => {
    const source = state.autoSource === null ? null : setMode(state, state.autoSource).config
    return source === null ? "" : diagramName(source, t)
  }
  const start = () => {
    const source = startSource()
    const next = startFromAuto(state, state.tuning, t)
    if (next === state || next.config === null) return
    announce.textContent = tn("fretboard.manual.announce.started", next.config.marks.length, {source, count: next.config.marks.length})
    apply(next)
  }
  startButton.addEventListener("click", () => {
    if (!canStart(state) || state.config === null) return
    const count = state.config.marks.length
    if (count === 0) return start()
    const body = startDialog.querySelector<HTMLElement>("#fretboard-start-dialog-body")
    if (body) body.textContent = tn("fretboard.manual.confirm_start", count, {source: startSource(), count})
    openDialog(startDialog, startButton)
  })
  startDialog.querySelector("#fretboard-start-confirm")?.addEventListener("click", () => {
    closeDialog(startDialog)
    start()
  })
  startDialog.querySelector("#fretboard-start-cancel")?.addEventListener("click", () => closeDialog(startDialog))

  const clearButton = manualBox.querySelector<HTMLButtonElement>("#fretboard-clear") as HTMLButtonElement
  clearButton.addEventListener("click", () => {
    const next = clearMarks(state)
    if (next === state) return
    announce.textContent = t("fretboard.manual.announce.cleared")
    apply(next)
  })

  const announcement = (outcome: MarkOutcome, string: number, fret: number, mark: MarkType): string => {
    const spoken = (type: MarkType) => t(`fretboard.manual.spoken.${type}`)
    const name = stringNames(state.tuning)[string - 1]
    switch (outcome.kind) {
      case "added":
        return t("fretboard.manual.announce.added", {mark: spoken(mark), string: name, fret})
      case "removed":
        return t("fretboard.manual.announce.removed", {mark: spoken(mark), string: name, fret})
      case "replaced":
        return t("fretboard.manual.announce.replaced", {from: spoken(outcome.from), to: spoken(mark), string: name, fret})
      case "string_off":
        return t("fretboard.manual.announce.string_off", {string: name})
      default:
        return ""
    }
  }
  const place = (string: number, fret: number) => {
    const existing = state.config?.marks.find((m) => m.string === string && m.fret === fret)
    if (isLocked(locked, "edit_drawings") && state.config?.mode === "manual" && state.config.strings[string - 1]) {
      // Free: a mark can only be removed, never added or changed (069, FR-008).
      if (!existing) return explain(boardBox, "edit_drawings")
      if (existing.type !== state.mark) {
        const {state: next, outcome} = toggleMark({...state, mark: existing.type}, string, fret)
        announce.textContent = announcement(outcome, string, fret, existing.type)
        return void apply({...next, mark: state.mark})
      }
    }
    const {state: next, outcome} = toggleMark(state, string, fret)
    if (outcome.kind === "ignored") return
    announce.textContent = announcement(outcome, string, fret, state.mark)
    if (next !== state) apply(next)
  }

  const legendBox = el("div", {id: "fretboard-legend-field", class: "fb-field"})
  const boardBox = el("div", {id: "fretboard-board", class: "fb-box", tabindex: "0", role: "group"})
  boardBox.addEventListener("click", (event) => {
    const cell = (event.target as HTMLElement).closest<HTMLElement>(".fb-cell")
    const row = cell?.closest<HTMLElement>(".fb-row")
    if (!cell || !row || state.config?.mode !== "manual") return
    const next: FretboardState = {...state, focus: {string: Number(row.dataset.string), fret: Number(cell.dataset.fret)}}
    state = next
    place(next.focus.string, next.focus.fret)
  })
  boardBox.addEventListener("keydown", (event) => {
    if ((event.key === "Enter" || event.key === " ") && !event.altKey && !event.ctrlKey && !event.metaKey) {
      if (state.config?.mode !== "manual") return
      event.preventDefault()
      place(state.focus.string, state.focus.fret)
      return
    }
    if (!FOCUS_KEYS.includes(event.key as FocusKey) || event.altKey || event.ctrlKey || event.metaKey) return
    event.preventDefault()
    const next = moveFocus(state, event.key as FocusKey)
    if (next === state || next.config === null) return
    state = next
    drawBoard(next.config)
  })
  const status = el("p", {id: "fretboard-status", class: "fb-status", "aria-live": "polite"})

  for (const row of [modeField, regionField, manualBox]) row.dataset.proRow = ""

  const shown = [rootField.wrap, chordRootField.wrap, scale.wrap, chord.wrap, degreesBox, regionField, manualBox, stringsField.wrap, labelField.wrap, mirrorField, boardBox, legendBox, status]
  host.append(modeField, rootField.wrap, chordRootField.wrap, scale.wrap, chord.wrap, degreesBox, regionField, manualBox, stringsField.wrap, displayRow, boardBox, legendBox, status)

  const visible = (config: FretboardConfig | null) => ({
    [rootField.wrap.id]: config !== null,
    [chordRootField.wrap.id]: config?.mode === "both",
    [scale.wrap.id]: config?.mode === "scale" || config?.mode === "both",
    [chord.wrap.id]: config?.mode === "chord" || config?.mode === "both",
    [degreesBox.id]: config !== null && config.mode !== "manual",
    [regionField.id]: config !== null && config.mode !== "manual",
    [manualBox.id]: config?.mode === "manual",
    [stringsField.wrap.id]: config !== null,
    [labelField.wrap.id]: config !== null,
    [mirrorField.id]: config !== null,
    [boardBox.id]: config !== null,
    [legendBox.id]: config !== null,
    [status.id]: config !== null,
  })

  const pressed = (buttons: HTMLButtonElement[], value: string) => {
    for (const b of buttons) b.setAttribute("aria-pressed", String(b.dataset.value === value))
  }

  const drawBoard = (config: FretboardConfig) => {
    boardBox.replaceChildren(renderBoard(config, state.tuning, state.focus))
    boardBox.setAttribute("aria-activedescendant", positionId(state.focus.string, state.focus.fret))
  }

  const sync = () => {
    const config = state.config
    const mode: Mode | "blank" = config?.mode ?? "blank"
    pressed(modeButtons, mode)
    const flags = visible(config)
    for (const node of shown) node.hidden = !flags[node.id]
    if (!config) {
      boardBox.replaceChildren()
      degreesBox.replaceChildren()
      legendBox.replaceChildren()
      status.textContent = ""
      tagLocked()
      return
    }
    rootField.label.textContent = t(
      mode === "both" ? "fretboard.scale_root" : mode === "manual" ? "fretboard.manual.root_label" : "fretboard.root",
    )
    pressed(markButtons, state.mark)
    const startable = canStart(state)
    startButton.setAttribute("aria-disabled", String(!startable))
    startButton.setAttribute("aria-label", startable ? t("fretboard.manual.start") : `${t("fretboard.manual.start")}. ${t("fretboard.manual.start_unavailable")}`)
    startHint.hidden = startable
    clearButton.disabled = config.marks.length === 0
    if (nameInput.value !== config.name) nameInput.value = config.name
    root.group.setAttribute("aria-label", rootField.label.textContent)
    pressed(root.buttons, String(config.root))
    pressed(chordRoot.buttons, String(config.chord_root))
    scale.control.value = config.scale
    chord.control.value = config.chord
    const focused = host.contains(document.activeElement) ? document.activeElement?.id : ""
    degreesBox.replaceChildren(renderDegrees(config, renderQuick(state)))
    if (focused) {
      const again = document.getElementById(focused) as HTMLButtonElement | null
      if (again && !again.disabled && again !== document.activeElement) again.focus()
    }
    const names = stringNames(state.tuning)
    stringButtons.forEach((b, i) => {
      b.setAttribute("aria-pressed", String(config.strings[i]))
      // The visible "1ª E" is the name (axe label-content-name-mismatch); the group says "Cordas em uso".
      b.textContent = t("fretboard.string_short", {number: i + 1, name: names[i]})
    })
    pressed(labelButtons, config.label)
    mirrorButton.setAttribute("aria-pressed", String(config.mirrored))
    const regionFocus = regionControls.contains(document.activeElement) ? document.activeElement?.id : ""
    regionControls.replaceChildren(renderRegion(config))
    regionHintText.textContent = regionHint(config, state.tuning)
    regionNotice.hidden = state.notice === null
    regionNotice.textContent = noticeText(state.notice)
    if (regionFocus) {
      const again = document.getElementById(regionFocus) as HTMLButtonElement | null
      if (again && !again.disabled) again.focus()
    }
    drawBoard(config)
    legendBox.replaceChildren(renderLegend(config, state.tuning))
    const text = statusText(config, state.tuning)
    boardBox.setAttribute("aria-label", text)
    status.textContent = text
    tagLocked()
  }

  // Static labels of the controls; `sync` re-reads the rest (board, degrees, region, status).
  const relabel = () => {
    modeLabel.textContent = t("fretboard.mode.label")
    MODES.forEach((mode, i) => (modeButtons[i].textContent = t(`fretboard.mode.${mode}`)))
    for (const group of [root, chordRoot]) {
      group.buttons.forEach((b, pc) => setMusicText(b, t(noteKey(pc))))
    }
    chordRootField.label.textContent = t("fretboard.chord_root")
    chordRoot.group.setAttribute("aria-label", t("fretboard.chord_root"))
    for (const [sel, key, values] of [
      [scale, "fretboard.scale", SCALES],
      [chord, "fretboard.chord", CHORDS],
    ] as const) {
      sel.label.textContent = t(sel === scale ? "fretboard.scale_label" : "fretboard.chord_label")
      Array.from(sel.control.options).forEach((option, i) => (option.textContent = t(`${key}.${values[i]}`)))
    }
    stringChips.setAttribute("aria-label", t("fretboard.strings"))
    stringsField.label.textContent = t("fretboard.strings")
    labelGroup.setAttribute("aria-label", t("fretboard.label.title"))
    labelField.label.textContent = t("fretboard.label.title")
    labelButtons.forEach((b) => (b.textContent = t(`fretboard.label.${b.dataset.value}`)))
    mirrorButton.textContent = t("fretboard.mirror")
    const orientation = mirrorField.querySelector(".fb-field-label")
    if (orientation) orientation.textContent = t("fretboard.orientation")
    relabelManual(manualBox)
    sync()
  }

  const apply = (next: FretboardState) => {
    // A user edit that changes what is stored counts as using the editor (feature 058).
    const changed = serialize(next) !== hidden.value
    state = next
    sync()
    hidden.value = serialize(state)
    if (changed) recordFeatureUse("fretboard_editing")
    hidden.dispatchEvent(new CustomEvent("fm:fretboard-change", {bubbles: true}))
  }

  hidden.value = serialize(state)
  sync()

  // The tablature editor announces a confirmed tuning change; the notes are recomputed from it.
  const tuningHost: HTMLElement | Document = host.closest("form") ?? document
  const onTuningChange = (event: Event) => {
    const tuning = (event as CustomEvent<{tuning?: Tuning}>).detail?.tuning
    if (!tuning || !TUNINGS.includes(tuning)) return
    state = setTuning(state, tuning)
    sync()
  }
  tuningHost.addEventListener("fm:tuning-change", onTuningChange)
  const offLanguage = onLanguageChanged(relabel)

  const adopt = (value: string) => {
    let payload: FretboardPayload | null
    try {
      const parsed: unknown = value === "blank" ? null : JSON.parse(value)
      payload = parsed && typeof parsed === "object" ? (parsed as FretboardPayload) : null
    } catch {
      return
    }
    const stored = fromPayload(payload, state.tuning)
    state = {...state, config: stored.config, lastConfig: stored.config ?? state.lastConfig, notice: null}
    sync()
    hidden.value = serialize(state)
  }

  return {
    state: () => state,
    adopt,
    destroy() {
      closeExplanation()
      offLanguage()
      tuningHost.removeEventListener("fm:tuning-change", onTuningChange)
      host.replaceChildren(hidden)
    },
  }
}

type HookContext = {
  el: HTMLElement
  editor?: EditorHandle
  handleEvent?: (event: string, cb: (payload?: unknown) => void) => void
}

export const FretboardEditor = {
  mounted(this: HookContext) {
    this.editor = mountEditor(this.el)
    this.handleEvent?.("fretboard:stored", (payload?: unknown) => {
      const value = (payload as {value?: unknown} | undefined)?.value
      if (typeof value === "string") this.editor?.adopt(value)
    })
  },

  destroyed(this: HookContext) {
    this.editor?.destroy()
  },
}

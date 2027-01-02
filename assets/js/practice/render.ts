// Pure view builders for the practice screen (research R-01): each takes plain view state and
// returns an HTMLElement. No timers, no I/O, no engine state; text is always set through
// `textContent`, never `innerHTML`.

import {currentLocale, t, tn} from "../i18n/catalog"
import {adjacentBlock, completedMinutes, entryOf, findBlock, summaryOf, totalMinutes} from "./session"
import type {BlockStatus, DisplayStatus, PlanGroup, PracticeBlock, Session} from "./session"
import type {Signature} from "./metronome"
import {MAX_BPM, MIN_BPM, canStep} from "./tempo"
import {CONTROL_CAPABILITY, isLocked, proTag, type Capability} from "../pro_tools"
import {prefillTrainer, type AtTarget, type TrainerDraft, type TrainerField, type TrainerMode} from "./speed_trainer"
import type {StepDelta} from "./tempo"
import {formatClock} from "./timer"
import {formatCents, formatFrequency, formatNoteName, formatSolfegeName, showsSolfege} from "../i18n/format"
import {noteKey, spellingFor, stringTarget} from "../music/theory"
import type {RecorderViewState} from "./recorder"
import {elapsedText, limitFraction, limitText} from "./recorder_model"
import type {NoteReaderViewState} from "./note_reader"
import type {NoteReading} from "./note_reader_model"
import type {TunerViewState} from "./tuner"
import {statusText, type TunerReading} from "./tuner_model"

export function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  attrs: Record<string, string> = {},
  text?: string,
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag)
  for (const [name, value] of Object.entries(attrs)) node.setAttribute(name, value)
  if (text !== undefined) node.textContent = text
  return node
}

export function renderHeader(session: Session): HTMLElement {
  const total = totalMinutes(session)
  const done = completedMinutes(session)
  const header = el("header", {id: "practice-header", class: "practice-header"})
  const date = new Date(`${session.date}T12:00:00Z`)
  const dayText = new Intl.DateTimeFormat(currentLocale(), {weekday: "long", timeZone: "UTC"}).format(date)

  // One meta line: weekday · blocks · total · "Editar plano" (R-16).
  const meta = el("p", {id: "practice-meta", class: "practice-meta fm-numeral"})
  const editPlan = el("a", {id: "practice-edit-plan", class: "inline-link", href: "/plan"}, t("practice.header.edit_plan"))
  meta.append(
    el("span", {id: "practice-day"}, dayText.charAt(0).toUpperCase() + dayText.slice(1)),
    " · ",
    el("span", {id: "practice-block-count"}, tn("practice.header.blocks", session.blocks.length)),
    " · ",
    el("span", {id: "practice-total"}, t("practice.header.total", {minutes: total})),
    " · ",
    editPlan,
  )

  const progressText = t("practice.header.progress", {done, total})
  const progress = el("div", {class: "practice-progress"})
  progress.append(
    el("span", {id: "practice-progress-label"}, t("practice.header.progress_label")),
    el("progress", {
      id: "practice-progress",
      max: String(total),
      value: String(done),
      "aria-labelledby": "practice-progress-label",
      "aria-valuetext": progressText,
    }),
    el("span", {id: "practice-progress-text"}, progressText),
  )

  header.append(meta, progress)
  return header
}

export type BlockItemState = {
  /** 1-based position in the list. */
  number: number
  focused: boolean
  /** "MM:SS restantes" for a started, uncompleted block; empty otherwise. */
  remaining: string
  /** The server has not confirmed the block's data yet. */
  pending: boolean
  /** The word shown in the meta line; `data-status` keeps the fact status. */
  display?: DisplayStatus
}

export function renderBlockItem(
  block: PracticeBlock,
  status: BlockStatus,
  state: BlockItemState = {number: 1, focused: false, remaining: "", pending: false},
): HTMLElement {
  const button = el("button", {
    type: "button",
    id: `practice-block-${block.id}`,
    class: "practice-block",
    "aria-pressed": String(state.focused),
    "data-status": status,
  })
  const number = el("span", {class: "practice-block-number", "aria-hidden": "true"})
  if (status === "completed") number.append(icon("completed"))
  else number.textContent = String(state.number)

  const mark = el("span", {class: "practice-pending-mark pending-meta", "data-block-id": block.id}, t("offline.item_pending"))
  mark.hidden = true
  button.append(
    number,
    el("span", {class: "practice-block-name", "data-user-data": ""}, block.exerciseName),
    el(
      "span",
      {class: "practice-block-meta"},
      t("practice.block.meta", {
        category: t(`practice.category.${block.category}`),
        minutes: block.durationMinutes,
        state: t(`practice.state.${state.display ?? status}`),
      }),
    ),
    el("span", {class: "practice-remaining"}, state.remaining),
    mark,
  )
  const item = el("li", {class: "practice-block-item"})
  if (state.pending) item.dataset.pending = "true"
  item.append(button)
  return item
}

/**
 * One plan's blocks inside a combined session (R-11): a labelled section with the plan's name as
 * a level-3 heading, wrapped in the list item the outer list expects. Shown only when two or
 * more plans contribute. The name is user text: `textContent` only.
 */
export function renderPlanGroup(plan: PlanGroup, items: HTMLElement[]): HTMLElement {
  const section = el("section", {
    class: "practice-plan-group",
    "data-plan-id": plan.id,
    "aria-label": t("practice.group_label", {name: plan.name}),
  })
  const heading = el("h3", {class: "practice-plan-group-heading", "data-user-data": ""})
  heading.textContent = plan.name
  const list = el("ol", {class: "practice-plan-group-blocks"})
  list.append(...items)
  section.append(heading, list)
  const item = el("li", {class: "practice-plan-group-item"})
  item.append(section)
  return item
}

export type TimerCardState = {
  running: boolean
  /** The zero notice already announced once: it is inserted pre-filled instead of empty. */
  zeroFilled: boolean
}

function icon(name: string): HTMLElement {
  return el("span", {class: `practice-icon practice-icon-${name}`, "aria-hidden": "true"})
}

/** Fills the (empty, already inserted) zero notice so the polite region announces it once. */
export function fillZeroNotice(notice: HTMLElement): void {
  if (notice.childNodes.length > 0) return
  notice.append(
    el("strong", {class: "notice-title"}, t("practice.zero.title")),
    el("span", {class: "notice-body"}, t("practice.zero.message")),
    el("button", {type: "button", id: "practice-zero-complete", class: "secondary-button"}, t("practice.zero.complete")),
    el("button", {type: "button", id: "practice-zero-restart", class: "outline-button"}, t("practice.zero.restart")),
  )
}

/** A Heroicon (the `hero-*` classes come from the Tailwind plugin), hidden from assistive technology. */
function heroIcon(name: string): HTMLElement {
  return el("span", {class: name, "aria-hidden": "true"})
}

function transportButton(id: string, label: string, glyph: string, available: boolean): HTMLElement {
  const button = el("button", {type: "button", id, class: "icon-button-circular", "aria-label": label})
  if (!available) button.setAttribute("aria-disabled", "true")
  button.append(heroIcon(glyph))
  return button
}

export function renderTimerCard(session: Session, state: TimerCardState = {running: false, zeroFilled: false}): HTMLElement {
  const block = findBlock(session, session.focusBlockId)!
  const entry = entryOf(session, block.id)
  const atZero = entry.remainingMs === 0
  const card = el("section", {
    id: "practice-focus",
    class: "card practice-timer-card",
    "aria-labelledby": "practice-focus-heading",
  })

  card.append(
    el(
      "p",
      {id: "practice-overline"},
      t("practice.focus.overline", {
        category: t(`practice.category.${block.category}`),
        minutes: block.durationMinutes,
      }),
    ),
    el("h2", {id: "practice-focus-heading", tabindex: "-1", "data-user-data": ""}, block.exerciseName),
  )
  if (block.instructions) card.append(el("p", {id: "practice-instructions", "data-user-data": ""}, block.instructions))
  if (block.notes) {
    const well = el("div", {id: "practice-notes-well", class: "well"})
    well.append(el("h3", {}, t("practice.focus.notes")), el("p", {id: "practice-notes", "data-user-data": ""}, block.notes))
    card.append(well)
  }

  card.append(
    el("output", {id: "practice-timer", class: "fm-numeral", "aria-live": "off"}, formatClock(entry.remainingMs)),
  )

  const transport = el("div", {class: "practice-transport"})
  transport.append(
    transportButton("practice-prev", t("practice.transport.previous"), "hero-backward", adjacentBlock(session, block.id, "prev") !== null),
  )
  if (entry.completed) {
    transport.append(el("p", {class: "practice-completed"}, t("practice.timer.completed")))
  } else if (state.running) {
    const pause = el("button", {type: "button", id: "practice-pause", class: "primary-button practice-primary-large"})
    pause.append(heroIcon("hero-pause"), el("span", {}, t("practice.timer.pause")))
    transport.append(pause)
  } else {
    const start = el("button", {type: "button", id: "practice-start", class: "primary-button practice-primary-large"})
    if (atZero) start.setAttribute("aria-disabled", "true")
    start.append(heroIcon("hero-play-solid"), el("span", {}, t("practice.timer.start")))
    transport.append(start)
  }
  transport.append(
    transportButton("practice-next", t("practice.transport.next"), "hero-forward", adjacentBlock(session, block.id, "next") !== null),
  )
  card.append(transport)

  if (!entry.completed && atZero) {
    const notice = el("div", {id: "practice-zero", class: "notice notice-info", role: "status"})
    if (state.zeroFilled) fillZeroNotice(notice)
    card.append(notice)
  }

  const actions = el("div", {class: "practice-timer-actions"})
  actions.append(el("button", {type: "button", id: "practice-restart", class: "outline-button"}, t("practice.timer.restart")))
  if (!entry.completed) {
    // Both timer actions are secondary and share one variant (#52).
    actions.append(el("button", {type: "button", id: "practice-complete", class: "outline-button"}, t("practice.timer.complete")))
  }
  card.append(actions)
  return card
}

/** The tools the screen can show as tabs; the others in a plan are not built yet. */
export type BuiltTool = "metronome" | "tuner" | "recorder" | "note_reader"

export type ToolsColumnState = {
  /** Tabs in order; empty renders the one-sentence no-tools state. */
  tools: BuiltTool[]
  /** Panel content per tool (the metronome section). */
  panels: Partial<Record<BuiltTool, HTMLElement>>
  /** The block has clips: the no-tools sentence says the videos come from the exercise. */
  hasClips?: boolean
}

export function renderToolsColumn(state: ToolsColumnState): HTMLElement {
  const section = el("section", {id: "practice-tools", class: "card practice-tools", "aria-labelledby": "practice-tools-heading"})
  const head = el("div", {class: "practice-tools-head"})
  head.append(
    el("h2", {id: "practice-tools-heading"}, t("practice.tools.heading")),
    el("p", {class: "practice-tools-note"}, t("practice.tools.note")),
  )
  section.append(head)
  if (state.tools.length === 0) {
    const [before = "", after = ""] = t(state.hasClips ? "practice.tools.none_with_video" : "practice.tools.none", {link: "\u0000"}).split("\u0000")
    const none = el("p", {id: "practice-tools-none"}, before)
    none.append(
      el("a", {id: "practice-tools-plan-link", href: "/plan", class: "practice-link inline-link"}, t("practice.tools.none_link")),
      document.createTextNode(after),
    )
    section.append(none)
    return section
  }

  // Every switched-on tool sits in its own well; there is nothing to switch between (041).
  const wells = el("div", {id: "practice-tool-wells", class: "practice-tool-wells"})
  for (const tool of state.tools) {
    const well = el("div", {
      id: `practice-tool-${tool}`,
      class: "practice-tool-well",
      role: "group",
      "aria-labelledby": `practice-tool-${tool}-heading`,
      "data-tool": tool,
    })
    well.append(el("h3", {id: `practice-tool-${tool}-heading`, class: "practice-tool-single"}, t(`practice.tool.${tool}`)))
    const content = state.panels[tool]
    if (content) well.append(content)
    wells.append(well)
  }
  section.append(wells)
  return section
}

export const SIGNATURES: Signature[] = ["2/4", "3/4", "4/4", "6/8"]
export const STEPS: {id: string; delta: StepDelta; label: string}[] = [
  {id: "m5", delta: -5, label: "−5"},
  {id: "m1", delta: -1, label: "−1"},
  {id: "p1", delta: 1, label: "+1"},
  {id: "p5", delta: 5, label: "+5"},
]

export type MetronomeViewState = {
  bpm: number
  on: boolean
  /** Marks in the indicator (the signature's beats). */
  beats: number
  /** Zero-based current beat, or null when idle. */
  beat: number | null
  signature: Signature
  muteVideo: boolean
  /** Starting the block timer starts the metronome too (and pausing it stops the clicks). */
  withTimer?: boolean
  soundBlocked: boolean
  /** Speed trainer (052); absent means Fixed mode with the default form. */
  trainer?: TrainerView
  /** The Pro tools this account lacks (069): the speed trainer stays in place, marked Pro. */
  locked?: ReadonlySet<Capability>
}

/** A speed-trainer run in progress, as the panel shows it: read-only settings and a meter. */
export type TrainerRunView = {
  startBpm: number
  targetBpm: number
  increment: number
  barsPerStep: number
  atTarget: AtTarget
  /** Zero-based step that plays, and the number of steps. */
  stepIndex: number
  steps: number
  /** The run plays its last step or holds the target: no next step to count down to. */
  holding: boolean
}

export type TrainerView = {
  mode: TrainerMode
  draft: TrainerDraft
  /** The progress line of a run in progress ("70→80 bpm · Step 3 of 5"); absent outside a run. */
  progress?: string | null
  /** The run in progress; absent outside a run, where the form is shown. */
  run?: TrainerRunView | null
}

const TRAINER_FIELDS: TrainerField[] = ["start", "target", "increment", "bars"]
/** The unit written inside each trainer field (the visible label stays short). */
const TRAINER_UNITS: Record<TrainerField, string | null> = {start: "bpm", target: "bpm", increment: "bpm", bars: null}

/** The mode control: Fixed or Speed trainer, two native radios in a pill segmented control (02 § 2.3). */
function renderTrainerMode(mode: TrainerMode, locked: ReadonlySet<Capability> = new Set()): HTMLElement {
  // `data-pro-row`: the Pro explanation opens right after this row, inside the metronome well.
  const fieldset = el("fieldset", {id: "metronome-mode", class: "metronome-signature metronome-mode", "data-pro-row": ""})
  // The two options name themselves: the legend stays for assistive technology only.
  fieldset.append(el("legend", {class: "metronome-legend sr-only"}, t("practice.metronome.trainer.mode_legend")))
  const options = el("div", {class: "metronome-signature-options"})
  fieldset.append(options)
  for (const value of ["fixed", "trainer"] as const) {
    const id = `metronome-mode-${value}`
    const input = el("input", {type: "radio", id, name: "metronome-mode", value})
    input.checked = mode === value
    const label = el("label", {for: id, class: "metronome-signature-option"})
    label.append(input, el("span", {}, t(`practice.metronome.trainer.mode_${value}`)))
    if (value === "trainer" && isLocked(locked, CONTROL_CAPABILITY["metronome-mode"])) {
      const tagId = "pro-tag-speed_trainer"
      input.setAttribute("aria-describedby", tagId)
      input.setAttribute("data-pro-locked", "true")
      label.append(proTag(tagId))
    }
    options.append(label)
  }
  return fieldset
}

/** What happens at the target: Hold or Stop, two toggle chips as a radio group (02 § 2.1, FR-010). */
function renderTrainerAtTarget(atTarget: AtTarget): HTMLElement {
  const fieldset = el("fieldset", {id: "metronome-trainer-at-target", class: "metronome-signature metronome-signature-inline metronome-trainer-at-target"})
  fieldset.append(el("legend", {class: "metronome-legend"}, t("practice.metronome.trainer.at_target_legend")))
  const options = el("div", {class: "metronome-signature-options"})
  fieldset.append(options)
  for (const value of ["hold", "stop"] as const) {
    const id = `metronome-trainer-${value}`
    const input = el("input", {type: "radio", id, name: "metronome-trainer-at-target", value})
    input.checked = atTarget === value
    const label = el("label", {for: id, class: "metronome-signature-option"})
    label.append(input, el("span", {}, t(`practice.metronome.trainer.${value}`)))
    options.append(label)
  }
  return fieldset
}

/**
 * The trainer: four short-labelled text fields kept as the draft strings (R-06), hidden outside
 * trainer mode. During a run the fields give way to a read-only summary, a step meter and an edit
 * action, so a setting cannot change under a run.
 */
function renderTrainerForm(view: TrainerView): HTMLElement {
  const form = el("div", {id: "metronome-trainer", class: "metronome-trainer"})
  if (view.mode !== "trainer") form.setAttribute("hidden", "")
  // Not a live region: the step changes are announced once through #practice-status (R-10).
  const progress = el("p", {id: "metronome-trainer-progress", class: "metronome-trainer-progress fm-numeral"}, view.progress ?? "")
  if (!view.progress) progress.setAttribute("hidden", "")
  form.append(progress)
  if (view.run) {
    form.dataset.running = "true"
    form.append(...renderTrainerRun(view.run))
    return form
  }
  for (const field of TRAINER_FIELDS) {
    const id = `metronome-trainer-${field}`
    const labelId = `${id}-label`
    const row = el("div", {class: "metronome-trainer-field"})
    const input = el("input", {
      type: "text",
      id,
      name: id,
      class: "metronome-trainer-input fm-numeral",
      inputmode: "numeric",
      autocomplete: "off",
    })
    input.value = view.draft[field]
    const box = el("div", {class: "metronome-trainer-box"})
    box.append(input)
    const unit = TRAINER_UNITS[field]
    if (unit) {
      // The unit sits inside the field and is part of its name ("Start bpm").
      const unitId = `${id}-unit`
      box.append(el("span", {id: unitId, class: "metronome-trainer-unit", "aria-hidden": "true"}, unit))
      input.setAttribute("aria-labelledby", `${labelId} ${unitId}`)
    }
    row.append(el("label", {for: id, id: labelId, class: "metronome-trainer-label"}, t(`practice.metronome.trainer.${field}`)), box)
    // Icon + text, never color alone (Principle V); the field points at its own error (FR-005).
    const code = view.draft.errors[field]
    if (code) {
      const errorId = `${id}-error`
      input.setAttribute("aria-invalid", "true")
      input.setAttribute("aria-describedby", errorId)
      const error = el("p", {id: errorId, class: "field-error metronome-trainer-error"})
      error.append(heroIcon("hero-exclamation-circle-mini"), el("span", {}, t(`practice.metronome.trainer.error.${code}`)))
      row.append(error)
    }
    form.append(row)
  }
  form.append(renderTrainerAtTarget(view.draft.atTarget))
  form.append(el("p", {id: "metronome-trainer-summary", class: "metronome-note metronome-trainer-summary"}, trainerSummary(view.draft)))
  return form
}

/** The run's meter, its countdown to the next step, the settings it runs with and the edit action. */
function renderTrainerRun(run: TrainerRunView): HTMLElement[] {
  const meter = el("div", {id: "metronome-trainer-meter", class: "metronome-trainer-meter", "aria-hidden": "true"})
  const fill = el("span", {class: "metronome-trainer-meter-fill"})
  meter.append(fill)
  meter.style.setProperty("--trainer-progress", String(trainerFraction(run.stepIndex, run.steps)))
  const next = el("p", {id: "metronome-trainer-next", class: "metronome-note metronome-trainer-next fm-numeral"})
  if (run.holding) next.setAttribute("hidden", "")

  const summary = el(
    "p",
    {id: "metronome-trainer-summary", class: "metronome-note metronome-trainer-summary"},
    tn("practice.metronome.trainer.summary", run.barsPerStep, {increment: run.increment}),
  )
  const plan = el(
    "p",
    {id: "metronome-trainer-plan", class: "metronome-note metronome-trainer-plan fm-numeral"},
    t(`practice.metronome.trainer.run_plan_${run.atTarget}`, {bpm: run.targetBpm}),
  )
  const edit = el("button", {type: "button", id: "metronome-trainer-edit", class: "outline-button button-compact metronome-trainer-edit"})
  edit.append(heroIcon("hero-pencil-square-mini"), el("span", {}, t("practice.metronome.trainer.edit")))
  const settings = el("div", {class: "metronome-trainer-settings"})
  const text = el("div", {class: "metronome-trainer-settings-text"})
  text.append(summary, plan)
  settings.append(text, edit)
  return [meter, next, settings]
}

/** How much of the climb the meter fills: one share per step, full at the target. */
export function trainerFraction(stepIndex: number, steps: number): number {
  return steps <= 1 ? 1 : Math.min(Math.max((stepIndex + 1) / steps, 0), 1)
}

/** "+5 bpm every 4 bars" for the draft; empty while either number is not a whole number (nothing is corrected). */
function trainerSummary(draft: TrainerDraft): string {
  const increment = draft.increment.trim()
  const bars = draft.bars.trim()
  if (!/^\d+$/.test(increment) || !/^\d+$/.test(bars) || Number(bars) < 1) return ""
  return tn("practice.metronome.trainer.summary", Number(bars), {increment: Number(increment)})
}

/** The toggle's label: the trainer starts a "training", a run in progress stops it. */
export function toggleLabel(on: boolean, mode: TrainerMode, running: boolean): string {
  if (on) return t(running ? "practice.metronome.trainer.stop_training" : "practice.metronome.turn_off")
  return t(mode === "trainer" ? "practice.metronome.trainer.start_training" : "practice.metronome.turn_on")
}

/** Writes the toggle's state in place: accent fill and a stop icon while the clicks play. */
export function paintToggle(button: HTMLElement, on: boolean, label: string): void {
  button.className = `${on ? "primary-button" : "secondary-button"} metronome-toggle`
  button.toggleAttribute("data-running", on)
  button.replaceChildren(heroIcon(on ? "hero-stop-solid" : "hero-play-solid"), el("span", {class: "metronome-toggle-label"}, label))
}

/** An on/off option of the panel: one row, the label on the left and a switch on the right. */
function switchRow(id: string, label: string, on: boolean): HTMLElement {
  const button = el("button", {type: "button", id, class: "chip metronome-mute", "aria-pressed": String(on)})
  button.append(el("span", {class: "metronome-mute-label"}, label), el("span", {class: "metronome-switch", "aria-hidden": "true"}))
  return button
}

/** The tempo numeral is a spin button: arrows, wheel and a vertical drag change it, Enter or a click types it. */
function tempoDial(bpm: number): HTMLElement {
  const dial = el("div", {
    id: "metronome-bpm-edit",
    class: "metronome-bpm-edit",
    role: "spinbutton",
    tabindex: "0",
    "aria-label": t("practice.metronome.tempo_label"),
    "aria-valuemin": String(MIN_BPM),
    "aria-valuemax": String(MAX_BPM),
    "aria-valuenow": String(bpm),
    "aria-valuetext": `${bpm} ${t("practice.metronome.bpm_unit")}`,
    "aria-describedby": "metronome-bpm-hint",
  })
  dial.append(
    el("output", {id: "metronome-bpm", class: "metronome-bpm fm-numeral", "data-bpm": String(bpm)}, String(bpm)),
    el("span", {class: "metronome-unit"}, ` ${t("practice.metronome.bpm_unit")}`),
  )
  return dial
}

/** The field that replaces the numeral while the player types a tempo. */
export function renderTempoInput(bpm: number): HTMLInputElement {
  const input = el("input", {
    type: "text",
    id: "metronome-bpm-input",
    class: "metronome-bpm-input fm-numeral",
    inputmode: "numeric",
    autocomplete: "off",
    maxlength: "3",
    "aria-label": t("practice.metronome.tempo_input_label", {min: MIN_BPM, max: MAX_BPM}),
  })
  input.value = String(bpm)
  return input
}

/** The tempo-dependent controls, written in place so a drag on the slider or the numeral is never cut. */
export function paintTempo(root: ParentNode, bpm: number): void {
  const output = root.querySelector<HTMLElement>("#metronome-bpm")
  if (output) {
    output.dataset.bpm = String(bpm)
    output.textContent = String(bpm)
  }
  const dial = root.querySelector<HTMLElement>("#metronome-bpm-edit")
  dial?.setAttribute("aria-valuenow", String(bpm))
  dial?.setAttribute("aria-valuetext", `${bpm} ${t("practice.metronome.bpm_unit")}`)
  const slider = root.querySelector<HTMLInputElement>("#metronome-slider")
  if (slider && slider.value !== String(bpm)) slider.value = String(bpm)
  slider?.setAttribute("aria-valuetext", `${bpm} ${t("practice.metronome.bpm_unit")}`)
  const mini = root.querySelector<HTMLElement>("#metronome-mini-bpm")
  if (mini) mini.textContent = String(bpm)
  const steps = [...STEPS.map(s => ({id: `step-${s.id}`, delta: s.delta})), ...MINI_STEPS]
  for (const {id, delta} of steps) {
    const button = root.querySelector<HTMLElement>(`#metronome-${id}`)
    if (!button) continue
    if (canStep(bpm, delta)) button.removeAttribute("aria-disabled")
    else button.setAttribute("aria-disabled", "true")
  }
}

const MINI_STEPS: {id: string; delta: StepDelta}[] = [
  {id: "mini-m1", delta: -1},
  {id: "mini-p1", delta: 1},
]

/**
 * The narrow-screen mini bar: tempo, ±1 and play/stop, pinned to the bottom of the viewport while
 * the metronome itself is scrolled out of view (the CSS shows it only then).
 */
function renderMiniBar(state: MetronomeViewState, label: string): HTMLElement {
  const bar = el("div", {id: "metronome-mini", class: "metronome-mini", role: "group", "aria-label": t("practice.metronome.mini_label")})
  const down = el("button", {type: "button", id: "metronome-mini-m1", class: "outline-button button-compact metronome-mini-step", "aria-label": t("practice.metronome.step_down", {n: 1})}, "−")
  const up = el("button", {type: "button", id: "metronome-mini-p1", class: "outline-button button-compact metronome-mini-step", "aria-label": t("practice.metronome.step_up", {n: 1})}, "+")
  if (!canStep(state.bpm, -1)) down.setAttribute("aria-disabled", "true")
  if (!canStep(state.bpm, 1)) up.setAttribute("aria-disabled", "true")
  // The tempo jumps back to the full metronome; its name is the visible tempo after a hidden "Go to the metronome:".
  const tempo = el("a", {href: "#practice-tool-metronome", id: "metronome-mini-jump", class: "metronome-mini-tempo fm-numeral"})
  tempo.append(
    el("span", {class: "sr-only"}, `${t("practice.metronome.mini_jump")} `),
    el("span", {id: "metronome-mini-bpm", class: "metronome-mini-bpm"}, String(state.bpm)),
    // The unit is spoken, not shown: the narrow bar keeps the number clear of the buttons.
    el("span", {class: "sr-only"}, ` ${t("practice.metronome.bpm_unit")}`),
  )
  const toggle = el("button", {type: "button", id: "metronome-mini-toggle", class: `${state.on ? "primary-button" : "secondary-button"} metronome-mini-toggle`, "aria-label": label})
  toggle.toggleAttribute("data-running", state.on)
  toggle.append(heroIcon(state.on ? "hero-stop-solid" : "hero-play-solid"))
  bar.append(down, tempo, up, toggle)
  return bar
}

export function renderMetronomePanel(state: MetronomeViewState): HTMLElement {
  // The well's heading names the metronome; the section adds no second name (#122).
  const section = el("section", {id: "metronome", class: "metronome"})
  const trainer = state.trainer ?? {mode: "fixed" as const, draft: prefillTrainer(null, null)}
  const label = toggleLabel(state.on, trainer.mode, !!trainer.run)

  const indicator = el("ol", {id: "metronome-indicator", class: "metronome-indicator", "aria-hidden": "true"})
  for (let i = 0; i < state.beats; i++) {
    const mark = el("li", {class: "metronome-mark", "data-beat": String(i + 1)})
    if (state.beat === i) mark.setAttribute("data-current", "")
    indicator.append(mark)
  }

  const tempo = el("div", {class: "metronome-tempo"})
  tempo.append(
    tempoDial(state.bpm),
    el("span", {id: "metronome-bpm-hint", class: "sr-only"}, t("practice.metronome.tempo_hint")),
  )
  const slider = el("input", {
    type: "range",
    id: "metronome-slider",
    class: "metronome-slider",
    min: String(MIN_BPM),
    max: String(MAX_BPM),
    step: "1",
    // Named by the visible tempo control above it ("Tempo"), the value spoken as "60 bpm".
    "aria-labelledby": "metronome-bpm-edit",
    "aria-valuetext": `${state.bpm} ${t("practice.metronome.bpm_unit")}`,
  })
  slider.value = String(state.bpm)

  const steps = el("div", {class: "metronome-steps", role: "group", "aria-label": t("practice.metronome.steps_label")})
  for (const {id, delta, label: text} of STEPS) {
    const button = el(
      "button",
      {
        type: "button",
        id: `metronome-step-${id}`,
        class: "outline-button button-compact metronome-step",
        "aria-label": t(delta < 0 ? "practice.metronome.step_down" : "practice.metronome.step_up", {n: Math.abs(delta)}),
      },
      text,
    )
    if (!canStep(state.bpm, delta)) button.setAttribute("aria-disabled", "true")
    steps.append(button)
  }

  const actions = el("div", {class: "metronome-actions"})
  const toggle = el("button", {type: "button", id: "metronome-toggle", "aria-describedby": "metronome-beat-text", "aria-keyshortcuts": "Space"})
  paintToggle(toggle, state.on, label)
  actions.append(
    toggle,
    el(
      "button",
      {type: "button", id: "metronome-tap", class: "outline-button metronome-tap", "aria-label": t("practice.metronome.tap_label"), "aria-keyshortcuts": "T"},
      t("practice.metronome.tap"),
    ),
  )

  const signature = el("fieldset", {id: "metronome-signature", class: "metronome-signature"})
  signature.append(el("legend", {class: "metronome-legend"}, t("practice.metronome.signature_legend")))
  const options = el("div", {class: "metronome-signature-options"})
  signature.append(options)
  for (const sig of SIGNATURES) {
    const id = `metronome-signature-${sig.replace("/", "-")}`
    const input = el("input", {type: "radio", id, name: "metronome-signature", value: sig})
    input.checked = state.signature === sig
    const option = el("label", {for: id, class: "metronome-signature-option"})
    option.append(input, el("span", {}, sig))
    options.append(option)
  }

  const switches = el("div", {class: "metronome-switches"})
  switches.append(
    switchRow("metronome-with-timer", t("practice.metronome.with_timer"), !!state.withTimer),
    switchRow("metronome-mute-video", t("practice.metronome.mute_video"), state.muteVideo),
  )
  const shortcuts = el("p", {id: "metronome-shortcuts", class: "metronome-note metronome-shortcuts"}, t("practice.metronome.shortcuts"))
  const beatText = el(
    "span",
    {id: "metronome-beat-text", class: "sr-only"},
    state.beat === null ? "" : t("practice.metronome.beat_of", {n: state.beat + 1, m: state.beats}),
  )
  const sound = el(
    "p",
    {id: "metronome-sound-message", class: "metronome-note", role: "status", "aria-live": "polite"},
    state.soundBlocked ? t("practice.metronome.sound_blocked") : "",
  )

  section.append(
    indicator,
    tempo,
    slider,
    steps,
    actions,
    signature,
    renderTrainerMode(trainer.mode, state.locked),
    renderTrainerForm(trainer),
    switches,
    shortcuts,
    beatText,
    sound,
    renderMiniBar(state, label),
  )
  return section
}

export type TempoTokenState = {
  id: string
  bpm: number
  /** Medium date, shown in the token and the delete label. */
  date: string
  pending: boolean
}

export type TempoLogViewState = {
  bpm: number
  origin: string
  target: string
  /** Oldest first. */
  entries: TempoTokenState[]
}

/** "· not saved yet": the separator is joined here, not part of the translated text. */
function pendingText(): HTMLElement {
  return el("span", {class: "pending-meta"}, ` · ${t("offline.item_pending")}`)
}

export function renderTempoLog(state: TempoLogViewState): HTMLElement {
  const section = el("section", {id: "tempo-log", class: "card tempo-log", "aria-labelledby": "tempo-log-heading"})
  const hint = el("p", {id: "tempo-log-hint", class: "metronome-note"})
  hint.append(
    el("span", {id: "metronome-origin"}, state.origin),
    document.createTextNode(" · "),
    el("span", {id: "metronome-target"}, state.target),
  )
  const head = el("div", {class: "tempo-log-head"})
  head.append(
    el(
      "h3",
      {id: "tempo-log-heading", class: "practice-notes-label"},
      `${t("practice.tempo_log.heading")} · ${tn("practice.tempo_log.count", state.entries.length)}`,
    ),
  )
  const actions = el("div", {class: "tempo-log-actions"})
  actions.append(
    el("button", {type: "button", id: "tempo-log-add", class: "secondary-button tempo-log-add"}, t("practice.tempo_log.add", {bpm: state.bpm})),
    el("div", {id: "tempo-log-save-indicator", class: "save-indicator", role: "status", "phx-update": "ignore"}),
  )
  head.append(actions)
  section.append(head, hint)
  if (state.entries.length === 0) {
    section.append(el("p", {id: "tempo-log-empty", class: "metronome-note"}, t("practice.tempo_log.empty")))
    return section
  }
  const list = el("ol", {id: "tempo-log-list", class: "tempo-log-tokens"})
  for (const entry of state.entries) {
    const item = el("li", {id: `tempo-entry-${entry.id}`, class: "tempo-token"})
    item.append(
      el("span", {class: "tempo-token-date"}, entry.date),
      el("span", {class: "tempo-token-value fm-numeral"}, `${entry.bpm} ${t("practice.metronome.bpm_unit")}`),
    )
    if (entry.pending) {
      item.dataset.pending = "true"
      item.append(pendingText())
    }
    item.append(
      el(
        "button",
        {
          type: "button",
          id: `tempo-entry-delete-${entry.id}`,
          class: "outline-button button-compact tempo-entry-delete",
          "aria-label": t("practice.tempo_log.delete", {bpm: entry.bpm, date: entry.date}),
        },
        "×",
      ),
    )
    list.append(item)
  }
  section.append(list)
  return section
}

/** The end-of-session card; the tempo lines come from the engine, which owns the tempo log. The
 *  optional `mark` is the session-end logo animation (026): decoration above the heading. */
export function renderSummary(
  session: Session,
  tempos: HTMLElement,
  mark: HTMLElement | null = null,
  streak: HTMLElement | null = null,
): HTMLElement {
  const summary = summaryOf(session)
  const section = el("section", {
    id: "practice-summary",
    class: "card card-emphasis practice-summary",
    "aria-labelledby": "practice-summary-heading",
  })
  if (mark) section.append(mark)
  section.append(
    el("h2", {id: "practice-summary-heading", tabindex: "-1"}, t("practice.summary.heading")),
    el(
      "p",
      {id: "practice-summary-line"},
      t("practice.summary.line", {
        blocks: tn("practice.header.blocks", summary.blocks),
        minutes: t("practice.header.total", {minutes: summary.minutes}),
      }),
    ),
    ...(streak ? [streak] : []),
    tempos,
    el("a", {id: "practice-summary-plan-link", href: "/plan", class: "practice-link"}, t("practice.summary.plan_link")),
    el(
      "a",
      {id: "practice-summary-progress-link", href: "/progress", class: "secondary-button"},
      t("practice.summary.progress_link"),
    ),
  )
  return section
}

///// Tuner (043)

/** Note name of a reading, in the spelling of the block's tuning. */
function tunerNote(reading: TunerReading, state: TunerViewState): string {
  return t(noteKey(reading.pc, spellingFor(state.tuning)))
}

function tunerStatusLine(state: TunerViewState): string {
  return state.reading ? statusText(state.reading) : t("tuner.listening")
}

/** Writes the per-frame parts of the panel in place; the status text is replaced only when it changes. */
export function paintTunerReading(root: ParentNode, state: TunerViewState): void {
  const reading = state.reading
  const section = root instanceof HTMLElement && root.id === "tuner" ? root : root.querySelector<HTMLElement>("#tuner")
  if (!section) return
  section.dataset.status = reading ? reading.status : "none"

  const note = root.querySelector("#tuner-note")
  if (note) {
    const text = reading ? tunerNote(reading, state) : "—"
    if (note.textContent !== text) note.textContent = text
    note.classList.toggle("tuner-note-empty", !reading)
  }

  const needle = root.querySelector<HTMLElement>("#tuner-needle")
  if (needle) {
    needle.hidden = !reading
    if (reading) needle.style.setProperty("--tuner-needle", String(reading.needle))
  }

  const frequency = root.querySelector("#tuner-frequency")
  if (frequency) {
    frequency.textContent = reading ? formatFrequency(reading.frequency) : ""
    ;(frequency as HTMLElement).hidden = !reading
  }

  const status = root.querySelector("#tuner-status")
  if (status && state.phase !== "start") {
    const text = tunerStatusLine(state)
    const label = status.querySelector(".tuner-status-text")
    if (label && label.textContent !== text) label.textContent = text
    const icon = status.querySelector<HTMLElement>(".tuner-status-icon")
    if (icon) icon.hidden = reading?.status !== "in_tune"
  }
}

/** Six string chips, string 6 → 1, named in the tuning's spelling. */
function renderTunerStrings(state: TunerViewState): HTMLElement {
  const group = el("div", {id: "tuner-strings", class: "tuner-strings", role: "group", "aria-label": t("tuner.strings_label")})
  for (const n of [6, 5, 4, 3, 2, 1] as const) {
    const note = t(noteKey(stringTarget(state.tuning, n).pc, spellingFor(state.tuning)))
    group.append(
      el(
        "button",
        {
          type: "button",
          id: `tuner-string-${n}`,
          class: "chip tuner-string",
          "aria-pressed": String(state.string === n),
          "aria-label": t("tuner.string", {number: n, note}),
        },
        note,
      ),
    )
  }
  return group
}

/** The tuner well's panel (contracts/ui-tuner.md §§ 2–3). */
export function renderTunerPanel(state: TunerViewState): HTMLElement {
  const active = state.phase === "starting" || state.phase === "listening"
  const section = el("section", {
    id: "tuner",
    class: "tuner",
    "aria-labelledby": "practice-tool-tuner-heading",
    "data-phase": state.phase,
    "data-status": "none",
  })

  if (state.phase === "explain") {
    section.append(
      el("span", {id: "tuner-mic-icon", class: "tuner-mic-icon hero-microphone", "aria-hidden": "true"}),
      el("p", {id: "tuner-explanation", class: "tuner-explanation"}, t("tuner.permission.text")),
      el("button", {type: "button", id: "tuner-allow", class: "secondary-button tuner-action"}, t("tuner.permission.allow")),
    )
    return section
  }

  if (state.phase === "error" && state.error) {
    const body = el("div", {class: "notice-body"})
    body.append(el("p", {class: "notice-title"}, t(`tuner.${state.error}.title`)), el("p", {class: "tuner-notice-text"}, t(`tuner.${state.error}.text`)))
    const notice = el("div", {id: "tuner-error", class: "notice notice-error", role: "alert"})
    notice.append(errorIcon(), body)
    section.append(notice, el("button", {type: "button", id: "tuner-retry", class: "outline-button tuner-action"}, t("tuner.retry")))
    return section
  }

  const dial = el("div", {id: "tuner-dial", class: "tuner-dial", "aria-hidden": "true"})
  dial.append(
    el("div", {class: "tuner-tick tuner-tick-quarter", "data-at": "-50"}),
    el("div", {class: "tuner-tick tuner-tick-quarter", "data-at": "-25"}),
    el("div", {class: "tuner-tick tuner-tick-center"}),
    el("div", {class: "tuner-tick tuner-tick-quarter", "data-at": "25"}),
    el("div", {class: "tuner-tick tuner-tick-quarter", "data-at": "50"}),
  )
  const needle = el("div", {id: "tuner-needle", class: "tuner-needle"})
  needle.hidden = true
  dial.append(needle)

  const frequency = el("output", {id: "tuner-frequency", class: "tuner-frequency fm-numeral"})
  frequency.hidden = true
  if (state.notice === "disconnected" && state.phase === "start") {
    section.append(el("p", {id: "tuner-disconnected", class: "notice notice-neutral", role: "status"}, t("tuner.disconnected.text")))
  }
  section.append(renderTunerStrings(state), dial, el("output", {id: "tuner-note", class: "tuner-note tuner-note-empty"}, "—"), frequency)

  if (active) {
    const status = el("p", {id: "tuner-status", class: "tuner-status", role: "status", "aria-live": "polite"})
    const icon = el("span", {class: "tuner-status-icon hero-check", "aria-hidden": "true"})
    icon.hidden = true
    status.append(icon, el("span", {class: "tuner-status-text"}, t("tuner.listening")))
    section.append(status)
  }

  if (state.phase === "listening" && state.ambient) {
    section.append(el("p", {id: "tuner-ambient", class: "notice notice-neutral"}, t("tuner.ambient")))
  }
  section.append(el("p", {id: "tuner-help", class: "tuner-help"}, t(`tuner.help.${state.tuning}`)))
  section.append(
    active
      ? el("button", {type: "button", id: "tuner-stop", class: "outline-button tuner-action"}, t("tuner.stop"))
      : el("button", {type: "button", id: "tuner-start", class: "primary-button tuner-action"}, t("tuner.start")),
  )
  paintTunerReading(section, state)
  return section
}

///// Note Reader (101)

/** Writes the per-frame parts of the panel in place; a node is written only when its text changes. */
export function paintNoteReaderReading(root: ParentNode, reading: NoteReading | null, state: NoteReaderViewState): void {
  const section = root instanceof HTMLElement && root.id === "note-reader" ? root : root.querySelector<HTMLElement>("#note-reader")
  if (!section) return
  const has = String(reading !== null)
  if (section.dataset.hasReading !== has) section.dataset.hasReading = has

  const note = root.querySelector("#note-reader-note")
  if (note) {
    const text = reading ? formatNoteName(reading.midi, state.spelling) : "—"
    if (note.textContent !== text) note.textContent = text
    note.classList.toggle("note-reader-note-empty", !reading)
  }

  const solfege = root.querySelector<HTMLElement>("#note-reader-solfege")
  if (solfege) {
    const text = reading ? formatSolfegeName(reading.midi, state.spelling) : ""
    if (solfege.textContent !== text) solfege.textContent = text
    solfege.hidden = !reading
  }

  const detail = root.querySelector("#note-reader-detail")
  if (detail) {
    const text = reading ? `${formatFrequency(reading.frequency)} · ${formatCents(reading.rounded)}` : t("note_reader.listening")
    if (detail.textContent !== text) detail.textContent = text
  }
}

/** The announcement: the main line, plus the solfege line where the language shows it (ui-note-reader.md § 2). */
function noteReaderAnnouncement(state: NoteReaderViewState): string {
  if (state.announced === null) return ""
  const main = formatNoteName(state.announced, state.spelling)
  return showsSolfege() ? `${main}, ${formatSolfegeName(state.announced, state.spelling)}` : main
}

/**
 * Writes the trail and the announcement in place, so the live region keeps its node and a change is spoken.
 * A node is written only when its text changes.
 */
export function paintNoteReaderTrail(root: ParentNode, state: NoteReaderViewState): void {
  const announce = root.querySelector("#note-reader-announce")
  if (announce) {
    const text = noteReaderAnnouncement(state)
    if (announce.textContent !== text) announce.textContent = text
  }
  const trail = root.querySelector("#note-reader-trail")
  if (!trail) return
  const names = state.trail.map(midi => formatNoteName(midi, state.spelling))
  const current = [...trail.children].map(li => li.textContent)
  if (names.length === current.length && names.every((name, i) => name === current[i])) return
  trail.replaceChildren(...names.map(name => el("li", {class: "note-reader-trail-entry"}, name)))
}

/** The Note Reader well's panel (contracts/ui-note-reader.md § 2). */
export function renderNoteReaderPanel(state: NoteReaderViewState, locked: ReadonlySet<Capability> = new Set()): HTMLElement {
  const active = state.phase === "starting" || state.phase === "listening"
  const section = el("section", {
    id: "note-reader",
    class: "note-reader",
    "aria-labelledby": "practice-tool-note_reader-heading",
    "data-phase": state.phase,
    "data-has-reading": "false",
  })
  // Locked (069): the well stays, marked Pro; the start controls open the explanation instead of the microphone.
  const proLocked = isLocked(locked, CONTROL_CAPABILITY["note-reader"])
  const gate = (button: HTMLElement): HTMLElement => {
    if (!proLocked) return button
    button.setAttribute("aria-describedby", "pro-tag-note_reader")
    button.setAttribute("data-pro-locked", "true")
    button.setAttribute("data-pro-row", "")
    return button
  }
  if (proLocked) section.append(proTag("pro-tag-note_reader"))
  // The announcement is written only for a stable note (US2); it is always present so the region is registered.
  section.append(el("p", {id: "note-reader-announce", class: "practice-visually-hidden", role: "status", "aria-live": "polite"}))

  if (state.phase === "explain") {
    section.append(
      el("span", {id: "note-reader-mic-icon", class: "note-reader-mic-icon hero-microphone", "aria-hidden": "true"}),
      el("p", {id: "note-reader-explanation", class: "note-reader-explanation"}, t("note_reader.permission.text")),
      gate(el("button", {type: "button", id: "note-reader-allow", class: "secondary-button note-reader-action"}, t("note_reader.permission.allow"))),
    )
    return section
  }

  if (state.phase === "error" && state.error) {
    const body = el("div", {class: "notice-body"})
    body.append(
      el("p", {class: "notice-title"}, t(`note_reader.${state.error}.title`)),
      el("p", {class: "note-reader-notice-text"}, t(`note_reader.${state.error}.text`)),
    )
    const notice = el("div", {id: "note-reader-error", class: "notice notice-error", role: "alert", "data-cause": state.error})
    notice.append(errorIcon(), body)
    section.append(notice, gate(el("button", {type: "button", id: "note-reader-retry", class: "outline-button note-reader-action"}, t("note_reader.retry"))))
    return section
  }

  if (state.notice === "disconnected" && state.phase === "start") {
    section.append(el("p", {id: "note-reader-disconnected", class: "notice notice-neutral", role: "status"}, t("note_reader.disconnected.text")))
  }
  const display = el("div", {class: "note-reader-display"})
  display.append(el("output", {id: "note-reader-note", class: "note-reader-note note-reader-note-empty"}, "—"))
  if (showsSolfege()) {
    const solfege = el("p", {id: "note-reader-solfege", class: "note-reader-solfege"})
    solfege.hidden = true
    display.append(solfege)
  }
  display.append(el("p", {id: "note-reader-detail", class: "note-reader-detail fm-numeral"}, t("note_reader.listening")))
  section.append(display)
  if (state.phase === "listening" && state.ambient) {
    section.append(el("p", {id: "note-reader-ambient", class: "notice notice-neutral"}, t("note_reader.ambient")))
  }
  section.append(el("ol", {id: "note-reader-trail", class: "note-reader-trail", "aria-label": t("note_reader.trail_label")}))

  section.append(
    active
      ? el("button", {type: "button", id: "note-reader-stop", class: "outline-button note-reader-action"}, t("note_reader.stop"))
      : gate(el("button", {type: "button", id: "note-reader-start", class: "secondary-button note-reader-action"}, t("note_reader.start"))),
  )
  paintNoteReaderReading(section, state.reading, state)
  paintNoteReaderTrail(section, state)
  return section
}

/**
 * The recorder well's panel (contracts/ui-recorder.md § 1): the section with its phase, the polite live
 * region, the controls of the phase and the device notice; each story adds the parts of its phase.
 * Every phase keeps the same minimum height (`--recorder-panel-measure`), so the well never jumps.
 */
export function renderRecorderPanel(state: RecorderViewState): HTMLElement {
  const section = el("section", {
    id: "recorder",
    class: "recorder",
    "aria-labelledby": "practice-tool-recorder-heading",
    "data-phase": state.phase,
  })
  const status = el("p", {id: "recorder-status", class: "practice-visually-hidden", role: "status", "aria-live": "polite"})

  if (state.phase === "explain") {
    section.append(
      el("span", {id: "recorder-mic-icon", class: "recorder-mic-icon hero-microphone", "aria-hidden": "true"}),
      el("p", {id: "recorder-explain", class: "recorder-explain"}, t("recorder.permission.text")),
      el("button", {type: "button", id: "recorder-allow", class: "secondary-button recorder-action"}, t("recorder.permission.allow")),
      status,
    )
    return section
  }

  section.append(status)
  const noSpace = state.storageError === "no_space"
  if (state.phase === "error" && state.error) {
    section.append(renderRecorderError(state.error))
    section.append(el("button", {type: "button", id: "recorder-retry", class: "outline-button recorder-action"}, t("recorder.retry")))
  } else if (state.phase === "recording") {
    if (state.metronome) section.append(renderRecorderMetronomeNotice())
    section.append(...renderRecorderRecording(state))
  }
  else if (state.phase === "review" && state.take) {
    if (state.notice === "limit") section.append(renderRecorderLimitNotice(state))
    if (state.notice === "disconnected") section.append(renderRecorderDisconnectedNotice())
    if (state.storageError) section.append(renderRecorderStorageError(state.storageError))
    // A full device keeps Start in sight but disabled until a recording is deleted (FR-015).
    if (noSpace) section.append(renderRecorderButton(true))
    section.append(renderRecorderReview(state, state.take))
  } else {
    if (state.notice === "limit") section.append(renderRecorderLimitNotice(state))
    if (state.notice === "kept_takes" && state.maxKeptTakes !== null) section.append(renderRecorderKeptTakesNotice(state.maxKeptTakes))
    section.append(renderRecorderButton(state.phase === "starting" || noSpace))
  }
  section.append(renderRecorderList(state))
  section.append(el("p", {id: "recorder-device-notice", class: "recorder-device-notice"}, t("recorder.device_notice")))
  return section
}

/** The kept recordings of the exercise, newest first, or the empty state (FR-014). */
function renderRecorderList(state: RecorderViewState): HTMLElement {
  const wrap = el("div", {class: "recorder-list"})
  if (state.recordings.length === 0) {
    wrap.append(
      el("p", {id: "recorder-empty", class: "recorder-empty"}, `${t("recorder.empty")} ${t("recorder.other_devices")}`),
    )
    return wrap
  }
  wrap.append(
    el("h3", {id: "recorder-list-heading", class: "recorder-list-heading"}, tn("recorder.count", state.recordings.length)),
  )
  const list = el("ul", {id: "recorder-recordings", class: "recorder-recordings", "aria-label": t("recorder.list_label")})
  for (const row of state.recordings) {
    const item = el("li", {id: `recording-${row.id}`, class: "recorder-row"})
    const play = el("button", {
      type: "button",
      id: `recording-play-${row.id}`,
      class: "recorder-row-play",
      "data-recording-play": row.id,
      "aria-label": t(row.playing ? "recorder.pause_from" : "recorder.play_from", {date: row.label}),
    })
    play.append(heroIcon(row.playing ? "hero-pause" : "hero-play-solid"))
    play.disabled = row.unplayable
    const info = el("div", {class: "recorder-row-info"})
    info.append(
      el("p", {class: "recorder-row-date"}, row.label),
      el("p", {class: "recorder-row-duration fm-numeral"}, row.duration),
    )
    if (row.unplayable) info.append(el("p", {class: "recording-unplayable"}, t("recorder.unplayable")))
    const armed = state.armedId === row.id
    const del = el("button", {
      type: "button",
      id: `recording-delete-${row.id}`,
      class: "outline-button delete-button recorder-row-delete",
      "data-recording-delete": row.id,
      "data-state": armed ? "armed" : "idle",
    })
    del.append(
      el("span", {class: "delete-idle"}, t("recorder.delete")),
      el("span", {class: "delete-armed"}, t("recorder.confirm_delete")),
    )
    item.append(play, info, del)
    list.append(item)
  }
  wrap.append(list)
  return wrap
}

/** The decorative warning glyph of an error notice (the kind is also carried by the wording). */
function errorIcon(): HTMLElement {
  return el("span", {class: "notice-icon hero-exclamation-triangle", "aria-hidden": "true"})
}

/** The microphone could not be used: the cause as title and sentence, announced at once. */
function renderRecorderError(cause: NonNullable<RecorderViewState["error"]>): HTMLElement {
  const body = el("div", {class: "notice-body"})
  body.append(el("p", {class: "notice-title"}, t(`recorder.${cause}.title`)), el("p", {class: "recorder-notice-text"}, t(`recorder.${cause}.text`)))
  const notice = el("div", {id: "recorder-error", class: "notice notice-error recorder-notice", role: "alert", "data-cause": cause})
  notice.append(errorIcon(), body)
  return notice
}

/** The input went away mid-recording; the take up to that point is ready to hear. */
function renderRecorderDisconnectedNotice(): HTMLElement {
  return el("p", {id: "recorder-disconnected-notice", class: "notice notice-neutral recorder-notice", role: "status"}, t("recorder.disconnected"))
}

/** The metronome is sounding, so the click will be on the recording. */
function renderRecorderMetronomeNotice(): HTMLElement {
  return el("p", {id: "recorder-metronome-notice", class: "notice notice-neutral recorder-notice", role: "status"}, t("recorder.metronome_notice"))
}

/** "Reached the 2:00 limit. The take was stopped." */
function renderRecorderLimitNotice(state: RecorderViewState): HTMLElement {
  return el(
    "p",
    {id: "recorder-limit-notice", class: "notice notice-neutral recorder-notice", role: "status"},
    t("recorder.limit_notice", {limit: limitText(state.limitMs)}),
  )
}

/** Free keeps a limited number of takes per exercise (068): what the limit is, what to do, and that Pro raises it. */
function renderRecorderKeptTakesNotice(limit: number): HTMLElement {
  const notice = el("div", {
    id: "recorder-kept-limit-notice",
    class: "notice notice-neutral recorder-notice",
    role: "alert",
    tabindex: "-1",
  })
  const body = el("div", {class: "notice-body"})
  body.append(
    el("p", {class: "notice-title"}, tn("recorder.limit.kept_takes", limit, {count: limit})),
    el("p", {class: "recorder-notice-text"}, t("recorder.limit.delete_to_record")),
    el("p", {class: "recorder-notice-text"}, t("recorder.limit.pro_raises")),
  )
  notice.append(el("span", {class: "notice-icon hero-information-circle", "aria-hidden": "true"}), body)
  return notice
}

/** The save failed: the cause as title and sentence, announced at once. */
function renderRecorderStorageError(cause: NonNullable<RecorderViewState["storageError"]>): HTMLElement {
  const body = el("div", {class: "notice-body"})
  body.append(el("p", {class: "notice-title"}, t(`recorder.${cause}.title`)), el("p", {class: "recorder-notice-text"}, t(`recorder.${cause}.text`)))
  const notice = el("div", {id: "recorder-storage-error", class: "notice notice-error recorder-notice", role: "alert", "data-cause": cause})
  notice.append(errorIcon(), body)
  return notice
}

/** The record button at rest: a circle indicator and "Record"; disabled while the microphone opens. */
function renderRecorderButton(starting: boolean): HTMLElement {
  const button = el("button", {type: "button", id: "recorder-start", class: "record-button", "aria-pressed": "false"})
  button.append(el("span", {id: "recorder-indicator", class: "record-indicator", "aria-hidden": "true"}), el("span", {}, t("recorder.start")))
  button.disabled = starting
  return button
}

/** The same button pressed (square indicator, "Stop"), the elapsed time and the limit bar. */
function renderRecorderRecording(state: RecorderViewState): HTMLElement[] {
  const button = el("button", {type: "button", id: "recorder-stop", class: "record-button", "aria-pressed": "true"})
  button.append(el("span", {id: "recorder-indicator", class: "record-indicator", "aria-hidden": "true"}), el("span", {}, t("recorder.stop")))
  const time = el("div", {class: "recorder-time"})
  time.append(
    el("p", {id: "recorder-elapsed", class: "recorder-elapsed fm-numeral"}, elapsedText(state.elapsedMs)),
    el("p", {id: "recorder-limit", class: "recorder-limit"}, t("recorder.of_limit", {limit: limitText(state.limitMs)})),
  )
  const bar = el("div", {id: "recorder-limit-bar", class: "recorder-bar", role: "presentation"})
  bar.style.setProperty("--recorder-fill", String(limitFraction(state.elapsedMs, state.limitMs)))
  bar.append(el("div", {class: "recorder-bar-fill"}))
  return [button, time, bar]
}

/** The take under review: play/pause, position and length, then Discard and Keep. */
function renderRecorderReview(state: RecorderViewState, take: NonNullable<RecorderViewState["take"]>): HTMLElement {
  const wrap = el("div", {class: "recorder-decide"})
  const well = el("div", {id: "recorder-review", class: "recorder-review"})
  const play = el("button", {
    type: "button",
    id: "recorder-review-play",
    class: "recorder-play",
    "aria-label": t(take.playing ? "recorder.pause" : "recorder.play"),
  })
  play.append(heroIcon(take.playing ? "hero-pause" : "hero-play-solid"))
  const bar = el("div", {id: "recorder-review-bar", class: "recorder-bar", role: "presentation"})
  bar.style.setProperty("--recorder-fill", String(limitFraction(take.positionMs, take.durationMs)))
  bar.append(el("div", {class: "recorder-bar-fill"}))
  const time = el(
    "p",
    {id: "recorder-review-time", class: "recorder-review-time fm-numeral"},
    `${elapsedText(take.positionMs)} ${t("recorder.of_limit", {limit: elapsedText(take.durationMs)})}`,
  )
  const track = el("div", {class: "recorder-review-track"})
  track.append(bar, time)
  well.append(play, track)
  const actions = el("div", {class: "recorder-actions"})
  const discard = el("button", {type: "button", id: "recorder-discard", class: "outline-button"}, t("recorder.discard"))
  const keep = el("button", {type: "button", id: "recorder-keep", class: "secondary-button"}, t("recorder.keep"))
  discard.disabled = state.keeping
  keep.disabled = state.keeping
  actions.append(discard, keep)
  wrap.append(well, actions)
  return wrap
}

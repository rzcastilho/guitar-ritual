import {t} from "../i18n/catalog"
import {renderStepper} from "../stepper"
import {
  DAYS,
  categoryToken,
  dayName,
  dayTotal,
  fieldValue,
  findBlock,
  formatDuration,
  isOverLimit,
  type BlockView,
  type DayNumber,
  type Direction,
  type PlanState,
  type UpdateField,
} from "./model"

// Pure rendering of the Plan screen: every function builds DOM from the model and writes user
// text with `textContent` only (R-16). Events, sync and focus stay in `board.ts` (R-01).

/** Same ids as the contract (contracts/ui-plan-screen.md § 3). */
export const DAY_HEADING = (day: DayNumber) => `day-${day}-heading`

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

/** "· not saved yet": the separator is joined here, not part of the translated text. */
export function pendingMeta(): HTMLElement {
  return el("span", {class: "pending-meta"}, ` · ${t("offline.item_pending")}`)
}

export function icon(name: string): HTMLElement {
  return el("span", {class: `plan-icon plan-icon-${name}`, "aria-hidden": "true"})
}

type StepperField = {field: UpdateField; wrapper: string; input: string; label: string; unit: string; min: number; max: number; step: number}

const STEPPERS: StepperField[] = [
  {field: "duration_minutes", wrapper: "block-duration-stepper", input: "block-duration", label: "plan.block.duration", unit: "plan.block.unit_minutes", min: 5, max: 120, step: 5},
  {field: "start_bpm", wrapper: "block-start-bpm-stepper", input: "block-start-bpm", label: "plan.block.start_bpm", unit: "plan.block.unit_bpm", min: 40, max: 240, step: 1},
  {field: "target_bpm", wrapper: "block-target-bpm-stepper", input: "block-target-bpm", label: "plan.block.target_bpm", unit: "plan.block.unit_bpm", min: 40, max: 240, step: 1},
]

/** A 014 stepper carrying the field name and its own error line (contract § 3). */
export function blockStepper(spec: StepperField, value?: number): HTMLElement {
  const wrapper = renderStepper({
    id: spec.wrapper,
    inputId: spec.input,
    field: spec.field,
    label: t(spec.label),
    unit: t(spec.unit),
    min: spec.min,
    max: spec.max,
    step: spec.step,
    value,
  })
  const input = wrapper.querySelector("input")
  input?.setAttribute("data-field", spec.field)
  input?.setAttribute("aria-describedby", `${spec.input}-error`)
  wrapper.append(el("p", {id: `${spec.input}-error`, class: "field-error", role: "alert", hidden: ""}))
  return wrapper
}

export function notesField(): HTMLElement {
  const wrap = el("div", {class: "block-field"})
  wrap.append(
    el("label", {for: "block-notes", class: "block-label"}, t("plan.block.notes")),
    el("textarea", {
      id: "block-notes",
      class: "block-input block-notes",
      rows: "3",
      placeholder: t("plan.block.notes_placeholder"),
      "data-field": "notes",
      "aria-describedby": "block-notes-count block-notes-error",
    }),
    el("p", {id: "block-notes-count", class: "block-count"}),
    el("p", {id: "block-notes-error", class: "block-error", role: "alert", hidden: ""}),
  )
  return wrap
}

export const BLOCK_MOVES: {id: string; direction: Direction; label: string; icon: string}[] = [
  {id: "block-move-up", direction: "up", label: "plan.block.move_up", icon: "hero-arrow-up"},
  {id: "block-move-down", direction: "down", label: "plan.block.move_down", icon: "hero-arrow-down"},
  {id: "block-move-prev-day", direction: "prev_day", label: "plan.block.move_prev_day", icon: "hero-chevron-left"},
  {id: "block-move-next-day", direction: "next_day", label: "plan.block.move_next_day", icon: "hero-chevron-right"},
]

/** Four icon moves, "More actions" (duplicate), then remove last with the danger look (R-11). */
export function actions(): HTMLElement {
  const group = el("div", {id: "block-actions", class: "block-actions", role: "group", "aria-label": t("plan.block.actions")})
  for (const move of BLOCK_MOVES) {
    const button = el("button", {
      type: "button",
      id: move.id,
      class: "icon-button block-icon-action",
      "data-action": move.direction,
      "aria-label": t(move.label),
      title: t(move.label),
      "aria-describedby": `${move.id}-reason`,
    })
    button.append(el("span", {class: move.icon, "aria-hidden": "true"}))
    group.append(button, el("span", {id: `${move.id}-reason`, class: "sr-only"}))
  }
  const more = el("button", {
    type: "button",
    id: "block-more",
    class: "outline-button button-compact",
    "aria-expanded": "false",
    "aria-controls": "block-more-menu",
  })
  more.append(el("span", {class: "hero-ellipsis-horizontal", "aria-hidden": "true"}), document.createTextNode(t("plan.block.more_actions")))
  const menu = el("div", {id: "block-more-menu", class: "block-more-menu", hidden: ""})
  menu.append(el("button", {type: "button", id: "block-duplicate", class: "secondary-button button-compact", "data-action": "duplicate"}, t("plan.block.duplicate")))
  group.append(
    more,
    menu,
    el("button", {type: "button", id: "block-remove", class: "block-action-danger button-compact", "data-action": "remove"}, t("plan.block.remove")),
  )
  return group
}

function toolButton(id: string, labelKey: string): HTMLElement {
  const button = el("button", {type: "button", id, class: "chip tool-toggle", "aria-pressed": "false"})
  button.append(el("span", {class: "hero-check tool-toggle-check", "aria-hidden": "true"}), document.createTextNode(t(labelKey)))
  return button
}

export const metronomeButton = (): HTMLElement => toolButton("block-metronome", "plan.block.metronome")

export const fretboardButton = (): HTMLElement => toolButton("block-fretboard", "plan.block.fretboard")

export function renderDay(state: PlanState, day: DayNumber, unsaved: Set<string>): HTMLElement {
  const blocks = state.days[day]
  const minutes = dayTotal(state, day)
  const section = el("section", {
    id: `day-${day}`,
    class: "plan-day",
    "aria-labelledby": DAY_HEADING(day),
    "data-selected": String(state.selectedDay === day),
  })
  if (blocks.length === 0) section.dataset.rest = "true"

  // The day is always selected or not; a selected block does not change that (FR-004).
  const select = el("button", {
    type: "button",
    id: `day-${day}-select`,
    class: "plan-day-select",
    "aria-pressed": String(state.selectedDay === day),
    "data-day": String(day),
  })
  // An empty day is "Livre" (free); its body keeps the "Descanso" rest label.
  const label = blocks.length === 0 ? t("plan.week.free") : formatDuration(minutes)
  const total = el(
    "span",
    {id: `day-${day}-total`, class: "plan-day-total"},
    state.today === day ? t("plan.week.today_note", {total: label}) : label,
  )
  if (state.today === day) select.setAttribute("aria-current", "date")
  if (isOverLimit(minutes)) {
    total.dataset.overLimit = "true"
    total.append(" · ", icon("warning"), el("span", {}, t("plan.over_limit")))
  }
  if (unsaved.has(`day:${day}`)) {
    section.dataset.pending = "true"
    total.append(pendingMeta())
  }
  select.append(el("span", {class: "plan-day-name"}, dayName(day)), total)
  const heading = el("h3", {id: DAY_HEADING(day), class: "plan-day-heading"})
  heading.append(select)
  section.append(heading)

  if (blocks.length === 0) {
    section.append(el("p", {class: "plan-rest-label"}, t("plan.rest_day")))
  } else {
    const list = el("ol", {class: "plan-blocks"})
    for (const block of blocks) list.append(renderBlock(state, block, unsaved))
    section.append(list)
  }
  return section
}

/** Three lines: category, the full name (clamped by CSS only) and the metadata (§ 2.1). */
export function renderBlock(state: PlanState, block: BlockView, unsaved: Set<string>): HTMLElement {
  const item = el("li", {id: `block-${block.id}`, class: "plan-block"})
  const button = el("button", {
    type: "button",
    id: `block-${block.id}-select`,
    class: "plan-block-select",
    "aria-pressed": String(state.selectedBlockId === block.id),
    "data-block": block.id,
    ...(block.origin ? {"data-origin": block.origin} : {}),
  })
  const marker = el("span", {class: "category-marker", "aria-hidden": "true"})
  marker.style.background = `var(${categoryToken(block.category)})`
  const category = el("span", {class: "plan-block-category"})
  category.append(marker, el("span", {}, t(`category.${block.category}`)))
  const meta = el(
    "span",
    {class: "plan-block-meta fm-numeral"},
    t("plan.block.meta", {duration: block.duration, start: block.startBpm, target: block.targetBpm}),
  )
  if (unsaved.has(block.id)) {
    item.dataset.pending = "true"
    meta.append(pendingMeta())
  }
  button.append(category, el("span", {class: "plan-block-name"}, block.exerciseName), meta)
  item.append(button)
  return item
}

/** Context line and the full exercise name (contract § 3). */
export function renderHeader(day: DayNumber, block: BlockView): HTMLElement {
  const header = el("div", {class: "block-editor-header"})
  const title = el("div")
  title.append(
    el("p", {id: "block-context", class: "block-context"}, t("plan.block.context", {category: t(`category.${block.category}`), day: dayName(day)})),
    el("h2", {id: "block-heading", class: "block-heading"}, block.exerciseName),
  )
  header.append(title, actions())
  return header
}

/** The week card: a named, keyboard-scrollable region holding the seven day columns. */
export function renderWeek(state: PlanState, unsaved: Set<string> = new Set()): HTMLElement {
  const card = el("section", {
    id: "plan-week-card",
    class: "card plan-week-card",
    role: "region",
    tabindex: "0",
    "aria-labelledby": "plan-week-heading",
  })
  const week = el("div", {id: "plan-week", class: "plan-week"})
  for (const day of DAYS) week.append(renderDay(state, day, unsaved))
  card.append(el("h2", {id: "plan-week-heading", class: "sr-only"}, t("plan.week.label")), week)
  return card
}

/** The editor panel content: the empty prompt, or the fields of the selected block. */
export function renderEditor(state: PlanState): HTMLElement[] {
  const selected = state.selectedBlockId ? findBlock(state, state.selectedBlockId) : undefined
  if (!selected) return [el("p", {id: "block-panel-empty", class: "muted"}, t("plan.block.empty_panel"))]

  const steppers = el("div", {class: "block-steppers"})
  for (const spec of STEPPERS) steppers.append(blockStepper(spec, fieldValue(selected, spec.field) as number))

  const tools = el("div", {id: "block-tools", class: "block-tools", role: "group", "aria-labelledby": "block-tools-label"})
  tools.append(el("p", {id: "block-tools-label", class: "block-label"}, t("plan.block.tools")), metronomeButton(), fretboardButton())
  const columns = el("div", {class: "block-editor-columns"})
  columns.append(tools, notesField())

  return [renderHeader(state.selectedDay, selected), el("p", {id: "block-rule", class: "block-rule"}, t("plan.block.rule")), steppers, columns]
}

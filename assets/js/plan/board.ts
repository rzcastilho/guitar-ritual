import {installLeaveGuard} from "../leave_guard"
import {t, tn} from "../i18n/catalog"
import {
  DAYS,
  MAX_BLOCKS_PER_DAY,
  addBlock,
  codePoints,
  duplicateBlock,
  moveBlock,
  moveUnavailableKey,
  fieldValue,
  setBlockTool,
  updateField,
  validateField,
  applySnapshot,
  categoryToken,
  dayName,
  dayOfBlock,
  dayTotal,
  findBlock,
  formatMinutes,
  isDay,
  isOverLimit,
  removeBlock,
  selectBlock,
  selectDay,
  studyDays,
  todayFor,
  weekTotal,
  toBlockView,
  type BlockView,
  type Change,
  type DayNumber,
  type Direction,
  type PlanState,
  type UpdateField,
  type ServerBlock,
  type ServerPlan,
} from "./model"
import {pendingChanged, registerPendingSource} from "../states/connection"
import {LoadState} from "../states/load_state"
import {SaveIndicator} from "../states/save_indicator"
import {listSkeleton, loadFailed} from "../states/skeleton"
import {SyncQueue, type Activity, type Reply} from "./sync"

/** What the board needs from LiveView: events with a reply. */
export type BoardIO = {
  push: (event: string, payload: object, onReply: (reply: Reply | LoadReply) => void) => void
}

export type LoadReply = {status: "ok"; plan: ServerPlan} | {status: "no_plan"}

/** What the library sends when an exercise is activated (`plan:add` on `#plan-board`). */
export type AddRequest = {
  exerciseId: string
  name: string
  category: string
  origin?: string
  duration: number
  startBpm: number
  targetBpm: number
}

export const ADD_EVENT = "plan:add"
export const DAY_SELECTED_EVENT = "plan:day-selected"

export type BoardOptions = {
  now?: () => Date
  timeZone?: string
  uuid?: () => string
}

/** Same ids as the contract (contracts/ui-plan-screen.md § 3). */
const DAY_HEADING = (day: DayNumber) => `day-${day}-heading`

function el<K extends keyof HTMLElementTagNameMap>(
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
function pendingMeta(): HTMLElement {
  return el("span", {class: "pending-meta"}, ` · ${t("offline.item_pending")}`)
}

function icon(name: string): HTMLElement {
  return el("span", {class: `plan-icon plan-icon-${name}`, "aria-hidden": "true"})
}

/**
 * The week of the plan: a local model drawn into `root`, with every edit sent through the
 * sync queue. Everything the user typed is written with `textContent` (R-16).
 */
export class Board {
  state: PlanState | null = null
  readonly sync: SyncQueue
  private views = new Map<string, {day: DayNumber; view: BlockView}>()
  // The panel is kept between renders so typing and focus are not interrupted.
  private week: HTMLElement | null = null
  private panel: HTMLElement | null = null
  private panelFor: string | null = null
  private fieldErrors = new Map<string, string>()
  private readonly uuid: () => string
  private readonly indicator: SaveIndicator
  private readonly loadState: LoadState
  private readonly unregisterPending: () => void

  constructor(
    private readonly root: HTMLElement,
    private readonly io: BoardIO,
    private readonly options: BoardOptions = {},
  ) {
    this.uuid = options.uuid ?? (() => crypto.randomUUID())
    this.indicator = new SaveIndicator({
      retryId: "plan-save-retry",
      onRetry: () => this.retrySave(),
      el: document.getElementById("plan-save-indicator"),
    })
    this.loadState = new LoadState({
      region: this.root,
      label: t("state.loading.plan"),
      skeleton: () => listSkeleton(7),
      failure: () => loadFailed("plan", "plan", () => this.load()),
    })
    this.sync = new SyncQueue({
      push: (change, onReply) => this.io.push("change", change, reply => onReply(reply as Reply)),
      onQueueChange: () => {
        this.render()
        pendingChanged()
      },
      onActivity: activity => this.activity(activity),
      onApplied: (change, reply) => this.applied(change, reply),
      onRejected: (change, reply) => this.rejected(change, reply),
      onDropped: changes => this.dropped(changes),
      uuid: options.uuid,
    })
    this.unregisterPending = registerPendingSource("plan", () => this.sync.pendingCount())
    this.root.addEventListener("click", this.onClick)
    this.root.addEventListener("input", this.onInput)
    this.root.addEventListener("change", this.onChange)
    this.root.addEventListener("focusout", this.onFocusOut)
    this.root.addEventListener(ADD_EVENT, this.onAdd)
  }

  destroy(): void {
    this.root.removeEventListener("click", this.onClick)
    this.root.removeEventListener("input", this.onInput)
    this.root.removeEventListener("change", this.onChange)
    this.root.removeEventListener("focusout", this.onFocusOut)
    this.root.removeEventListener(ADD_EVENT, this.onAdd)
    this.sync.destroy()
    this.unregisterPending()
    this.indicator.destroy()
    this.loadState.destroy()
  }

  /**
   * Asks the server for the stored plan and draws it, keeping what is still unsent. While no plan
   * is drawn yet the wait shows the skeleton and a failure shows "Try again"; a refresh over a
   * plan already on screen stays silent.
   */
  load(): void {
    const attempt = this.state ? undefined : this.loadState.start()
    this.io.push("load", {}, reply => {
      const loaded = reply as LoadReply | {status: "retry"}
      if (loaded.status === "retry") {
        this.loadState.fail(attempt)
        return
      }
      this.loadState.succeed(attempt)
      if (loaded.status !== "ok") return
      this.applyLoaded(loaded.plan)
      this.sync.reconnected()
    })
  }

  /** Draws a snapshot; selection survives a reload when its target still exists. */
  applyLoaded(plan: ServerPlan): void {
    const today = todayFor(this.options.now?.() ?? new Date(), this.options.timeZone)
    const previous = this.state
    let next = applySnapshot(plan, today)
    if (previous) {
      next = selectDay(next, previous.selectedDay)
      if (previous.selectedBlockId && findBlock(next, previous.selectedBlockId)) {
        next = selectBlock(next, previous.selectedBlockId)
      }
    }
    this.state = this.reapplyPending(next)
    this.render()
  }

  // A change the server has not confirmed yet must still show after a reload.
  private reapplyPending(state: PlanState): PlanState {
    let next = state
    for (const change of this.sync.pending()) {
      if (change.op === "update") {
        next = updateField(next, change.block_id, change.field, change.value)
        continue
      }
      if (change.op === "set_tool") {
        next = setBlockTool(next, change.block_id, change.tool, change.on)
        continue
      }
      if (change.op === "move") {
        next = this.keepSelection(next, moveBlock(next, change.block_id, change.direction))
        continue
      }
      if (change.op === "remove") {
        next = removeBlock(next, change.block_id)
        continue
      }
      if (change.op === "duplicate") {
        const local = this.views.get(change.new_block_id)
        if (local && !findBlock(next, change.new_block_id)) {
          next = this.keepSelection(next, duplicateBlock(next, change.block_id, local.view))
        }
        continue
      }
      if (change.op !== "add" || findBlock(next, change.block_id)) continue
      const local = this.views.get(change.block_id)
      if (!local) continue
      next = this.keepSelection(next, addBlock(next, local.day, local.view))
    }
    return next
  }

  // Reapplying an unconfirmed change must not move the person's selection.
  private keepSelection(from: PlanState, to: PlanState): PlanState {
    return {...to, selectedDay: from.selectedDay, selectedBlockId: from.selectedBlockId}
  }

  private readonly onAdd = (event: Event) => {
    const detail = (event as CustomEvent<AddRequest>).detail
    if (detail) this.add(detail)
  }

  /** Adds the exercise to the end of the selected day (FR-004, FR-012). */
  add(request: AddRequest): void {
    const state = this.state
    if (!state) return
    const day = state.selectedDay
    if (state.days[day].length >= MAX_BLOCKS_PER_DAY) {
      this.alert(t("plan.error.day_full"))
      return
    }

    const view: BlockView = {
      id: this.uuid(),
      exerciseId: request.exerciseId,
      exerciseName: request.name,
      category: request.category,
      origin: request.origin,
      duration: request.duration,
      startBpm: request.startBpm,
      targetBpm: request.targetBpm,
      tools: [],
      notes: "",
    }
    this.views.set(view.id, {day, view})
    this.alert("")
    this.state = addBlock(state, day, view)
    this.sync.enqueue({op: "add", block_id: view.id, exercise_id: request.exerciseId, day})
    this.render()
    this.focus(`block-${view.id}-select`)
  }

  private readonly onClick = (event: MouseEvent) => {
    const state = this.state
    const target = event.target instanceof Element ? event.target : null
    if (state && target?.closest("#block-metronome")) {
      this.toggleMetronome(state)
      return
    }
    const action = target?.closest("button[data-action]")
    if (state && action instanceof HTMLElement && this.panel?.contains(action)) {
      this.runAction(state, action)
      return
    }
    const button = target?.closest("button[data-day], button[data-block]")
    if (!state || !(button instanceof HTMLElement)) return

    if (button.dataset.block) {
      this.state = selectBlock(state, button.dataset.block)
    } else {
      const day = Number(button.dataset.day)
      if (isDay(day)) this.state = selectDay(state, day)
    }
    this.render()
    this.focus(button.id)
  }

  // Block panel -----------------------------------------------------------------------

  private selectedBlock(): BlockView | undefined {
    const state = this.state
    return state?.selectedBlockId ? findBlock(state, state.selectedBlockId) : undefined
  }

  private toggleMetronome(state: PlanState): void {
    const block = this.selectedBlock()
    if (!block) return
    const on = !block.tools.includes("metronome")
    this.state = setBlockTool(state, block.id, "metronome", on)
    this.sync.enqueue({op: "set_tool", block_id: block.id, tool: "metronome", on})
    this.render()
  }

  private runAction(state: PlanState, button: HTMLElement): void {
    const block = this.selectedBlock()
    if (!block) return
    const action = button.dataset.action
    if (action === "duplicate") return this.duplicate(state, block)
    if (action === "remove") return this.remove(state, block)

    const direction = action as Direction
    const reason = moveUnavailableKey(state, block.id, direction)
    if (reason !== null) {
      this.alert(t(reason))
      return
    }
    this.alert("")
    this.state = moveBlock(state, block.id, direction)
    this.sync.enqueue({op: "move", block_id: block.id, direction})
    this.render()
    this.focus(button.id)
  }

  private duplicate(state: PlanState, source: BlockView): void {
    const day = dayOfBlock(state, source.id)
    if (day === undefined) return
    if (state.days[day].length >= MAX_BLOCKS_PER_DAY) {
      this.alert(t("plan.error.day_full"))
      return
    }
    const copy: BlockView = {...source, id: this.uuid(), tools: [...source.tools]}
    this.views.set(copy.id, {day, view: copy})
    this.alert("")
    this.state = duplicateBlock(state, source.id, copy)
    this.sync.enqueue({op: "duplicate", block_id: source.id, new_block_id: copy.id})
    this.render()
    this.focus(`block-${copy.id}-select`)
  }

  // Removing is immediate; the day stays selected and takes the focus (FR-011).
  private remove(state: PlanState, block: BlockView): void {
    const day = dayOfBlock(state, block.id)
    if (day === undefined) return
    this.alert("")
    this.state = removeBlock(state, block.id)
    this.sync.enqueue({op: "remove", block_id: block.id})
    this.render()
    this.focus(`day-${day}-select`)
  }

  private fieldOf(target: EventTarget | null): {field: UpdateField; input: HTMLInputElement | HTMLTextAreaElement} | null {
    if (!(target instanceof HTMLInputElement || target instanceof HTMLTextAreaElement)) return null
    const field = target.dataset.field as UpdateField | undefined
    return field && this.panel?.contains(target) ? {field, input: target} : null
  }

  // Typing marks the control as being edited so a redraw does not overwrite it.
  private readonly onInput = (event: Event) => {
    const edited = this.fieldOf(event.target)
    const block = this.selectedBlock()
    if (!edited || !block) return
    edited.input.dataset.editing = "true"
    this.fieldErrors.delete(`${block.id}:${edited.field}`)

    if (edited.field !== "notes") return
    const check = validateField("notes", edited.input.value)
    this.renderNotesCount(edited.input.value)
    if (check.ok) {
      this.state = this.state && updateField(this.state, block.id, "notes", edited.input.value)
      this.sync.queueNotes(block.id, edited.input.value)
      pendingChanged()
    } else {
      this.fieldErrors.set(`${block.id}:notes`, check.message)
    }
    this.showError(block.id, "notes")
  }

  // Numbers are committed when the control loses focus or Enter is pressed.
  private readonly onChange = (event: Event) => {
    const edited = this.fieldOf(event.target)
    const block = this.selectedBlock()
    if (!edited || !block || edited.field === "notes") return
    delete edited.input.dataset.editing
    this.fieldErrors.delete(`${block.id}:${edited.field}`)

    const check = validateField(edited.field, edited.input.value)
    if (!check.ok) {
      this.fieldErrors.set(`${block.id}:${edited.field}`, check.message)
    } else if (check.value !== fieldValue(block, edited.field)) {
      this.state = this.state && updateField(this.state, block.id, edited.field, check.value)
      this.sync.enqueue({op: "update", block_id: block.id, field: edited.field, value: check.value})
    }
    this.render()
  }

  private readonly onFocusOut = (event: FocusEvent) => {
    const edited = this.fieldOf(event.target)
    const block = this.selectedBlock()
    if (!edited || edited.field !== "notes" || !block) return
    delete edited.input.dataset.editing
    this.sync.flushNotes(block.id)
    // A refused text keeps the previous notes (FR-007).
    if (this.fieldErrors.has(`${block.id}:notes`)) edited.input.value = block.notes
    this.renderNotesCount(edited.input.value)
  }

  private renderNotesCount(value: string): void {
    const count = document.getElementById("block-notes-count")
    if (count) count.textContent = t("plan.block.notes_count", {count: codePoints(value)})
  }

  private showError(blockId: string, field: UpdateField): void {
    const id = this.fieldId(field)
    const error = document.getElementById(`${id}-error`)
    const input = document.getElementById(id)
    const message = this.fieldErrors.get(`${blockId}:${field}`) ?? ""
    if (error) {
      error.textContent = message
      error.hidden = message === ""
    }
    if (input) input.setAttribute("aria-invalid", String(message !== ""))
  }

  private fieldId(field: UpdateField): string {
    return {
      duration_minutes: "block-duration",
      start_bpm: "block-start-bpm",
      target_bpm: "block-target-bpm",
      notes: "block-notes",
    }[field]
  }

  private focus(id: string): void {
    document.getElementById(id)?.focus()
  }

  // Replies --------------------------------------------------------------------------

  private applied(change: Change, reply: Extract<Reply, {status: "ok"}>): void {
    if (change.op === "add") this.views.delete(change.block_id)
    if (change.op === "duplicate") this.views.delete(change.new_block_id)
    const server = reply.block as ServerBlock | undefined
    if (!server || !this.state) return
    // The canonical block replaces the optimistic one (name and defaults come from storage).
    const day = dayOfBlock(this.state, server.id)
    if (day === undefined) return
    const view = toBlockView(server)
    const days = {...this.state.days, [day]: this.state.days[day].map(b => (b.id === view.id ? view : b))}
    this.state = {...this.state, days}
    this.render()
  }

  private rejected(change: Change, reply: Reply): void {
    // A refusal that can never succeed keeps its specific message; there is nothing to retry.
    this.indicator.clear()
    if (change.op === "add") {
      this.views.delete(change.block_id)
      if (this.state) this.state = removeBlock(this.state, change.block_id)
    }
    if (change.op === "duplicate") this.discardCopy(change.new_block_id)

    switch (reply.status) {
      case "invalid":
        if (this.rejectedEdit(change, reply.errors)) break
        this.alert(Object.values(reply.errors)[0] ?? t("plan.error.generic"))
        break
      case "unavailable":
        this.alert(reply.message ?? t("plan.error.generic"))
        this.load()
        break
      case "gone":
        if (this.state && change.op !== "add") this.state = removeBlock(this.state, change.block_id)
        this.alert(reply.message ?? t("plan.status.gone"))
        break
      case "full":
        this.alert(reply.message ?? t("plan.error.day_full"))
        // A refused move leaves the block where the server keeps it.
        if (change.op === "move") this.load()
        break
      default:
        this.alert("message" in reply && reply.message ? reply.message : t("plan.error.generic"))
    }
    this.render()
  }

  // The server refused an edit: the stored values come back and its message shows on the field.
  private rejectedEdit(change: Change, errors: Record<string, string>): boolean {
    if (change.op !== "update" && change.op !== "set_tool") return false
    const field = change.op === "update" ? change.field : null
    const message = (field && errors[field]) || Object.values(errors)[0] || t("plan.error.generic")
    if (field) {
      this.fieldErrors.set(`${change.block_id}:${field}`, message)
    } else {
      this.alert(message)
    }
    this.load()
    return true
  }

  private discardCopy(id: string): void {
    this.views.delete(id)
    if (this.state) this.state = removeBlock(this.state, id)
  }

  private dropped(changes: Change[]): void {
    for (const change of changes) {
      if (change.op === "add") this.discardCopy(change.block_id)
      if (change.op === "duplicate") this.discardCopy(change.new_block_id)
    }
    this.render()
  }

  // Announcements --------------------------------------------------------------------

  // Save indicator -------------------------------------------------------------------

  private activity(activity: Activity): void {
    switch (activity) {
      case "sending":
        this.indicator.saving()
        break
      case "idle":
        this.indicator.saved()
        break
      case "failed":
        // Offline, the queued items take the pending form instead of an error.
        if (navigator.onLine !== false) this.indicator.notSaved()
        break
    }
  }

  private retrySave(): void {
    this.sync.flushNotes()
    this.sync.retryNow()
  }

  private alert(message: string): void {
    const region = document.getElementById("plan-alert")
    if (region) region.textContent = message
  }

  // Rendering ------------------------------------------------------------------------

  /** Block ids and `day:N` markers touched by a change that is not saved yet. */
  private unsavedMarkers(state: PlanState): Set<string> {
    const marked = new Set<string>()
    // A change confirmed on its first attempt never flashes the pending form (R-06).
    if (!this.sync.isUnsaved()) return marked
    for (const change of this.sync.pending()) {
      marked.add(change.block_id)
      const day = change.op === "add" ? change.day : dayOfBlock(state, change.block_id)
      if (day !== undefined) marked.add(`day:${day}`)
    }
    return marked
  }

  render(): void {
    const state = this.state
    if (!state) return
    const unsaved = this.unsavedMarkers(state)

    const week = el("div", {id: "plan-week", class: "plan-week"})
    for (const day of DAYS) week.append(this.renderDay(state, day, unsaved))

    if (!this.panel) {
      this.panel = el("aside", {id: "block-panel", class: "block-panel"})
    }
    this.syncPanel(state)

    // Redrawing replaces the buttons, so the one holding focus is found again by id. The
    // panel stays in place, so a field being edited keeps focus and its cursor.
    const active = document.activeElement
    const focusId =
      active instanceof HTMLElement && this.root.contains(active) && !this.panel.contains(active)
        ? active.id
        : ""

    this.root.dataset.selectedDay = String(state.selectedDay)
    if (this.week && this.week.parentElement === this.root) {
      this.week.replaceWith(week)
    } else {
      this.root.replaceChildren(week, this.panel)
    }
    this.week = week
    if (focusId) this.focus(focusId)
    this.renderSummary(state)
    document.dispatchEvent(new CustomEvent(DAY_SELECTED_EVENT, {detail: {day: state.selectedDay}}))
  }

  /** Builds the panel for the selected block, or only refreshes it when it is already shown. */
  private syncPanel(state: PlanState): void {
    const panel = this.panel
    if (!panel) return
    const selected = state.selectedBlockId ? findBlock(state, state.selectedBlockId) : undefined

    if (!selected) {
      if (this.panelFor !== null || panel.childElementCount === 0) {
        panel.removeAttribute("aria-labelledby")
        panel.replaceChildren(el("p", {id: "block-panel-empty", class: "muted"}, t("plan.block.empty_panel")))
      }
      this.panelFor = null
      return
    }

    if (this.panelFor !== selected.id) {
      panel.setAttribute("aria-labelledby", "block-heading")
      panel.replaceChildren(
        this.renderHeading(state.selectedDay, selected),
        el("p", {id: "block-rule", class: "block-rule"}, t("plan.block.rule")),
        this.numberField("duration_minutes", "block-duration", t("plan.block.duration"), {min: "5", max: "120", step: "5"}),
        this.numberField("start_bpm", "block-start-bpm", t("plan.block.start_bpm"), {min: "40", max: "240", step: "1"}),
        this.numberField("target_bpm", "block-target-bpm", t("plan.block.target_bpm"), {min: "40", max: "240", step: "1"}),
        this.notesField(),
        this.metronomeButton(),
        this.actions(),
      )
      this.panelFor = selected.id
    } else {
      const heading = panel.querySelector("#block-heading")
      const fresh = this.renderHeading(state.selectedDay, selected)
      if (heading) heading.replaceWith(fresh)
    }

    for (const field of ["duration_minutes", "start_bpm", "target_bpm", "notes"] as const) {
      const input = document.getElementById(this.fieldId(field)) as HTMLInputElement | HTMLTextAreaElement | null
      // A control being typed in keeps what the person wrote until the edit is committed.
      if (input && !input.dataset.editing) input.value = String(fieldValue(selected, field))
      this.showError(selected.id, field)
    }
    this.renderNotesCount(selected.notes)
    this.refreshActions(state, selected)
    const metronome = document.getElementById("block-metronome")
    metronome?.setAttribute("aria-pressed", String(selected.tools.includes("metronome")))
  }

  private numberField(
    field: UpdateField,
    id: string,
    label: string,
    range: {min: string; max: string; step: string},
  ): HTMLElement {
    const wrap = el("div", {class: "block-field"})
    wrap.append(
      el("label", {for: id, class: "block-label"}, label),
      el("input", {
        type: "number",
        id,
        class: "block-input",
        inputmode: "numeric",
        "data-field": field,
        "aria-describedby": `${id}-error`,
        ...range,
      }),
      el("p", {id: `${id}-error`, class: "block-error", role: "alert", hidden: ""}),
    )
    return wrap
  }

  private notesField(): HTMLElement {
    const wrap = el("div", {class: "block-field"})
    wrap.append(
      el("label", {for: "block-notes", class: "block-label"}, t("plan.block.notes")),
      el("textarea", {
        id: "block-notes",
        class: "block-input block-notes",
        rows: "4",
        "data-field": "notes",
        "aria-describedby": "block-notes-count block-notes-error",
      }),
      el("p", {id: "block-notes-count", class: "block-count"}),
      el("p", {id: "block-notes-error", class: "block-error", role: "alert", hidden: ""}),
    )
    return wrap
  }

  private static readonly MOVES: {id: string; direction: Direction; label: string}[] = [
    {id: "block-move-up", direction: "up", label: "plan.block.move_up"},
    {id: "block-move-down", direction: "down", label: "plan.block.move_down"},
    {id: "block-move-prev-day", direction: "prev_day", label: "plan.block.move_prev_day"},
    {id: "block-move-next-day", direction: "next_day", label: "plan.block.move_next_day"},
  ]

  private actions(): HTMLElement {
    const group = el("div", {id: "block-actions", class: "block-actions", role: "group", "aria-label": t("plan.block.actions")})
    for (const move of Board.MOVES) {
      const button = el("button", {
        type: "button",
        id: move.id,
        class: "block-action",
        "data-action": move.direction,
        "aria-describedby": `${move.id}-reason`,
      })
      button.append(icon(move.direction), el("span", {}, t(move.label)))
      group.append(button, el("span", {id: `${move.id}-reason`, class: "sr-only"}))
    }
    const duplicate = el("button", {type: "button", id: "block-duplicate", class: "block-action", "data-action": "duplicate"})
    duplicate.append(icon("duplicate"), el("span", {}, t("plan.block.duplicate")))
    const remove = el("button", {type: "button", id: "block-remove", class: "block-action block-action-danger", "data-action": "remove"})
    remove.append(icon("remove"), el("span", {}, t("plan.block.remove")))
    group.append(duplicate, remove)
    return group
  }

  // Unavailable moves stay focusable: `aria-disabled` plus the reason as description.
  private refreshActions(state: PlanState, block: BlockView): void {
    for (const move of Board.MOVES) {
      const button = document.getElementById(move.id)
      const reason = document.getElementById(`${move.id}-reason`)
      if (!button || !reason) continue
      const key = moveUnavailableKey(state, block.id, move.direction)
      if (key === null) button.removeAttribute("aria-disabled")
      else button.setAttribute("aria-disabled", "true")
      reason.textContent = key === null ? "" : t(key)
    }
  }

  private metronomeButton(): HTMLElement {
    const button = el("button", {type: "button", id: "block-metronome", class: "block-toggle", "aria-pressed": "false"})
    button.append(icon("check"), el("span", {}, t("plan.block.metronome")))
    return button
  }

  private renderDay(state: PlanState, day: DayNumber, unsaved: Set<string>): HTMLElement {
    const blocks = state.days[day]
    const minutes = dayTotal(state, day)
    const over = isOverLimit(minutes)
    const section = el("section", {
      id: `day-${day}`,
      class: "plan-day",
      "aria-labelledby": DAY_HEADING(day),
      "data-selected": String(state.selectedDay === day),
    })
    if (blocks.length === 0) section.dataset.rest = "true"

    const heading = el("h3", {id: DAY_HEADING(day), class: "plan-day-heading"})
    const select = el("button", {
      type: "button",
      id: `day-${day}-select`,
      class: "plan-day-select",
      "aria-pressed": String(state.selectedDay === day && state.selectedBlockId === null),
      "data-day": String(day),
    })
    select.append(icon("check"), el("span", {class: "plan-day-name"}, dayName(day)))
    if (state.today === day) {
      select.setAttribute("aria-current", "date")
      select.append(el("span", {class: "plan-today-badge"}, t("plan.today")))
    }
    heading.append(select)

    const total = el("p", {id: `day-${day}-total`, class: "plan-day-total"}, formatMinutes(minutes))
    if (over) {
      total.dataset.overLimit = "true"
      total.append(icon("warning"), el("span", {}, t("plan.over_limit")))
    }

    if (unsaved.has(`day:${day}`)) {
      section.dataset.pending = "true"
      total.append(pendingMeta())
    }
    section.append(heading, total)

    if (blocks.length === 0) {
      section.append(el("p", {class: "plan-rest-label"}, t("plan.rest_day")))
    } else {
      const list = el("ol", {class: "plan-blocks"})
      for (const block of blocks) list.append(this.renderBlock(state, block, unsaved))
      section.append(list)
    }
    return section
  }

  private renderBlock(state: PlanState, block: BlockView, unsaved: Set<string>): HTMLElement {
    const item = el("li", {id: `block-${block.id}`, class: "plan-block"})
    const button = el("button", {
      type: "button",
      id: `block-${block.id}-select`,
      class: "plan-block-select",
      "aria-pressed": String(state.selectedBlockId === block.id),
      "data-block": block.id,
    })
    const marker = el("span", {class: "category-marker", "aria-hidden": "true"})
    marker.style.background = `var(${categoryToken(block.category)})`
    button.append(
      icon("check"),
      marker,
      el("span", {class: "plan-block-name"}, block.exerciseName),
      ...(block.origin === "template"
        ? [
            el(
              "span",
              {class: "origin-badge", "data-role": "origin-badge", "data-origin": "template"},
              t("exercise.origin.template"),
            ),
          ]
        : []),
      el("span", {class: "plan-block-duration gr-numeral"}, formatMinutes(block.duration)),
    )
    if (unsaved.has(block.id)) {
      item.dataset.pending = "true"
      button.append(pendingMeta())
    }
    item.append(button)
    return item
  }

  private renderHeading(day: DayNumber, block: BlockView): HTMLElement {
    const heading = el("h3", {id: "block-heading", class: "block-heading"})
    const marker = el("span", {class: "category-marker", "aria-hidden": "true"})
    marker.style.background = `var(${categoryToken(block.category)})`
    heading.append(marker, el("span", {}, `${dayName(day)} · ${block.exerciseName}`))
    return heading
  }

  private renderSummary(state: PlanState): void {
    const total = document.getElementById("week-total")
    const days = document.getElementById("study-days")
    if (total) total.textContent = `${t("plan.week_total")}: ${formatMinutes(weekTotal(state))}`
    if (days) days.textContent = tn("plan.study_days", studyDays(state))
  }
}

type HookContext = {
  el: HTMLElement
  pushEvent: (event: string, payload: object, onReply: (reply: unknown) => void) => void
  js?: () => {navigate(href: string): void}
  board?: Board
  cleanup?: () => void
}

/** LiveView hook of `#plan-board` (contracts/plan-sync-protocol.md). */
export const PlanBoard = {
  mounted(this: HookContext) {
    const board = new Board(this.el, {
      push: (event, payload, onReply) => this.pushEvent(event, payload, onReply as (r: unknown) => void),
    })
    this.board = board
    board.load()

    const onOnline = () => board.sync.online()
    const onPageHide = () => board.sync.flushNotes()
    window.addEventListener("online", onOnline)
    window.addEventListener("pagehide", onPageHide)

    const uninstallGuard = installLeaveGuard({
      isDirty: () => board.sync.isDirty(),
      dialogId: "plan-leave-dialog",
      stayId: "plan-leave-stay",
      discardId: "plan-leave-discard",
      navigate: href => this.js?.().navigate(href),
    })

    this.cleanup = () => {
      uninstallGuard()
      window.removeEventListener("online", onOnline)
      window.removeEventListener("pagehide", onPageHide)
      board.destroy()
    }
  },

  disconnected(this: HookContext) {
    // Notes still debouncing join the queue so they are resent with the rest.
    this.board?.sync.disconnected()
    this.board?.sync.flushNotes()
  },

  // The stored plan is read again and the unsent changes are shown on top of it, then resent.
  reconnected(this: HookContext) {
    this.board?.load()
  },

  destroyed(this: HookContext) {
    this.cleanup?.()
  },
}

import {formatTotal} from "../i18n/format"
import {installLeaveGuard} from "../leave_guard"
import {onLanguageChanged, t} from "../i18n/catalog"
import {
  DAYS,
  MAX_BLOCKS_PER_DAY,
  addBlock,
  codePoints,
  dayName,
  duplicateBlock,
  moveBlock,
  moveUnavailableKey,
  fieldValue,
  setBlockTool,
  updateField,
  validateField,
  applySnapshot,
  dayOfBlock,
  findBlock,
  isDay,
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
import {CONTROL_CAPABILITY, closeExplanation, isLocked, openExplanation, parseLockedTools, proTag, type Capability} from "../pro_tools"
import {BLOCK_MOVES, el, PLAN_TOOL_CHIPS, type PlanTool, renderEditor, renderWeek, toolChipId} from "./render"
import {stepValue, stepperInput, syncSteppers} from "../stepper"

/** What the board needs from LiveView: events with a reply. */
export type BoardIO = {
  push: (event: string, payload: object, onReply: (reply: Reply | LoadReply) => void) => void
}

export type LoadReply =
  | {status: "ok"; plan: ServerPlan}
  | {status: "plan_gone"; message?: string}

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
  private scrolledToToday = false
  private readonly uuid: () => string
  private readonly indicator: SaveIndicator
  private readonly loadState: LoadState
  private readonly unregisterPending: () => void
  private readonly unsubscribeLanguage: () => void
  /** Read once: a different plan is a different board element (R-05). */
  private readonly planId: string
  /** Free keeps this plan above its limit: the board shows it and changes nothing (068 FR-010). */
  private readonly readOnly: boolean
  /** The Pro tools this account lacks (069), read once from the board root. */
  private readonly locked: ReadonlySet<Capability>

  constructor(
    private readonly root: HTMLElement,
    private readonly io: BoardIO,
    private readonly options: BoardOptions = {},
  ) {
    this.uuid = options.uuid ?? (() => crypto.randomUUID())
    this.planId = root.dataset.planId ?? ""
    this.readOnly = root.dataset.readOnly === "true"
    this.locked = parseLockedTools(root.dataset.lockedTools)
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
      planId: this.planId,
      push: (change, onReply) => this.io.push("change", change, reply => onReply(reply as Reply)),
      onQueueChange: () => {
        this.render()
        pendingChanged()
      },
      onActivity: activity => this.activity(activity),
      onApplied: (change, reply) => this.applied(change, reply),
      onRejected: (change, reply) => this.rejected(change, reply),
      onDropped: changes => this.dropped(changes),
      onPlanGone: (message, dropped) => this.planGone(message, dropped),
      uuid: options.uuid,
    })
    this.unregisterPending = registerPendingSource("plan", () => this.sync.pendingCount())
    this.root.addEventListener("click", this.onClick)
    this.root.addEventListener("input", this.onInput)
    this.root.addEventListener("change", this.onChange)
    this.root.addEventListener("focusout", this.onFocusOut)
    this.root.addEventListener(ADD_EVENT, this.onAdd)
    this.unsubscribeLanguage = onLanguageChanged(() => this.relabel())
  }

  /**
   * Redraws the labels from the current model: the editor panel is rebuilt (its static labels
   * are only built once) keeping focus and any uncommitted text; the queue is untouched.
   */
  relabel(): void {
    if (!this.state) return
    const active = document.activeElement
    const inPanel = this.panel && active instanceof HTMLElement && this.panel.contains(active) ? active : null
    const typed =
      inPanel instanceof HTMLInputElement || inPanel instanceof HTMLTextAreaElement
        ? {id: inPanel.id, value: inPanel.value, start: inPanel.selectionStart, end: inPanel.selectionEnd, editing: inPanel.dataset.editing}
        : null
    const focusId = inPanel?.id ?? ""
    // The open Pro explanation is a child of the panel being rebuilt: open it again, in the new language (069).
    const well = document.getElementById("pro-explanation")
    const explained = well && this.panel?.contains(well) ? well.dataset.capability : undefined
    if (this.panel) {
      this.panel.replaceChildren()
      this.panelFor = null
    }
    this.render()
    const chip = document.getElementById(toolChipId("note_reader"))
    if (explained && chip) openExplanation(chip, explained)
    if (typed) {
      const input = document.getElementById(typed.id) as HTMLInputElement | HTMLTextAreaElement | null
      if (input) {
        input.value = typed.value
        if (typed.editing !== undefined) input.dataset.editing = typed.editing
        if (typed.start !== null && typed.end !== null) input.setSelectionRange(typed.start, typed.end)
      }
    }
    if (focusId) document.getElementById(focusId)?.focus({preventScroll: true})
  }

  destroy(): void {
    this.unsubscribeLanguage()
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
    this.io.push("load", {plan_id: this.planId}, reply => {
      const loaded = reply as LoadReply | {status: "retry"}
      if (loaded.status === "retry") {
        this.loadState.fail(attempt)
        return
      }
      this.loadState.succeed(attempt)
      if (loaded.status === "plan_gone") {
        this.planGone(loaded.message, [])
        return
      }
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
    if (detail && !this.readOnly) this.add(detail)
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
    const chip = target?.closest("button.tool-toggle")
    const tool = PLAN_TOOL_CHIPS.find(key => chip?.id === toolChipId(key))
    if (this.readOnly) {
      // Only selecting a day or a block stays: it changes nothing on the server.
      this.select(state, target)
      return
    }
    if (state && tool) {
      if (this.noteReaderLocked(tool)) {
        openExplanation(chip as HTMLElement, CONTROL_CAPABILITY["block-note-reader"])
        return
      }
      this.toggleTool(state, tool)
      return
    }
    const stepper = target?.closest("button[data-stepper-step]")
    if (state && stepper instanceof HTMLButtonElement && this.panel?.contains(stepper)) {
      this.onStep(stepper)
      return
    }
    const action = target?.closest("button[data-action]")
    if (state && action instanceof HTMLElement && this.panel?.contains(action)) {
      this.runAction(state, action)
      return
    }
    this.select(state, target)
  }

  private select(state: PlanState | null, target: Element | null): void {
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

  /** Note Reader is locked and off on the selected block: choosing it explains and sends nothing (069, R-08). */
  private noteReaderLocked(tool: PlanTool): boolean {
    if (tool !== "note_reader" || !isLocked(this.locked, CONTROL_CAPABILITY["block-note-reader"])) return false
    const block = this.selectedBlock()
    return !!block && !block.tools.includes(tool)
  }

  private toggleTool(state: PlanState, tool: PlanTool): void {
    closeExplanation()
    const block = this.selectedBlock()
    if (!block) return
    const on = !block.tools.includes(tool)
    this.state = setBlockTool(state, block.id, tool, on)
    this.sync.enqueue({op: "set_tool", block_id: block.id, tool, on})
    this.render()
  }

  /** − / + : the next step of the field, committed like a typed value and coalesced in the queue. */
  private onStep(button: HTMLButtonElement): void {
    const block = this.selectedBlock()
    const input = stepperInput(button)
    const field = input?.dataset.field as UpdateField | undefined
    if (!block || !input || !field || field === "notes" || button.disabled) return
    const direction = Number(button.dataset.stepperStep) < 0 ? -1 : 1
    const next = stepValue(input.value, direction, Number(input.min), Number(input.max), Number(input.step) || 1)
    input.value = String(next)
    this.commitField(block, field, input)
  }

  private commitField(block: BlockView, field: UpdateField, input: HTMLInputElement): void {
    delete input.dataset.editing
    this.fieldErrors.delete(`${block.id}:${field}`)
    const check = validateField(field, input.value)
    if (!check.ok) {
      this.fieldErrors.set(`${block.id}:${field}`, check.message)
    } else if (check.value !== fieldValue(block, field)) {
      this.state = this.state && updateField(this.state, block.id, field, check.value)
      this.sync.enqueue({op: "update", block_id: block.id, field, value: check.value})
    }
    this.render()
  }

  private runAction(state: PlanState, button: HTMLElement): void {
    const block = this.selectedBlock()
    if (!block) return
    const action = button.dataset.action
    if (action === "duplicate") {
      return this.duplicate(state, block)
    }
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
    if (this.readOnly) return null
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
    if (edited.input instanceof HTMLInputElement) this.commitField(block, edited.field, edited.input)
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
    this.state = this.reapplyEdits({...this.state, days}, view.id)
    this.render()
  }

  // Edits of a block still waiting to be sent stay on screen over its canonical version: their
  // replies carry no block, so nothing would bring them back before a reload.
  private reapplyEdits(state: PlanState, blockId: string): PlanState {
    let next = state
    for (const change of this.sync.pending()) {
      if (change.op === "update" && change.block_id === blockId) {
        next = updateField(next, change.block_id, change.field, change.value)
      } else if (change.op === "set_tool" && change.block_id === blockId) {
        next = setBlockTool(next, change.block_id, change.tool, change.on)
      }
    }
    return next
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

  // The plan was deleted elsewhere: the server re-renders the list and picks another plan.
  private planGone(message: string | undefined, dropped: Change[]): void {
    this.dropped(dropped)
    this.alert(message ?? t("plan.status.plan_deleted"))
    this.io.push("refresh_plans", {}, () => {})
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

    const week = renderWeek(state, unsaved)

    if (!this.panel) {
      this.panel = el("section", {id: "block-panel", class: "card block-editor"})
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
    if (this.readOnly) this.disableEditing(this.panel)
    if (this.week && this.week.parentElement === this.root) {
      // The new card starts at scrollLeft 0: keep the column the user was looking at.
      const scrollLeft = this.week.scrollLeft
      this.week.replaceWith(week)
      week.scrollLeft = scrollLeft
    } else {
      this.root.replaceChildren(week, this.panel)
    }
    this.week = week
    this.scrollToToday(week)
    // Focus returns to the same button in the same place, so the card must not scroll for it.
    if (focusId) document.getElementById(focusId)?.focus({preventScroll: true})
    this.renderSummary(state)
    document.dispatchEvent(new CustomEvent(DAY_SELECTED_EVENT, {detail: {day: state.selectedDay}}))
  }

  /** A read-only plan lists its blocks with every editing control disabled. */
  private disableEditing(panel: HTMLElement): void {
    const controls = panel.querySelectorAll<HTMLInputElement | HTMLTextAreaElement | HTMLButtonElement>(
      "input, textarea, button.tool-toggle, button[data-stepper-step], button[data-action]",
    )
    for (const control of controls) control.disabled = true
  }

  /** Brings today's column into view, once per mount: the week card scrolls, never the page. */
  private scrollToToday(card: HTMLElement): void {
    if (this.scrolledToToday) return
    this.scrolledToToday = true
    const today = card.querySelector<HTMLElement>('.plan-day-select[aria-current="date"]')?.closest<HTMLElement>("section.plan-day")
    if (!today) return
    const left = card.scrollLeft + today.getBoundingClientRect().left - card.getBoundingClientRect().left
    const reduced = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches ?? false
    card.scrollTo({left: Math.max(0, left), behavior: reduced ? "instant" : "smooth"})
  }

  /** Builds the panel for the selected block, or only refreshes it when it is already shown. */
  private syncPanel(state: PlanState): void {
    const panel = this.panel
    if (!panel) return
    const selected = state.selectedBlockId ? findBlock(state, state.selectedBlockId) : undefined

    if (!selected) {
      if (this.panelFor !== null || panel.childElementCount === 0) {
        panel.removeAttribute("aria-labelledby")
        panel.replaceChildren(...renderEditor(state))
      }
      this.panelFor = null
      return
    }

    if (this.panelFor !== selected.id) {
      panel.setAttribute("aria-labelledby", "block-heading")
      panel.replaceChildren(...renderEditor(state))
      this.panelFor = selected.id
    } else {
      const context = panel.querySelector("#block-context")
      const heading = panel.querySelector("#block-heading")
      if (context) context.textContent = t("plan.block.context", {category: t(`category.${selected.category}`), day: dayName(state.selectedDay)})
      if (heading) heading.textContent = selected.exerciseName
    }

    for (const field of ["duration_minutes", "start_bpm", "target_bpm", "notes"] as const) {
      const input = document.getElementById(this.fieldId(field)) as HTMLInputElement | HTMLTextAreaElement | null
      // A control being typed in keeps what the person wrote until the edit is committed.
      if (input && !input.dataset.editing) input.value = String(fieldValue(selected, field))
      this.showError(selected.id, field)
    }
    this.renderNotesCount(selected.notes)
    syncSteppers(panel)
    this.refreshActions(state, selected)
    for (const tool of PLAN_TOOL_CHIPS) {
      document.getElementById(toolChipId(tool))?.setAttribute("aria-pressed", String(selected.tools.includes(tool)))
    }
    this.syncProTag(selected)
  }

  // The Pro tag shows on the Note Reader chip while it is locked and off; a block that has it on
  // keeps a plain chip that can be turned off (069, US4-3).
  private syncProTag(selected: BlockView): void {
    const chip = document.getElementById(toolChipId("note_reader"))
    if (!chip) return
    const tagId = `${chip.id}-pro-tag`
    const wanted = isLocked(this.locked, CONTROL_CAPABILITY["block-note-reader"]) && !selected.tools.includes("note_reader")
    const present = document.getElementById(tagId)
    if (wanted && !present) chip.append(" ", proTag(tagId))
    if (!wanted && present) present.remove()
  }

  // Unavailable moves stay focusable: `aria-disabled` plus the reason as description.
  private refreshActions(state: PlanState, block: BlockView): void {
    for (const move of BLOCK_MOVES) {
      const button = document.getElementById(move.id)
      const reason = document.getElementById(`${move.id}-reason`)
      if (!button || !reason) continue
      const key = moveUnavailableKey(state, block.id, move.direction)
      if (key === null) button.removeAttribute("aria-disabled")
      else button.setAttribute("aria-disabled", "true")
      reason.textContent = key === null ? "" : t(key)
    }
  }

  private renderSummary(state: PlanState): void {
    const total = document.getElementById("week-total")
    const days = document.getElementById("study-days")
    if (total) total.textContent = formatTotal(weekTotal(state))
    if (days) days.textContent = t("plan.study_days_value", {count: studyDays(state)})
  }
}

type HookContext = {
  el: HTMLElement
  pushEvent: (event: string, payload: object, onReply: (reply: unknown) => void) => void
  js?: () => {navigate(href: string): void; patch(href: string): void}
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
      navigate: (href, kind) =>
        kind === "patch" ? this.js?.().patch(href) : this.js?.().navigate(href),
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

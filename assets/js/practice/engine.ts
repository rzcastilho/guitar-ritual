// The `PracticeEngine` hook (contracts/ui-practice-screen.md, practice-protocol.md § 1, R-02).
//
// Everything inside `#practice-engine` is drawn here from the `load` reply, with `textContent`
// only (R-16), and keeps working offline: starting, pausing and completing never wait for the
// server. Every state-changing action writes the local mirror and queues a fact in the outbox.

import {t, tn, currentLocale} from "../i18n/catalog"
import {BACKOFF_SECONDS} from "../plan/sync"
import {categoryToken} from "../plan/model"
import {currentOwnerId} from "../session_owner"
import {localDateFor, type LocalDate} from "../time_zone"
import type {AdapterFactory} from "../clip_player/controller"
import {Chime, type SoundStatus} from "./chime"
import {Material} from "./material"
import {getOutbox} from "./outbox"
import {
  blockStatus,
  completeBlock,
  completedMinutes,
  createSession,
  durationMs,
  entryOf,
  findBlock,
  markCounted,
  mergeState,
  newerState,
  nextPending,
  pendingCompletion,
  restartBlock,
  restoreCheckpoint,
  selectBlock,
  setRemaining,
  summaryOf,
  toPracticeBlock,
  totalMinutes,
  viewOf,
  type Completion,
  type PracticeBlock,
  type SavedState,
  type ServerBlock,
  type Session,
} from "./session"
import type {OutboxEvent} from "./outbox"
import {sharedStore, takeUnavailableNotice, type DayStateRecord, type Fact, type FactKind, type FactState, type PracticeStore} from "./store"
import {REFRESH_MS, SYSTEM_CLOCK, Timer, formatClock, type Clock} from "./timer"

export type LoadReply =
  | {status: "no_plan"}
  | {status: "invalid" | "retry"; message?: string}
  | {
      status: "ok"
      plan_id: string | null
      today_weekday: number
      rest_day: boolean
      day_counts?: Record<string, number>
      practiced_weekday: number | null
      blocks: ServerBlock[]
      state?: SavedState | null
    }

/** Reply of `load_day` (practice-protocol.md § 1): the rest-day choice. */
export type DayReply =
  | {status: "no_plan"}
  | {status: "empty" | "invalid" | "retry"; message?: string}
  | {status: "ok"; plan_id: string | null; practiced_weekday: number; blocks: ServerBlock[]; state?: SavedState | null}

export type EngineIO = {
  push: (event: string, payload: object, onReply: (reply: LoadReply & DayReply) => void) => void
}

export type EngineDeps = {
  store: PracticeStore
  outbox: {
    enqueue(fact: Fact): Promise<void>
    retryNow?(): void
    subscribe?(listener: (event: OutboxEvent) => void): () => void
  }
  /** Resolves true once when progress cannot be stored on this device. */
  unavailableNotice?: () => Promise<boolean>
  chime?: Chime
  clock?: Clock
  timeZone?: string
  ownerId?: () => string | null
  uuid?: () => string
  /** Whether the device is connected; choosing another day needs it. */
  online?: () => boolean
  /** Platform player behind the clip section; tests inject a simulated one. */
  clipAdapter?: AdapterFactory
}

type Frame = {
  layout: HTMLElement
  header: HTMLElement
  summary: HTMLElement
  focus: HTMLElement
  blocks: HTMLElement
}

export type ViewState = "loading" | "rest" | "session" | "summary" | "no_plan"

/** How long a fact stays unsent before "pending" is announced (ms). */
const PENDING_ANNOUNCE_MS = 3000

const CHECKPOINT_EVERY = Math.round(1000 / REFRESH_MS)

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

function icon(name: string): HTMLElement {
  return el("span", {class: `practice-icon practice-icon-${name}`, "aria-hidden": "true"})
}

function capitalize(text: string): string {
  return text.charAt(0).toUpperCase() + text.slice(1)
}

export class Engine {
  session: Session | null = null
  private timer: Timer | null = null
  private day: LocalDate | null = null
  private view: ViewState = "loading"
  private restDay = false
  private dayCounts: Record<string, number> = {}
  private planId: string | null = null
  private choosing = false
  private dayFailures = 0
  private offlineNote = false
  private interval: ReturnType<typeof setInterval> | null = null
  private retryTimer: ReturnType<typeof setTimeout> | null = null
  private loadFailures = 0
  private ticks = 0
  private pendingFocus: string | null = null
  private destroyed = false
  private pendingCount = 0
  private pendingBlockIds = new Set<string>()
  private held = false
  private hadPending = false
  private announceTimer: ReturnType<typeof setTimeout> | null = null
  private unsubscribe: (() => void) | null = null
  private frame: Frame | null = null

  private readonly store: PracticeStore
  private readonly outbox: EngineDeps["outbox"]
  private readonly chime: Chime
  private readonly clock: Clock
  private readonly timeZone: string | undefined
  private readonly ownerId: () => string | null
  private readonly uuid: () => string
  private readonly online: () => boolean
  private readonly unavailableNotice: () => Promise<boolean>
  private readonly material: Material

  constructor(
    private readonly root: HTMLElement,
    private readonly io: EngineIO,
    deps: EngineDeps,
  ) {
    this.store = deps.store
    this.outbox = deps.outbox
    this.clock = deps.clock ?? SYSTEM_CLOCK
    this.timeZone = deps.timeZone
    this.ownerId = deps.ownerId ?? (() => currentOwnerId())
    this.uuid = deps.uuid ?? (() => crypto.randomUUID())
    this.online = deps.online ?? (() => typeof navigator === "undefined" || navigator.onLine !== false)
    this.material = new Material({adapter: deps.clipAdapter, clock: this.clock, online: this.online})
    this.chime = deps.chime ?? new Chime()
    this.chime.setListener(status => this.onSound(status))
    this.unavailableNotice = deps.unavailableNotice ?? takeUnavailableNotice
    this.unsubscribe = this.outbox.subscribe?.(event => this.onOutbox(event)) ?? null

    this.root.addEventListener("click", this.onClick)
    document.addEventListener("visibilitychange", this.onVisibility)
    window.addEventListener("pageshow", this.onWake)
    window.addEventListener("focus", this.onWake)
    window.addEventListener("pagehide", this.onPageHide)
    this.renderLoading()
  }

  /** The session's date, fixed here and never recomputed (FR-012, R-03). */
  begin(): void {
    this.day = localDateFor(new Date(this.clock.now()), this.timeZone)
    void this.store.deleteOtherDates(this.day.date).catch(() => {})
    void this.unavailableNotice()
      .then(show => show && this.alert(t("practice.storage.unavailable")))
      .catch(() => {})
    this.load()
  }

  destroy(): void {
    this.destroyed = true
    this.stopTicking()
    this.chime.cancel()
    this.unsubscribe?.()
    if (this.announceTimer) clearTimeout(this.announceTimer)
    if (this.retryTimer) clearTimeout(this.retryTimer)
    this.root.removeEventListener("click", this.onClick)
    document.removeEventListener("visibilitychange", this.onVisibility)
    window.removeEventListener("pageshow", this.onWake)
    window.removeEventListener("focus", this.onWake)
    window.removeEventListener("pagehide", this.onPageHide)
    this.material.destroy()
  }

  /** The socket came back: pending facts are resent; the date is not recomputed. */
  reconnected(): void {
    this.outbox.retryNow?.()
  }

  ///// Loading

  private load(): void {
    if (!this.day || this.destroyed) return
    this.io.push("load", {date: this.day.date, weekday: this.day.weekday}, reply => this.onLoad(reply))
  }

  private onLoad(reply: LoadReply): void {
    if (this.destroyed) return
    switch (reply.status) {
      case "no_plan":
        this.setView("no_plan")
        this.setRoot()
        return
      case "invalid":
        this.setRoot(el("p", {id: "practice-loading", class: "practice-notice"}, t("practice.clock.invalid")))
        this.alert(reply.message || t("practice.clock.invalid"))
        return
      case "retry":
        this.retryLoad()
        return
      case "ok":
        this.loadFailures = 0
        this.open(reply)
    }
  }

  private retryLoad(): void {
    this.setRoot(el("p", {id: "practice-loading", class: "practice-notice"}, t("practice.load.retrying")))
    const seconds = BACKOFF_SECONDS[Math.min(this.loadFailures, BACKOFF_SECONDS.length - 1)]
    this.loadFailures += 1
    this.retryTimer = setTimeout(() => this.load(), seconds * 1000)
  }

  private open(reply: Extract<LoadReply, {status: "ok"}>): void {
    const day = this.day!
    this.restDay = reply.rest_day
    this.dayCounts = reply.day_counts ?? {}
    this.planId = reply.plan_id
    if (reply.blocks.length === 0) {
      this.showRest()
      return
    }
    this.openBlocks(reply.practiced_weekday ?? day.weekday, reply)
  }

  private openBlocks(
    weekday: number,
    reply: {plan_id: string | null; blocks: ServerBlock[]; state?: SavedState | null},
  ): void {
    const fresh = createSession({
      date: this.day!.date,
      weekday,
      planId: reply.plan_id,
      blocks: reply.blocks.map(toPracticeBlock),
    })
    void this.restore(fresh, reply.state ?? null)
  }

  ///// Rest day: choosing another day (FR-024)

  private showRest(): void {
    this.session = null
    this.timer = null
    this.offlineNote = false
    this.setView("rest")
    this.renderRest()
  }

  private chooseDay(weekday: number): void {
    if (!this.day || this.choosing) return
    if (!this.online()) {
      this.offlineNote = true
      this.renderRest()
      return
    }
    this.offlineNote = false
    this.choosing = true
    this.io.push("load_day", {date: this.day.date, weekday}, reply => this.onDay(weekday, reply))
  }

  private onDay(weekday: number, reply: DayReply): void {
    this.choosing = false
    if (this.destroyed) return
    switch (reply.status) {
      case "ok":
        this.dayFailures = 0
        this.restDay = true
        this.planId = reply.plan_id
        this.openBlocks(reply.practiced_weekday ?? weekday, reply)
        return
      case "empty":
      case "invalid":
        this.alert(reply.message || t("practice.rest.no_blocks"))
        return
      case "no_plan":
        this.setView("no_plan")
        this.setRoot()
        return
      case "retry": {
        this.alert(reply.message || t("practice.load.retrying"))
        const seconds = BACKOFF_SECONDS[Math.min(this.dayFailures, BACKOFF_SECONDS.length - 1)]
        this.dayFailures += 1
        this.retryTimer = setTimeout(() => this.chooseDay(weekday), seconds * 1000)
      }
    }
  }

  /** Back to the picker; the day being left keeps its saved progress. */
  private leaveDay(): void {
    if (!this.session) return
    this.chime.cancel()
    this.pause()
    this.emit("day_state")
    this.showRest()
    document.getElementById("practice-rest-title")?.focus()
  }

  /**
   * Lays the newer of the device mirror and the server state over today's blocks (R-11), then
   * records a completion the saved progress already implies (R-10). Runs once per load.
   */
  private async restore(fresh: Session, server: SavedState | null): Promise<void> {
    let local: SavedState | undefined
    const owner = this.ownerId()
    if (owner) {
      try {
        local = await this.store.getDayState(owner, fresh.date, fresh.weekday)
      } catch {
        local = undefined
      }
    }
    if (this.destroyed) return

    const chosen = newerState(local, server)
    let session = fresh
    if (chosen) {
      session = mergeState(fresh, restoreCheckpoint(chosen))
      const counted = new Set([...(server?.counted_block_ids ?? []), ...(local?.counted_block_ids ?? [])])
      session = {...session, countedBlockIds: session.blocks.filter(b => counted.has(b.id)).map(b => b.id)}
    }

    this.session = session
    const completion = pendingCompletion(session, this.uuid)
    if (completion) {
      this.session = markCounted(session, completion)
      this.enqueueCompletion(completion)
      void this.persistLocal()
    }
    this.timer = this.timerFor(this.session.focusBlockId)
    this.pendingFocus = viewOf(this.session) === "summary" ? "practice-summary-heading" : null
    this.render()
    this.updateSync()
  }

  ///// Timer plumbing

  private timerFor(id: string | null): Timer | null {
    const block = this.session && findBlock(this.session, id)
    if (!this.session || !block) return null
    return new Timer({
      durationMs: durationMs(block),
      remainingMs: entryOf(this.session, block.id).remainingMs,
      clock: this.clock,
    })
  }

  private startTicking(): void {
    if (this.interval) return
    this.interval = setInterval(() => this.tick(), REFRESH_MS)
  }

  private stopTicking(): void {
    if (this.interval) clearInterval(this.interval)
    this.interval = null
  }

  /** Display refresh and zero detection; also called when the page wakes (R-05). */
  tick(): void {
    const timer = this.timer
    if (!timer || !this.session) return
    if (timer.running && timer.atZero()) {
      this.reachedZero()
      return
    }
    this.updateLive()
    this.ticks += 1
    if (timer.running && this.ticks % CHECKPOINT_EVERY === 0) {
      this.syncFocus()
      void this.persistLocal()
    }
  }

  private reachedZero(): void {
    this.timer?.pause()
    this.stopTicking()
    this.syncFocus()
    this.emit("day_state")
    this.render()
    this.alert(t("practice.zero.message"))
  }

  private syncFocus(): void {
    if (!this.session || !this.timer || !this.session.focusBlockId) return
    this.session = setRemaining(this.session, this.session.focusBlockId, this.timer.remaining())
  }

  private onSound(status: SoundStatus): void {
    this.root.dataset.sound = status
  }

  ///// Actions

  private onClick = (event: Event) => {
    const target = (event.target as HTMLElement | null)?.closest("button")
    if (!target) return
    if (target.getAttribute("aria-disabled") === "true") return

    const id = target.id
    if (id.startsWith("practice-rest-day-")) {
      this.chooseDay(Number(id.slice("practice-rest-day-".length)))
      return
    }
    if (!this.session) return
    if (id === "practice-choose-day") this.leaveDay()
    else if (id.startsWith("practice-block-")) this.select(id.slice("practice-block-".length))
    else if (id === "practice-start") this.startTimer()
    else if (id === "practice-pause") this.pauseTimer()
    else if (id === "practice-restart" || id === "practice-zero-restart") this.restart()
    else if (id === "practice-complete" || id === "practice-zero-complete") this.complete()
  }

  private select(id: string): void {
    const session = this.session
    if (!session || id === session.focusBlockId) return
    this.chime.cancel()
    this.pause()
    this.session = selectBlock(session, id)
    this.timer = this.timerFor(id)
    this.pendingFocus = "practice-focus-heading"
    this.emit("day_state")
    this.render()
    this.announceFocus()
  }

  private startTimer(): void {
    const timer = this.timer
    const session = this.session
    if (!timer || !session?.focusBlockId) return
    if (entryOf(session, session.focusBlockId).completed || timer.atZero()) return

    // The click is the user gesture that lets the browser play the chime later.
    this.chime.unlock()
    timer.start()
    this.chime.schedule(timer.remaining())
    this.startTicking()
    this.emit("day_state")
    this.pendingFocus = "practice-pause"
    this.render()
    this.status(t("practice.status.started", {time: formatClock(timer.remaining())}))
  }

  private pauseTimer(): void {
    if (!this.timer) return
    this.chime.cancel()
    this.pause()
    this.emit("day_state")
    this.pendingFocus = "practice-start"
    this.render()
    this.status(t("practice.status.paused", {time: formatClock(this.timer.remaining())}))
  }

  private pause(): void {
    this.timer?.pause()
    this.stopTicking()
    this.syncFocus()
  }

  private restart(): void {
    const session = this.session
    const id = session?.focusBlockId
    if (!session || !id || !this.timer) return

    const wasCompleted = entryOf(session, id).completed
    this.chime.cancel()
    this.stopTicking()
    this.session = restartBlock(session, id)
    this.timer = this.timerFor(id)
    this.emit(wasCompleted ? "block_restarted" : "day_state", id)
    this.pendingFocus = "practice-start"
    this.render()
    this.status(t("practice.status.restarted", {time: formatClock(this.timer?.remaining() ?? 0)}))
  }

  private complete(): void {
    const session = this.session
    const id = session?.focusBlockId
    if (!session || !id) return

    this.chime.cancel()
    this.pause()
    let next = completeBlock(this.session!, id)
    this.session = next
    this.emit("block_completed", id)

    const completion = pendingCompletion(next, this.uuid)
    if (completion) {
      next = markCounted(next, completion)
      this.session = next
      this.enqueueCompletion(completion)
    }

    this.timer = this.timerFor(next.focusBlockId)
    const following = nextPending(next, id)
    if (viewOf(next) === "summary") {
      this.pendingFocus = "practice-summary-heading"
      this.render()
      this.status(t("practice.status.session_completed"))
    } else {
      this.pendingFocus = "practice-focus-heading"
      this.render()
      this.status(t("practice.status.block_completed", {name: following?.exerciseName ?? ""}))
    }
    void this.persistLocal()
  }

  ///// Persistence: local mirror and outbox

  private stateSnapshot(): FactState {
    const session = this.session!
    const blocks: FactState["blocks"] = {}
    for (const block of session.blocks) {
      const entry = entryOf(session, block.id)
      blocks[block.id] = {remaining_ms: Math.round(entry.remainingMs), completed: entry.completed}
    }
    return {
      focus_block_id: session.focusBlockId,
      blocks,
      saved_at: new Date(this.clock.now()).toISOString(),
    }
  }

  private async persistLocal(): Promise<void> {
    const session = this.session
    const owner = this.ownerId()
    if (!session || !owner) return
    const state = this.stateSnapshot()
    const record: DayStateRecord = {
      owner_id: owner,
      date: session.date,
      weekday: session.weekday,
      plan_id: session.planId,
      focus_block_id: state.focus_block_id,
      blocks: state.blocks,
      counted_block_ids: session.countedBlockIds,
      saved_at: state.saved_at,
      running_since: this.timer?.running ? this.clock.now() : null,
      checkpoint_at: this.clock.now(),
    }
    try {
      await this.store.putDayState(record)
    } catch {
      // The session keeps working; the fact below still reaches the server while connected.
    }
  }

  private emit(kind: Extract<FactKind, "day_state" | "block_completed" | "block_restarted">, blockId?: string): void {
    const session = this.session
    if (!session) return
    this.syncFocus()
    const fact: Fact = {
      id: this.uuid(),
      kind,
      date: session.date,
      weekday: session.weekday,
      plan_id: session.planId,
      state: this.stateSnapshot(),
      ...(blockId ? {block_id: blockId} : {}),
    }
    void this.persistLocal()
    void this.outbox.enqueue(fact).catch(() => {})
  }

  private enqueueCompletion(completion: Completion): void {
    const session = this.session
    if (!session) return
    void this.outbox
      .enqueue({
        id: this.uuid(),
        kind: "session_completed",
        date: session.date,
        weekday: session.weekday,
        plan_id: session.planId,
        session_id: completion.session_id,
        blocks: completion.blocks,
      })
      .catch(() => {})
  }

  ///// Pending markers

  private onOutbox(event: OutboxEvent): void {
    if (this.destroyed) return
    if (event.type === "rejected") {
      this.alert(t("practice.fact.rejected"))
      return
    }

    const before = this.pendingCount
    this.pendingCount = event.pending
    this.held = event.held
    // Every fact is pending for an instant while it is sent; only a fact that stays unsent
    // is announced, so the start/pause announcements are not talked over.
    if (before === 0 && event.pending > 0) {
      this.announceTimer ??= setTimeout(() => this.announcePending(), PENDING_ANNOUNCE_MS)
    } else if (event.pending === 0) {
      if (this.announceTimer) clearTimeout(this.announceTimer)
      this.announceTimer = null
      if (this.hadPending) this.status(t("practice.status.saved"))
      this.hadPending = false
    }
    void this.refreshPendingBlocks()
    this.updateSync()
  }

  private announcePending(): void {
    this.announceTimer = null
    if (this.destroyed || this.pendingCount === 0) return
    this.hadPending = true
    this.status(t("practice.status.pending"))
    if (typeof navigator !== "undefined" && navigator.onLine === false) this.alert(t("practice.fact.offline"))
  }

  private async refreshPendingBlocks(): Promise<void> {
    const ids = new Set<string>()
    try {
      for (const {fact} of await this.store.listFacts()) {
        if (fact.block_id) ids.add(fact.block_id)
        for (const block of fact.blocks ?? []) ids.add(block.block_id)
      }
    } catch {
      // Without the list only the header marker shows.
    }
    if (this.destroyed) return
    this.pendingBlockIds = ids
    this.updateSync()
  }

  /** Shows or hides the header marker, the per-block markers and the sign-in notice. */
  private updateSync(): void {
    const sync = this.root.querySelector("#practice-sync") as HTMLElement | null
    if (sync) {
      sync.hidden = this.pendingCount === 0
      const label = sync.querySelector(".practice-sync-text")
      if (label) label.textContent = t("practice.sync.pending", {count: this.pendingCount})
    }
    for (const mark of this.root.querySelectorAll<HTMLElement>(".practice-pending-mark")) {
      mark.hidden = !this.pendingBlockIds.has(mark.dataset.blockId ?? "")
    }
    const notice = this.root.querySelector("#practice-sign-in") as HTMLElement | null
    if (notice) notice.hidden = !this.held
  }

  ///// Page events

  private onVisibility = () => {
    if (document.visibilityState === "hidden") this.onHide()
    else this.onWake()
  }

  private onWake = () => this.tick()

  // Leaving the page stops the video; hiding the tab does not (a clip may play alongside).
  private onPageHide = () => {
    this.material.pause()
    this.onHide()
  }

  // Leaving or hiding saves the state now: the checkpoint may be a second old (R-07).
  private onHide = () => {
    if (!this.session || !this.timer) return
    this.syncFocus()
    this.emit("day_state")
  }

  ///// Rendering

  private setView(view: ViewState): void {
    this.view = view
    this.root.dataset.view = view
  }

  /** Replaces everything under the root; the frame (and the video in it) goes away. */
  private setRoot(...nodes: Node[]): void {
    this.frame = null
    this.material.hide()
    this.root.replaceChildren(...nodes)
  }

  /** The stable slots of the session view: only their contents are redrawn (R-07). */
  private ensureFrame(): Frame {
    if (this.frame && this.frame.layout.parentNode === this.root) return this.frame
    const slot = (id: string) => el("div", {id, class: "practice-slot"})
    const header = slot("practice-header-slot")
    const summary = slot("practice-summary-slot")
    const focus = slot("practice-focus-slot")
    const blocks = slot("practice-blocks-slot")
    const main = el("div", {id: "practice-main", class: "practice-main"})
    main.append(summary, focus, this.material.el)
    const layout = el("div", {class: "practice-layout"})
    layout.append(main, blocks)
    this.root.replaceChildren(header, layout)
    this.frame = {layout, header, summary, focus, blocks}
    return this.frame
  }

  private renderLoading(): void {
    this.setView("loading")
    this.setRoot(el("p", {id: "practice-loading", class: "practice-notice"}, t("practice.loading")))
  }

  private renderRest(): void {
    const section = el("section", {id: "practice-rest", class: "practice-rest", "aria-labelledby": "practice-rest-title"})
    section.append(
      el("h2", {id: "practice-rest-title", tabindex: "-1"}, t("practice.rest.title")),
      el("p", {}, t("practice.rest.prompt")),
    )

    const counts = Array.from({length: 7}, (_, i) => this.dayCounts[String(i + 1)] ?? 0)
    const list = el("ul", {id: "practice-rest-days", class: "practice-rest-days"})
    counts.forEach((count, i) => {
      const weekday = i + 1
      const button = el("button", {type: "button", id: `practice-rest-day-${weekday}`, class: "practice-button practice-rest-day"})
      if (count === 0) button.setAttribute("aria-disabled", "true")
      button.append(
        el("span", {class: "practice-rest-day-name"}, capitalize(weekdayName(weekday))),
        el("span", {class: "practice-rest-day-count"}, count === 0 ? t("practice.rest.no_blocks") : tn("practice.rest.day_blocks", count)),
      )
      const item = el("li", {})
      item.append(button)
      list.append(item)
    })
    section.append(list)

    if (counts.every(count => count === 0)) {
      section.append(
        el("p", {id: "practice-rest-empty"}, t("practice.rest.all_empty")),
        el("a", {id: "practice-rest-plan-link", href: "/plan", class: "practice-link"}, t("practice.rest.plan_link")),
      )
    }
    if (this.offlineNote) section.append(el("p", {id: "practice-rest-offline", class: "practice-notice", role: "note"}, t("practice.rest.offline")))
    this.setRoot(section)
  }

  private render(): void {
    const session = this.session
    if (!session) return
    const keep = this.pendingFocus ?? (document.activeElement as HTMLElement | null)?.id ?? null
    this.pendingFocus = null
    this.setView(viewOf(session))

    const frame = this.ensureFrame()
    frame.header.replaceChildren(this.headerView())
    frame.summary.replaceChildren(...(viewOf(session) === "summary" ? [this.summaryView()] : []))
    frame.focus.replaceChildren(this.focusView())
    frame.blocks.replaceChildren(this.listView())
    this.material.focus(viewOf(session) === "session" ? findBlock(session, session.focusBlockId) : undefined)
    if (keep) document.getElementById(keep)?.focus()
    this.updateLive()
  }

  private headerView(): HTMLElement {
    const session = this.session!
    const total = totalMinutes(session)
    const done = completedMinutes(session)
    const header = el("header", {id: "practice-header", class: "practice-header"})

    const date = new Date(`${session.date}T12:00:00Z`)
    const dayText = new Intl.DateTimeFormat(currentLocale(), {
      weekday: "long",
      day: "numeric",
      month: "long",
      timeZone: "UTC",
    }).format(date)

    const progressText = el("span", {id: "practice-progress-text"}, t("practice.header.progress", {done, total}))
    const progress = el("progress", {
      id: "practice-progress",
      max: String(total),
      value: String(done),
      "aria-labelledby": "practice-progress-text",
      "aria-valuetext": t("practice.header.progress", {done, total}),
    })

    header.append(el("p", {id: "practice-day", class: "practice-day"}, capitalize(dayText)))
    if (this.restDay) {
      const practicing = el("p", {class: "practice-practicing"})
      practicing.append(
        el("span", {id: "practice-practicing"}, t("practice.header.practicing", {day: weekdayName(session.weekday)})),
        el("button", {type: "button", id: "practice-choose-day", class: "practice-button"}, t("practice.rest.choose_day")),
      )
      header.append(practicing)
    }
    header.append(
      el("p", {class: "practice-meta"}),
      progress,
      progressText,
    )
    const sync = el("p", {id: "practice-sync", class: "practice-sync"})
    sync.hidden = true
    sync.append(icon("pending-sync"), el("span", {class: "practice-sync-text"}))
    const signIn = el("p", {id: "practice-sign-in", class: "practice-notice"}, `${t("practice.fact.sign_in")} `)
    signIn.hidden = true
    signIn.append(el("a", {id: "practice-sign-in-link", href: "/", class: "practice-link"}, t("practice.fact.sign_in_link")))
    header.append(sync, signIn)
    header
      .querySelector(".practice-meta")!
      .append(
        el("span", {id: "practice-block-count"}, tn("practice.header.blocks", session.blocks.length)),
        el("span", {id: "practice-total"}, t("practice.header.total", {minutes: total})),
      )
    return header
  }

  private listView(): HTMLElement {
    const session = this.session!
    const list = el("ol", {id: "practice-blocks", class: "practice-blocks"})
    for (const block of session.blocks) {
      const status = blockStatus(session, block.id)
      const button = el("button", {
        type: "button",
        id: `practice-block-${block.id}`,
        class: "practice-block",
        "aria-pressed": String(session.focusBlockId === block.id),
        "data-status": status,
      })
      const category = el("span", {class: "practice-category"})
      const swatch = el("span", {class: "practice-swatch", "aria-hidden": "true"})
      swatch.style.background = `var(${categoryToken(block.category)})`
      category.append(swatch, categoryName(block))

      const state = el("span", {class: "practice-state"})
      state.append(icon(status), el("span", {}, t(`practice.state.${status}`)))

      button.append(
        el("span", {class: "practice-block-name"}, block.exerciseName),
        category,
        el("span", {class: "practice-block-duration"}, t("practice.block.duration", {minutes: block.durationMinutes})),
        state,
        el("span", {class: "practice-remaining"}, this.remainingLabel(block)),
        pendingMark(block.id),
      )
      const item = el("li", {class: "practice-block-item"})
      item.append(button)
      list.append(item)
    }
    return list
  }

  private focusView(): HTMLElement {
    const session = this.session!
    const block = findBlock(session, session.focusBlockId)!
    const entry = entryOf(session, block.id)
    const area = el("section", {id: "practice-focus", class: "practice-focus", "aria-labelledby": "practice-focus-heading"})

    area.append(
      el("h2", {id: "practice-focus-heading", tabindex: "-1"}, block.exerciseName),
      el("p", {class: "practice-focus-meta"}, `${categoryName(block)} · ${t("practice.block.duration", {minutes: block.durationMinutes})}`),
    )
    if (block.instructions) area.append(el("p", {id: "practice-instructions", class: "practice-text"}, block.instructions))
    if (block.notes) {
      const notes = el("div", {class: "practice-notes"})
      notes.append(
        el("h3", {class: "practice-notes-label"}, t("practice.focus.notes")),
        el("p", {id: "practice-notes", class: "practice-text"}, block.notes),
      )
      area.append(notes)
    }

    const timer = el("output", {id: "practice-timer", class: "practice-timer", "aria-live": "off"})
    const controls = el("div", {class: "practice-controls"})
    if (entry.completed) {
      controls.append(el("p", {class: "practice-completed"}, t("practice.timer.completed")))
    } else {
      const atZero = entry.remainingMs === 0
      if (this.timer?.running) {
        controls.append(el("button", {type: "button", id: "practice-pause", class: "practice-button"}, t("practice.timer.pause")))
      } else {
        const start = el("button", {type: "button", id: "practice-start", class: "practice-button practice-primary"}, t("practice.timer.start"))
        if (atZero) start.setAttribute("aria-disabled", "true")
        controls.append(start)
      }
    }
    controls.append(el("button", {type: "button", id: "practice-restart", class: "practice-button"}, t("practice.timer.restart")))
    if (!entry.completed) {
      controls.append(el("button", {type: "button", id: "practice-complete", class: "practice-button"}, t("practice.timer.complete")))
    }
    area.append(timer, controls, this.toolsView(block))

    if (!entry.completed && entry.remainingMs === 0) {
      const zero = el("div", {id: "practice-zero", class: "practice-zero"})
      zero.append(
        el("p", {}, t("practice.zero.message")),
        el("button", {type: "button", id: "practice-zero-complete", class: "practice-button"}, t("practice.zero.complete")),
        el("button", {type: "button", id: "practice-zero-restart", class: "practice-button"}, t("practice.zero.restart")),
      )
      area.append(zero)
    }
    return area
  }

  /** The tools on for the block, by name; none are usable yet (FR-016). */
  private toolsView(block: PracticeBlock): HTMLElement {
    const panel = el("section", {id: "practice-tools", class: "practice-tools", "aria-labelledby": "practice-tools-heading"})
    panel.append(el("h3", {id: "practice-tools-heading", class: "practice-notes-label"}, t("practice.tools.heading")))
    if (block.tools.length === 0) {
      panel.append(
        el("p", {id: "practice-tools-none"}, t("practice.tools.none")),
        el("a", {id: "practice-tools-plan-link", href: "/plan", class: "practice-link"}, t("practice.tools.plan_link")),
      )
      return panel
    }
    const list = el("ul", {id: "practice-tools-list", class: "practice-tools-list"})
    for (const tool of block.tools) {
      list.append(el("li", {class: "practice-tool", "data-tool": tool}, `${t(`practice.tool.${tool}`)} — ${t("practice.tools.soon")}`))
    }
    panel.append(list)
    return panel
  }

  private summaryView(): HTMLElement {
    const summary = summaryOf(this.session!)
    const section = el("section", {id: "practice-summary", class: "practice-summary", "aria-labelledby": "practice-summary-heading"})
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
      el("a", {id: "practice-summary-plan-link", href: "/plan", class: "practice-link"}, t("practice.summary.plan_link")),
    )
    return section
  }

  /** "m:ss restantes" for a block that was started and not completed, else empty. */
  private remainingLabel(block: PracticeBlock, remaining?: number): string {
    const session = this.session!
    const entry = entryOf(session, block.id)
    const left = remaining ?? entry.remainingMs
    return !entry.completed && left < durationMs(block)
      ? t("practice.block.remaining", {time: formatClock(left)})
      : ""
  }

  /** Updates the timer text and the focus block's "m:ss restantes" without redrawing. */
  private updateLive(): void {
    const session = this.session
    const timer = this.timer
    if (!session || !timer || !session.focusBlockId) return
    const remaining = timer.remaining()
    const output = this.root.querySelector("#practice-timer")
    if (output) output.textContent = formatClock(remaining)

    const label = this.root.querySelector(`#practice-block-${session.focusBlockId} .practice-remaining`)
    const block = findBlock(session, session.focusBlockId)
    if (label && block) label.textContent = this.remainingLabel(block, remaining)
  }

  private announceFocus(): void {
    const session = this.session
    const block = session && findBlock(session, session.focusBlockId)
    if (!block || !this.timer) return
    this.status(t("practice.status.focus", {name: block.exerciseName, time: formatClock(this.timer.remaining())}))
    if (this.timer.remaining() === 0 && !entryOf(this.session!, block.id).completed) {
      this.alert(t("practice.zero.message"))
    }
  }

  private status(text: string): void {
    const region = document.getElementById("practice-status")
    if (region) region.textContent = text
  }

  private alert(text: string): void {
    const region = document.getElementById("practice-alert")
    if (!region) return
    region.textContent = ""
    region.textContent = text
  }
}

function pendingMark(blockId: string): HTMLElement {
  const mark = el("span", {class: "practice-pending-mark", "data-block-id": blockId}, t("practice.block.pending_mark"))
  mark.hidden = true
  return mark
}

/** Weekday 1 (Monday) .. 7 (Sunday) in the page's language. */
function weekdayName(weekday: number): string {
  return new Intl.DateTimeFormat(currentLocale(), {weekday: "long", timeZone: "UTC"}).format(
    new Date(`2024-01-0${weekday}T12:00:00Z`),
  )
}

function categoryName(block: PracticeBlock): string {
  return t(`practice.category.${block.category}`)
}

type HookContext = {
  el: HTMLElement
  pushEvent: (event: string, payload: object, onReply: (reply: unknown) => void) => void
  engine?: Engine
  gone?: boolean
}

/** LiveView hook of `#practice-engine`. */
export const PracticeEngine = {
  mounted(this: HookContext) {
    void Promise.all([sharedStore(), getOutbox()]).then(([{store}, outbox]) => {
      if (this.gone) return
      this.engine = new Engine(
        this.el,
        {push: (event, payload, onReply) => this.pushEvent(event, payload, onReply as (r: unknown) => void)},
        {store, outbox},
      )
      this.engine.begin()
    })
  },

  // Neither disconnecting nor reconnecting recomputes the date or reloads the day (FR-012).
  reconnected(this: HookContext) {
    this.engine?.reconnected()
  },

  destroyed(this: HookContext) {
    this.gone = true
    this.engine?.destroy()
  },
}

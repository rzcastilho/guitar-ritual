// The `PracticeEngine` hook (contracts/ui-practice-screen.md, practice-protocol.md § 1, R-02).
//
// Everything inside `#practice-engine` is drawn here from the `load` reply, with `textContent`
// only (R-16), and keeps working offline: starting, pausing and completing never wait for the
// server. Every state-changing action writes the local mirror and queues a fact in the outbox.

import {t, tn, currentLocale} from "../i18n/catalog"
import {BACKOFF_SECONDS} from "../plan/sync"
import {LoadState} from "../states/load_state"
import {cardSkeleton, loadFailed} from "../states/skeleton"
import {categoryToken} from "../plan/model"
import {currentOwnerId} from "../session_owner"
import {isoWithOffset, localDateFor, type LocalDate} from "../time_zone"
import type {AdapterFactory} from "../clip_player/controller"
import {PracticeAudio} from "./audio"
import {Chime, type SoundStatus} from "./chime"
import {Material} from "./material"
import {BEATS, Metronome, type Beat, type Signature, type SoundState} from "./metronome"
import {readMuteVideo, writeMuteVideo} from "./mute_preference"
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
  toTempoEntries,
  type ServerTempoEntry,
  totalMinutes,
  viewOf,
  type Completion,
  type PracticeBlock,
  type SavedState,
  type ServerBlock,
  type Session,
} from "./session"
import type {OutboxEvent} from "./outbox"
import {SaveIndicator} from "../states/save_indicator"
import {sharedStore, takeUnavailableNotice, type DayStateRecord, type Fact, type FactKind, type FactState, type PracticeStore} from "./store"
import {LogGuard, TempoLog, openingTempo, type Opening, type TempoEntry} from "./tempo_log"
import {MAX_BPM, MIN_BPM, canStep, step, tap, type StepDelta, type TapState} from "./tempo"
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
      tempo_entries?: ServerTempoEntry[] | null
    }

/** Reply of `load_day` (practice-protocol.md § 1): the rest-day choice. */
export type DayReply =
  | {status: "no_plan"}
  | {status: "empty" | "invalid" | "retry"; message?: string}
  | {status: "ok"; plan_id: string | null; practiced_weekday: number; blocks: ServerBlock[]; state?: SavedState | null; tempo_entries?: ServerTempoEntry[] | null}

export type EngineIO = {
  push: (event: string, payload: object, onReply: (reply: LoadReply & DayReply) => void) => void
}

export type EngineDeps = {
  store: PracticeStore
  outbox: {
    enqueue(fact: Fact): Promise<void>
    retryNow?(): void
    /** Ids of the entries with a `tempo_*` fact still queued (R-13). */
    pendingEntryIds?(): Set<string>
    /** Deletes an entry: drops its unsent log, else queues the fact `makeDelete` builds. */
    withdraw?(entryId: string, makeDelete: () => Fact): Promise<unknown>
    subscribe?(listener: (event: OutboxEvent) => void): () => void
  }
  /** Resolves true once when progress cannot be stored on this device. */
  unavailableNotice?: () => Promise<boolean>
  /** The audio shared by the chime and the metronome; tests inject a fake context. */
  audio?: PracticeAudio
  chime?: Chime
  metronome?: Metronome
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

/** Delay before a tempo change by step or tap is announced (ms). */
const TEMPO_ANNOUNCE_MS = 500

const SIGNATURES: Signature[] = ["2/4", "3/4", "4/4", "6/8"]
const STEPS: {id: string; delta: StepDelta; label: string}[] = [
  {id: "m5", delta: -5, label: "−5"},
  {id: "m1", delta: -1, label: "−1"},
  {id: "p1", delta: 1, label: "+1"},
  {id: "p5", delta: 5, label: "+5"},
]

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
  private loadAttempt = 0
  private readonly loadState: LoadState
  private ticks = 0
  private pendingFocus: string | null = null
  private destroyed = false
  private pendingCount = 0
  private pendingBlockIds = new Set<string>()
  private held = false
  private hadPending = false
  private announceTimer: ReturnType<typeof setTimeout> | null = null
  private unsubscribe: (() => void) | null = null
  // The tempo log redraws its section, so the indicator is re-attached to each new container.
  private tempoIndicator = new SaveIndicator({retryId: "tempo-log-save-retry", onRetry: () => this.outbox.retryNow?.()})
  private tempoSent = false
  private frame: Frame | null = null
  private metroFocus: string | null = null
  private metroBpm = 100
  private muteVideo = false
  private videoPlaying = false
  private metroOpening: Opening | null = null
  private tempoLog = new TempoLog()
  private readonly logGuard = new LogGuard()
  private metroBeat: number | null = null
  private metroBeats = 4
  private tapState: TapState = {times: []}
  private tempoTimer: ReturnType<typeof setTimeout> | null = null
  private unsubscribeMetronome: (() => void)[] = []

  private readonly store: PracticeStore
  private readonly outbox: EngineDeps["outbox"]
  private readonly chime: Chime
  private readonly metronome: Metronome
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
    const audio = deps.audio ?? new PracticeAudio()
    this.chime = deps.chime ?? new Chime({audio})
    this.metronome = deps.metronome ?? new Metronome({audio})
    this.metroBeats = BEATS[this.metronome.signature]
    this.unsubscribeMetronome = [
      this.metronome.onBeat(beat => this.onBeat(beat)),
      this.metronome.onSoundState(state => this.onMetronomeSound(state)),
    ]
    this.muteVideo = readMuteVideo(this.ownerId())
    this.unsubscribeMetronome.push(
      this.material.onPlayback(playing => {
        this.videoPlaying = playing
        this.applyVideoMute()
      }),
    )
    this.root.dataset.metronome = "off"
    this.root.dataset.metronomeSound = "idle"
    this.setupProbe()
    this.chime.setListener(status => this.onSound(status))
    this.unavailableNotice = deps.unavailableNotice ?? takeUnavailableNotice
    this.unsubscribe = this.outbox.subscribe?.(event => this.onOutbox(event)) ?? null

    this.loadState = new LoadState({
      region: this.root,
      label: t("state.loading.session"),
      skeleton: cardSkeleton,
      failure: () => loadFailed("session", "practice", () => this.retryLoadNow()),
    })

    this.root.addEventListener("click", this.onClick)
    this.root.addEventListener("pointerdown", this.onPointerDown)
    this.root.addEventListener("change", this.onChange)
    document.addEventListener("visibilitychange", this.onVisibility)
    window.addEventListener("pageshow", this.onWake)
    window.addEventListener("focus", this.onWake)
    window.addEventListener("pagehide", this.onPageHide)
    window.addEventListener("online", this.onConnectivity)
    window.addEventListener("offline", this.onConnectivity)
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
    this.tempoIndicator.destroy()
    this.loadState.destroy()
    if (this.announceTimer) clearTimeout(this.announceTimer)
    if (this.retryTimer) clearTimeout(this.retryTimer)
    this.root.removeEventListener("click", this.onClick)
    this.root.removeEventListener("pointerdown", this.onPointerDown)
    this.root.removeEventListener("change", this.onChange)
    this.metronome.destroy()
    for (const off of this.unsubscribeMetronome) off()
    if (this.tempoTimer) clearTimeout(this.tempoTimer)
    document.removeEventListener("visibilitychange", this.onVisibility)
    window.removeEventListener("pageshow", this.onWake)
    window.removeEventListener("focus", this.onWake)
    window.removeEventListener("pagehide", this.onPageHide)
    window.removeEventListener("online", this.onConnectivity)
    window.removeEventListener("offline", this.onConnectivity)
    this.material.destroy()
  }

  /** The socket came back: pending facts are resent; the date is not recomputed. */
  reconnected(): void {
    this.outbox.retryNow?.()
  }

  ///// Loading

  // A fresh load shows the skeleton after 300 ms; the automatic retry behind the failure block
  // keeps that block on screen until the reply arrives.
  private load(fresh = true): void {
    if (!this.day || this.destroyed) return
    const attempt = fresh ? this.loadState.start() : this.loadAttempt
    this.loadAttempt = attempt
    this.io.push("load", {date: this.day.date, weekday: this.day.weekday}, reply => this.onLoad(reply, attempt))
  }

  /** "Try again" on the failure block: loads now and cancels the pending back-off. */
  private retryLoadNow(): void {
    if (this.retryTimer) clearTimeout(this.retryTimer)
    this.retryTimer = null
    this.load()
  }

  private onLoad(reply: LoadReply, attempt: number): void {
    if (this.destroyed || attempt !== this.loadAttempt) return
    if (reply.status === "retry") {
      this.loadState.fail(attempt)
      this.scheduleRetry()
      return
    }
    this.loadState.succeed(attempt)
    switch (reply.status) {
      case "no_plan":
        this.setView("no_plan")
        this.setRoot()
        return
      case "invalid":
        this.setRoot(el("p", {id: "practice-loading", class: "practice-notice"}, t("practice.clock.invalid")))
        this.alert(reply.message || t("practice.clock.invalid"))
        return
      case "ok":
        this.loadFailures = 0
        this.open(reply)
    }
  }

  private scheduleRetry(): void {
    const seconds = BACKOFF_SECONDS[Math.min(this.loadFailures, BACKOFF_SECONDS.length - 1)]
    this.loadFailures += 1
    if (this.retryTimer) clearTimeout(this.retryTimer)
    this.retryTimer = setTimeout(() => this.load(false), seconds * 1000)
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
    reply: {plan_id: string | null; blocks: ServerBlock[]; state?: SavedState | null; tempo_entries?: ServerTempoEntry[] | null},
  ): void {
    const fresh = createSession({
      date: this.day!.date,
      weekday,
      planId: reply.plan_id,
      blocks: reply.blocks.map(toPracticeBlock),
    })
    void this.restore(fresh, reply.state ?? null, toTempoEntries(reply))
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
  private async restore(fresh: Session, server: SavedState | null, tempoEntries: ServerTempoEntry[] = []): Promise<void> {
    let local: SavedState | undefined
    const owner = this.ownerId()
    if (owner) {
      try {
        local = await this.store.getDayState(owner, fresh.date, fresh.weekday)
      } catch {
        local = undefined
      }
    }
    const pendingFacts = await this.pendingTempoFacts(owner)
    if (this.destroyed) return
    this.tempoLog = TempoLog.from(tempoEntries, pendingFacts)
    this.metroFocus = null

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

  /** The `tempo_*` facts still in the outbox for `owner`, in queue order (R-13). */
  private async pendingTempoFacts(owner: string | null): Promise<Fact[]> {
    if (!owner) return []
    try {
      const rows = await this.store.listFacts()
      return rows.filter(row => row.owner_id === owner && row.fact.entry).map(row => row.fact)
    } catch {
      return []
    }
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
    if (id.startsWith("metronome-")) {
      this.onMetronomeClick(id, event)
      return
    }
    if (id === "tempo-log-add") {
      this.logTempo()
      return
    }
    if (id.startsWith("tempo-entry-delete-")) {
      this.deleteTempo(id.slice("tempo-entry-delete-".length))
      return
    }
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
    if (event.type === "sending" || event.type === "outcome") {
      this.onTempoActivity(event)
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
    const entryIds = this.outbox.pendingEntryIds?.() ?? new Set<string>()
    this.tempoLog.setPending(entryIds)
    if (this.tempoSent && entryIds.size === 0) {
      this.tempoSent = false
      this.tempoIndicator.saved()
    }
    this.refreshTempoViews()
  }

  // Save indicator of the tempo log, driven by the `tempo_*` facts of the outbox.
  private onTempoActivity(event: Extract<OutboxEvent, {type: "sending" | "outcome"}>): void {
    if (!event.fact.kind.startsWith("tempo_")) return
    if (event.type === "sending") {
      this.tempoIndicator.saving()
      return
    }
    switch (event.outcome) {
      case "sent":
        this.tempoSent = true
        break
      case "retry":
        // Offline, the entry takes the pending form instead of an error.
        if (this.online()) this.tempoIndicator.notSaved()
        else this.tempoIndicator.clear()
        break
      default:
        this.tempoIndicator.clear()
    }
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
      // Offline, the banner shows the count.
      sync.hidden = this.pendingCount === 0 || !this.online()
      const label = sync.querySelector(".practice-sync-text")
      if (label) label.textContent = this.pendingCount === 0 ? "" : tn("offline.pending", this.pendingCount)
    }
    for (const mark of this.root.querySelectorAll<HTMLElement>(".practice-pending-mark")) {
      const pending = this.pendingBlockIds.has(mark.dataset.blockId ?? "")
      mark.hidden = !pending
      const row = mark.closest("li")
      if (row) {
        if (pending) row.dataset.pending = "true"
        else delete row.dataset.pending
      }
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

  // The tag moves between the header (online) and the banner (offline).
  private onConnectivity = () => {
    if (!this.destroyed) this.updateSync()
  }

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
    this.leaveMetronome()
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
    this.setRoot()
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

    this.syncMetronomeFocus()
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
      el("p", {class: "practice-meta gr-numeral"}),
      progress,
      progressText,
    )
    const sync = el("p", {id: "practice-sync", class: "practice-sync tag offline-pending"})
    sync.hidden = true
    sync.append(el("span", {class: "practice-sync-text"}))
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
        el("span", {class: "practice-block-duration gr-numeral"}, t("practice.block.duration", {minutes: block.durationMinutes})),
        state,
        el("span", {class: "practice-remaining"}, this.remainingLabel(block)),
        pendingMark(block.id),
      )
      const item = el("li", {class: "practice-block-item"})
      if (this.pendingBlockIds.has(block.id)) item.dataset.pending = "true"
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

    const timer = el("output", {id: "practice-timer", class: "practice-timer gr-numeral", "aria-live": "off"})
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
    area.append(timer, controls)
    const metronome = this.hasMetronome(block)
    if (metronome) area.append(this.metronomeView(), this.tempoLogView(block))
    const tools = this.toolsView(block, metronome)
    if (tools) area.append(tools)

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
  private toolsView(block: PracticeBlock, withoutMetronome: boolean): HTMLElement | null {
    const tools = withoutMetronome ? block.tools.filter(tool => tool !== "metronome") : block.tools
    if (withoutMetronome && tools.length === 0) return null
    const panel = el("section", {id: "practice-tools", class: "practice-tools", "aria-labelledby": "practice-tools-heading"})
    panel.append(el("h3", {id: "practice-tools-heading", class: "practice-notes-label"}, t("practice.tools.heading")))
    if (tools.length === 0) {
      panel.append(
        el("p", {id: "practice-tools-none"}, t("practice.tools.none")),
        el("a", {id: "practice-tools-plan-link", href: "/plan", class: "practice-link"}, t("practice.tools.plan_link")),
      )
      return panel
    }
    const list = el("ul", {id: "practice-tools-list", class: "practice-tools-list"})
    for (const tool of tools) {
      list.append(el("li", {class: "practice-tool", "data-tool": tool}, `${t(`practice.tool.${tool}`)} — ${t("practice.tools.soon")}`))
    }
    panel.append(list)
    return panel
  }

  ///// Metronome (008)

  /** A block shows the metronome when it has the tool and both tempos (006 panel otherwise). */
  private hasMetronome(block: PracticeBlock): boolean {
    return block.tools.includes("metronome") && block.startBpm !== null && block.targetBpm !== null
  }

  /** On every focus change: the tempo is re-derived; a block without the tool stops the clicks. */
  private syncMetronomeFocus(): void {
    const session = this.session!
    const block = viewOf(session) === "session" ? findBlock(session, session.focusBlockId) : undefined
    const id = block?.id ?? null
    if (id === this.metroFocus) return
    this.metroFocus = id
    this.videoPlaying = false
    this.applyVideoMute()
    if (block && this.hasMetronome(block)) {
      const opening = openingTempo(
        {exercise_id: block.exerciseId, start_bpm: block.startBpm!, target_bpm: block.targetBpm!},
        this.tempoLog,
        this.timeZone,
      )
      this.metroOpening = opening
      this.metroBpm = opening.bpm
      this.metronome.setBpm(this.metroBpm)
    } else {
      this.leaveMetronome(true)
    }
  }

  /** Silences the clicks only while a clip really plays and the option is on (FR-013). */
  private applyVideoMute(): void {
    this.metronome.setMuted("video", this.muteVideo && this.videoPlaying)
    this.root.dataset.metronomeMuted = String(this.metronome.muted)
  }

  private toggleMuteVideo(): void {
    this.muteVideo = !this.muteVideo
    writeMuteVideo(this.ownerId(), this.muteVideo)
    this.applyVideoMute()
    this.refreshMetronome()
  }

  private originText(): string {
    const opening = this.metroOpening
    if (!opening) return ""
    if (opening.origin === "start" || !opening.date) return t("practice.metronome.origin_start")
    const [year, month, day] = opening.date.split("-").map(Number)
    const date = new Intl.DateTimeFormat(currentLocale(), {dateStyle: "medium"}).format(new Date(year, month - 1, day))
    return t("practice.metronome.origin_last", {date})
  }

  private leaveMetronome(keepFocus = false): void {
    if (!keepFocus) this.metroFocus = null
    this.metronome.stop()
    this.metroBeat = null
    this.root.dataset.metronome = "off"
  }

  private metronomeView(): HTMLElement {
    const on = this.metronome.on
    const section = el("section", {id: "metronome", class: "metronome", "aria-labelledby": "metronome-heading"})
    section.append(
      el("h3", {id: "metronome-heading", class: "practice-notes-label"}, t("practice.metronome.heading")),
      el("p", {id: "metronome-origin", class: "metronome-note"}, this.originText()),
      el("p", {id: "metronome-target", class: "metronome-note"}, this.metroOpening ? t("practice.metronome.target", {bpm: this.metroOpening.target}) : ""),
    )

    const tempo = el("p", {class: "metronome-tempo"})
    const bpm = el("output", {id: "metronome-bpm", class: "metronome-bpm gr-numeral", "data-bpm": String(this.metroBpm)}, String(this.metroBpm))
    tempo.append(bpm, el("span", {class: "metronome-unit"}, ` ${t("practice.metronome.bpm_unit")}`))

    const steps = el("div", {class: "metronome-steps", role: "group", "aria-label": t("practice.metronome.heading")})
    for (const {id, delta, label} of STEPS) {
      const n = String(Math.abs(delta))
      const button = el(
        "button",
        {
          type: "button",
          id: `metronome-step-${id}`,
          class: "practice-button metronome-step",
          "aria-label": t(delta < 0 ? "practice.metronome.step_down" : "practice.metronome.step_up", {n}),
        },
        label,
      )
      if (!canStep(this.metroBpm, delta)) button.setAttribute("aria-disabled", "true")
      steps.append(button)
    }

    const toggle = el(
      "button",
      {
        type: "button",
        id: "metronome-toggle",
        class: "practice-button practice-primary metronome-toggle",
        "aria-pressed": String(on),
        "aria-describedby": "metronome-beat-text",
      },
      t(on ? "practice.metronome.turn_off" : "practice.metronome.turn_on"),
    )
    const controls = el("div", {class: "metronome-controls"})
    controls.append(
      steps,
      el("button", {type: "button", id: "metronome-tap", class: "practice-button metronome-tap"}, t("practice.metronome.tap")),
      toggle,
      el("span", {id: "metronome-state", class: "metronome-state"}, t(on ? "practice.metronome.state_on" : "practice.metronome.state_off")),
    )

    const signature = el("fieldset", {id: "metronome-signature", class: "metronome-signature"})
    signature.append(el("legend", {class: "metronome-legend"}, t("practice.metronome.signature_legend")))
    for (const sig of SIGNATURES) {
      const id = `metronome-signature-${sig.replace("/", "-")}`
      const input = el("input", {type: "radio", id, name: "metronome-signature", value: sig})
      input.checked = this.metronome.signature === sig
      const label = el("label", {for: id, class: "metronome-signature-option"})
      label.append(input, el("span", {}, sig))
      signature.append(label)
    }

    const mute = el(
      "button",
      {
        type: "button",
        id: "metronome-mute-video",
        class: "practice-button metronome-mute",
        role: "switch",
        "aria-checked": String(this.muteVideo),
      },
      t("practice.metronome.mute_video"),
    )

    const indicator = el("ol", {id: "metronome-indicator", class: "metronome-indicator", "aria-hidden": "true"})
    for (let i = 0; i < this.metroBeats; i++) {
      const mark = el("li", {class: i === 0 ? "metronome-mark metronome-mark--accent" : "metronome-mark", "data-beat": String(i + 1)})
      if (this.metroBeat === i) mark.setAttribute("data-current", "")
      indicator.append(mark)
    }
    const beatText = el(
      "span",
      {id: "metronome-beat-text", class: "sr-only"},
      this.metroBeat === null ? "" : t("practice.metronome.beat_of", {n: this.metroBeat + 1, m: this.metroBeats}),
    )

    section.append(tempo, controls, signature, mute, indicator, beatText, el("p", {id: "metronome-sound-message", class: "metronome-note", role: "status", "aria-live": "polite"}, this.metronome.soundState === "blocked" ? t("practice.metronome.sound_blocked") : ""))
    return section
  }

  /** Redraws the metronome section in place, keeping the keyboard focus on the same control. */
  private refreshMetronome(): void {
    const session = this.session
    const block = session && findBlock(session, session.focusBlockId)
    const current = this.root.querySelector("#metronome")
    if (!block || !current || !this.hasMetronome(block)) return
    const keep = (document.activeElement as HTMLElement | null)?.id
    current.replaceWith(this.metronomeView())
    const add = this.root.querySelector("#tempo-log-add")
    if (add) add.textContent = t("practice.tempo_log.add", {bpm: this.metroBpm})
    if (keep && this.root.contains(document.activeElement) === false) document.getElementById(keep)?.focus()
    this.root.dataset.metronome = this.metronome.on ? "on" : "off"
  }

  ///// Clean tempo log (008)

  private focusedBlock(): PracticeBlock | undefined {
    const session = this.session
    return session ? findBlock(session, session.focusBlockId) : undefined
  }

  /** Entries listed for the focused block: its exercise's whole history, oldest first. */
  private blockEntries(block: PracticeBlock): TempoEntry[] {
    return block.exerciseId ? this.tempoLog.history(block.exerciseId) : []
  }

  private entryDate(entry: TempoEntry, style: {dateStyle: "medium"; timeStyle?: "short"}): string {
    const zone = this.timeZone ? {timeZone: this.timeZone} : {}
    try {
      return new Intl.DateTimeFormat(currentLocale(), {...style, ...zone}).format(new Date(entry.logged_at))
    } catch {
      return new Intl.DateTimeFormat(currentLocale(), style).format(new Date(entry.logged_at))
    }
  }

  private tempoLogView(block: PracticeBlock): HTMLElement {
    const entries = this.blockEntries(block)
    const section = el("section", {id: "tempo-log", class: "tempo-log", "aria-labelledby": "tempo-log-heading"})
    section.append(
      el("h3", {id: "tempo-log-heading", class: "practice-notes-label"}, `${t("practice.tempo_log.heading")} · ${tn("practice.tempo_log.count", entries.length)}`),
      el("button", {type: "button", id: "tempo-log-add", class: "practice-button tempo-log-add"}, t("practice.tempo_log.add", {bpm: this.metroBpm})),
    )
    const indicator = el("div", {id: "tempo-log-save-indicator", class: "save-indicator", role: "status", "phx-update": "ignore"})
    section.append(indicator)
    this.tempoIndicator.attach(indicator)
    if (entries.length === 0) {
      section.append(el("p", {id: "tempo-log-empty", class: "metronome-note"}, t("practice.tempo_log.empty")))
      return section
    }
    const list = el("ol", {id: "tempo-log-list", class: "tempo-log-list"})
    for (const entry of entries) {
      const item = el("li", {id: `tempo-entry-${entry.id}`, class: "tempo-entry"})
      const when = this.entryDate(entry, {dateStyle: "medium", timeStyle: "short"})
      item.append(el("span", {class: "tempo-entry-text gr-numeral"}, `${entry.bpm} ${t("practice.metronome.bpm_unit")} — ${when}`))
      if (entry.pending) {
        item.dataset.pending = "true"
        item.append(this.pendingText())
      }
      item.append(
        el(
          "button",
          {
            type: "button",
            id: `tempo-entry-delete-${entry.id}`,
            class: "practice-button tempo-entry-delete",
            "aria-label": t("practice.tempo_log.delete", {bpm: entry.bpm, date: this.entryDate(entry, {dateStyle: "medium"})}),
          },
          "×",
        ),
      )
      list.append(item)
    }
    section.append(list)
    return section
  }

  private pendingText(): HTMLElement {
    return pendingMeta()
  }

  /** Redraws the log and the summary's tempo lines in place, keeping the focused control. */
  private refreshTempoViews(): void {
    const block = this.focusedBlock()
    const current = this.root.querySelector("#tempo-log")
    if (block && current && this.hasMetronome(block)) {
      const keep = (document.activeElement as HTMLElement | null)?.id
      current.replaceWith(this.tempoLogView(block))
      if (keep && !this.root.contains(document.activeElement)) document.getElementById(keep)?.focus()
    }
    const summary = this.root.querySelector("#practice-summary-tempos")
    if (summary && this.session) summary.replaceWith(this.summaryTempos())
  }

  private tempoFact(kind: "tempo_logged" | "tempo_deleted", entry: TempoEntry): Fact {
    const session = this.session!
    return {
      id: this.uuid(),
      kind,
      date: session.date,
      weekday: session.weekday,
      plan_id: session.planId,
      entry: {
        id: entry.id,
        exercise_id: entry.exercise_id,
        exercise_name: entry.exercise_name,
        bpm: entry.bpm,
        logged_at: entry.logged_at,
      },
    }
  }

  private logTempo(): void {
    const block = this.focusedBlock()
    if (!this.session || !block || !this.hasMetronome(block)) return
    if (!this.logGuard.accept()) return

    const entry = this.tempoLog.add({
      id: crypto.randomUUID(),
      exercise_id: block.exerciseId,
      exercise_name: block.exerciseName,
      bpm: this.metroBpm,
      logged_at: isoWithOffset(new Date(this.clock.now()), this.timeZone),
    })
    void this.outbox.enqueue(this.tempoFact("tempo_logged", entry)).catch(() => {})
    this.refreshTempoViews()
    this.status(t("practice.tempo_log.logged", {bpm: entry.bpm}))
  }

  private deleteTempo(id: string): void {
    const block = this.focusedBlock()
    if (!this.session || !block) return
    const ids = this.blockEntries(block).map(entry => entry.id)
    const index = ids.indexOf(id)
    const removed = this.tempoLog.remove(id)
    if (!removed) return

    const neighbour = ids[index + 1] ?? ids[index - 1]
    this.pendingFocus = neighbour ? `tempo-entry-delete-${neighbour}` : "tempo-log-add"
    this.refreshTempoViews()
    document.getElementById(this.pendingFocus)?.focus()
    this.pendingFocus = null
    this.status(t("practice.tempo_log.deleted", {bpm: removed.bpm}))

    const makeDelete = () => this.tempoFact("tempo_deleted", removed)
    const queued = this.outbox.withdraw ? this.outbox.withdraw(id, makeDelete) : this.outbox.enqueue(makeDelete())
    void queued.catch(() => {})
  }

  /** The summary's clean tempos of the session's date, oldest first (R-14). */
  private summaryTempos(): HTMLElement {
    const entries = this.tempoLog.ofDay(this.session!.date, this.timeZone)
    const wrap = el("div", {id: "practice-summary-tempos"})
    if (entries.length === 0) {
      wrap.append(el("p", {id: "practice-summary-no-tempos"}, t("practice.summary.no_tempos")))
      return wrap
    }
    wrap.append(el("p", {id: "practice-summary-tempos-count"}, tn("practice.summary.tempos", entries.length)))
    const list = el("ul", {id: "practice-summary-tempos-list"})
    for (const entry of entries) {
      const item = el("li", {}, `${entry.exercise_name} — ${entry.bpm} ${t("practice.metronome.bpm_unit")}`)
      if (entry.pending) {
        item.dataset.pending = "true"
        item.append(this.pendingText())
      }
      list.append(item)
    }
    wrap.append(list)
    return wrap
  }

  private onMetronomeClick(id: string, event: Event): void {
    if (id === "metronome-toggle") this.toggleMetronome()
    else if (id === "metronome-mute-video") this.toggleMuteVideo()
    else if (id === "metronome-tap") {
      // A pointer press is handled on pointerdown; this is the keyboard activation.
      if ((event as MouseEvent).detail === 0) this.tapTempo()
    } else if (id.startsWith("metronome-step-")) {
      const delta = STEPS.find(s => `metronome-step-${s.id}` === id)?.delta
      if (delta) this.stepTempo(delta)
    }
  }

  private onPointerDown = (event: Event) => {
    const target = (event.target as HTMLElement | null)?.closest("button")
    if (target?.id === "metronome-tap") this.tapTempo()
  }

  private onChange = (event: Event) => {
    const input = event.target as HTMLInputElement | null
    if (input?.name !== "metronome-signature") return
    const signature = input.value as Signature
    this.metronome.setSignature(signature)
    this.status(t("practice.metronome.signature_changed", {signature}))
    if (!this.metronome.on) {
      this.metroBeats = BEATS[signature]
      this.refreshMetronome()
    }
  }

  private toggleMetronome(): void {
    if (this.metronome.on) {
      this.leaveMetronome(true)
      this.status(t("practice.metronome.state_off"))
    } else {
      // The press is the gesture that lets the browser start the audio.
      this.metroBeats = BEATS[this.metronome.signature]
      void this.metronome.start()
      this.status(t("practice.metronome.state_on"))
    }
    this.refreshMetronome()
  }

  private stepTempo(delta: StepDelta): void {
    if (!canStep(this.metroBpm, delta)) return
    this.setTempo(step(this.metroBpm, delta))
  }

  private tapTempo(): void {
    const result = tap(this.tapState, performance.now())
    this.tapState = result.state
    if (result.bpm !== null) this.setTempo(result.bpm)
  }

  private setTempo(bpm: number): void {
    this.metroBpm = Math.min(Math.max(bpm, MIN_BPM), MAX_BPM)
    this.metronome.setBpm(this.metroBpm)
    this.refreshMetronome()
    if (this.tempoTimer) clearTimeout(this.tempoTimer)
    this.tempoTimer = setTimeout(() => {
      this.tempoTimer = null
      this.status(t("practice.metronome.tempo_changed", {bpm: this.metroBpm}))
    }, TEMPO_ANNOUNCE_MS)
  }

  private onBeat(beat: Beat): void {
    if (this.destroyed) return
    const probe = (window as unknown as {__metronomeProbe?: {paints: number[]; late: number[]}}).__metronomeProbe
    if (probe) {
      const now = performance.now()
      probe.paints.push(now)
      if (beat.heardAt !== undefined) probe.late.push(now - beat.heardAt)
    }
    this.metroBeat = beat.beat
    if (beat.beats !== this.metroBeats) {
      this.metroBeats = beat.beats
      this.refreshMetronome()
      return
    }
    const marks = this.root.querySelectorAll<HTMLElement>("#metronome-indicator .metronome-mark")
    marks.forEach((mark, i) => (i === beat.beat ? mark.setAttribute("data-current", "") : mark.removeAttribute("data-current")))
    const text = this.root.querySelector("#metronome-beat-text")
    if (text) text.textContent = t("practice.metronome.beat_of", {n: beat.beat + 1, m: beat.beats})
  }

  private onMetronomeSound(state: SoundState): void {
    this.root.dataset.metronomeSound = state
    if (state === "idle") this.metroBeat = null
    const message = this.root.querySelector("#metronome-sound-message")
    if (message) message.textContent = state === "blocked" ? t("practice.metronome.sound_blocked") : ""
  }

  /** Records scheduled clicks and indicator paints when compiled with the test routes (T025). */
  private setupProbe(): void {
    if (!this.root.hasAttribute("data-metronome-probe")) return
    const probe = {clicks: [] as number[], paints: [] as number[], late: [] as number[]}
    const byTime = new Map<number, number>()
    ;(window as unknown as {__metronomeProbe: typeof probe}).__metronomeProbe = probe
    const publish = () => (probe.clicks = [...byTime.values()])
    // One fixed audio-to-presentation offset, so output-timestamp estimation jitter does not
    // show up as click spacing error; paints are still compared on the presentation clock.
    let offset: number | null = null
    this.unsubscribeMetronome.push(
      this.metronome.onScheduled((time, perfMs) => {
        offset ??= perfMs - time * 1000
        byTime.set(time, offset + time * 1000)
        publish()
      }),
      this.metronome.onCancelled(time => (byTime.delete(time), publish())),
    )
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
      this.summaryTempos(),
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

/** "· not saved yet": the separator is joined here, not part of the translated text. */
function pendingMeta(): HTMLElement {
  return el("span", {class: "pending-meta"}, ` · ${t("offline.item_pending")}`)
}

function pendingMark(blockId: string): HTMLElement {
  const mark = el("span", {class: "practice-pending-mark pending-meta", "data-block-id": blockId}, t("offline.item_pending"))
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

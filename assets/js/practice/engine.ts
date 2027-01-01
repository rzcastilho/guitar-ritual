// The `PracticeEngine` hook (contracts/ui-practice-screen.md, practice-protocol.md § 1, R-02).
//
// Everything inside `#practice-engine` is drawn here from the `load` reply, with `textContent`
// only (R-16), and keeps working offline: starting, pausing and completing never wait for the
// server. Every state-changing action writes the local mirror and queues a fact in the outbox.

import type {PeaksLoader} from "../audio_player/waveform"
import {t, tn, currentLocale, onLanguageChanged} from "../i18n/catalog"
import {formatDayMonth, formatTempoRange} from "../i18n/format"
import {recordFeatureUse} from "../feature_use"
import {BACKOFF_SECONDS} from "../plan/sync"
import {LoadState} from "../states/load_state"
import {cardSkeleton, loadFailed} from "../states/skeleton"
import {currentOwnerId} from "../session_owner"
import {isoWithOffset, localDateFor, type LocalDate} from "../time_zone"
import type {AdapterFactory} from "../clip_player/controller"
import {PracticeAudio} from "./audio"
import {Chime, type SoundStatus} from "./chime"
import type {AudioAdapterFactory} from "../audio_player/controller"
import {Material} from "./material"
import {mountLogoAnimation, prefersReducedMotion, type Handle} from "../logo_animation"
import {Recorder} from "./recorder"
import {parseMaxKeptTakes} from "./recorder_model"
import {Tuner, type TunerString} from "./tuner"
import {ExplainedFlag} from "./tuner_explained"
import {NoteReader} from "./note_reader"
import {spellingFor} from "../music/theory"
import {BEATS, Metronome, type Beat, type Signature, type SoundState} from "./metronome"
import {readMuteVideo, readWithTimer, writeMuteVideo, writeWithTimer} from "./mute_preference"
import {
  prefillTrainer,
  programFor,
  stepAtBar,
  stepBpm,
  stepCount,
  validateTrainer,
  type TrainerDraft,
  type TrainerField,
  type TrainerMode,
  type TrainerSettings,
} from "./speed_trainer"
import {getOutbox} from "./outbox"
import {closeExplanation, isLocked, openExplanation, parseLockedTools, CONTROL_CAPABILITY, type Capability} from "../pro_tools"
import {engineIO, liveViewHost, type LiveViewHost, type PracticeHost, type PushEventHook} from "./host"
import {
  adjacentBlock,
  blockStatus,
  displayStatus,
  completeBlock,
  createSession,
  sessionKey,
  sessionPlanIds,
  durationMs,
  entryOf,
  findBlock,
  markCounted,
  mergeState,
  overlayState,
  nextPending,
  pendingCompletion,
  restartBlock,
  restoreCheckpoint,
  screenWakeWanted,
  selectBlock,
  setRemaining,
  toPracticeBlock,
  toTempoEntries,
  toolWells,
  type ServerTempoEntry,
  viewOf,
  type Completion,
  type PlanGroup,
  type PracticeBlock,
  type SavedState,
  type ServerBlock,
  type Session,
} from "./session"
import type {OutboxEvent} from "./outbox"
import {SaveIndicator} from "../states/save_indicator"
import {sharedStore, takeUnavailableNotice, type DayStateRecord, type Fact, type FactKind, type FactState, type PracticeStore} from "./store"
import {LogGuard, TempoLog, openingTempo, type Opening, type TempoEntry} from "./tempo_log"
import {forgetSession, remember, remembered} from "./variation_memory"
import {MAX_BPM, MIN_BPM, canStep, clampBpm, step, tap, type StepDelta, type TapState} from "./tempo"
import {
  STEPS,
  type BuiltTool,
  fillZeroNotice,
  renderBlockItem,
  renderHeader,
  renderMetronomePanel,
  renderTempoInput,
  paintTempo,
  trainerFraction,
  type TrainerRunView,
  renderToolsColumn,
  renderRecorderPanel,
  renderTunerPanel,
  paintTunerReading,
  renderNoteReaderPanel,
  paintNoteReaderReading,
  paintNoteReaderTrail,
  renderTempoLog,
  renderPlanGroup,
  renderSummary,
  renderTimerCard,
} from "./render"
import {projectStreak, renderStreak, type StreakSnapshot} from "./streak"
import {REFRESH_MS, SYSTEM_CLOCK, Timer, formatClock, type Clock} from "./timer"
import {ScreenWake} from "./wake_lock"

export type LoadReply =
  | {status: "no_plan"}
  | {status: "invalid" | "retry"; message?: string}
  | {
      status: "ok"
      plan_id: string | null
      plans?: PlanGroup[]
      today_weekday: number
      rest_day: boolean
      day_counts?: Record<string, number>
      practiced_weekday: number | null
      blocks: ServerBlock[]
      state?: SavedState | null
      tempo_entries?: ServerTempoEntry[] | null
      /** The week streak snapshot (062); `null` when the server could not compute it. */
      streak?: StreakSnapshot | null
    }

/** Reply of `load_day` (practice-protocol.md § 1): the rest-day choice. */
export type DayReply =
  | {status: "no_plan"}
  | {status: "empty" | "invalid" | "retry"; message?: string}
  | {status: "ok"; plan_id: string | null; plans?: PlanGroup[]; practiced_weekday: number; blocks: ServerBlock[]; state?: SavedState | null; tempo_entries?: ServerTempoEntry[] | null}

export type EngineIO = {
  push: (event: string, payload: object, onReply: (reply: LoadReply & DayReply) => void) => void
}

export type EngineDeps = {
  store: PracticeStore
  /** The plan comes from the kept week, not the server (065): media show a notice while offline. */
  keptPlan?: boolean
  /** The "Plan from …" line of a kept plan (065, FR-014); absent on the live plan. */
  planFrom?: () => string | undefined
  /** Kept takes allowed per exercise on this device (068): `Infinity` or absent means no limit. */
  maxKeptTakes?: number
  /** The Pro tools this account lacks (069), read once at mount; absent means nothing is locked. */
  lockedTools?: ReadonlySet<Capability>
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
  /** The tuner; tests inject one with a fake microphone. */
  tuner?: Tuner
  /** Note Reader; tests inject one with a fake microphone. */
  noteReader?: NoteReader
  /** The recorder; tests inject one with a fake capture and store. */
  recorder?: Recorder
  clock?: Clock
  timeZone?: string
  ownerId?: () => string | null
  uuid?: () => string
  /** Whether the device is connected; choosing another day needs it. */
  online?: () => boolean
  /** Platform player behind the clip section; tests inject a simulated one. */
  clipAdapter?: AdapterFactory
  audioAdapter?: AudioAdapterFactory
  /** Peaks loader of the audio waveform; tests pass `false` (progress bar only). */
  waveform?: PeaksLoader | false
}

type Frame = {
  layout: HTMLElement
  header: HTMLElement
  summary: HTMLElement
  focus: HTMLElement
  /** The persistent `ol#practice-blocks`; only its items are redrawn. */
  blocks: HTMLElement
  log: HTMLElement
  tools: HTMLElement
}

/** sessionStorage prefix of the session-end mark (026): one entry per practice day and plan. */
export const SUMMARY_MARK_KEY_PREFIX = "fretmonk:summary-mark:"

/** True the first time `key` is claimed in this browser session. Without storage, the engine's
 *  own memory is the only guard. */
function claimOnce(key: string): boolean {
  try {
    if (window.sessionStorage.getItem(key)) return false
    window.sessionStorage.setItem(key, "1")
  } catch {
    // Storage unavailable: play it, at most once per engine.
  }
  return true
}

export type ViewState = "loading" | "rest" | "session" | "summary" | "no_plan"

/** How long a fact stays unsent before "pending" is announced (ms). */
const PENDING_ANNOUNCE_MS = 3000

/** Delay before a tempo change by step or tap is announced (ms). */
const TEMPO_ANNOUNCE_MS = 500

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
  /** A block was picked from the list while the summary showed: the timer card replaces it. */
  private summaryDismissed = false
  private summaryMark: {key: string; el: HTMLElement; handle: Handle} | null = null
  /** The last week streak snapshot of the server (062); `null` until one arrives or is read from the device. */
  private streakSnapshot: StreakSnapshot | null = null
  /** Dates of the `session_completed` facts still in the outbox, for the summary's projection. */
  private streakDates: string[] = []
  private zeroAnnounced = false
  private destroyed = false
  /** Keeps the screen on while practising (064); driven only by render, never by a timer or the outbox. */
  private readonly wake = new ScreenWake()
  private pendingCount = 0
  private pendingBlockIds = new Set<string>()
  private held = false
  private hadPending = false
  private announceTimer: ReturnType<typeof setTimeout> | null = null
  private unsubscribe: (() => void) | null = null
  private unsubscribeLanguage: (() => void) | null = null
  // The tempo log redraws its section, so the indicator is re-attached to each new container.
  private tempoIndicator = new SaveIndicator({retryId: "tempo-log-save-retry", onRetry: () => this.outbox.retryNow?.()})
  private tempoSent = false
  private frame: Frame | null = null
  private metroFocus: string | null = null
  private metroBpm = 100
  private muteVideo = false
  /** Starting the block timer starts the metronome, pausing it stops the clicks (#122). */
  private withTimer = false
  /** A vertical drag on the tempo numeral: where it began; `moved` keeps the click from opening the field. */
  private tempoDrag: {pointerId: number; y: number; bpm: number; moved: boolean} | null = null
  private tempoDragged = false
  /** The bar the trainer plays, for the countdown to its next step. */
  private trainerBar = 0
  /** Alternates the downbeat pulse between two identical animations, so each bar restarts it. */
  private downbeatFlip = false
  /** Shows the narrow-screen mini bar while the metronome's controls are scrolled out of view. */
  private metroObserver: IntersectionObserver | null = null
  private mediaPlaying = false
  private metroOpening: Opening | null = null
  /** The tablature the focused block shows; kept for the session by `variation_memory` (049). */
  private variationIndex = 0
  private tempoLog = new TempoLog()
  private readonly logGuard = new LogGuard()
  private metroBeat: number | null = null
  private metroBeats = 4
  private tapState: TapState = {times: []}
  /** Speed trainer (052): every page load opens in Fixed, the draft keeps what the player typed. */
  private trainerMode: TrainerMode = "fixed"
  /** The Pro tools this account lacks (069): fixed for the life of the session (FR-017). */
  private readonly locked: ReadonlySet<Capability>
  private trainerDraft: TrainerDraft = prefillTrainer(null, null)
  /** Exists only while a run plays: the settings snapshot and the step last shown. */
  private trainerRun: {settings: TrainerSettings; shownIndex: number; phase: "climbing" | "holding" | "finished"} | null = null
  private tempoTimer: ReturnType<typeof setTimeout> | null = null
  private unsubscribeMetronome: (() => void)[] = []

  private readonly store: PracticeStore
  private readonly outbox: EngineDeps["outbox"]
  /** The plan comes from the kept week (065). */
  private readonly keptPlan: boolean
  private readonly planFrom: (() => string | undefined) | undefined
  /** The refusal of a fact (`422`) is told once per engine (FR-022). */
  private refusalShown = false
  private readonly chime: Chime
  private readonly metronome: Metronome
  private readonly tuner: Tuner
  private readonly noteReader: NoteReader
  private readonly recorder: Recorder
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
    this.keptPlan = deps.keptPlan ?? false
    this.planFrom = deps.planFrom
    this.online = deps.online ?? (() => typeof navigator === "undefined" || navigator.onLine !== false)
    this.material = new Material({
      adapter: deps.clipAdapter,
      audioAdapter: deps.audioAdapter,
      waveform: deps.waveform,
      clock: this.clock,
      online: this.online,
      keptPlan: deps.keptPlan,
      lockedTools: deps.lockedTools,
    })
    const audio = deps.audio ?? new PracticeAudio()
    this.chime = deps.chime ?? new Chime({audio})
    this.metronome = deps.metronome ?? new Metronome({audio})
    this.metroBeats = BEATS[this.metronome.signature]
    this.unsubscribeMetronome = [
      this.metronome.onBeat(beat => this.onBeat(beat)),
      this.metronome.onSoundState(state => this.onMetronomeSound(state)),
      this.metronome.onEnd(() => this.finishTrainer()),
    ]
    // One "explanation seen" flag for both microphone tools (research R-08).
    const explained = new ExplainedFlag()
    this.tuner = deps.tuner ?? new Tuner({explained})
    this.locked = deps.lockedTools ?? new Set()
    this.recorder = deps.recorder ?? new Recorder({explained, maxKeptTakes: deps.maxKeptTakes})
    this.noteReader = deps.noteReader ?? new NoteReader({explained})
    this.unsubscribeMetronome.push(
      this.tuner.onChange(() => this.refreshTuner()),
      this.tuner.onReading(() => this.paintTuner()),
      this.recorder.onChange(() => this.refreshRecorder()),
      this.noteReader.onChange(() => this.refreshNoteReader()),
      this.noteReader.onReading(() => this.paintNoteReader()),
    )
    this.muteVideo = readMuteVideo(this.ownerId())
    this.withTimer = readWithTimer(this.ownerId())
    this.unsubscribeMetronome.push(
      this.material.onVariation((blockId, index) => this.selectVariation(blockId, index)),
      this.material.onPlayback(playing => {
        this.mediaPlaying = playing
        this.applyMediaMute()
        this.syncAmbient()
      }),
    )
    this.root.dataset.metronome = "off"
    this.root.dataset.metronomeMode = this.trainerMode
    this.root.dataset.trainer = "idle"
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
    this.root.addEventListener("focusout", this.onFocusOut)
    this.root.addEventListener("keydown", this.onKeyDown)
    this.root.addEventListener("change", this.onChange)
    this.root.addEventListener("input", this.onInput)
    this.root.addEventListener("wheel", this.onWheel, {passive: false})
    this.root.addEventListener("pointermove", this.onPointerMove)
    this.root.addEventListener("pointerup", this.onPointerUp)
    this.root.addEventListener("pointercancel", this.onPointerUp)
    document.addEventListener("keydown", this.onShortcut)
    document.addEventListener("visibilitychange", this.onVisibility)
    window.addEventListener("pageshow", this.onWake)
    window.addEventListener("focus", this.onWake)
    window.addEventListener("pagehide", this.onPageHide)
    window.addEventListener("online", this.onConnectivity)
    window.addEventListener("offline", this.onConnectivity)
    this.unsubscribeLanguage = onLanguageChanged(() => this.relabel())
    this.renderLoading()
  }

  /** Redraws the catalog text from the current model; no state, timer or outbox is touched. */
  private relabel(): void {
    if (this.destroyed) return
    // A Pro explanation open in a panel that is rebuilt opens again on its control, in the new language (069).
    const well = document.getElementById("pro-explanation")
    const explained = well && this.root.contains(well) ? well.dataset.capability : undefined
    if (this.view === "rest" && !this.session) this.renderRest()
    else if (this.session && (this.view === "session" || this.view === "summary")) this.render()
    if (explained) this.reopenExplanation(explained)
  }

  private reopenExplanation(cap: string): void {
    const selector =
      cap === CONTROL_CAPABILITY["note-reader"]
        ? "#note-reader-allow, #note-reader-start, #note-reader-retry"
        : cap === CONTROL_CAPABILITY["metronome-mode"]
          ? "#metronome-mode-trainer"
          : null
    const control = selector ? this.root.querySelector<HTMLElement>(selector) : null
    if (control?.hasAttribute("data-pro-locked") && !document.getElementById("pro-explanation")) openExplanation(control, cap)
  }

  /** The session's date, fixed here and never recomputed (FR-012, R-03). */
  begin(): void {
    this.day = localDateFor(new Date(this.clock.now()), this.timeZone)
    this.showPlanFrom()
    void this.store.deleteOtherDates(this.day.date).catch(() => {})
    void this.unavailableNotice()
      .then(show => show && this.alert(t("practice.storage.unavailable")))
      .catch(() => {})
    this.load()
  }

  /** The age of the kept plan, as a static line just above the screen; the live plan has none (065). */
  private showPlanFrom(): void {
    const text = this.keptPlan ? this.planFrom?.() : undefined
    if (!text) return
    const line = el("p", {id: "practice-plan-from", class: "practice-plan-from"}, text)
    this.root.before(line)
  }

  destroy(): void {
    this.destroyed = true
    this.stopTicking()
    this.chime.cancel()
    this.unsubscribe?.()
    this.unsubscribeLanguage?.()
    this.tempoIndicator.destroy()
    this.loadState.destroy()
    if (this.announceTimer) clearTimeout(this.announceTimer)
    if (this.retryTimer) clearTimeout(this.retryTimer)
    this.root.removeEventListener("click", this.onClick)
    this.root.removeEventListener("pointerdown", this.onPointerDown)
    this.root.removeEventListener("focusout", this.onFocusOut)
    this.root.removeEventListener("keydown", this.onKeyDown)
    this.root.removeEventListener("change", this.onChange)
    this.root.removeEventListener("input", this.onInput)
    this.root.removeEventListener("wheel", this.onWheel)
    this.root.removeEventListener("pointermove", this.onPointerMove)
    this.root.removeEventListener("pointerup", this.onPointerUp)
    this.root.removeEventListener("pointercancel", this.onPointerUp)
    document.removeEventListener("keydown", this.onShortcut)
    this.wake.destroy()
    this.metroObserver?.disconnect()
    this.metronome.destroy()
    this.tuner.destroy()
    this.noteReader.destroy()
    this.recorder.destroy()
    for (const off of this.unsubscribeMetronome) off()
    if (this.tempoTimer) clearTimeout(this.tempoTimer)
    document.removeEventListener("visibilitychange", this.onVisibility)
    window.removeEventListener("pageshow", this.onWake)
    window.removeEventListener("focus", this.onWake)
    window.removeEventListener("pagehide", this.onPageHide)
    window.removeEventListener("online", this.onConnectivity)
    window.removeEventListener("offline", this.onConnectivity)
    this.material.destroy()
    this.summaryMark?.handle.destroy()
  }

  /** A block's timer runs, or the metronome, tuner, note reader or recorder is on: nothing may be swapped under it. */
  busy(): boolean {
    return !!(this.timer?.running || this.metronome.active || this.tuner.active || this.noteReader.active || this.recorder.active)
  }

  /**
   * The host's plan changed (065, R-06): shows it in place once nothing is running. The day keeps
   * its own date and the saved progress, so a finished session is not reopened; no reload happens.
   */
  async replacePlan(): Promise<void> {
    if (this.destroyed || !this.day || this.busy()) return
    await this.persistLocal()
    if (this.destroyed || this.busy()) return
    document.getElementById("practice-plan-from")?.remove()
    this.status(t("practice.offline.plan_updated"))
    this.load()
  }

  /** The socket came back: pending facts are resent; the date is not recomputed. */
  reconnected(): void {
    // A rejoin re-applies the server's markup to the root; the view the engine shows stays.
    this.root.dataset.view = this.view
    this.outbox.retryNow?.()
    if (this.summaryShowing()) this.askStreak()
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
        this.adoptStreak(reply.streak)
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
    if (reply.blocks.length === 0) {
      this.showRest()
      return
    }
    this.openBlocks(reply.practiced_weekday ?? day.weekday, reply)
  }

  private openBlocks(
    weekday: number,
    reply: {plan_id: string | null; plans?: PlanGroup[]; blocks: ServerBlock[]; state?: SavedState | null; tempo_entries?: ServerTempoEntry[] | null},
  ): void {
    if ((reply.plans ?? []).length > 1) recordFeatureUse("multiple_active_plans")
    const fresh = createSession({
      date: this.day!.date,
      weekday,
      planId: reply.plan_id,
      plans: reply.plans ?? [],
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
    this.wake.want(false)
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
   * Lays the newer of the device mirror and the server state, over the older one's block entries (R-05), over today's blocks (R-11), then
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

    const chosen = overlayState(local, server)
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

  ///// Week streak (062)

  /** Keeps the snapshot of a `load`/`streak` reply on the device; without one, the stored snapshot stays in use. */
  private adoptStreak(snapshot: StreakSnapshot | null | undefined): void {
    const owner = this.ownerId()
    if (snapshot) {
      this.streakSnapshot = snapshot
      if (owner) void this.store.putStreak(owner, snapshot).catch(() => {})
      return
    }
    if (!owner || this.streakSnapshot) return
    void this.store
      .getStreak(owner)
      .then(stored => {
        if (this.destroyed || !stored || this.streakSnapshot) return
        this.streakSnapshot = stored
        this.redrawStreak()
      })
      .catch(() => {})
  }

  /** Dates of the owner's `session_completed` facts not yet confirmed (research R-07). */
  private async pendingSessionDates(owner: string | null): Promise<string[]> {
    if (!owner) return []
    try {
      const rows = await this.store.listFacts()
      return rows.filter(row => row.owner_id === owner && row.fact.kind === "session_completed").map(row => row.fact.date)
    } catch {
      return []
    }
  }

  private streakView(): HTMLElement {
    const date = this.session?.date ?? this.day?.date ?? ""
    return renderStreak(projectStreak(this.streakSnapshot, date, this.streakDates), "compact")
  }

  /** Redraws the summary's streak in place: no focus move, no announcement (FR-023). */
  private redrawStreak(): void {
    const current = this.root.querySelector("#practice-summary-streak")
    if (current && this.session) current.replaceWith(this.streakView())
  }

  /** Re-reads the pending sessions of the device and redraws the projection. */
  private async refreshStreak(): Promise<void> {
    this.streakDates = await this.pendingSessionDates(this.ownerId())
    if (!this.destroyed) this.redrawStreak()
  }

  /** Asks the server for the confirmed figures; a `retry`, `invalid` or lost reply keeps the projection silently. */
  private askStreak(): void {
    const session = this.session
    if (!session || this.destroyed || !this.online()) return
    try {
      this.io.push("streak", {date: session.date}, reply => {
        if (this.destroyed || reply.status !== "ok" || !reply.streak) return
        this.adoptStreak(reply.streak)
        this.redrawStreak()
      })
    } catch {
      // The projection stays on screen.
    }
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
    this.stopLinkedMetronome()
    this.stopTicking()
    this.syncFocus()
    this.emit("day_state")
    this.render()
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
    // The tempo numeral is a spin button, not a button: a click (not the end of a drag) types it.
    if ((event.target as HTMLElement | null)?.closest("#metronome-bpm-edit")) {
      if (!this.tempoDragged) this.openTempoInput()
      this.tempoDragged = false
      return
    }
    if (this.onProModeClick(event)) return
    const target = (event.target as HTMLElement | null)?.closest("button")
    if (!target) return
    if (target.getAttribute("aria-disabled") === "true") return

    const id = target.id
    if (this.session && this.onRecordingRowClick(target)) return
    if (id.startsWith("practice-rest-day-")) {
      this.chooseDay(Number(id.slice("practice-rest-day-".length)))
      return
    }
    if (!this.session) return
    if (id.startsWith("metronome-")) {
      this.onMetronomeClick(id, event)
      return
    }
    if (id.startsWith("tuner-")) {
      this.onTunerClick(id)
      return
    }
    if (id.startsWith("note-reader-")) {
      this.onNoteReaderClick(id)
      return
    }
    if (id.startsWith("recorder-")) {
      this.onRecorderClick(id)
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
    else if (id === "practice-prev" || id === "practice-next") this.selectAdjacent(id === "practice-next" ? "next" : "prev")
    else if (id.startsWith("practice-block-")) this.select(id.slice("practice-block-".length))
    else if (id === "practice-start") this.startTimer()
    else if (id === "practice-pause") this.pauseTimer()
    else if (id === "practice-restart" || id === "practice-zero-restart") this.restart()
    else if (id === "practice-complete" || id === "practice-zero-complete") this.complete()
  }

  private selectAdjacent(direction: "prev" | "next"): void {
    const session = this.session
    const neighbour = session && adjacentBlock(session, session.focusBlockId, direction)
    if (neighbour) this.select(neighbour.id, direction)
  }

  /** `via`: the transport button that was used; it keeps focus while it is still enabled. */
  private select(id: string, via?: "prev" | "next"): void {
    const session = this.session
    if (!session) return
    if (id === session.focusBlockId) {
      if (this.summaryShowing()) {
        this.summaryDismissed = true
        this.pendingFocus = "practice-focus-heading"
        this.render()
      }
      return
    }
    this.chime.cancel()
    this.pause()
    if (this.summaryShowing()) this.summaryDismissed = true
    this.session = selectBlock(session, id)
    this.timer = this.timerFor(id)
    this.zeroAnnounced = false
    this.pendingFocus = via && adjacentBlock(this.session, id, via) ? `practice-${via}` : "practice-focus-heading"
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
    // "Start with the timer": the same press starts the clicks (or the speed trainer).
    const block = findBlock(session, session.focusBlockId)
    if (this.withTimer && block && this.hasMetronome(block) && !this.metronome.on) this.toggleMetronome()
    this.emit("day_state")
    this.pendingFocus = "practice-pause"
    this.render()
    this.status(t("practice.status.started", {time: formatClock(timer.remaining())}))
  }

  private pauseTimer(): void {
    if (!this.timer) return
    this.chime.cancel()
    this.pause()
    this.stopLinkedMetronome()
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
    this.zeroAnnounced = false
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
    this.zeroAnnounced = false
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
      plan_id: blockId ? (findBlock(session, blockId)?.planId ?? session.planId) : session.planId,
      state: this.stateSnapshot(),
      ...(blockId ? {block_id: blockId} : {}),
    }
    void this.persistLocal()
    this.keepFact(fact)
  }

  /** Queues `fact`; offline with a store that only lives in memory, says it may not survive (FR-023, R-11). */
  private keepFact(fact: Fact): void {
    if (!this.store.persistent && !this.online()) this.alert(t("practice.offline.not_kept"))
    void this.outbox.enqueue(fact).catch(() => {})
  }

  private enqueueCompletion(completion: Completion): void {
    const session = this.session
    if (!session) return
    this.keepFact({
      id: this.uuid(),
      kind: "session_completed",
      date: session.date,
      weekday: session.weekday,
      plan_id: completion.plan_id,
      session_id: completion.session_id,
      blocks: completion.blocks,
    })
  }

  ///// Pending markers

  private onOutbox(event: OutboxEvent): void {
    if (this.destroyed) return
    if (event.type === "rejected") {
      // A fact refused for good is told once, however many follow it (FR-022).
      if (this.refusalShown) return
      this.refusalShown = true
      this.alert(t(this.keptPlan ? "practice.offline.refused" : "practice.fact.rejected"))
      return
    }
    if (event.type === "sending" || event.type === "outcome") {
      this.onTempoActivity(event)
      if (event.type === "outcome" && event.outcome === "sent" && event.fact.kind === "session_completed") {
        void this.refreshStreak()
        if (this.summaryShowing()) this.askStreak()
      }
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
      // Offline, the banner shows the count; the offline shell has none, so its tag shows it (065).
      sync.hidden = this.pendingCount === 0 || (!this.online() && !this.keptPlan)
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
    else {
      // Another tab may have kept or deleted recordings meanwhile (US3).
      this.recorder.refresh()
      this.onWake()
    }
  }

  private onWake = () => {
    this.tick()
    // A page restored from the back/forward cache lost its lock at pagehide.
    if (this.session && !this.destroyed) this.wake.want(screenWakeWanted(this.session, this.timer?.running ?? false))
  }

  // The tag moves between the header (online) and the banner (offline).
  private onConnectivity = () => {
    if (!this.destroyed) this.updateSync()
  }

  // Leaving the page stops the video; hiding the tab does not (a clip may play alongside).
  private onPageHide = () => {
    this.wake.want(false)
    this.material.pause()
    this.tuner.stop()
    this.noteReader.stop()
    this.recorder.pageHidden()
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
    const log = slot("practice-log-slot")

    const blocks = el("ol", {id: "practice-blocks", class: "practice-blocks"})
    const blocksColumn = el("section", {
      id: "practice-blocks-column",
      class: "practice-blocks-column",
      "aria-labelledby": "practice-blocks-heading",
    })
    blocksColumn.append(el("h2", {id: "practice-blocks-heading", class: "sr-only"}, t("practice.blocks.heading")), blocks)

    // The tools sit under the timer, in the full-width main column (#52): the metronome is in
    // reach on narrow screens and the fretboard gets the width it needs.
    const tools = el("section", {id: "practice-tools-column", class: "practice-tools-column"})
    tools.hidden = true

    const main = el("div", {id: "practice-main", class: "practice-main"})
    main.append(summary, focus, tools, this.material.el, log)

    const layout = el("div", {class: "practice-layout"})
    layout.append(blocksColumn, main)
    this.root.replaceChildren(header, layout)
    this.frame = {layout, header, summary, focus, blocks, log, tools}
    return this.frame
  }

  private renderLoading(): void {
    this.setView("loading")
    this.wake.want(false)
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
      const button = el("button", {type: "button", id: `practice-rest-day-${weekday}`, class: "secondary-button practice-rest-day"})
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

  private summaryShowing(): boolean {
    return !!this.session && viewOf(this.session) === "summary" && !this.summaryDismissed
  }

  private render(): void {
    const session = this.session
    if (!session) return
    // A redraw is a block change or the end of the session: the explanation of a Pro tool goes with it (069, FR-003).
    closeExplanation()
    if (viewOf(session) !== "summary") this.summaryDismissed = false
    const keep = this.pendingFocus ?? (document.activeElement as HTMLElement | null)?.id ?? null
    this.pendingFocus = null
    this.setView(viewOf(session))

    // The summary ends the recording; the take stays held until the page is left (research R-12).
    if (this.summaryShowing()) {
      this.recorder.stop()
      this.noteReader.stop()
      for (const planId of sessionPlanIds(session)) forgetSession(planId, session.date)
    }
    this.syncMetronomeFocus()
    const frame = this.ensureFrame()
    const blocksHeading = frame.layout.querySelector("#practice-blocks-heading")
    if (blocksHeading) blocksHeading.textContent = t("practice.blocks.heading")
    frame.header.replaceChildren(this.headerView())
    frame.summary.replaceChildren(...(this.summaryShowing() ? [this.summaryView()] : []))
    frame.focus.replaceChildren(...this.focusView())
    this.renderTools()
    this.observeMetronome()
    frame.log.replaceChildren(...this.logView())
    for (const slot of [frame.summary, frame.focus, frame.log]) slot.hidden = slot.childElementCount === 0
    this.announceZero()
    frame.blocks.replaceChildren(...this.listItems())
    this.material.focus(
      !this.summaryShowing() ? findBlock(session, session.focusBlockId) : undefined,
      this.variationIndex,
    )
    if (keep) document.getElementById(keep)?.focus()
    this.updateLive()
    this.wake.want(screenWakeWanted(session, this.timer?.running ?? false))
  }

  private headerView(): HTMLElement {
    const session = this.session!
    const header = renderHeader(session)
    if (this.restDay) {
      const practicing = el("p", {class: "practice-practicing"})
      practicing.append(
        el("span", {id: "practice-practicing"}, t("practice.header.practicing", {day: weekdayName(session.weekday)})),
        el("button", {type: "button", id: "practice-choose-day", class: "secondary-button"}, t("practice.rest.choose_day")),
      )
      header.querySelector("#practice-meta")!.after(practicing)
    }
    // The meta line is the page header's subtitle (R-08): it moves into the server slot, so the
    // 6-point gap under the title applies. Without the slot it stays in the header row.
    const metaSlot = document.getElementById("practice-meta-slot")
    const meta = header.querySelector("#practice-meta")
    if (metaSlot && meta) metaSlot.replaceChildren(meta)
    const sync = el("p", {id: "practice-sync", class: "practice-sync tag offline-pending"})
    sync.hidden = true
    sync.append(el("span", {class: "practice-sync-text"}))
    const signIn = el("p", {id: "practice-sign-in", class: "practice-notice"}, `${t("practice.fact.sign_in")} `)
    signIn.hidden = true
    signIn.append(el("a", {id: "practice-sign-in-link", href: "/sign-in", class: "practice-link"}, t("practice.fact.sign_in_link")))
    header.append(sync, signIn)
    return header
  }

  private listItems(): HTMLElement[] {
    const session = this.session!
    const items = session.blocks.map((block, index) => {
      const status = blockStatus(session, block.id)
      const focused = session.focusBlockId === block.id
      return renderBlockItem(block, status, {
        number: index + 1,
        focused,
        display: displayStatus(session, block.id),
        remaining: this.remainingLabel(block),
        pending: this.pendingBlockIds.has(block.id),
      })
    })
    // One plan: the flat list of today. Two or more: a labelled group per plan (R-11).
    if (session.plans.length < 2) return items
    return session.plans.map(plan =>
      renderPlanGroup(
        plan,
        items.filter((_, index) => session.blocks[index]?.planId === plan.id),
      ),
    )
  }

  private focusView(): HTMLElement[] {
    const session = this.session!
    if (this.summaryShowing()) return []
    const card = renderTimerCard(session, {running: this.timer?.running ?? false, zeroFilled: this.zeroAnnounced})
    return [card]
  }

  /** The tempo log card sits under the material, only for a block that shows the metronome. */
  private logView(): HTMLElement[] {
    const session = this.session!
    if (this.summaryShowing()) return []
    const block = findBlock(session, session.focusBlockId)
    return block && this.hasMetronome(block) ? [this.tempoLogView(block)] : []
  }

  /** The zero notice is inserted empty and filled on the next frame, so it is announced once. */
  private announceZero(): void {
    if (this.zeroAnnounced || !document.getElementById("practice-zero")) return
    this.zeroAnnounced = true
    requestAnimationFrame(() => {
      const notice = document.getElementById("practice-zero")
      if (notice) fillZeroNotice(notice)
    })
  }

  /** The tools column: a well per built tool of the block, or the no-tools sentence. */
  private toolsView(block: PracticeBlock): HTMLElement {
    // The recorder files takes under the account and the exercise, so it needs an owner too.
    const tools: BuiltTool[] = toolWells(block).filter(
      (tool): tool is BuiltTool => tool !== "recorder" || this.ownerId() !== null,
    )
    const panels: Partial<Record<BuiltTool, HTMLElement>> = {}
    if (tools.includes("metronome")) panels.metronome = this.metronomeView()
    if (tools.includes("tuner")) panels.tuner = renderTunerPanel(this.tuner.viewState())
    if (tools.includes("recorder")) panels.recorder = renderRecorderPanel(this.recorder.viewState())
    if (tools.includes("note_reader")) panels.note_reader = renderNoteReaderPanel(this.noteReader.viewState(), this.locked)
    return renderToolsColumn({tools, panels, hasClips: block.clips.length > 0})
  }

  private renderTools(): void {
    const session = this.session!
    const column = this.frame!.tools
    if (this.summaryShowing()) {
      column.hidden = true
      column.replaceChildren()
      return
    }
    const block = findBlock(session, session.focusBlockId)!
    column.hidden = false
    column.replaceChildren(this.toolsView(block))
  }

  ///// Tuner (043)

  private onTunerClick(id: string): void {
    // The microphone is the tuner's from here: a recording in progress stops into review first, and Note Reader stops.
    if (id === "tuner-allow" || id === "tuner-start" || id === "tuner-retry") {
      this.recorder.interrupt()
      this.noteReader.stop()
    }
    if (id === "tuner-allow") {
      this.pendingFocus = "tuner-stop"
      this.tuner.allow()
    }
    else if (id === "tuner-start") this.tuner.start()
    else if (id === "tuner-retry") {
      this.pendingFocus = "tuner-stop"
      this.tuner.start()
    }
    else if (/^tuner-string-[1-6]$/.test(id)) {
      this.pendingFocus = id
      this.tuner.chooseString(Number(id.slice("tuner-string-".length)) as TunerString)
    }
    else if (id === "tuner-stop") {
      this.pendingFocus = "tuner-start"
      this.tuner.stop()
    }
  }

  /** The phase, string, notice or ambient state changed: redraw the panel, keeping the focused control. */
  private refreshTuner(): void {
    if (this.destroyed) return
    const current = this.root.querySelector("#tuner")
    if (!current) return
    const keep = this.pendingFocus ?? (document.activeElement as HTMLElement | null)?.id ?? null
    this.pendingFocus = null
    const state = this.tuner.viewState()
    current.replaceWith(renderTunerPanel(state))
    if (state.phase === "error") document.getElementById("tuner-retry")?.focus()
    else if (keep && !this.root.contains(document.activeElement)) document.getElementById(keep)?.focus()
  }

  ///// Note Reader (101)

  private onNoteReaderClick(id: string): void {
    // Locked (069): start, allow and retry explain the tool; no microphone is requested and nothing else stops.
    if (isLocked(this.locked, CONTROL_CAPABILITY["note-reader"]) && (id === "note-reader-allow" || id === "note-reader-start" || id === "note-reader-retry")) {
      const button = document.getElementById(id)
      if (button) openExplanation(button, CONTROL_CAPABILITY["note-reader"])
      return
    }
    // The microphone is Note Reader's from here: the tuner stops and a recording stops into review first (FR-012).
    if (id === "note-reader-allow" || id === "note-reader-start" || id === "note-reader-retry") {
      this.tuner.stop()
      this.recorder.interrupt()
    }
    if (id === "note-reader-allow") {
      // Marking the shared flag redraws the tuner and recorder panels first, and that redraw would consume a
      // pending focus: the Stop button is already in the page once allow() returns, so it takes the focus here.
      this.noteReader.allow()
      document.getElementById("note-reader-stop")?.focus()
    }
    else if (id === "note-reader-start" || id === "note-reader-retry") {
      this.pendingFocus = "note-reader-stop"
      this.noteReader.start()
    }
    else if (id === "note-reader-stop") {
      this.pendingFocus = "note-reader-start"
      this.noteReader.stop()
    }
  }

  /** The phase or the spelling changed: redraw the panel, keeping the focused control. */
  private refreshNoteReader(): void {
    if (this.destroyed) return
    const current = this.root.querySelector<HTMLElement>("#note-reader")
    if (!current) return
    const state = this.noteReader.viewState()
    // Same phase and notices: only the trail, the announcement and the reading changed. They are written in place, so the
    // polite live region keeps its node and a new stable note is spoken.
    const ambientShown = current.querySelector("#note-reader-ambient") !== null
    if (current.dataset.phase === state.phase && ambientShown === (state.phase === "listening" && state.ambient)) {
      paintNoteReaderTrail(current, state)
      paintNoteReaderReading(current, state.reading, state)
      return
    }
    const keep = this.pendingFocus ?? (document.activeElement as HTMLElement | null)?.id ?? null
    this.pendingFocus = null
    current.replaceWith(renderNoteReaderPanel(state, this.locked))
    // A new error moves focus to Try again.
    if (state.phase === "error") document.getElementById("note-reader-retry")?.focus()
    else if (keep && !this.root.contains(document.activeElement)) document.getElementById(keep)?.focus()
  }

  /** One reading per animation frame: only the changing nodes are written. */
  private paintNoteReader(): void {
    if (this.destroyed) return
    const state = this.noteReader.viewState()
    paintNoteReaderReading(this.root, state.reading, state)
  }

  ///// Recorder (044)

  private onRecorderClick(id: string): void {
    if (id === "recorder-allow") {
      this.pendingFocus = "recorder-stop"
      this.startRecording(true)
    } else if (id === "recorder-start" || id === "recorder-retry") {
      this.pendingFocus = "recorder-stop"
      this.startRecording()
    } else if (id === "recorder-stop") {
      this.pendingFocus = "recorder-review-play"
      this.recorder.stop()
    } else if (id === "recorder-review-play") this.recorder.togglePlay({kind: "take"})
    else if (id === "recorder-keep" || id === "recorder-discard") {
      this.pendingFocus = "recorder-start"
      if (id === "recorder-keep") void this.recorder.keep()
      else this.recorder.discard()
    }
  }

  /** Play and delete buttons of the kept recordings carry data attributes instead of ids. */
  private onRecordingRowClick(button: HTMLElement): boolean {
    const play = button.getAttribute("data-recording-play")
    if (play !== null) {
      // The microphone-free playback still yields to a clip or the video, like the tuner's click.
      this.recorder.togglePlay({kind: "recording", id: play})
      return true
    }
    const del = button.getAttribute("data-recording-delete")
    if (del === null) return false
    const row = button.closest("li")
    // After a confirmed delete focus moves to the next row's play button, else to Record.
    const armed = button.getAttribute("data-state") === "armed"
    if (armed) {
      const next = row?.nextElementSibling ?? row?.previousElementSibling
      const nextId = next?.id.startsWith("recording-") ? next.id.slice("recording-".length) : null
      this.pendingFocus = nextId ? `recording-play-${nextId}` : "recorder-start"
    }
    this.recorder.armDelete(del)
    return true
  }

  /** The microphone is the recorder's alone while it records; the clip and the video pause first. */
  private startRecording(allow = false): void {
    this.tuner.stop()
    this.noteReader.stop()
    this.material.pause()
    if (allow) this.recorder.allow()
    else this.recorder.start()
  }

  /** The phase or the list changed: redraw the panel, keeping the focused control. */
  private refreshRecorder(): void {
    if (this.destroyed) return
    const current = this.root.querySelector("#recorder")
    if (!current) return
    const keep = this.pendingFocus ?? (document.activeElement as HTMLElement | null)?.id ?? null
    const state = this.recorder.viewState()
    const wasError = current.getAttribute("data-phase") === "error"
    const hadKeptNotice = current.querySelector("#recorder-kept-limit-notice") !== null
    current.replaceWith(renderRecorderPanel(state))
    // The kept-takes notice takes focus when it appears, once; later redraws leave focus alone (068).
    if (state.notice === "kept_takes" && !hadKeptNotice) {
      this.pendingFocus = null
      document.getElementById("recorder-kept-limit-notice")?.focus()
      return
    }
    // A new error moves focus to Try again; later redraws of the same error leave it alone.
    if (state.phase === "error" && !wasError) {
      this.pendingFocus = null
      document.getElementById("recorder-retry")?.focus()
      return
    }
    // The pending target is only taken once its control exists (the take arrives after the stop press).
    if (this.pendingFocus && !document.getElementById(this.pendingFocus)) {
      if (state.phase === "ready" || state.phase === "error" || state.phase === "explain") this.pendingFocus = null
      return
    }
    this.pendingFocus = null
    if (keep && !this.root.contains(document.activeElement)) document.getElementById(keep)?.focus()
  }

  /** The tuner is told whether the metronome or a clip is sounding (research R-11). */
  private syncAmbient(): void {
    this.tuner.setAmbient(this.metronome.on || this.mediaPlaying)
    this.noteReader.setAmbient(this.metronome.on || this.mediaPlaying)
    this.recorder.setMetronome(this.metronome.on)
  }

  /** One reading per animation frame: only the changing nodes are written. */
  private paintTuner(): void {
    if (this.destroyed) return
    paintTunerReading(this.root, this.tuner.viewState())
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
    this.variationIndex = block?.tablatures
      ? remembered(
          block.planId ?? session.planId ?? "",
          session.date,
          block.id,
          block.tablatures.map(tab => tab.label),
        )
      : 0
    this.tuner.reset()
    this.noteReader.reset()
    this.recorder.focusBlock(block?.id ?? null, block?.exerciseId ?? null, this.ownerId())
    if (block) this.tuner.setTuning(block.tuning)
    this.noteReader.setSpelling(block ? spellingFor(block.tuning) : "sharp")
    this.mediaPlaying = false
    this.applyMediaMute()
    this.syncAmbient()
    if (block && this.hasMetronome(block)) {
      const opening = this.openingFor(block)
      this.metroOpening = opening
      this.metroBpm = opening.bpm
      this.endTrainerRun()
      this.trainerDraft = prefillTrainer(block.startBpm, block.targetBpm)
      this.metronome.setBpm(this.metroBpm)
    } else {
      this.endTrainerRun()
      this.leaveMetronome(true)
    }
  }

  /** The tempo a block opens at: the selected tablature's hint, else the tempo of the exercise's last clean practice. */
  private openingFor(block: PracticeBlock): Opening {
    const hint = block.tablatures?.[this.variationIndex]?.tempo_hint ?? null
    if (hint !== null) {
      return {bpm: Math.min(Math.max(hint, MIN_BPM), MAX_BPM), origin: "variation", target: block.targetBpm!}
    }
    return openingTempo(
      {exercise_id: block.exerciseId, start_bpm: block.startBpm!, target_bpm: block.targetBpm!},
      this.tempoLog,
      this.timeZone,
    )
  }

  /**
   * The player chose another tablature of the focused block (contracts/practice-payload.md § 5):
   * the choice is remembered, and the tempo follows it. A running metronome keeps running and
   * takes the new tempo from its next scheduled beat; the tempo log is never written.
   */
  private selectVariation(blockId: string, index: number): void {
    const session = this.session
    const block = this.focusedBlock()
    if (!session || !block || block.id !== blockId) return
    const tablature = block.tablatures?.[index]
    if (!tablature) return
    this.variationIndex = index
    if (tablature.label !== null) remember(block.planId ?? session.planId ?? "", session.date, block.id, tablature.label)
    if (!this.hasMetronome(block)) return
    const opening = this.openingFor(block)
    this.metroOpening = opening
    this.metroBpm = opening.bpm
    // A run ended by the choice re-prefills the form from the block, like a focus move (FR-025).
    if (this.endTrainerRun()) this.trainerDraft = prefillTrainer(block.startBpm, block.targetBpm)
    this.metronome.setBpm(this.metroBpm)
    this.refreshMetronome()
    this.refreshTempoViews()
    this.status(t("practice.metronome.tempo_changed", {bpm: this.metroBpm}))
  }

  /** Silences the clicks only while a clip or an audio item really plays and the option is on (FR-013). */
  private applyMediaMute(): void {
    this.metronome.setMuted("media", this.muteVideo && this.mediaPlaying)
    this.root.dataset.metronomeMuted = String(this.metronome.muted)
  }

  private toggleMuteVideo(): void {
    this.muteVideo = !this.muteVideo
    writeMuteVideo(this.ownerId(), this.muteVideo)
    this.applyMediaMute()
    this.refreshMetronome()
  }

  private originText(): string {
    const opening = this.metroOpening
    if (!opening) return ""
    if (opening.origin === "variation") return t("practice.metronome.origin_variation")
    if (opening.origin === "start" || !opening.date) return t("practice.metronome.origin_start")
    const [year, month, day] = opening.date.split("-").map(Number)
    const date = formatDayMonth(new Date(year, month - 1, day))
    return t("practice.metronome.origin_last", {date})
  }

  private leaveMetronome(keepFocus = false): void {
    if (!keepFocus) this.metroFocus = null
    this.metronome.stop()
    this.trainerRun = null
    this.syncTrainerView()
    this.metroBeat = null
    this.root.dataset.metronome = "off"
    this.root.querySelector("#practice-tool-metronome")?.removeAttribute("data-downbeat")
    this.syncAmbient()
  }

  private metronomeView(): HTMLElement {
    return renderMetronomePanel({
      bpm: this.metroBpm,
      on: this.metronome.on,
      beats: this.metroBeats,
      beat: this.metroBeat,
      signature: this.metronome.signature,
      muteVideo: this.muteVideo,
      withTimer: this.withTimer,
      soundBlocked: this.metronome.soundState === "blocked",
      trainer: {mode: this.trainerMode, draft: this.trainerDraft, progress: this.trainerProgress(), run: this.trainerRunView()},
      locked: this.locked,
    })
  }

  /** The run as the panel shows it; null outside a run. */
  private trainerRunView(): TrainerRunView | null {
    const run = this.trainerRun
    if (!run || run.phase === "finished") return null
    const {settings} = run
    return {
      startBpm: settings.startBpm,
      targetBpm: settings.targetBpm,
      increment: settings.increment,
      barsPerStep: settings.barsPerStep,
      atTarget: settings.atTarget,
      stepIndex: run.shownIndex,
      steps: stepCount(settings),
      holding: run.phase === "holding",
    }
  }

  /** Redraws the metronome section in place, keeping the keyboard focus on the same control. */
  private refreshMetronome(): void {
    const session = this.session
    const block = session && findBlock(session, session.focusBlockId)
    const current = this.root.querySelector("#metronome")
    if (!block || !current || !this.hasMetronome(block)) return
    const keep = (document.activeElement as HTMLElement | null)?.id
    const explained = current.querySelector("#pro-explanation") ? "speed_trainer" : null
    current.replaceWith(this.metronomeView())
    const trainerRadio = this.root.querySelector<HTMLElement>("#metronome-mode-trainer")
    if (explained && trainerRadio?.hasAttribute("data-pro-locked")) openExplanation(trainerRadio, explained)
    const add = this.root.querySelector("#tempo-log-add")
    if (add) add.textContent = t("practice.tempo_log.add", {bpm: this.metroBpm})
    if (keep && this.root.contains(document.activeElement) === false) document.getElementById(keep)?.focus()
    this.root.dataset.metronome = this.metronome.on ? "on" : "off"
    this.syncTrainerView()
    this.syncAmbient()
    this.observeMetronome()
  }

  /**
   * The mini bar (narrow screens) shows while the play button is out of view: an observer writes
   * `data-metronome-in-view`, re-attached to each new panel. Without IntersectionObserver the bar never shows.
   */
  private observeMetronome(): void {
    this.metroObserver?.disconnect()
    const target = this.root.querySelector("#metronome .metronome-actions")
    if (!target || typeof IntersectionObserver === "undefined") {
      this.root.dataset.metronomeInView = "true"
      return
    }
    this.metroObserver ??= new IntersectionObserver(entries => {
      const entry = entries[entries.length - 1]
      if (entry) this.root.dataset.metronomeInView = String(entry.isIntersecting)
    })
    this.metroObserver.observe(target)
  }

  /** Writes the tempo-dependent controls in place (numeral, slider, steps, mini bar, "Log N bpm"). */
  private paintTempoView(): void {
    paintTempo(this.root, this.metroBpm)
    const add = this.root.querySelector("#tempo-log-add")
    if (add) add.textContent = t("practice.tempo_log.add", {bpm: this.metroBpm})
  }

  /** "Start with the timer": a pause or the timer's end stops the clicks it started. */
  private stopLinkedMetronome(): void {
    if (!this.withTimer || !this.metronome.on) return
    this.endTrainerRun()
    this.leaveMetronome(true)
    this.refreshMetronome()
  }

  private toggleWithTimer(): void {
    this.withTimer = !this.withTimer
    writeWithTimer(this.ownerId(), this.withTimer)
    this.refreshMetronome()
  }

  ///// Typing, dragging and scrolling the tempo (#122)

  /** The numeral gives way to a text field; Enter or leaving it applies the tempo, Escape keeps the old one. */
  private openTempoInput(): void {
    const dial = this.root.querySelector<HTMLElement>("#metronome-bpm-edit")
    if (!dial || this.root.querySelector("#metronome-bpm-input")) return
    const input = renderTempoInput(this.metroBpm)
    dial.hidden = true
    dial.before(input)
    input.focus()
    input.select()
  }

  /** `apply`: false for Escape. `refocus`: the numeral takes the focus back (not when focus moved on). */
  private closeTempoInput(apply: boolean, refocus: boolean): void {
    const input = this.root.querySelector<HTMLInputElement>("#metronome-bpm-input")
    if (!input) return
    const text = input.value.trim()
    input.remove()
    const dial = this.root.querySelector<HTMLElement>("#metronome-bpm-edit")
    if (dial) dial.hidden = false
    if (apply && /^\d+$/.test(text)) {
      const bpm = clampBpm(Number(text))
      if (bpm !== this.metroBpm) this.setTempo(bpm)
    }
    if (refocus) this.root.querySelector<HTMLElement>("#metronome-bpm-edit")?.focus()
  }

  /** Keys of the tempo spin button: arrows ±1 (Shift ±5), Page Up/Down ±5, Home/End the limits, Enter types. */
  private onTempoKey(event: KeyboardEvent): boolean {
    const big = event.shiftKey ? 5 : 1
    let next: number | null = null
    switch (event.key) {
      case "ArrowUp":
      case "ArrowRight":
        next = this.metroBpm + big
        break
      case "ArrowDown":
      case "ArrowLeft":
        next = this.metroBpm - big
        break
      case "PageUp":
        next = this.metroBpm + 5
        break
      case "PageDown":
        next = this.metroBpm - 5
        break
      case "Home":
        next = MIN_BPM
        break
      case "End":
        next = MAX_BPM
        break
      case "Enter":
      case "F2":
        this.openTempoInput()
        return true
      default:
        return false
    }
    const bpm = clampBpm(next)
    if (bpm !== this.metroBpm) this.setTempo(bpm)
    return true
  }

  private onWheel = (event: Event) => {
    if (!(event.target as HTMLElement | null)?.closest("#metronome-bpm-edit")) return
    const wheel = event as WheelEvent
    if (wheel.deltaY === 0) return
    event.preventDefault()
    this.nudgeTempo(wheel.deltaY < 0 ? 1 : -1)
  }

  private nudgeTempo(delta: number): void {
    const bpm = clampBpm(this.metroBpm + delta)
    if (bpm !== this.metroBpm) this.setTempo(bpm)
  }

  private onPointerMove = (event: Event) => {
    const drag = this.tempoDrag
    const pointer = event as PointerEvent
    if (!drag || pointer.pointerId !== drag.pointerId) return
    const dy = drag.y - pointer.clientY
    if (!drag.moved && Math.abs(dy) < TEMPO_DRAG_SLOP_PX) return
    drag.moved = true
    const bpm = clampBpm(drag.bpm + Math.round(dy / TEMPO_DRAG_PX_PER_BPM))
    if (bpm !== this.metroBpm) this.setTempo(bpm)
  }

  private onPointerUp = (event: Event) => {
    const drag = this.tempoDrag
    if (!drag || (event as PointerEvent).pointerId !== drag.pointerId) return
    this.tempoDragged = drag.moved
    this.tempoDrag = null
  }

  /**
   * Keyboard shortcuts while the focus is on no control: Space starts or stops, arrows ±1 (Shift
   * ±5), T taps. A focused field, button, link or player keeps its own keys.
   */
  private onShortcut = (event: KeyboardEvent) => {
    if (event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey) return
    if (!this.root.isConnected || !this.session || this.summaryShowing() || !this.root.querySelector("#metronome")) return
    const target = event.target as HTMLElement | null
    if (target?.closest(SHORTCUT_EXEMPT) || document.querySelector("dialog[open]")) return
    if (event.key === " ") this.toggleMetronome()
    else if (event.key === "t" || event.key === "T") this.tapTempo()
    else if (event.key === "ArrowUp" || event.key === "ArrowRight") this.nudgeTempo(event.shiftKey ? 5 : 1)
    else if (event.key === "ArrowDown" || event.key === "ArrowLeft") this.nudgeTempo(event.shiftKey ? -5 : -1)
    else return
    event.preventDefault()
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

  private entryDate(entry: TempoEntry): string {
    const logged = new Date(entry.logged_at)
    try {
      return formatDayMonth(logged, this.timeZone || undefined)
    } catch {
      return formatDayMonth(logged)
    }
  }

  private tempoLogView(block: PracticeBlock): HTMLElement {
    const section = renderTempoLog({
      bpm: this.metroBpm,
      origin: this.originText(),
      target: this.metroOpening ? t("practice.metronome.target", {bpm: this.metroOpening.target}) : "",
      entries: this.blockEntries(block).map(entry => ({
        id: entry.id,
        bpm: entry.bpm,
        date: this.entryDate(entry),
        pending: Boolean(entry.pending),
      })),
    })
    this.tempoIndicator.attach(section.querySelector<HTMLElement>("#tempo-log-save-indicator")!)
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
    this.keepFact(this.tempoFact("tempo_logged", entry))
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
    if (id === "metronome-toggle" || id === "metronome-mini-toggle") this.toggleMetronome()
    else if (id === "metronome-mute-video") this.toggleMuteVideo()
    else if (id === "metronome-with-timer") this.toggleWithTimer()
    else if (id === "metronome-trainer-edit") this.editTrainer()
    else if (id === "metronome-mini-m1" || id === "metronome-mini-p1") this.stepTempo(id.endsWith("m1") ? -1 : 1)
    else if (id === "metronome-tap") {
      // A pointer press is handled on pointerdown; this is the keyboard activation.
      if ((event as MouseEvent).detail === 0) this.tapTempo()
    } else if (id.startsWith("metronome-step-")) {
      const delta = STEPS.find(s => `metronome-step-${s.id}` === id)?.delta
      if (delta) this.stepTempo(delta)
    }
  }

  private onPointerDown = (event: Event) => {
    const dial = (event.target as HTMLElement | null)?.closest<HTMLElement>("#metronome-bpm-edit")
    const pointer = event as PointerEvent
    if (dial && pointer.button === 0) {
      this.tempoDrag = {pointerId: pointer.pointerId, y: pointer.clientY, bpm: this.metroBpm, moved: false}
      this.tempoDragged = false
      dial.setPointerCapture?.(pointer.pointerId)
    }
    const target = (event.target as HTMLElement | null)?.closest("button")
    if (target?.id === "metronome-tap") this.tapTempo()
    // A press anywhere but on the armed delete button disarms it.
    if (!target?.hasAttribute("data-recording-delete")) this.recorder.disarm()
  }

  /** Focus leaving an armed delete button disarms it. */
  private onFocusOut = (event: Event) => {
    const target = event.target as HTMLElement | null
    if (target?.id === "metronome-bpm-input") {
      // Leaving the field applies it; the focus stays where it went.
      queueMicrotask(() => this.closeTempoInput(true, false))
      return
    }
    // A redraw of the panel removes the focused button too (browsers fire focusout while it is still
    // connected), so the check waits until the removal is done; only a real blur disarms.
    if (!target?.hasAttribute("data-recording-delete")) return
    queueMicrotask(() => {
      if (target.isConnected) this.recorder.disarm()
    })
  }

  private onKeyDown = (event: Event) => {
    const key = event as KeyboardEvent
    const target = event.target as HTMLElement | null
    if (target?.id === "metronome-bpm-input") {
      if (key.key === "Enter" || key.key === "Escape") {
        event.preventDefault()
        this.closeTempoInput(key.key === "Enter", true)
      }
      return
    }
    if (target?.id === "metronome-bpm-edit" && this.onTempoKey(key)) {
      event.preventDefault()
      return
    }
    if (key.key === "Escape") this.recorder.disarm()
  }

  /**
   * A locked Pro mode (069): choosing the speed trainer on Free is refused before it changes anything
   * (click, Space and the arrow keys all arrive as a click on the radio) and explained in place. The
   * mode, the tempo, the timer and the clicks are not touched, and no usage is recorded (FR-003, FR-023).
   */
  private onProModeClick(event: Event): boolean {
    const input = (event.target as HTMLElement | null)?.closest<HTMLInputElement>("input[data-pro-locked]")
    if (!input || input.name !== "metronome-mode") return false
    event.preventDefault()
    // The browser puts the checked radio back after a cancelled click; this keeps any other host the same.
    input.checked = false
    const fixed = this.root.querySelector<HTMLInputElement>("#metronome-mode-fixed")
    if (fixed) fixed.checked = true
    openExplanation(input, CONTROL_CAPABILITY["metronome-mode"])
    return true
  }

  private onChange = (event: Event) => {
    const input = event.target as HTMLInputElement | null
    if (input?.name === "metronome-mode" && input.value === "trainer" && isLocked(this.locked, CONTROL_CAPABILITY["metronome-mode"])) {
      // Never reached by a click (refused above); a safety net for any other way a change arrives.
      input.checked = false
      const fixed = this.root.querySelector<HTMLInputElement>("#metronome-mode-fixed")
      if (fixed) fixed.checked = true
      return
    }
    if (input?.name === "metronome-mode") return this.setTrainerMode(input.value === "trainer" ? "trainer" : "fixed")
    if (input?.name === "metronome-trainer-at-target") {
      this.trainerDraft = {...this.trainerDraft, atTarget: input.value === "stop" ? "stop" : "hold"}
      return
    }
    if (input?.name !== "metronome-signature") return
    const signature = input.value as Signature
    this.metronome.setSignature(signature)
    this.status(t("practice.metronome.signature_changed", {signature}))
    if (!this.metronome.on) {
      this.metroBeats = BEATS[signature]
      this.refreshMetronome()
    }
  }

  /** Keeps the draft strings as typed, so a redraw of the panel never loses or rewrites them (FR-005). */
  private onInput = (event: Event) => {
    const input = event.target as HTMLInputElement | null
    if (input?.id === "metronome-slider") {
      const bpm = clampBpm(Number(input.value))
      if (bpm !== this.metroBpm) this.setTempo(bpm)
      return
    }
    const field = TRAINER_INPUTS[input?.id ?? ""]
    if (!input || !field) return
    this.trainerDraft = {...this.trainerDraft, [field]: input.value}
    if (Object.keys(this.trainerDraft.errors).length > 0) this.clearSolvedTrainerErrors()
  }

  private setTrainerMode(mode: TrainerMode): void {
    if (mode === this.trainerMode) return
    this.trainerMode = mode
    this.root.dataset.metronomeMode = mode
    // Leaving the trainer while it plays: the heard tempo goes on as a fixed tempo (FR-013).
    if (mode === "fixed" && this.trainerRun) {
      this.endTrainerRun()
      this.metronome.setBpm(this.metroBpm)
    }
    // Choosing the trainer while the clicks play starts the run at once, from a new downbeat (#122);
    // an invalid draft is refused as on a start, and the fixed tempo keeps playing.
    if (mode === "trainer" && this.metronome.on && !this.trainerRun) {
      if (validateTrainer(this.trainerDraft).ok) this.metronome.stop()
      if (this.startTrainer()) {
        this.refreshMetronome()
        return
      }
    }
    this.refreshMetronome()
  }

  /** "Edit" on a run: the clicks stop and the form comes back, focused on its first field. */
  private editTrainer(): void {
    if (!this.trainerRun) return
    this.endTrainerRun()
    this.leaveMetronome(true)
    this.metronome.setBpm(this.metroBpm)
    this.refreshMetronome()
    this.root.querySelector<HTMLElement>("#metronome-trainer-start")?.focus()
  }

  /**
   * Every interruption of a run goes through here: the program is dropped and "Speed trainer ended"
   * is announced; the caller re-anchors the grid with `setBpm` (R-04) and says what comes next.
   * Returns whether a run was in progress.
   */
  private endTrainerRun(): boolean {
    if (!this.trainerRun) return false
    this.trainerRun = null
    this.syncTrainerView()
    this.metronome.setProgram(null)
    this.announceTrainer(t("practice.metronome.trainer.ended"))
    return true
  }

  /** "Stop at target": the target step has played in full, so the run is over; the tempo shown is the target (FR-010, FR-024). */
  private finishTrainer(): void {
    const run = this.trainerRun
    if (this.destroyed || !run) return
    const target = run.settings.targetBpm
    this.trainerRun = null
    this.leaveMetronome(true)
    this.metroBpm = target
    this.refreshMetronome()
    this.refreshTempoViews()
    this.announceTrainer(t("practice.metronome.trainer.finished", {bpm: target}))
  }

  private toggleMetronome(): void {
    if (this.metronome.on) {
      this.endTrainerRun()
      this.leaveMetronome(true)
    } else if (this.trainerMode === "trainer") {
      if (!this.startTrainer()) return
    } else {
      // The press is the gesture that lets the browser start the audio.
      this.metroBeats = BEATS[this.metronome.signature]
      void this.metronome.start()
    }
    this.refreshMetronome()
  }

  /** Starts a run from the draft at step 1 on a downbeat; an invalid draft starts nothing (FR-005, FR-022). */
  private startTrainer(): boolean {
    const result = validateTrainer(this.trainerDraft)
    if (!result.ok) {
      this.showTrainerErrors(result.errors)
      return false
    }
    if (Object.keys(this.trainerDraft.errors).length > 0) this.trainerDraft = {...this.trainerDraft, errors: {}}
    const settings = result.settings
    recordFeatureUse("speed_trainer")
    this.trainerRun = {settings, shownIndex: 0, phase: "climbing"}
    this.trainerBar = 0
    this.metroBpm = settings.startBpm
    this.metroBeats = BEATS[this.metronome.signature]
    this.metronome.setBpm(settings.startBpm)
    this.metronome.setProgram(programFor(settings))
    void this.metronome.start()
    this.announceTrainer(
      t("practice.metronome.trainer.started", {
        range: formatTempoRange(settings.startBpm, settings.targetBpm),
        steps: stepCount(settings),
      }),
    )
    return true
  }

  /** Refused start: every error is shown, nothing is corrected, focus goes to the first invalid field (FR-005, R-07). */
  private showTrainerErrors(errors: TrainerDraft["errors"]): void {
    this.trainerDraft = {...this.trainerDraft, errors}
    this.refreshMetronome()
    const first = TRAINER_FIELDS.find(field => errors[field])
    if (first) this.root.querySelector<HTMLElement>(`#metronome-trainer-${first}`)?.focus()
    this.alert(t("practice.metronome.trainer.invalid"))
  }

  /** A field's error goes away on its next valid input; the panel is not redrawn, so the caret stays put. */
  private clearSolvedTrainerErrors(): void {
    const shown = this.trainerDraft.errors
    const result = validateTrainer(this.trainerDraft)
    const still = result.ok ? {} : result.errors
    const errors: TrainerDraft["errors"] = {}
    for (const field of TRAINER_FIELDS) {
      if (!shown[field]) continue
      if (still[field]) {
        errors[field] = shown[field]
        continue
      }
      const input = this.root.querySelector<HTMLElement>(`#metronome-trainer-${field}`)
      input?.removeAttribute("aria-invalid")
      input?.removeAttribute("aria-describedby")
      this.root.querySelector(`#metronome-trainer-${field}-error`)?.remove()
    }
    this.trainerDraft = {...this.trainerDraft, errors}
  }

  /** The progress line of the run: "70→80 bpm · Step 3 of 5", or "Target reached · holding" (FR-014). */
  private trainerProgress(): string | null {
    const run = this.trainerRun
    if (!run || run.phase === "finished") return null
    if (run.phase === "holding") return t("practice.metronome.trainer.reached")
    const {settings, shownIndex} = run
    const step = t("practice.metronome.trainer.step_of", {n: shownIndex + 1, m: stepCount(settings)})
    return `${formatTempoRange(stepBpm(settings, shownIndex), settings.targetBpm)} · ${step}`
  }

  /** The `data-trainer*` test hooks and the progress line, written in place (R-06). */
  private syncTrainerView(): void {
    const run = this.trainerRun && this.trainerRun.phase !== "finished" ? this.trainerRun : null
    this.root.dataset.trainer = run ? run.phase : "idle"
    if (run) this.root.dataset.trainerStep = String(run.shownIndex + 1)
    else delete this.root.dataset.trainerStep
    const progress = this.root.querySelector<HTMLElement>("#metronome-trainer-progress")
    if (!progress) return
    const text = this.trainerProgress()
    progress.textContent = text ?? ""
    progress.toggleAttribute("hidden", !text)
    if (!run) return
    const steps = stepCount(run.settings)
    this.root.querySelector<HTMLElement>("#metronome-trainer-meter")?.style.setProperty("--trainer-progress", String(trainerFraction(run.shownIndex, steps)))
    const next = this.root.querySelector<HTMLElement>("#metronome-trainer-next")
    if (!next) return
    const last = run.phase === "holding" || run.shownIndex >= steps - 1
    next.toggleAttribute("hidden", last)
    if (last) return
    const increment = stepBpm(run.settings, run.shownIndex + 1) - stepBpm(run.settings, run.shownIndex)
    const bars = run.settings.barsPerStep - (this.trainerBar % run.settings.barsPerStep)
    next.textContent = tn("practice.metronome.trainer.next", bars, {increment})
  }

  /** One polite announcement; a pending manual "Tempo N bpm" would talk over it, so it is dropped (R-10). */
  private announceTrainer(text: string): void {
    if (this.tempoTimer) clearTimeout(this.tempoTimer)
    this.tempoTimer = null
    this.status(text)
  }

  /** Follows the heard beat: one view update and one announcement per tempo change, none between (SC-006). */
  private followTrainer(beat: Beat): void {
    const run = this.trainerRun
    if (!run) return
    if (beat.bpm !== this.metroBpm) this.showHeardTempo(beat.bpm)
    const step = stepAtBar(run.settings, beat.bar)
    if (beat.bar !== this.trainerBar) {
      this.trainerBar = beat.bar
      if (step.kind !== "end" && step.index === run.shownIndex) this.syncTrainerView()
    }
    if (step.kind === "end" || step.index === run.shownIndex) return
    run.shownIndex = step.index
    this.flashStep()
    const reached = step.kind === "hold" || step.last
    run.phase = reached ? "holding" : "climbing"
    this.syncTrainerView()
    this.announceTrainer(
      reached
        ? t("practice.metronome.trainer.reached_announce", {bpm: step.bpm})
        : t("practice.metronome.trainer.step", {bpm: step.bpm, n: step.index + 1, m: stepCount(run.settings)}),
    )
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
    const ended = this.endTrainerRun()
    this.metronome.setBpm(this.metroBpm)
    // In place, so a drag on the slider or the numeral goes on; the end of a run changes the panel.
    if (ended) this.refreshMetronome()
    else this.paintTempoView()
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
    if (beat.beat === 0) this.pulseDownbeat()
    this.followTrainer(beat)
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

  /** During a run the shown tempo and "Log N bpm" follow the beat that is heard (FR-023, FR-024). */
  private showHeardTempo(bpm: number): void {
    this.metroBpm = bpm
    this.paintTempoView()
  }

  /** A soft pulse of the well's border on each downbeat, for playing with the sound low (#122). */
  private pulseDownbeat(): void {
    const well = this.root.querySelector<HTMLElement>("#practice-tool-metronome")
    if (!well) return
    this.downbeatFlip = !this.downbeatFlip
    well.dataset.downbeat = this.downbeatFlip ? "a" : "b"
  }

  /** The numeral steps up with a short lift when the trainer moves to its next tempo. */
  private flashStep(): void {
    const dial = this.root.querySelector<HTMLElement>("#metronome-bpm-edit")
    if (!dial) return
    dial.dataset.stepped = dial.dataset.stepped === "a" ? "b" : "a"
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
    void this.refreshStreak()
    return renderSummary(this.session!, this.summaryTempos(), this.summaryMarkView(), this.streakView())
  }

  /** The session-end mark (026): the short logo animation, once per practice day and plan in
   *  this browser session, when the account's preference is on and motion is not reduced. The
   *  same element is reused by every redraw, so the animation is never restarted. */
  private summaryMarkView(): HTMLElement | null {
    const session = this.session!
    const key = `${SUMMARY_MARK_KEY_PREFIX}${session.date}:${sessionKey(session)}`
    if (this.summaryMark?.key === key) return this.summaryMark.el
    if (this.root.dataset.animateSessionEnd !== "true") return null
    if (prefersReducedMotion(window) || !claimOnce(key)) return null
    const mark = el("div", {id: "practice-summary-mark", class: "practice-summary-mark"})
    this.summaryMark?.handle.destroy()
    const handle = mountLogoAnimation(mark, {variant: "short"})
    this.summaryMark = {key, el: mark, handle}
    return mark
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

const TRAINER_FIELDS: TrainerField[] = ["start", "target", "increment", "bars"]

/** A drag on the tempo numeral: pixels before it counts as a drag, then pixels per bpm. */
const TEMPO_DRAG_SLOP_PX = 4
const TEMPO_DRAG_PX_PER_BPM = 6

/** Focus targets whose keys are their own: the metronome shortcuts stay out of them. */
const SHORTCUT_EXEMPT =
  "input, textarea, select, button, a[href], summary, iframe, video, audio, [contenteditable], [role=spinbutton], [role=slider], [role=tab], [role=menuitem], [role=listbox], [role=grid], [tabindex]:not([tabindex='-1'])"

const TRAINER_INPUTS: Record<string, TrainerField> = {
  "metronome-trainer-start": "start",
  "metronome-trainer-target": "target",
  "metronome-trainer-increment": "increment",
  "metronome-trainer-bars": "bars",
}

/** "· not saved yet": the separator is joined here, not part of the translated text. */
function pendingMeta(): HTMLElement {
  return el("span", {class: "pending-meta"}, ` · ${t("offline.item_pending")}`)
}

/** Weekday 1 (Monday) .. 7 (Sunday) in the page's language. */
function weekdayName(weekday: number): string {
  return new Intl.DateTimeFormat(currentLocale(), {weekday: "long", timeZone: "UTC"}).format(
    new Date(`2024-01-0${weekday}T12:00:00Z`),
  )
}

/** An engine mounted on a host: the way to stop it (and the host's connection signal). */
export type MountedEngine = {engine: Engine; destroy(): void}

/**
 * Starts the practice engine on `root`, loading through `host` (research R-05). Resolves `null`
 * when `cancelled()` turns true before the stores are ready (the hook went away first).
 */
export async function mountPracticeEngine(
  root: HTMLElement,
  host: PracticeHost,
  cancelled: () => boolean = () => false,
): Promise<MountedEngine | null> {
  const [{store}, outbox] = await Promise.all([sharedStore(), getOutbox()])
  if (cancelled()) return null
  // Read once at mount (068, R-08): the server's attribute on the live page, the kept week's value offline.
  const maxKeptTakes = host.maxKeptTakes?.() ?? parseMaxKeptTakes(root.dataset.maxKeptTakes)
  // Read once too (069, FR-017): a tier change mid-session never re-reads it.
  const lockedTools = host.lockedTools?.() ?? parseLockedTools(root.dataset.lockedTools)
  const engine = new Engine(root, engineIO(host), {
    store,
    outbox,
    keptPlan: host.keptPlan,
    planFrom: host.planFrom?.bind(host),
    maxKeptTakes,
    lockedTools,
  })
  const stopConnection = host.onConnection(() => engine.reconnected())
  engine.begin()
  return {
    engine,
    destroy() {
      stopConnection()
      engine.destroy()
    },
  }
}

type HookContext = {
  el: HTMLElement
  pushEvent: PushEventHook["pushEvent"]
  host?: LiveViewHost
  running?: MountedEngine
  gone?: boolean
}

/** LiveView hook of `#practice-engine`: a thin adapter over `mountPracticeEngine`. */
export const PracticeEngine = {
  mounted(this: HookContext) {
    const host = liveViewHost(this)
    this.host = host
    void mountPracticeEngine(this.el, host, () => !!this.gone).then(mounted => {
      if (!mounted) return
      if (this.gone) mounted.destroy()
      else this.running = mounted
    })
  },

  // Neither disconnecting nor reconnecting recomputes the date or reloads the day (FR-012).
  reconnected(this: HookContext) {
    this.host?.reconnected()
  },

  destroyed(this: HookContext) {
    this.gone = true
    this.running?.destroy()
  },
}

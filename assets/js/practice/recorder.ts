// Recorder controller (contracts/recorder-engine.md § 5; data-model.md § 5–6): owns the takes of the
// session, the list of kept recordings of the focused exercise and the view state. Nothing here
// reaches the server, the outbox or `store.ts`: no `pushEvent`, no `fetch`, no measurement event.
// The recording, review and keep paths live here; the other stories extend them.

import {formatClipTime} from "../clip_player/clip_model"
import {t} from "../i18n/catalog"
import {formatRecordedAt} from "../i18n/format"
import type {MicError} from "./microphone"
import {openCapture, type Capture, type CaptureFactory} from "./recorder_capture"
import {MAX_TAKE_MS} from "./recorder_model"
import {RecorderPlayback, type PlaybackSource} from "./recorder_playback"
import {recordingStore, type RecordingRecord, type RecordingStore, type StoreFailure} from "./recorder_store"
import {ExplainedFlag} from "./tuner_explained"

export type RecorderPhase = "explain" | "ready" | "starting" | "recording" | "review" | "error"

/** One kept recording as the well shows it. */
export type RecordingRow = {
  id: string
  /** `formatRecordedAt(recorded_at)`. */
  label: string
  /** `formatClipTime(floor(duration_ms / 1000))`. */
  duration: string
  playing: boolean
  unplayable: boolean
}

export type RecorderViewState = {
  phase: RecorderPhase
  /** Set in phase `error`. */
  error: MicError | null
  /** Shown in `review` and `ready`. */
  notice: "limit" | "disconnected" | "kept_takes" | null
  /** Shown in `review`; `no_space` also disables Start. */
  storageError: StoreFailure | null
  /** The click will be part of the recording (shown while recording). */
  metronome: boolean
  /** Phase `recording`. */
  elapsedMs: number
  /** `MAX_TAKE_MS` unless injected. */
  limitMs: number
  /** Phase `review`. */
  take: {durationMs: number; positionMs: number; playing: boolean} | null
  /** Newest first. */
  recordings: RecordingRow[]
  /** The account's kept-takes limit, shown by the `kept_takes` notice; `null` when there is none. */
  maxKeptTakes: number | null
  /** The row whose delete is armed (two-step delete). */
  armedId: string | null
  /** Keep is in flight. */
  keeping: boolean
}

/** A recording held in memory until Keep or Discard (data-model § 3). */
export type Take = {
  blockId: string
  exerciseId: string
  /** Epoch ms; becomes `recorded_at` on Keep. */
  startedAt: number
  durationMs: number
  mimeType: string
  audio: Blob
  endedBy: "user" | "limit" | "disconnected" | "block" | "displaced"
}

export type RecorderDeps = {
  capture?: CaptureFactory
  store?: () => Promise<RecordingStore | null>
  /** Shared with the tuner (R-08). */
  explained?: ExplainedFlag
  /** Milliseconds, monotonic. */
  clock?: {now(): number}
  /** `Date.now`, for `recorded_at`. */
  wallClock?: () => number
  scheduler?: {set(fn: () => void, ms: number): unknown; clear(handle: unknown): void}
  /** Kept takes allowed per exercise on this device; `Infinity` (default) means no limit (068, R-08). Read once. */
  maxKeptTakes?: number
  /** Default `MAX_TAKE_MS`; the e2e seam is `window.__fmRecorderLimitMs`. */
  limitMs?: number
  playback?: RecorderPlayback
  /** The well's polite live region. */
  announce?: (text: string) => void
}

declare global {
  interface Window {
    /** e2e seam: shortens the take limit. */
    __fmRecorderLimitMs?: number
  }
}

/** How often the elapsed counter is refreshed (research R-04: at most 250 ms behind). */
const TICK_MS = 250

/** The recording in progress: the block it belongs to and what is needed to finish it. */
type Active = {
  token: number
  blockId: string
  exerciseId: string
  capture: Capture | null
  /** MediaRecorder "start" arrived. */
  began: boolean
  startedAt: number
  startMono: number
  ticker: unknown
  /** One-shot stop at `limitMs` (research R-04). */
  limitTimer: unknown
  stopping: boolean
}

const defaultScheduler = {
  set: (fn: () => void, ms: number): unknown => setTimeout(fn, ms),
  clear: (handle: unknown): void => clearTimeout(handle as ReturnType<typeof setTimeout>),
}

function seamLimit(): number | undefined {
  if (typeof window === "undefined") return undefined
  const value = window.__fmRecorderLimitMs
  return typeof value === "number" && value > 0 ? value : undefined
}

export class Recorder {
  readonly capture: CaptureFactory
  readonly store: () => Promise<RecordingStore | null>
  readonly explained: ExplainedFlag
  readonly clock: {now(): number}
  readonly wallClock: () => number
  readonly scheduler: {set(fn: () => void, ms: number): unknown; clear(handle: unknown): void}
  readonly limitMs: number
  /** Read once at mount: a tier change mid-session takes effect with the next mount (FR-017). */
  readonly maxKeptTakes: number
  readonly announce: (text: string) => void

  private readonly playback: RecorderPlayback
  private readonly unsubscribeExplained: () => void
  private readonly listeners = new Set<(state: RecorderViewState) => void>()

  /** At most one undecided take per block (data-model § 3). */
  private readonly takes = new Map<string, Take>()
  private records: RecordingRecord[] = []
  private blockId: string | null = null
  private exerciseId: string | null = null
  private ownerId: string | null = null
  private listVersion = 0
  private active_: Active | null = null
  private tokens = 0

  private phase: RecorderPhase
  private error: MicError | null = null
  private notice: RecorderViewState["notice"] = null
  private storageError: StoreFailure | null = null
  private metronome = false
  private elapsedMs = 0
  private armedId: string | null = null
  private keeping = false
  private unplayable = new Set<string>()
  private destroyed = false
  /** The kept-takes check of a Record press is reading the store. */
  private checking = false

  constructor(deps: RecorderDeps = {}) {
    this.capture = deps.capture ?? openCapture
    this.store = deps.store ?? recordingStore
    this.explained = deps.explained ?? new ExplainedFlag()
    this.clock = deps.clock ?? {now: () => performance.now()}
    this.wallClock = deps.wallClock ?? (() => Date.now())
    this.scheduler = deps.scheduler ?? defaultScheduler
    this.limitMs = deps.limitMs ?? seamLimit() ?? MAX_TAKE_MS
    this.maxKeptTakes = deps.maxKeptTakes ?? Number.POSITIVE_INFINITY
    this.announce = deps.announce ?? (() => {})
    this.playback =
      deps.playback ??
      new RecorderPlayback({
        onChange: () => this.notify(),
        onUnplayable: source => {
          if (source.kind === "recording") this.unplayable.add(source.id)
          this.notify()
        },
      })
    this.phase = this.idlePhase()
    // The tuner's "Allow microphone" marks the flag for both tools: leave the explanation at once.
    this.unsubscribeExplained = this.explained.subscribe(() => this.explainedChanged())
  }

  /** True while the microphone is starting or recording, for the engine's arbitration. */
  get active(): boolean {
    return this.active_ !== null
  }

  viewState(): RecorderViewState {
    const take = this.heldTake()
    return {
      phase: this.phase,
      error: this.error,
      notice: this.notice,
      storageError: this.storageError,
      metronome: this.metronome,
      elapsedMs: this.elapsedMs,
      limitMs: this.limitMs,
      take:
        this.phase === "review" && take
          ? {
              durationMs: take.durationMs,
              positionMs: this.playback.current()?.kind === "take" ? this.playback.positionMs() : 0,
              playing: this.playback.current()?.kind === "take" && this.playback.playing(),
            }
          : null,
      recordings: this.records.map(record => this.row(record)),
      maxKeptTakes: Number.isFinite(this.maxKeptTakes) ? this.maxKeptTakes : null,
      armedId: this.armedId,
      keeping: this.keeping,
    }
  }

  onChange(listener: (state: RecorderViewState) => void): () => void {
    this.listeners.add(listener)
    return () => this.listeners.delete(listener)
  }

  /** Focus moved to `blockId`: show its held take, if any, else the ready phase, and reload its list. */
  focusBlock(blockId: string | null, exerciseId: string | null, ownerId: string | null): void {
    if (this.destroyed) return
    if (this.active_ && blockId === this.active_.blockId) return
    // Another block: a recording in progress is stopped into that block's own take (FR-013).
    if (this.active_) this.finish("block")
    const sameList = this.exerciseId === exerciseId && this.ownerId === ownerId
    this.blockId = blockId
    this.exerciseId = exerciseId
    this.ownerId = ownerId
    this.armedId = null
    this.playback.stop()
    this.error = null
    this.notice = null
    this.storageError = null
    const held = blockId === null ? undefined : this.takes.get(blockId)
    this.phase = held ? "review" : this.idlePhase()
    if (!sameList) this.records = []
    this.notify()
    void this.reload()
  }

  /** The tuner pressed Allow: re-reads the shared flag. */
  explainedChanged(): void {
    if (this.destroyed || this.phase !== "explain" || !this.explained.seen) return
    this.phase = "ready"
    this.notify()
  }

  /** "Allow microphone": the flag is written before the microphone is requested, then recording starts at once. */
  allow(): void {
    if (this.destroyed || this.phase !== "explain") return
    // The phase moves first, so this controller's own subscription to the flag does not redraw in between.
    this.phase = "ready"
    this.explained.mark()
    this.start()
  }

  /** The page is going away: stops the active recording and keeps the held takes. Nothing is written. */
  pageHidden(): void {
    if (this.destroyed) return
    this.abortActive()
    this.playback.stop()
    this.armedId = null
    this.phase = this.heldTake() ? "review" : this.idlePhase()
    this.notify()
  }

  /** Releases everything and drops every take. */
  destroy(): void {
    if (this.destroyed) return
    this.destroyed = true
    this.abortActive()
    this.unsubscribeExplained()
    this.playback.destroy()
    this.takes.clear()
    this.records = []
    this.listeners.clear()
  }

  /** "Record": opens the microphone; the recording begins when the capture reports its start. */
  start(): void {
    if (this.destroyed || this.active_ || this.keeping || this.checking) return
    if (this.phase !== "ready" && this.phase !== "error") return
    if (this.storageError === "no_space" || this.heldTake()) return
    if (this.blockId === null || this.exerciseId === null || this.ownerId === null) return
    if (Number.isFinite(this.maxKeptTakes)) void this.startIfRoom(this.blockId, this.exerciseId, this.ownerId)
    else this.begin()
  }

  /**
   * Free keeps a limited number of takes per exercise on this device (068, FR-015): the store is read
   * before the microphone is touched, and a full list shows the notice instead of recording. A store
   * that cannot be read does not refuse: the take could not be kept either way, and the server never
   * refuses sooner than the device.
   */
  private async startIfRoom(blockId: string, exerciseId: string, ownerId: string): Promise<void> {
    this.checking = true
    let kept: RecordingRecord[] | null = null
    try {
      const store = await this.store()
      kept = store ? await store.list(ownerId, exerciseId) : null
    } catch {
      kept = null
    } finally {
      this.checking = false
    }
    if (this.destroyed || this.active_ || this.heldTake()) return
    if (this.blockId !== blockId || this.exerciseId !== exerciseId || this.ownerId !== ownerId) return
    if (kept !== null && kept.length >= this.maxKeptTakes) {
      this.records = kept
      this.notice = "kept_takes"
      this.notify()
      return
    }
    this.begin()
  }

  private begin(): void {
    if (this.blockId === null || this.exerciseId === null || this.ownerId === null) return
    const active: Active = {
      token: ++this.tokens,
      blockId: this.blockId,
      exerciseId: this.exerciseId,
      capture: null,
      began: false,
      startedAt: 0,
      startMono: 0,
      ticker: null,
      limitTimer: null,
      stopping: false,
    }
    this.active_ = active
    this.error = null
    this.notice = null
    this.elapsedMs = 0
    this.phase = "starting"
    this.notify()
    this.capture({
      onStarted: () => {
        if (this.active_ !== active) return
        active.began = true
        this.enterRecording(active)
      },
      onEnded: () => this.captureEnded(active),
    }).then(
      capture => {
        if (this.destroyed || this.active_ !== active) {
          capture.abort()
          return
        }
        active.capture = capture
        this.enterRecording(active)
      },
      failure => {
        if (this.active_ === active) this.fail(active, failure)
      },
    )
  }

  /** "Stop recording": the take moves to review. */
  stop(): void {
    if (this.active_) this.finish("user")
  }

  /** The tuner or Note Reader took the microphone: the recording stops into review like a press of Stop (FR-012). */
  interrupt(): void {
    if (this.active_) this.finish("displaced")
  }

  /** Whether the metronome click will be part of the recording; only the notice depends on it. */
  setMetronome(on: boolean): void {
    if (this.destroyed || this.metronome === on) return
    this.metronome = on
    this.notify()
  }

  /** Plays or pauses the review take or a kept recording; one source at a time. */
  togglePlay(source: PlaybackSource): void {
    if (this.destroyed) return
    if (source.kind === "take") {
      const take = this.heldTake()
      if (take) this.playback.toggle(source, take.audio)
      return
    }
    const record = this.records.find(candidate => candidate.id === source.id)
    if (record) this.playback.toggle(source, record.audio)
  }

  /** "Keep": the only path that writes a recording (FR-004). */
  async keep(): Promise<void> {
    const take = this.heldTake()
    if (this.destroyed || !take || this.keeping) return
    this.keeping = true
    this.storageError = null
    this.notify()
    const ownerId = this.ownerId
    try {
      const store = ownerId === null ? null : await this.store()
      if (!store || ownerId === null) throw {failure: "save_failed"}
      const record: RecordingRecord = {
        id: crypto.randomUUID(),
        owner_id: ownerId,
        exercise_id: take.exerciseId,
        recorded_at: take.startedAt,
        duration_ms: take.durationMs,
        mime_type: take.mimeType,
        audio: take.audio,
      }
      await store.add(record)
      if (this.destroyed) return
      this.takes.delete(take.blockId)
      this.keeping = false
      if (this.exerciseId === take.exerciseId && this.ownerId === ownerId) {
        this.records = [record, ...this.records].sort((a, b) => b.recorded_at - a.recorded_at)
      }
      if (this.blockId === take.blockId) {
        this.playback.stop()
        this.phase = this.idlePhase()
      }
      this.announce(t("recorder.announce.kept"))
    } catch (failure) {
      if (this.destroyed) return
      this.keeping = false
      const cause = (failure as {failure?: StoreFailure} | null)?.failure
      this.storageError = cause === "no_space" ? "no_space" : "save_failed"
    }
    this.notify()
  }

  /** "Discard": drops the take; nothing was written. */
  discard(): void {
    const take = this.heldTake()
    if (this.destroyed || !take || this.keeping) return
    this.takes.delete(take.blockId)
    this.playback.stop()
    this.storageError = null
    this.phase = this.idlePhase()
    this.announce(t("recorder.announce.discarded"))
    this.notify()
  }

  /** First press arms the delete of a kept recording; a second press on the same id deletes it (research R-13). */
  armDelete(id: string): void {
    if (this.destroyed || !this.records.some(record => record.id === id)) return
    if (this.armedId !== id) {
      this.armedId = id
      this.notify()
      return
    }
    this.armedId = null
    void this.remove(id)
  }

  /** Blur, Escape or a press elsewhere: the recording stays. */
  disarm(): void {
    if (this.destroyed || this.armedId === null) return
    this.armedId = null
    this.notify()
  }

  /** Re-reads the list of the focused exercise (another tab may have kept or deleted rows). */
  refresh(): void {
    if (!this.destroyed) void this.reload()
  }

  private async remove(id: string): Promise<void> {
    const {exerciseId, ownerId} = this
    try {
      const store = await this.store()
      if (!store) return
      await store.remove(id)
    } catch {
      return
    }
    if (this.destroyed) return
    if (this.exerciseId === exerciseId && this.ownerId === ownerId) {
      this.records = this.records.filter(record => record.id !== id)
    }
    this.unplayable.delete(id)
    const current = this.playback.current()
    if (current?.kind === "recording" && current.id === id) this.playback.stop()
    // Freed space lets a full device record again (FR-015).
    if (this.storageError === "no_space") this.storageError = null
    // Room under the kept-takes limit takes the notice away: Record works again.
    if (this.notice === "kept_takes" && this.records.length < this.maxKeptTakes) this.notice = null
    this.announce(t("recorder.announce.deleted"))
    this.notify()
  }

  /** Both the capture and the recorder's "start" arrived: the clock starts here (research R-03). */
  private enterRecording(active: Active): void {
    if (!active.capture || !active.began || this.active_ !== active || active.startMono !== 0 || active.ticker !== null) return
    active.startMono = this.clock.now()
    active.startedAt = this.wallClock()
    active.ticker = this.scheduler.set(() => this.tick(active), TICK_MS)
    active.limitTimer = this.scheduler.set(() => this.limitReached(active), this.limitMs)
    if (this.blockId === active.blockId) {
      this.phase = "recording"
      this.elapsedMs = 0
    }
    this.announce(t("recorder.announce.started"))
    this.notify()
  }

  private tick(active: Active): void {
    if (this.active_ !== active || active.stopping) return
    this.elapsedMs = Math.min(this.clock.now() - active.startMono, this.limitMs)
    active.ticker = this.scheduler.set(() => this.tick(active), TICK_MS)
    this.notify()
  }

  /** The one-shot at `limitMs` fired: the take stops itself and the review explains why. */
  private limitReached(active: Active): void {
    if (this.active_ !== active || active.stopping) return
    this.finish("limit")
  }

  /** Ends the active recording: the duration is measured now, the take arrives when the capture resolves. */
  private finish(endedBy: Take["endedBy"]): void {
    const active = this.active_
    if (!active || active.stopping) return
    if (!active.capture || active.ticker === null) {
      // Still starting: nothing was captured.
      this.release(active)
      return
    }
    active.stopping = true
    this.scheduler.clear(active.ticker)
    if (active.limitTimer !== null) this.scheduler.clear(active.limitTimer)
    const durationMs = Math.min(Math.max(this.clock.now() - active.startMono, 0), this.limitMs)
    this.elapsedMs = durationMs
    const capture = active.capture
    capture.stop().then(
      ({audio, mimeType}) => {
        if (this.active_ === active) this.active_ = null
        if (this.destroyed) return
        this.takes.set(active.blockId, {
          blockId: active.blockId,
          exerciseId: active.exerciseId,
          startedAt: active.startedAt,
          durationMs,
          mimeType,
          audio,
          endedBy,
        })
        if (this.blockId === active.blockId) {
          this.phase = "review"
          this.notice = endedBy === "limit" ? "limit" : endedBy === "disconnected" ? "disconnected" : null
        }
        this.announce(
          t(
            endedBy === "limit"
              ? "recorder.announce.limit"
              : endedBy === "disconnected"
                ? "recorder.announce.disconnected"
                : "recorder.announce.stopped",
          ),
        )
        this.notify()
      },
      () => {
        if (this.active_ === active) this.release(active)
      },
    )
    if (this.blockId === active.blockId && endedBy !== "block") this.notify()
  }

  /** The input track ended mid-recording: what was captured is kept as a take (FR-011). */
  private captureEnded(active: Active): void {
    if (this.active_ !== active || active.stopping) return
    this.finish("disconnected")
  }

  /** The microphone could not be opened: the cause is shown with a way to try again, nothing is kept. */
  private fail(active: Active, failure: unknown): void {
    const cause = (failure as {error?: unknown} | null)?.error
    const error: MicError = cause === "denied" || cause === "missing" || cause === "in_use" || cause === "unsupported" ? cause : "missing"
    this.release(active)
    if (this.destroyed || this.blockId !== active.blockId || this.heldTake()) return
    this.error = error
    this.phase = "error"
    this.notify()
  }

  /** Back to the idle phase, microphone released, nothing kept. */
  private release(active: Active): void {
    if (active.ticker !== null) this.scheduler.clear(active.ticker)
    if (active.limitTimer !== null) this.scheduler.clear(active.limitTimer)
    active.capture?.abort()
    if (this.active_ === active) this.active_ = null
    if (this.blockId === active.blockId && !this.destroyed) {
      this.phase = this.heldTake() ? "review" : this.idlePhase()
      this.notify()
    }
  }

  /** The page is leaving: the recording and its audio are dropped. */
  private abortActive(): void {
    const active = this.active_
    if (!active) return
    if (active.ticker !== null) this.scheduler.clear(active.ticker)
    if (active.limitTimer !== null) this.scheduler.clear(active.limitTimer)
    active.capture?.abort()
    this.active_ = null
  }

  private idlePhase(): RecorderPhase {
    return this.explained.seen ? "ready" : "explain"
  }

  private heldTake(): Take | undefined {
    return this.blockId === null ? undefined : this.takes.get(this.blockId)
  }

  private row(record: RecordingRecord): RecordingRow {
    const current = this.playback.current()
    return {
      id: record.id,
      label: formatRecordedAt(record.recorded_at),
      duration: formatClipTime(Math.floor(record.duration_ms / 1000)),
      playing: current?.kind === "recording" && current.id === record.id && this.playback.playing(),
      unplayable: this.unplayable.has(record.id),
    }
  }

  /** Loads the kept recordings of the focused exercise; a later focus change discards a late answer. */
  private async reload(): Promise<void> {
    const version = ++this.listVersion
    const {exerciseId, ownerId} = this
    if (exerciseId === null || ownerId === null) {
      this.records = []
      this.notify()
      return
    }
    let records: RecordingRecord[] = []
    try {
      const store = await this.store()
      records = store ? await store.list(ownerId, exerciseId) : []
    } catch {
      records = []
    }
    if (this.destroyed || version !== this.listVersion) return
    this.records = records
    this.notify()
  }

  private notify(): void {
    if (this.destroyed) return
    const state = this.viewState()
    for (const listener of [...this.listeners]) listener(state)
  }
}

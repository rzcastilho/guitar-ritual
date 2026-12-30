// Tuner controller (contracts/tuner-engine.md § 5; data-model.md § 6): owns the microphone, the sample
// ring, the detector and the reading tracker. Nothing here reaches the server, the outbox or the store.

import type {Tuning} from "../music/theory"
import {classify, openMicrophone, type MicError, type Microphone, type MicrophoneFactory} from "./microphone"
import {WINDOW, detectPitch} from "./pitch"
import {ExplainedFlag} from "./tuner_explained"
import {ReadingTracker, readingFor, type TunerReading} from "./tuner_model"

export type TunerPhase = "explain" | "start" | "starting" | "listening" | "error"
export type TunerString = 1 | 2 | 3 | 4 | 5 | 6

export type TunerViewState = {
  phase: TunerPhase
  error: MicError | null
  notice: "disconnected" | null
  string: TunerString | null
  tuning: Tuning
  ambient: boolean
  reading: TunerReading | null
}

export type TunerDeps = {
  microphone?: MicrophoneFactory
  clock?: {now(): number}
  /** The "explanation seen" flag shared with the recorder (R-08); defaults to one over `storage`. */
  explained?: ExplainedFlag
  /** Device storage of the flag when `explained` is not given; defaults to `localStorage`. */
  storage?: Storage
  /** Schedules a callback for the next animation frame; tests run it at once. */
  frame?: (callback: () => void) => void
}

const defaultFrame = (callback: () => void): void => {
  if (typeof requestAnimationFrame === "function") requestAnimationFrame(() => callback())
  else callback()
}

/** Reason a microphone factory rejected with, read as a tuner error. */
function failure(error: unknown): MicError {
  const cause = typeof error === "object" && error !== null ? (error as {error?: unknown}).error : undefined
  return cause === "denied" || cause === "missing" || cause === "in_use" || cause === "unsupported" ? cause : classify(error)
}

export class Tuner {
  private readonly open: MicrophoneFactory
  private readonly clock: {now(): number}
  private readonly frame: (callback: () => void) => void

  /** Holds the flag in memory, so it survives a storage write failure for as long as the engine is open. */
  private readonly explained: ExplainedFlag
  private readonly unsubscribeExplained: () => void
  private phase: TunerPhase
  private error: MicError | null = null
  private notice: "disconnected" | null = null
  private string: TunerString | null = null
  private tuning: Tuning = "standard"
  private ambient = false
  private reading: TunerReading | null = null

  private microphone: Microphone | null = null
  private attempt = 0
  private readonly tracker = new ReadingTracker()
  private readonly ring = new Float32Array(WINDOW)
  private readonly window = new Float32Array(WINDOW)
  private filled = 0
  private emitted: TunerReading | null = null
  private framePending = false
  private destroyed = false

  private readonly changeListeners = new Set<(state: TunerViewState) => void>()
  private readonly readingListeners = new Set<(reading: TunerReading | null) => void>()

  constructor(deps: TunerDeps = {}) {
    this.open = deps.microphone ?? openMicrophone
    this.clock = deps.clock ?? {now: () => performance.now()}
    this.frame = deps.frame ?? defaultFrame
    this.explained = deps.explained ?? new ExplainedFlag(deps.storage)
    this.phase = this.idlePhase()
    // The recorder's "Allow microphone" marks the flag for both tools: leave the explanation at once.
    this.unsubscribeExplained = this.explained.subscribe(() => {
      if (this.destroyed || this.phase !== "explain") return
      this.phase = "start"
      this.notify()
    })
  }

  /** The phase shown when nothing is running: the explanation until the user has pressed Allow. */
  private idlePhase(): TunerPhase {
    return this.explained.seen ? "start" : "explain"
  }

  /** True while the microphone is starting or listening, for the engine's arbitration. */
  get active(): boolean {
    return this.phase === "starting" || this.phase === "listening"
  }

  viewState(): TunerViewState {
    return {
      phase: this.phase,
      error: this.error,
      notice: this.notice,
      string: this.string,
      tuning: this.tuning,
      ambient: this.ambient,
      reading: this.reading,
    }
  }

  setTuning(tuning: Tuning): void {
    if (this.tuning === tuning) return
    this.tuning = tuning
    this.notify()
  }

  /** The metronome or a clip is sounding: the notice only shows while listening, and never restarts anything. */
  setAmbient(on: boolean): void {
    if (this.ambient === on) return
    this.ambient = on
    if (this.phase === "listening") this.notify()
  }

  /** Toggles the chosen string: a second press on the same chip clears it (chromatic mode again). */
  chooseString(n: TunerString): void {
    if (this.destroyed) return
    this.string = this.string === n ? null : n
    // The next reading is measured against the new reference; the one on screen is redone at once.
    const now = this.clock.now()
    const frequency = this.tracker.current(now)
    const at = this.tracker.at
    if (this.phase === "listening" && frequency !== null && at !== null) {
      this.reading = readingFor(frequency, at, this.tuning, this.string)
      this.scheduleReading()
    }
    this.notify()
  }

  /** "Allow microphone": the flag is written before the request, so a reload never shows the explanation again. */
  allow(): void {
    if (this.destroyed || this.phase !== "explain") return
    // The phase moves first, so this tool's own subscription to the flag does not redraw in between.
    this.phase = "start"
    this.explained.mark()
    this.start()
  }

  /** "Start tuner": must run synchronously from the press handler so the audio context can resume. */
  start(): void {
    if (this.destroyed || this.phase === "starting" || this.phase === "listening") return
    // The microphone is never requested before the explanation has been accepted (SC-003).
    if (this.phase === "explain") return
    const attempt = ++this.attempt
    this.error = null
    this.notice = null
    this.phase = "starting"
    this.notify()

    this.open({
      onHop: (samples, sampleRate) => this.onHop(attempt, samples, sampleRate),
      onEnded: () => this.onEnded(attempt),
    }).then(
      microphone => {
        if (this.destroyed || attempt !== this.attempt) {
          microphone.stop()
          return
        }
        this.microphone = microphone
        this.clearSignal()
        this.phase = "listening"
        this.notify()
      },
      cause => {
        if (this.destroyed || attempt !== this.attempt) return
        this.error = failure(cause)
        this.phase = "error"
        this.notify()
      },
    )
  }

  /** Releases the microphone and returns to the start state; also cancels a start in flight. */
  stop(): void {
    this.attempt++
    this.release()
    if (this.phase === "starting" || this.phase === "listening") {
      this.phase = "start"
      this.notify()
    }
  }

  /** Focus change: stop, forget the chosen string and any error, and return to the idle phase. */
  reset(): void {
    this.stop()
    const phase = this.idlePhase()
    if (this.string === null && this.phase === phase && this.error === null && this.notice === null) return
    this.string = null
    this.error = null
    this.notice = null
    this.phase = phase
    this.notify()
  }

  onChange(callback: (state: TunerViewState) => void): () => void {
    this.changeListeners.add(callback)
    return () => this.changeListeners.delete(callback)
  }

  /** Called at most once per animation frame, with `null` when the reading clears. */
  onReading(callback: (reading: TunerReading | null) => void): () => void {
    this.readingListeners.add(callback)
    return () => this.readingListeners.delete(callback)
  }

  destroy(): void {
    this.destroyed = true
    this.unsubscribeExplained()
    this.attempt++
    this.release()
    this.changeListeners.clear()
    this.readingListeners.clear()
  }

  private release(): void {
    const microphone = this.microphone
    this.microphone = null
    microphone?.stop()
    this.clearSignal()
  }

  private clearSignal(): void {
    this.filled = 0
    this.tracker.reset()
    this.reading = null
    this.emitted = null
  }

  private onEnded(attempt: number): void {
    if (this.destroyed || attempt !== this.attempt) return
    this.attempt++
    this.microphone = null
    this.clearSignal()
    this.notice = "disconnected"
    this.phase = "start"
    this.notify()
  }

  private onHop(attempt: number, samples: Float32Array, sampleRate: number): void {
    if (this.destroyed || attempt !== this.attempt || this.phase !== "listening") return
    this.push(samples)
    if (this.filled < WINDOW) return

    const now = this.clock.now()
    const frequency = this.tracker.push(detectPitch(this.window, sampleRate), now)
    const at = this.tracker.at
    this.reading = frequency === null || at === null ? null : readingFor(frequency, at, this.tuning, this.string)
    this.scheduleReading()
  }

  /** Slides the 2,048-sample window forward by one hop. */
  private push(samples: Float32Array): void {
    const n = Math.min(samples.length, WINDOW)
    this.ring.copyWithin(0, n)
    this.ring.set(samples.subarray(samples.length - n), WINDOW - n)
    this.filled = Math.min(WINDOW, this.filled + n)
    this.window.set(this.ring)
  }

  private scheduleReading(): void {
    if (this.framePending || this.reading === this.emitted) return
    this.framePending = true
    this.frame(() => {
      this.framePending = false
      if (this.destroyed || this.reading === this.emitted) return
      this.emitted = this.reading
      for (const callback of [...this.readingListeners]) callback(this.reading)
    })
  }

  private notify(): void {
    if (this.destroyed) return
    const state = this.viewState()
    for (const callback of [...this.changeListeners]) callback(state)
  }
}

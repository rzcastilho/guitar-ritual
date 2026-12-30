// Note Reader controller (contracts/note-reader-engine.md § 5; data-model.md § 6): owns the microphone, the
// sample window, the detector and the reading tracker. Nothing here reaches the server, the outbox or the store,
// except the anonymous once-a-day "Note Reader used" fact sent by `recordFeatureUse`.

import {recordFeatureUse} from "../feature_use"
import type {Spelling} from "../music/theory"
import {classify, openMicrophone, type MicError, type Microphone, type MicrophoneFactory} from "./microphone"
import {NOTE_READER_MAX_HZ, NoteTrail, StableNoteTracker, noteReadingFor, type NoteReading} from "./note_reader_model"
import {WINDOW, detectPitch} from "./pitch"
import {ExplainedFlag} from "./tuner_explained"
import {ReadingTracker} from "./tuner_model"

export type NoteReaderPhase = "explain" | "start" | "starting" | "listening" | "error"

export type NoteReaderViewState = {
  phase: NoteReaderPhase
  error: MicError | null
  notice: "disconnected" | null
  ambient: boolean
  spelling: Spelling
  reading: NoteReading | null
  /** The last stable notes as `midi` numbers, oldest first (at most 8). */
  trail: readonly number[]
  /** The stable note the live region last announced, or null. */
  announced: number | null
}

export type NoteReaderDeps = {
  microphone?: MicrophoneFactory
  /** The "explanation seen" flag shared with the tuner and the recorder. */
  explained?: ExplainedFlag
  /** Device storage of the flag when `explained` is not given. */
  storage?: Storage
  /** Schedules a callback for the next animation frame; tests run it at once. */
  frame?: (callback: () => void) => void
}

/** Reason a microphone factory rejected with, read as a Note Reader error. */
function failure(error: unknown): MicError {
  const cause = typeof error === "object" && error !== null ? (error as {error?: unknown}).error : undefined
  return cause === "denied" || cause === "missing" || cause === "in_use" || cause === "unsupported" ? cause : classify(error)
}

const defaultFrame = (callback: () => void): void => {
  if (typeof requestAnimationFrame === "function") requestAnimationFrame(() => callback())
  else callback()
}

export class NoteReader {
  private readonly open: MicrophoneFactory
  private readonly frame: (callback: () => void) => void

  private readonly explained: ExplainedFlag
  private readonly unsubscribeExplained: () => void
  private phase: NoteReaderPhase
  private error: MicError | null = null
  private notice: "disconnected" | null = null
  private ambient = false
  private spelling: Spelling = "sharp"
  private reading: NoteReading | null = null

  private microphone: Microphone | null = null
  private attempt = 0
  private readonly tracker = new ReadingTracker()
  private readonly stableTracker = new StableNoteTracker()
  private readonly trail = new NoteTrail()
  private announced: number | null = null
  private readonly ring = new Float32Array(WINDOW)
  private readonly window = new Float32Array(WINDOW)
  private filled = 0
  /** Audio clock in ms: the samples received since the microphone opened (research R-03). */
  private audioMs = 0
  private emitted: NoteReading | null = null
  private framePending = false
  private destroyed = false

  private readonly changeListeners = new Set<(state: NoteReaderViewState) => void>()
  private readonly readingListeners = new Set<(reading: NoteReading | null) => void>()

  constructor(deps: NoteReaderDeps = {}) {
    this.open = deps.microphone ?? openMicrophone
    this.frame = deps.frame ?? defaultFrame
    this.explained = deps.explained ?? new ExplainedFlag(deps.storage)
    this.phase = this.idlePhase()
    // The tuner's or the recorder's "Allow microphone" marks the flag for every tool: leave the explanation at once.
    this.unsubscribeExplained = this.explained.subscribe(() => {
      if (this.destroyed || this.phase !== "explain") return
      this.phase = "start"
      this.notify()
    })
  }

  /** The phase shown when nothing is running: the explanation until the user has pressed Allow. */
  private idlePhase(): NoteReaderPhase {
    return this.explained.seen ? "start" : "explain"
  }

  /** True while the microphone is starting or listening, for the engine's arbitration. */
  get active(): boolean {
    return this.phase === "starting" || this.phase === "listening"
  }

  viewState(): NoteReaderViewState {
    return {
      phase: this.phase,
      error: this.error,
      notice: this.notice,
      ambient: this.ambient,
      spelling: this.spelling,
      reading: this.reading,
      trail: this.trail.entries,
      announced: this.announced,
    }
  }

  /** The metronome or a clip is sounding: the notice only shows while listening, and never restarts anything. */
  setAmbient(on: boolean): void {
    if (this.ambient === on) return
    this.ambient = on
    if (this.phase === "listening") this.notify()
  }

  /** The block's tuning names the notes: sharps, or flats in half-step down. */
  setSpelling(spelling: Spelling): void {
    if (this.spelling === spelling) return
    this.spelling = spelling
    if (this.reading) {
      this.reading = noteReadingFor(this.reading.frequency, this.reading.at, spelling)
      this.scheduleReading()
    }
    this.notify()
  }

  /** "Allow microphone": the flag is written before the request, so a reload never shows the explanation again. */
  allow(): void {
    if (this.destroyed || this.phase !== "explain") return
    // The phase moves first, so this controller's own subscription to the flag does not redraw in between.
    this.phase = "start"
    this.explained.mark()
    this.start()
  }

  /** "Start Note Reader": must run synchronously from the press handler so the audio context can resume. */
  start(): void {
    if (this.destroyed || this.phase === "starting" || this.phase === "listening") return
    // The microphone is never requested before the explanation has been accepted (FR-004).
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
        recordFeatureUse("note_reader")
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
      this.phase = this.idlePhase()
      this.notify()
    }
  }

  /** Focus change: stop, forget any error or notice, and return to the idle phase. */
  reset(): void {
    this.stop()
    const phase = this.idlePhase()
    if (this.phase === phase && this.error === null && this.notice === null) return
    this.error = null
    this.notice = null
    this.phase = phase
    this.notify()
  }

  onChange(callback: (state: NoteReaderViewState) => void): () => void {
    this.changeListeners.add(callback)
    return () => this.changeListeners.delete(callback)
  }

  /** Called at most once per animation frame, with `null` when the reading clears. */
  onReading(callback: (reading: NoteReading | null) => void): () => void {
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
    this.clearTrail()
  }

  private clearTrail(): void {
    this.stableTracker.reset()
    this.trail.clear()
    this.announced = null
  }

  private clearSignal(): void {
    this.filled = 0
    this.audioMs = 0
    this.tracker.reset()
    this.reading = null
    this.emitted = null
  }

  private onEnded(attempt: number): void {
    if (this.destroyed || attempt !== this.attempt) return
    this.attempt++
    this.microphone = null
    this.clearSignal()
    this.clearTrail()
    this.notice = "disconnected"
    this.phase = this.idlePhase()
    this.notify()
  }

  private onHop(attempt: number, samples: Float32Array, sampleRate: number): void {
    if (this.destroyed || attempt !== this.attempt || this.phase !== "listening") return
    this.push(samples)
    this.audioMs += (samples.length / sampleRate) * 1000
    if (this.filled < WINDOW) return

    const frequency = this.tracker.push(detectPitch(this.window, sampleRate, NOTE_READER_MAX_HZ), this.audioMs)
    const at = this.tracker.at
    this.reading = frequency === null || at === null ? null : noteReadingFor(frequency, at, this.spelling)
    const stable = this.stableTracker.push(this.reading)
    if (stable !== null && this.trail.add(stable) && stable !== this.announced) {
      this.announced = stable
      this.notify()
    }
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

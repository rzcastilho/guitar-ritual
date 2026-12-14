// Shapes follow specs/044-recorder/contracts/recorder-engine.md § 2 (assets/js/practice/recorder_capture.ts).
export type MicError = "denied" | "missing" | "in_use" | "unsupported"
export type CaptureEvents = {onStarted(): void; onEnded(): void}
export interface Capture {
  stop(): Promise<{audio: Blob; mimeType: string}>
  abort(): void
}
export type CaptureFactory = (events: CaptureEvents) => Promise<Capture>

export type FakeCaptureOptions = {
  /** The factory rejects with `{error}` instead of opening. */
  reject?: MicError
  /** Stays pending until `release()` (to observe the `starting` phase). */
  hold?: boolean
  mimeType?: string
  /** Size of the Blob `stop()` resolves with. */
  bytes?: number
}

/** A scripted capture: tests fire `started`/`end` and read how often it was opened, stopped or aborted. */
export class FakeCapture {
  /** Times the factory was called (nothing may open before a press). */
  calls = 0
  /** Times a returned capture was stopped. */
  stops = 0
  /** Times a returned capture was aborted. */
  aborts = 0
  /** True while an opened capture has not been stopped, aborted or lost its track. */
  open = false
  reject?: MicError
  hold: boolean
  mimeType: string
  bytes: number

  private events: CaptureEvents | null = null
  private pending: (() => void) | null = null

  constructor(options: FakeCaptureOptions = {}) {
    this.reject = options.reject
    this.hold = options.hold ?? false
    this.mimeType = options.mimeType ?? "audio/webm;codecs=opus"
    this.bytes = options.bytes ?? 8
  }

  /** Pass as `RecorderDeps.capture`. */
  readonly factory: CaptureFactory = async events => {
    this.calls += 1
    if (this.hold) await new Promise<void>(resolve => (this.pending = resolve))
    if (this.reject) throw {error: this.reject}
    this.events = events
    this.open = true
    return {
      stop: async () => {
        this.stops += 1
        this.open = false
        this.events = null
        return {audio: new Blob([new Uint8Array(this.bytes)], {type: this.mimeType}), mimeType: this.mimeType}
      },
      abort: () => {
        this.aborts += 1
        this.open = false
        this.events = null
      },
    }
  }

  /** Resolves a factory call held by `hold`. */
  release(): void {
    this.hold = false
    this.pending?.()
    this.pending = null
  }

  /** The recorder reports `start` (recording began). */
  started(): void {
    this.events?.onStarted()
  }

  /** The input track ended (microphone disconnected). */
  end(): void {
    const events = this.events
    this.open = false
    events?.onEnded()
  }
}

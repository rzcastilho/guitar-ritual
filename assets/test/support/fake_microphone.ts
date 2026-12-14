// Shapes follow specs/043-tuner/contracts/tuner-engine.md § 4 (assets/js/practice/microphone.ts).
export type MicError = "denied" | "missing" | "in_use" | "unsupported"
export type MicEvents = {onHop(samples: Float32Array, sampleRate: number): void; onEnded(): void}
export interface Microphone {
  stop(): void
}
export type MicrophoneFactory = (events: MicEvents) => Promise<Microphone>

export type FakeMicrophoneOptions = {
  sampleRate?: number
  /** The factory rejects with `{error}` instead of opening. */
  reject?: MicError
  /** Stays pending until `release()` (to observe the `starting` phase). */
  hold?: boolean
}

/** A scripted microphone: tests push hops with `emit` and end the track with `end`. */
export class FakeMicrophone {
  /** Times the factory was called (SC-003: nothing before a press). */
  calls = 0
  /** Times a returned microphone was stopped. */
  stops = 0
  /** True while an opened microphone has not been stopped or ended. */
  open = false
  sampleRate: number
  reject?: MicError
  hold: boolean

  private events: MicEvents | null = null
  private pending: (() => void) | null = null

  constructor(options: FakeMicrophoneOptions = {}) {
    this.sampleRate = options.sampleRate ?? 48000
    this.reject = options.reject
    this.hold = options.hold ?? false
  }

  /** Pass as `TunerDeps.microphone`. */
  readonly factory: MicrophoneFactory = async events => {
    this.calls += 1
    if (this.hold) await new Promise<void>(resolve => (this.pending = resolve))
    if (this.reject) throw {error: this.reject}
    this.events = events
    this.open = true
    return {
      stop: () => {
        this.stops += 1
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

  /** Delivers one hop to the controller, as the worklet would. No-op when not open. */
  emit(samples: Float32Array): void {
    this.events?.onHop(samples, this.sampleRate)
  }

  /** Delivers consecutive hops. */
  emitAll(hops: Float32Array[]): void {
    for (const hop of hops) this.emit(hop)
  }

  /** Simulates the track `ended` event (device unplugged). */
  end(): void {
    const events = this.events
    this.open = false
    this.events = null
    events?.onEnded()
  }
}

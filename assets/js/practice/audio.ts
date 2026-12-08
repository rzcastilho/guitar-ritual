// One Web Audio context shared by the chime and the metronome (R-08). It is created and
// resumed inside a user gesture so the browser allows it; the audio clock keeps running in a
// background tab, unlike timers.

/** The small part of the Web Audio API the practice sounds use (a fake in tests). */
export type AudioContextLike = {
  readonly currentTime: number
  readonly state: string
  readonly destination: unknown
  readonly outputLatency?: number
  resume(): Promise<void>
  createOscillator(): OscillatorLike
  createGain(): GainLike
  getOutputTimestamp?(): {contextTime?: number; performanceTime?: number}
  addEventListener?(type: "statechange", cb: () => void): void
  removeEventListener?(type: "statechange", cb: () => void): void
}

export type OscillatorLike = {
  frequency: {value: number}
  type: string
  onended: (() => void) | null
  connect(node: unknown): unknown
  disconnect(): void
  start(when?: number): void
  stop(when?: number): void
}

export type GainLike = {
  gain: {
    value?: number
    setValueAtTime(value: number, when: number): unknown
    linearRampToValueAtTime(value: number, when: number): unknown
    exponentialRampToValueAtTime?(value: number, when: number): unknown
  }
  connect(node: unknown): unknown
  disconnect(): void
}

export type PracticeAudioOptions = {
  createContext?: () => AudioContextLike | null
}

function defaultContext(): AudioContextLike | null {
  const Ctor =
    typeof window === "undefined"
      ? undefined
      : ((window as unknown as {AudioContext?: new () => AudioContextLike}).AudioContext ??
        (window as unknown as {webkitAudioContext?: new () => AudioContextLike}).webkitAudioContext)
  return Ctor ? new Ctor() : null
}

export class PracticeAudio {
  private ctx: AudioContextLike | null = null
  private created = false
  private readonly createContext: () => AudioContextLike | null
  private readonly listeners = new Set<(running: boolean) => void>()
  private readonly notify = () => {
    const running = this.ctx?.state === "running"
    for (const listener of [...this.listeners]) listener(running)
  }

  constructor(options: PracticeAudioOptions = {}) {
    this.createContext = options.createContext ?? defaultContext
  }

  /** The context once `unlock` created it; `null` before, or without Web Audio. */
  get context(): AudioContextLike | null {
    return this.ctx
  }

  get running(): boolean {
    return this.ctx?.state === "running"
  }

  /**
   * Creates (once) and resumes the context; call it from a click handler. The context is
   * created and `resume()` called before the first await, inside the gesture. Resolves true
   * when the context is `running` within `timeoutMs`.
   */
  async unlock(timeoutMs = 1000): Promise<boolean> {
    if (!this.created) {
      this.created = true
      this.ctx = this.createContext()
      this.ctx?.addEventListener?.("statechange", this.notify)
    }
    const ctx = this.ctx
    if (!ctx) return false
    if (ctx.state === "running") return true

    let timer: ReturnType<typeof setTimeout> | undefined
    const timeout = new Promise<void>(resolve => {
      timer = setTimeout(resolve, timeoutMs)
    })
    const resumed = ctx.resume().catch(() => {})
    await Promise.race([resumed, timeout])
    clearTimeout(timer)
    return ctx.state === "running"
  }

  /** Calls `cb` whenever the context state changes; returns the unsubscribe function. */
  onStateChange(cb: (running: boolean) => void): () => void {
    this.listeners.add(cb)
    return () => void this.listeners.delete(cb)
  }
}

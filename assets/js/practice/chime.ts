// The sound at zero, scheduled on the audio clock (R-06). The audio clock keeps running in a
// background tab, unlike timers; the context is created and resumed inside the Start click
// handler so the browser allows it. No audio file: two short synthesized tones.

export type SoundStatus = "idle" | "scheduled" | "played" | "blocked"

/** The small part of the Web Audio API the chime uses (a fake in tests). */
export type AudioContextLike = {
  readonly currentTime: number
  readonly state: string
  readonly destination: unknown
  resume(): Promise<void>
  createOscillator(): OscillatorLike
  createGain(): GainLike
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
    setValueAtTime(value: number, when: number): unknown
    linearRampToValueAtTime(value: number, when: number): unknown
    exponentialRampToValueAtTime?(value: number, when: number): unknown
  }
  connect(node: unknown): unknown
  disconnect(): void
}

export type ChimeOptions = {
  createContext?: () => AudioContextLike | null
  onStatus?: (status: SoundStatus) => void
}

const TONES = [
  {frequency: 880, offset: 0},
  {frequency: 1318.5, offset: 0.35},
] as const
const TONE_SECONDS = 0.6

function defaultContext(): AudioContextLike | null {
  const Ctor =
    typeof window === "undefined"
      ? undefined
      : ((window as unknown as {AudioContext?: new () => AudioContextLike}).AudioContext ??
        (window as unknown as {webkitAudioContext?: new () => AudioContextLike}).webkitAudioContext)
  return Ctor ? new Ctor() : null
}

export class Chime {
  private ctx: AudioContextLike | null = null
  private nodes: {osc: OscillatorLike; gain: GainLike}[] = []
  private current: SoundStatus = "idle"
  private readonly createContext: () => AudioContextLike | null
  private onStatus?: (status: SoundStatus) => void

  constructor(options: ChimeOptions = {}) {
    this.createContext = options.createContext ?? defaultContext
    this.onStatus = options.onStatus
  }

  /** Replaces the status listener (the engine publishes it as `data-sound`). */
  setListener(listener: (status: SoundStatus) => void): void {
    this.onStatus = listener
  }

  get status(): SoundStatus {
    return this.current
  }

  /** Creates and resumes the audio context; call it from the Start click handler. */
  unlock(): void {
    this.ctx ??= this.createContext()
    if (this.ctx && this.ctx.state !== "running") void this.ctx.resume().catch(() => {})
  }

  /** Schedules the chime `remainingMs` from now on the audio clock. */
  schedule(remainingMs: number): void {
    this.cancel()
    const ctx = this.ctx
    if (!ctx || ctx.state !== "running") {
      this.set("blocked")
      return
    }

    const at = ctx.currentTime + Math.max(remainingMs, 0) / 1000
    TONES.forEach((tone, index) => {
      const osc = ctx.createOscillator()
      const gain = ctx.createGain()
      const start = at + tone.offset
      osc.type = "sine"
      osc.frequency.value = tone.frequency
      gain.gain.setValueAtTime(0, start)
      gain.gain.linearRampToValueAtTime(0.25, start + 0.03)
      gain.gain.linearRampToValueAtTime(0, start + TONE_SECONDS)
      osc.connect(gain)
      gain.connect(ctx.destination)
      if (index === TONES.length - 1) osc.onended = () => this.ended()
      osc.start(start)
      osc.stop(start + TONE_SECONDS)
      this.nodes.push({osc, gain})
    })
    this.set("scheduled")
  }

  /** Drops the scheduled chime (pause, selection, restart, completion). */
  cancel(): void {
    for (const {osc, gain} of this.nodes) {
      osc.onended = null
      try {
        osc.stop(0)
      } catch {
        // already stopped
      }
      osc.disconnect()
      gain.disconnect()
    }
    this.nodes = []
    if (this.current === "scheduled") this.set("idle")
  }

  private ended(): void {
    this.nodes = []
    this.set("played")
  }

  private set(status: SoundStatus): void {
    this.current = status
    this.onStatus?.(status)
  }
}

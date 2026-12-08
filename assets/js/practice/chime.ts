// The sound at zero, scheduled on the audio clock (R-06). The audio clock keeps running in a
// background tab, unlike timers; the context is created and resumed inside the Start click
// handler so the browser allows it (see audio.ts). No audio file: two short synthesized tones.

import {PracticeAudio, type AudioContextLike, type GainLike, type OscillatorLike} from "./audio"

export type {AudioContextLike, GainLike, OscillatorLike}
export type SoundStatus = "idle" | "scheduled" | "played" | "blocked"

export type ChimeOptions = {
  /** The shared audio; without it the chime owns one built from `createContext`. */
  audio?: PracticeAudio
  createContext?: () => AudioContextLike | null
  onStatus?: (status: SoundStatus) => void
}

const TONES = [
  {frequency: 880, offset: 0},
  {frequency: 1318.5, offset: 0.35},
] as const
const TONE_SECONDS = 0.6

export class Chime {
  private nodes: {osc: OscillatorLike; gain: GainLike}[] = []
  private current: SoundStatus = "idle"
  private readonly audio: PracticeAudio
  private onStatus?: (status: SoundStatus) => void

  constructor(options: ChimeOptions = {}) {
    this.audio = options.audio ?? new PracticeAudio({createContext: options.createContext})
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
    void this.audio.unlock()
  }

  /** Schedules the chime `remainingMs` from now on the audio clock. */
  schedule(remainingMs: number): void {
    this.cancel()
    const ctx = this.audio.context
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

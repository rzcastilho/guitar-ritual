// The metronome (research R-07, R-10, metronome-module.md). A driver loop only decides when to
// schedule; every click is an oscillator started with `start(when)` on the audio clock, at
// `anchor + n × 60/bpm` computed from the integer index, so nothing accumulates. The indicator
// is lit from a frame loop that maps audio time to the presentation clock.

import type {AudioContextLike, GainLike, OscillatorLike, PracticeAudio} from "./audio"
import {clampBpm} from "./tempo"

export type Signature = "2/4" | "3/4" | "4/4" | "6/8"
export const BEATS: Record<Signature, number> = {"2/4": 2, "3/4": 3, "4/4": 4, "6/8": 6}
export type SoundState = "idle" | "running" | "blocked"

/** `time` is in audio-clock seconds; `beat` is 0-based in the measure. */
export type Beat = {
  time: number
  index: number
  beat: number
  beats: number
  heardAt?: number
  /** 0-based bar since the run began (counts measures of any signature). */
  bar: number
  /** Tempo the beat was scheduled at. */
  bpm: number
}

/** BPM of a bar, or null to end playback before that bar. */
export type BarProgram = (bar: number) => number | null

export type MetronomeDeps = {
  audio: PracticeAudio
  driver?: {every(ms: number, fn: () => void): () => void}
  hidden?: () => boolean
  onVisibility?: (cb: () => void) => () => void
  frame?: (cb: (now: number) => void) => number
  cancelFrame?: (id: number) => void
  /** Presentation clock in ms (blocked-audio clock and indicator mapping). */
  visualNow?: () => number
}

const DRIVER_MS = 25
const HORIZON_VISIBLE = 0.12
const HORIZON_HIDDEN = 75
const LEAD = 0.05
const CLICK_SECONDS = 0.03
const ACCENT_HZ = 1760
const NORMAL_HZ = 1000
const PEAK = 0.6

type Scheduled = {
  time: number
  index: number
  idx: number
  pos: number
  beats: number
  beatsBefore: number
  consumed: Signature | null
  /** Grid state the slot was computed from, so `truncateAfter` can rewind it. */
  bar: number
  bpm: number
  anchor: number
  osc: OscillatorLike
  gain: GainLike
}

type Slot = Omit<Scheduled, "time" | "index" | "osc" | "gain">

const defaultDriver = {
  every(ms: number, fn: () => void): () => void {
    let timer: ReturnType<typeof setTimeout> | undefined
    let stopped = false
    const loop = () => {
      if (stopped) return
      fn()
      timer = setTimeout(loop, ms)
    }
    timer = setTimeout(loop, ms)
    return () => {
      stopped = true
      if (timer) clearTimeout(timer)
    }
  },
}

export class Metronome {
  bpm = 100
  signature: Signature = "4/4"
  on = false
  soundState: SoundState = "idle"

  private readonly audio: PracticeAudio
  private readonly driver: NonNullable<MetronomeDeps["driver"]>
  private readonly hidden: () => boolean
  private readonly frame: (cb: (now: number) => void) => number
  private readonly cancelFrame: (id: number) => void
  private readonly visualNow: () => number
  private readonly unVisibility: () => void
  private readonly unAudio: () => void
  /** Blocked-audio visual clock: presentation time (ms) of the next beat and its position. */
  private visualNext = 0
  private visualPos = 0

  private stopDriver: (() => void) | null = null
  private raf: number | null = null
  private run = 0
  private bus: GainLike | null = null
  private readonly muteReasons = new Set<"media">()
  private scheduled: Scheduled[] = []
  private queue: Beat[] = []
  private anchor = 0
  private n = 0
  private pos = 0
  private beats = 4
  private count = 0
  private pendingSignature: Signature | null = null
  /** Bar program (052) and the bar of the next beat to schedule; `endTime` is the audio time it ended at. */
  private program: BarProgram | null = null
  private bar = 0
  private endTime: number | null = null
  private endFired = false
  private readonly endListeners = new Set<() => void>()
  private readonly beatListeners = new Set<(beat: Beat) => void>()
  private readonly soundListeners = new Set<(state: SoundState) => void>()
  private readonly scheduledListeners = new Set<(time: number, perfMs: number) => void>()
  private readonly cancelledListeners = new Set<(time: number) => void>()

  constructor(deps: MetronomeDeps) {
    this.audio = deps.audio
    this.driver = deps.driver ?? defaultDriver
    this.hidden = deps.hidden ?? (() => typeof document !== "undefined" && document.visibilityState === "hidden")
    this.frame = deps.frame ?? (cb => requestAnimationFrame(cb))
    this.cancelFrame = deps.cancelFrame ?? (id => cancelAnimationFrame(id))
    this.visualNow = deps.visualNow ?? (() => performance.now())
    this.unVisibility = (deps.onVisibility ?? defaultOnVisibility)(() => this.visibilityChanged())
    this.unAudio = this.audio.onStateChange(running => this.audioStateChanged(running))
  }

  setBpm(bpm: number): void {
    const next = clampBpm(bpm)
    if (this.on && this.soundState === "blocked" && next !== this.bpm) {
      // The next beat keeps its time; later ones use the new interval.
      this.bpm = next
      return
    }
    const ctx = this.audio.context
    const now = ctx?.currentTime ?? 0
    // A program may have scheduled clicks at other tempos ahead of the one the grid ends on.
    const stale = this.scheduled.some(s => s.time > now && s.bpm !== next)
    if (!this.on || (next === this.bpm && !stale)) {
      this.bpm = next
      return
    }
    const upcoming = this.scheduled.find(s => s.time > now)
    if (upcoming) {
      this.truncateAfter(upcoming.time)
      this.anchor = upcoming.time
      upcoming.idx = 0
      upcoming.anchor = upcoming.time
      upcoming.bpm = next
      this.n = 1
      this.beats = upcoming.beats
      this.pos = (upcoming.pos + 1) % upcoming.beats
    } else {
      this.anchor += this.n * (60 / this.bpm)
      this.n = 0
    }
    this.scheduled = this.scheduled.filter(s => s.time >= this.anchor || s === upcoming)
    this.bpm = next
    this.tick()
  }

  setSignature(signature: Signature): void {
    this.signature = signature
    if (!this.on) {
      this.beats = BEATS[signature]
      this.pendingSignature = null
    } else {
      this.pendingSignature = signature
    }
  }

  /**
   * Bar program (052): consulted when the scheduler (audio or blocked visual clock) reaches beat 0
   * of a measure. A BPM different from the current one re-bases the grid on that downbeat, `null`
   * ends playback before that bar. Passing `null` clears the program; clicks already scheduled are
   * kept (call `setBpm` to re-anchor). Cleared by `stop()`.
   */
  setProgram(program: BarProgram | null): void {
    this.program = program
    this.endTime = null
    this.endFired = false
  }

  /**
   * Silences or restores the clicks without touching the grid (R-09): only the gain of the click
   * bus changes, so no `start(when)` moves and the indicator keeps running.
   */
  setMuted(reason: "media", muted: boolean): void {
    if (muted) this.muteReasons.add(reason)
    else this.muteReasons.delete(reason)
    const ctx = this.audio.context
    if (this.bus && ctx) this.bus.gain.setValueAtTime(this.muted ? 0 : 1, ctx.currentTime)
  }

  get muted(): boolean {
    return this.muteReasons.size > 0
  }

  /** True from `start()` until `stop()`: the click is running (or waiting for the audio to unlock). */
  get active(): boolean {
    return this.on
  }

  /** Call from the click handler: the audio unlock must happen inside the gesture. */
  async start(): Promise<void> {
    if (this.on && this.soundState !== "blocked") return
    const retry = this.on
    if (!retry) {
      this.count = 0
      this.bar = 0
      this.endTime = null
      this.endFired = false
    }
    const run = ++this.run
    this.on = true
    const unlocked = await this.audio.unlock()
    if (run !== this.run || !this.on) return
    const ctx = this.audio.context
    if (!unlocked || !ctx) {
      if (!retry) this.startVisual()
      return
    }
    this.stopVisual()
    this.begin(ctx, retry ? this.untilVisualBeat() : LEAD, retry ? this.visualPos : 0)
  }

  stop(): void {
    this.run += 1
    this.on = false
    this.stopDriver?.()
    this.stopDriver = null
    this.stopVisual()
    for (const s of this.scheduled) this.release(s)
    this.scheduled = []
    this.queue = []
    this.pendingSignature = null
    this.beats = BEATS[this.signature]
    this.program = null
    this.bar = 0
    this.endTime = null
    this.endFired = false
    this.setSound("idle")
  }

  onBeat(cb: (beat: Beat) => void): () => void {
    this.beatListeners.add(cb)
    return () => void this.beatListeners.delete(cb)
  }

  /** Fired once when a program-ended run has played its last click; the engine then calls `stop()`. */
  onEnd(cb: () => void): () => void {
    this.endListeners.add(cb)
    return () => void this.endListeners.delete(cb)
  }

  onSoundState(cb: (state: SoundState) => void): () => void {
    this.soundListeners.add(cb)
    return () => void this.soundListeners.delete(cb)
  }

  /** Reports every scheduled click mapped to the presentation clock (test probe). */
  onScheduled(cb: (time: number, perfMs: number) => void): () => void {
    this.scheduledListeners.add(cb)
    return () => void this.scheduledListeners.delete(cb)
  }

  /** Reports a scheduled click that was cancelled before it sounded (test probe). */
  onCancelled(cb: (time: number) => void): () => void {
    this.cancelledListeners.add(cb)
    return () => void this.cancelledListeners.delete(cb)
  }

  destroy(): void {
    this.stop()
    this.unVisibility()
    this.unAudio()
    this.beatListeners.clear()
    this.endListeners.clear()
    this.soundListeners.clear()
    this.scheduledListeners.clear()
    this.cancelledListeners.clear()
    this.bus?.disconnect()
    this.bus = null
  }

  ///// Scheduling

  /** Blocked audio: the indicator keeps time from the presentation clock (R-08). */
  private startVisual(): void {
    this.beats = BEATS[this.signature]
    this.pendingSignature = null
    this.visualPos = 0
    this.visualNext = this.visualNow()
    this.setSound("blocked")
    this.raf = this.frame(this.paintVisual)
  }

  private stopVisual(): void {
    if (this.raf !== null) this.cancelFrame(this.raf)
    this.raf = null
  }

  private untilVisualBeat(): number {
    return Math.max(LEAD, (this.visualNext - this.visualNow()) / 1000)
  }

  private paintVisual = () => {
    if (!this.on || this.soundState !== "blocked") return
    const now = this.visualNow()
    let due: Beat | null = null
    let ended = false
    while (this.visualNext <= now) {
      if (this.visualPos === 0) {
        const next = this.program ? this.program(this.bar) : this.bpm
        if (next === null) {
          ended = true
          break
        }
        this.bpm = clampBpm(next)
        if (this.pendingSignature) {
          this.beats = BEATS[this.pendingSignature]
          this.pendingSignature = null
        }
      }
      due = {
        time: this.visualNext / 1000,
        index: this.count++,
        beat: this.visualPos,
        beats: this.beats,
        heardAt: this.visualNext,
        bar: this.bar,
        bpm: this.bpm,
      }
      this.visualPos = (this.visualPos + 1) % this.beats
      if (this.visualPos === 0) this.bar += 1
      this.visualNext += 60000 / this.bpm
    }
    if (due) for (const cb of this.beatListeners) cb(due)
    if (ended) {
      this.raf = null
      this.fireEnd()
      return
    }
    this.raf = this.frame(this.paintVisual)
  }

  /** The context reached `running` after the visual clock took over: continue on the audio clock. */
  private audioStateChanged(running: boolean): void {
    const ctx = this.audio.context
    if (!running || !ctx || !this.on || this.soundState !== "blocked") return
    this.stopVisual()
    this.begin(ctx, this.untilVisualBeat(), this.visualPos)
  }

  private begin(ctx: AudioContextLike, lead = LEAD, pos = 0): void {
    this.bus = ctx.createGain()
    this.bus.gain.setValueAtTime(this.muted ? 0 : 1, ctx.currentTime)
    this.bus.connect(ctx.destination)
    this.pendingSignature = null
    this.beats = BEATS[this.signature]
    this.pos = pos % this.beats
    this.n = 0
    this.anchor = ctx.currentTime + lead
    this.setSound("running")
    this.tick()
    this.stopDriver = this.driver.every(DRIVER_MS, () => this.tick())
    this.raf = this.frame(this.paint)
  }

  private tick(): void {
    const ctx = this.audio.context
    if (!this.on || this.soundState !== "running" || !ctx || ctx.state !== "running") return
    const now = ctx.currentTime
    const limit = now + (this.hidden() ? HORIZON_HIDDEN : HORIZON_VISIBLE)
    for (;;) {
      if (this.endTime !== null) break
      const time = this.anchor + this.n * (60 / this.bpm)
      if (time >= limit) break
      const slot = this.advance(time)
      if (!slot) break
      if (time < now) continue // missed while the driver was away: keep the grid, skip the click
      this.click(ctx, time, slot)
    }
  }

  /**
   * Moves to the next beat, whose click falls at `time`. At a measure start the bar program is
   * asked first (null ends the run and changes nothing else), then a pending time signature is
   * applied. A new tempo re-bases the grid on this downbeat: `time` is the old grid's next beat.
   */
  private advance(time: number): Slot | null {
    const beatsBefore = this.beats
    let consumed: Signature | null = null
    if (this.pos === 0) {
      if (this.program) {
        const next = this.program(this.bar)
        if (next === null) {
          this.endTime = time
          return null
        }
        const bpm = clampBpm(next)
        if (bpm !== this.bpm) {
          this.anchor = time
          this.n = 0
          this.bpm = bpm
        }
      }
      if (this.pendingSignature) {
        consumed = this.pendingSignature
        this.beats = BEATS[consumed]
        this.pendingSignature = null
      }
    }
    const slot = {
      idx: this.n,
      pos: this.pos,
      beats: this.beats,
      beatsBefore,
      consumed,
      bar: this.bar,
      bpm: this.bpm,
      anchor: this.anchor,
    }
    this.n += 1
    this.pos = (this.pos + 1) % this.beats
    if (this.pos === 0) this.bar += 1
    return slot
  }

  private click(
    ctx: AudioContextLike,
    time: number,
    slot: Slot,
  ): void {
    const osc = ctx.createOscillator()
    const gain = ctx.createGain()
    osc.type = "square"
    osc.frequency.value = slot.pos === 0 ? ACCENT_HZ : NORMAL_HZ
    gain.gain.setValueAtTime(0, time)
    gain.gain.linearRampToValueAtTime(PEAK, time + 0.002)
    gain.gain.linearRampToValueAtTime(0, time + CLICK_SECONDS)
    osc.connect(gain)
    gain.connect(this.bus ?? ctx.destination)
    const entry: Scheduled = {time, index: this.count, ...slot, osc, gain}
    osc.onended = () => {
      this.scheduled = this.scheduled.filter(s => s !== entry)
      osc.disconnect()
      gain.disconnect()
    }
    osc.start(time)
    osc.stop(time + CLICK_SECONDS)
    this.scheduled.push(entry)
    this.queue.push({time, index: this.count++, beat: slot.pos, beats: slot.beats, bar: slot.bar, bpm: slot.bpm})
    for (const cb of this.scheduledListeners) cb(time, this.outputPerf(ctx, time))
  }

  /** Cancels clicks after `time` and rewinds the grid to the first of them. */
  private truncateAfter(time: number): void {
    const cut = this.scheduled.findIndex(s => s.time > time)
    if (cut < 0) return
    const dropped = this.scheduled.slice(cut)
    this.scheduled = this.scheduled.slice(0, cut)
    for (const s of dropped) {
      this.release(s)
      for (const cb of this.cancelledListeners) cb(s.time)
    }
    const first = dropped[0]
    this.n = first.idx
    this.anchor = first.anchor
    this.bpm = first.bpm
    this.bar = first.bar
    this.endTime = null
    this.endFired = false
    this.pos = first.pos
    this.beats = first.beatsBefore
    if (first.consumed && !this.pendingSignature) this.pendingSignature = first.consumed
    this.queue = this.queue.filter(b => b.time <= time)
    this.count = first.index
  }

  private release(s: Scheduled): void {
    s.osc.onended = null
    try {
      s.osc.stop(0)
    } catch {
      // already stopped
    }
    s.osc.disconnect()
    s.gain.disconnect()
  }

  private visibilityChanged(): void {
    const ctx = this.audio.context
    if (!this.on || !ctx || this.soundState !== "running") return
    if (this.hidden()) {
      this.tick() // schedule the long horizon before timers are throttled
      return
    }
    this.truncateAfter(ctx.currentTime + HORIZON_VISIBLE)
    this.tick()
  }

  ///// Indicator

  private paint = () => {
    if (!this.on) return
    const ctx = this.audio.context
    if (ctx && this.soundState === "running") {
      const now = this.visualNow()
      let due: Beat | null = null
      while (this.queue.length) {
        const heardAt = this.outputPerf(ctx, this.queue[0].time)
        if (heardAt > now) break
        due = {...this.queue.shift()!, heardAt}
      }
      if (due) for (const cb of this.beatListeners) cb(due)
      if (this.on && this.endTime !== null && !this.endFired && this.outputPerf(ctx, this.endTime) <= now) this.fireEnd()
    }
    if (!this.on) return
    this.raf = this.frame(this.paint)
  }

  private fireEnd(): void {
    if (this.endFired) return
    this.endFired = true
    for (const cb of this.endListeners) cb()
  }

  /** Audio time → presentation clock (ms), compensating the output latency. */
  private outputPerf(ctx: AudioContextLike, time: number): number {
    const ts = ctx.getOutputTimestamp?.()
    if (ts && ts.contextTime !== undefined && ts.performanceTime !== undefined && ts.performanceTime > 0) {
      return ts.performanceTime + (time - ts.contextTime) * 1000
    }
    return this.visualNow() + (time - ctx.currentTime - (ctx.outputLatency ?? 0)) * 1000
  }

  private setSound(state: SoundState): void {
    if (this.soundState === state) return
    this.soundState = state
    for (const cb of this.soundListeners) cb(state)
  }
}

function defaultOnVisibility(cb: () => void): () => void {
  if (typeof document === "undefined") return () => {}
  document.addEventListener("visibilitychange", cb)
  return () => document.removeEventListener("visibilitychange", cb)
}

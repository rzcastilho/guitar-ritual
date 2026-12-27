// Device-side audio playback: start/end/loop enforcement over an `AudioAdapter` (R-07, #70).
// Nothing here talks to the server: no `fetch`, no `pushEvent` (FR-012). The link is never
// logged and nothing is requested before the user presses play (P1).

import {recordFeatureUse} from "../feature_use"
import {SYSTEM_CLOCK, type Clock} from "../practice/timer"
import {SPEEDS, type Speed} from "../clip_player/clip_model"
import {decide, effectiveEnd, safeUrl, startOf, type AudioItem, type AudioStatus} from "./audio_model"

export interface AudioAdapter {
  setSource(url: string): void
  seek(seconds: number): void
  play(): Promise<void>
  pause(): void
  currentTime(): number
  duration(): number | null
  setRate(rate: number): void
  destroy(): void
}

export type AudioAdapterEvents = {
  onTime(): void
  onMetadata(): void
  onPlaying(): void
  onEnded(): void
  onError(): void
}

export type AudioAdapterFactory = (events: AudioAdapterEvents) => AudioAdapter

export type AudioState = {
  item: AudioItem | null
  status: AudioStatus
  position: number
  duration: number | null
  /** Starts as the item's stored flag; the Loop button flips it for this play only. */
  loop: boolean
  rate: Speed
}

export type AudioControllerDeps = {
  adapter: AudioAdapterFactory
  clock?: Clock
  online?: () => boolean
  startTimeoutMs?: number
  pollMs?: number
}

export type AudioSample = {event: "start" | "loop" | "finish"; position: number}

const MEASURE_KEY = "audio-player:measure"

function measuring(): boolean {
  try {
    return localStorage.getItem(MEASURE_KEY) === "1"
  } catch {
    return false
  }
}

function initialState(): AudioState {
  return {item: null, status: "cued", position: 0, duration: null, loop: false, rate: 1}
}

export class AudioController {
  onChange?: (state: AudioState) => void

  private readonly deps: AudioControllerDeps
  private readonly clock: Clock
  private readonly startTimeoutMs: number
  private readonly pollMs: number

  private current: AudioState = initialState()
  private adapter: AudioAdapter | null = null
  private adapterId = 0
  private metadataReady = false
  private wantPlay = false
  private poll: ReturnType<typeof setInterval> | null = null
  private startTimer: ReturnType<typeof setTimeout> | null = null
  private listening = false
  private sampleStart = false

  constructor(deps: AudioControllerDeps) {
    this.deps = deps
    this.clock = deps.clock ?? SYSTEM_CLOCK
    this.startTimeoutMs = deps.startTimeoutMs ?? 10_000
    this.pollMs = deps.pollMs ?? 100
  }

  get state(): Readonly<AudioState> {
    return this.current
  }

  /** Shows `item` ready to play without creating the element or setting a source (P1). */
  cue(item: AudioItem): void {
    this.release()
    this.update({item, status: "cued", position: startOf(item), duration: null, loop: item.loop})
  }

  /** Selects `item`, cued or playing at once (P8); a failed item is retried. */
  select(item: AudioItem, opts: {play: boolean}): void {
    this.cue(item)
    if (opts.play) this.begin()
  }

  togglePlay(): void {
    switch (this.current.status) {
      case "playing":
      case "loading":
        this.pause()
        break
      case "cued":
      case "paused":
      case "finished":
      case "failed":
        this.begin()
        break
    }
  }

  /** Back to the interval start, keeping the paused/playing state. */
  backToStart(): void {
    const {item, status} = this.current
    if (!item || !this.adapter || !this.metadataReady) return
    this.adapter.seek(startOf(item))
    this.update({position: startOf(item), status: status === "finished" ? "paused" : status})
  }

  setLoop(on: boolean): void {
    this.update({loop: on})
  }

  /** One of `SPEEDS`; kept across items until `resetForBlock`. */
  setRate(rate: number): void {
    const speed = SPEEDS.find(s => s === rate)
    if (speed === undefined) return
    this.update({rate: speed})
    this.applyRate()
    if (speed !== 1 && this.current.status === "playing") recordFeatureUse("speed_control")
  }

  /** New block focus: the speed goes back to 1× (the loop is reset by the next `cue`). */
  resetForBlock(): void {
    this.setRate(1)
  }

  /** Pauses without leaving the item (open in another tab, pagehide, other medium starts). */
  pause(): void {
    this.wantPlay = false
    const {status} = this.current
    if (status !== "playing" && status !== "loading") return
    this.clearTimers()
    this.adapter?.pause()
    this.update({status: "paused", position: this.readPosition()})
  }

  /** Releases the element and the source; the next `cue` starts clean (P10). */
  stop(): void {
    this.release()
    this.unlisten()
    this.update({...initialState(), rate: this.current.rate})
  }

  // --- internals ---

  private begin(): void {
    const {item, status} = this.current
    if (!item) return
    // A failed (or never started) item gets a fresh element; a paused one resumes its own.
    const fresh = !this.adapter || status === "failed"
    if (fresh) this.release()
    this.clearTimers()
    this.wantPlay = true
    this.listen()
    this.update({status: "loading"})

    if (!this.isOnline()) return this.fail()
    const url = safeUrl(item.url)
    if (url === null) return this.fail()
    this.startTimer = setTimeout(() => this.fail(), this.startTimeoutMs)

    try {
      if (fresh) {
        this.adapter = this.deps.adapter(this.events())
        this.adapter.setSource(url)
        this.applyRate()
      } else if (this.metadataReady) {
        this.startPlayback(status !== "paused")
      }
    } catch {
      this.fail()
    }
  }

  private startPlayback(fromStart: boolean): void {
    const {item} = this.current
    const adapter = this.adapter
    if (!item || !adapter) return
    if (fromStart && startOf(item) > 0) adapter.seek(startOf(item))
    else if (fromStart) adapter.seek(0)
    this.sampleStart = true
    recordFeatureUse("backing_audio")
    if (this.current.rate !== 1) recordFeatureUse("speed_control")
    const id = this.adapterId
    adapter.play().catch(() => {
      if (id === this.adapterId && this.current.status === "loading") this.fail()
    })
  }

  private events(): AudioAdapterEvents {
    const id = ++this.adapterId
    const live = () => id === this.adapterId
    return {
      onTime: () => live() && this.tick(),
      onMetadata: () => live() && this.handleMetadata(),
      onPlaying: () => live() && this.handlePlaying(),
      onEnded: () => live() && this.handleEnded(),
      onError: () => live() && this.handleError(),
    }
  }

  private handleMetadata(): void {
    this.metadataReady = true
    const {item, status} = this.current
    if (!item || !this.adapter) return
    this.update({duration: this.adapter.duration()})
    if (status === "loading" && this.wantPlay) this.startPlayback(true)
  }

  private handlePlaying(): void {
    const {status} = this.current
    if (status !== "loading" && status !== "paused") return
    if (status === "paused" && !this.wantPlay) return
    this.clearStartTimer()
    this.update({status: "playing", position: this.readPosition()})
    this.startPolling()
  }

  private handleEnded(): void {
    const {item, status, duration, loop} = this.current
    if (!item || (status !== "playing" && status !== "loading")) return
    if (loop) return this.restart(this.readPosition())
    const end = effectiveEnd(item, duration ?? this.adapter?.duration() ?? null)
    this.finish(end ?? this.readPosition())
  }

  /** The loop: back to the interval start and on playing (mirrors `ClipController.handleEnd`). */
  private restart(observed: number): void {
    const {item} = this.current
    const adapter = this.adapter
    if (!item || !adapter) return
    adapter.seek(startOf(item))
    this.sample("loop", observed)
    this.update({status: "playing", position: startOf(item)})
    const id = this.adapterId
    // The element pauses itself at the file end; a refused play leaves the item paused.
    adapter.play().catch(() => {
      if (id === this.adapterId && this.current.status === "playing") this.pause()
    })
    this.startPolling()
  }

  private handleError(): void {
    const {status} = this.current
    if (status === "loading" || status === "playing") this.fail()
  }

  /** Applies the pure decision to the current position (`timeupdate`, poll and visibility). */
  private tick(): void {
    const {item, status} = this.current
    if (!item || !this.adapter || status !== "playing") return
    const position = this.readPosition()
    const duration = this.adapter.duration()
    if (this.sampleStart) {
      this.sampleStart = false
      this.sample("start", position)
    }
    switch (decide(position, item, duration, this.current.loop)) {
      case "loop":
        this.restart(position)
        break
      case "finish":
        this.finish(effectiveEnd(item, duration) ?? position, position)
        break
      case "to_start":
        this.adapter.seek(startOf(item))
        this.update({position: startOf(item), duration})
        break
      default:
        this.update({position, duration})
    }
  }

  private finish(position: number, observed = position): void {
    this.wantPlay = false
    this.clearTimers()
    this.adapter?.pause()
    this.sample("finish", observed)
    this.update({status: "finished", position})
  }

  private fail(): void {
    this.wantPlay = false
    this.release()
    this.update({status: "failed"})
  }

  private release(): void {
    this.clearTimers()
    this.adapterId++
    this.metadataReady = false
    this.wantPlay = false
    const adapter = this.adapter
    this.adapter = null
    try {
      adapter?.destroy()
    } catch {
      /* releasing must never throw into the session */
    }
  }

  private applyRate(): void {
    try {
      this.adapter?.setRate(this.current.rate)
    } catch {
      /* a refused rate keeps playing at the element's own */
    }
  }

  private readPosition(): number {
    return this.adapter?.currentTime() ?? this.current.position
  }

  private startPolling(): void {
    if (this.poll) return
    this.poll = setInterval(() => this.tick(), this.pollMs)
  }

  private clearStartTimer(): void {
    if (this.startTimer) clearTimeout(this.startTimer)
    this.startTimer = null
  }

  private clearTimers(): void {
    if (this.poll) clearInterval(this.poll)
    this.poll = null
    this.clearStartTimer()
  }

  private readonly onVisibility = () => {
    if (document.visibilityState === "visible") this.tick()
  }

  private listen(): void {
    if (this.listening) return
    this.listening = true
    document.addEventListener("visibilitychange", this.onVisibility)
  }

  private unlisten(): void {
    this.listening = false
    document.removeEventListener("visibilitychange", this.onVisibility)
  }

  private isOnline(): boolean {
    return this.deps.online ? this.deps.online() : navigator.onLine !== false
  }

  private sample(event: AudioSample["event"], position: number): void {
    if (!measuring()) return
    const win = window as unknown as {__audioPlayerSamples?: (AudioSample & {at: number})[]}
    ;(win.__audioPlayerSamples ??= []).push({event, position, at: this.clock.now()})
  }

  private update(patch: Partial<AudioState>): void {
    this.current = {...this.current, ...patch}
    this.onChange?.(this.current)
  }
}

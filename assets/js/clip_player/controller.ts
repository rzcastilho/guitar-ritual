// Device-side clip playback: start/end/loop enforcement over a `VideoAdapter` (R-03, R-05).
// Nothing here talks to the server: no `fetch`, no `pushEvent` (FR-017).

import {recordFeatureUse} from "../feature_use"
import {SYSTEM_CLOCK, type Clock} from "../practice/timer"
import {
  SPEEDS,
  decide,
  effectiveEnd,
  failureOf,
  startOf,
  type Clip,
  type Failure,
  type Speed,
  type Status,
} from "./clip_model"
import {resetYouTubeApi} from "./youtube_api"

export interface VideoAdapter {
  /** `end` undefined plays to the end of the video. */
  load(videoId: string, start: number, end: number | undefined, autoplay: boolean): void
  play(): void
  pause(): void
  seek(seconds: number): void
  currentTime(): number
  duration(): number | null
  availableRates(): number[]
  setRate(rate: number): void
  destroy(): void
}

export type AdapterEvents = {
  /** The loaded video is cued (or already playing) and its duration is known. */
  onReady(): void
  onState(state: "playing" | "paused" | "ended" | "buffering" | "cued"): void
  onError(code: number): void
}

export type AdapterFactory = (host: HTMLElement, events: AdapterEvents) => Promise<VideoAdapter>

export type PlaybackState = {
  clip: Clip | null
  status: Status
  loop: boolean
  rate: Speed
  availableRates: Speed[]
  position: number
  duration: number | null
  failure: Failure | null
}

export type ClipControllerDeps = {
  adapter: AdapterFactory
  clock?: Clock
  online?: () => boolean
  loadTimeoutMs?: number
  pollMs?: number
  context: "session" | "preview"
}

export type ClipSample = {event: "start" | "loop" | "finish"; position: number}

const MEASURE_KEY = "clip-player:measure"

function measuring(): boolean {
  try {
    return localStorage.getItem(MEASURE_KEY) === "1"
  } catch {
    return false
  }
}

function initialState(): PlaybackState {
  return {
    clip: null,
    status: "idle",
    loop: false,
    rate: 1,
    availableRates: [...SPEEDS],
    position: 0,
    duration: null,
    failure: null,
  }
}

export class ClipController {
  readonly context: "session" | "preview"
  onChange?: (state: PlaybackState) => void

  private readonly host: HTMLElement
  private readonly deps: ClipControllerDeps
  private readonly clock: Clock
  private readonly loadTimeoutMs: number
  private readonly pollMs: number

  private current: PlaybackState = initialState()
  private adapter: VideoAdapter | null = null
  private adapterPromise: Promise<VideoAdapter | null> | null = null
  private adapterId = 0
  private epoch = 0
  private autoplay = false
  private poll: ReturnType<typeof setInterval> | null = null
  private loadTimer: ReturnType<typeof setTimeout> | null = null
  private listening = false
  private sampleStart = false

  /** `root` is the element the platform player is mounted into. */
  constructor(root: HTMLElement, deps: ClipControllerDeps) {
    this.host = root
    this.deps = deps
    this.context = deps.context
    this.clock = deps.clock ?? SYSTEM_CLOCK
    this.loadTimeoutMs = deps.loadTimeoutMs ?? 10_000
    this.pollMs = deps.pollMs ?? 250
  }

  get state(): Readonly<PlaybackState> {
    return this.current
  }

  select(clip: Clip, opts: {play: boolean}): void {
    const epoch = ++this.epoch
    this.clearTimers()
    this.autoplay = opts.play
    this.update({
      clip,
      status: "loading",
      loop: clip.loop,
      position: startOf(clip),
      duration: null,
      failure: null,
    })
    this.listen()

    if (!this.isOnline()) return this.fail("offline")
    this.loadTimer = setTimeout(() => this.failLoad(), this.loadTimeoutMs)

    void this.ensureAdapter().then(adapter => {
      if (!adapter || epoch !== this.epoch) return
      try {
        adapter.load(clip.videoId, startOf(clip), effectiveEnd(clip, null) ?? undefined, opts.play)
      } catch {
        this.failLoad()
      }
    })
  }

  /** Shows `clip` ready to play without creating the platform player (no platform request). */
  cue(clip: Clip): void {
    this.epoch++
    this.clearTimers()
    this.autoplay = false
    this.destroyAdapter()
    this.update({
      clip,
      status: "idle",
      loop: clip.loop,
      position: startOf(clip),
      duration: null,
      failure: null,
    })
  }

  /** New block focus: the speed goes back to 1× (the loop is reset by the next `select`). */
  resetForBlock(): void {
    this.update({rate: 1})
    this.adapter?.setRate(1)
  }

  togglePlay(): void {
    const {clip, status} = this.current
    if (!clip) return
    switch (status) {
      case "playing":
        this.pause()
        break
      case "ready":
      case "paused":
      case "finished":
        this.play(status !== "paused")
        break
      case "idle":
        this.select(clip, {play: true})
        break
      default:
        break
    }
  }

  backToStart(): void {
    const {clip, status} = this.current
    if (!clip || !this.adapter || !["ready", "playing", "paused", "finished"].includes(status)) return
    this.adapter.seek(startOf(clip))
    this.update({position: startOf(clip), status: status === "finished" ? "paused" : status})
  }

  setLoop(on: boolean): void {
    this.update({loop: on})
  }

  setRate(rate: number): void {
    const speed = SPEEDS.find(s => s === rate)
    if (speed === undefined || !this.current.availableRates.includes(speed)) return
    this.update({rate: speed})
    this.adapter?.setRate(speed)
    if (speed !== 1 && this.current.status === "playing") recordFeatureUse("speed_control")
  }

  retry(): void {
    if (this.current.status !== "failed" || !this.current.clip) return
    // A script that never answered must be injected again, not awaited again.
    this.destroyAdapter()
    resetYouTubeApi()
    this.select(this.current.clip, {play: true})
  }

  /** Pauses without leaving the clip (open on YouTube, pagehide). */
  pause(): void {
    this.autoplay = false
    if (this.current.status !== "playing") return
    this.adapter?.pause()
    this.stopPolling()
    this.update({status: "paused", position: this.readPosition()})
  }

  /** Destroys the platform player and goes back to idle. */
  stop(): void {
    this.epoch++
    this.clearTimers()
    this.unlisten()
    this.destroyAdapter()
    this.autoplay = false
    this.update({...initialState(), rate: this.current.rate})
  }

  // --- internals ---

  private play(fromStart: boolean): void {
    const {clip} = this.current
    if (!clip || !this.adapter) return
    if (fromStart) {
      this.adapter.seek(startOf(clip))
      this.update({position: startOf(clip)})
    }
    this.sampleStart = true
    this.adapter.play()
    if (this.current.rate !== 1) recordFeatureUse("speed_control")
    this.update({status: "playing"})
    this.startPolling()
  }

  private ensureAdapter(): Promise<VideoAdapter | null> {
    if (this.adapter) return Promise.resolve(this.adapter)
    if (this.adapterPromise) return this.adapterPromise

    const id = ++this.adapterId
    const live = () => id === this.adapterId
    const events: AdapterEvents = {
      onReady: () => live() && this.handleReady(),
      onState: state => live() && this.handleState(state),
      onError: code => live() && this.fail(failureOf(code, this.isOnline())),
    }

    const promise = Promise.resolve()
      .then(() => this.deps.adapter(this.host, events))
      .then(adapter => {
        if (!live()) {
          adapter.destroy()
          return null
        }
        this.adapter = adapter
        return adapter
      })
      .catch(() => {
        if (live()) this.failLoad()
        return null
      })
      .finally(() => {
        if (this.adapterPromise === promise) this.adapterPromise = null
      })
    this.adapterPromise = promise
    return promise
  }

  private handleReady(): void {
    const {clip, status} = this.current
    if (!clip || status !== "loading") return
    this.clearLoadTimer()
    const adapter = this.adapter
    const available = (adapter?.availableRates() ?? []).flatMap(r => SPEEDS.filter(s => s === r))
    const availableRates = available.length > 0 ? available : [1 as Speed]
    const rate = availableRates.includes(this.current.rate) ? this.current.rate : 1
    adapter?.setRate(rate)
    this.update({
      status: this.autoplay ? "playing" : "ready",
      availableRates,
      rate,
      duration: adapter?.duration() ?? null,
      position: startOf(clip),
    })
    if (this.autoplay) {
      this.sampleStart = true
      if (rate !== 1) recordFeatureUse("speed_control")
      this.startPolling()
    }
  }

  private handleState(state: "playing" | "paused" | "ended" | "buffering" | "cued"): void {
    const {status} = this.current
    switch (state) {
      case "ended":
        if (status === "playing" || status === "paused") this.handleEnd()
        break
      case "playing":
        if (status === "ready" || status === "paused") {
          this.update({status: "playing"})
          this.startPolling()
        }
        break
      case "paused":
        if (status === "playing") {
          this.stopPolling()
          this.update({status: "paused", position: this.readPosition()})
        }
        break
      default:
        break
    }
  }

  private handleEnd(): void {
    const {clip, loop, duration} = this.current
    if (!clip || !this.adapter) return
    if (loop) {
      this.adapter.seek(startOf(clip))
      this.adapter.play()
      this.sample("loop", startOf(clip))
      this.update({status: "playing", position: startOf(clip)})
      this.startPolling()
    } else {
      // Without a known end the video ended where it is: that is the end.
      this.finish(effectiveEnd(clip, duration ?? this.adapter.duration()) ?? this.readPosition())
    }
  }

  private finish(position: number, observed = position): void {
    this.adapter?.pause()
    this.stopPolling()
    this.sample("finish", observed)
    this.update({status: "finished", position})
  }

  /** Applies the pure decision to the current position (watchdog and visibility). */
  private tick(): void {
    const {clip, status, duration, loop} = this.current
    if (!clip || !this.adapter || status !== "playing") return
    const position = this.readPosition()
    if (this.sampleStart) {
      this.sampleStart = false
      this.sample("start", position)
    }
    switch (decide(status, position, clip, duration, loop)) {
      case "loop":
        this.adapter.seek(startOf(clip))
        this.sample("loop", position)
        this.update({position: startOf(clip)})
        break
      case "finish":
        this.finish(effectiveEnd(clip, duration) ?? position, position)
        break
      case "to_start":
        this.adapter.seek(startOf(clip))
        this.update({position: startOf(clip)})
        break
      default:
        this.update({position})
    }
  }

  private readPosition(): number {
    return this.adapter?.currentTime() ?? this.current.position
  }

  /** A script, timeout or adapter error: `offline` when the connection is down, else `load`. */
  private failLoad(): void {
    this.fail(this.isOnline() ? "load" : "offline")
  }

  private fail(failure: Failure): void {
    this.clearTimers()
    this.destroyAdapter()
    this.update({status: "failed", failure})
  }

  private destroyAdapter(): void {
    this.adapterId++
    this.adapterPromise = null
    this.adapter?.destroy()
    this.adapter = null
  }

  private startPolling(): void {
    if (this.poll) return
    this.poll = setInterval(() => this.tick(), this.pollMs)
  }

  private stopPolling(): void {
    if (this.poll) clearInterval(this.poll)
    this.poll = null
  }

  private clearLoadTimer(): void {
    if (this.loadTimer) clearTimeout(this.loadTimer)
    this.loadTimer = null
  }

  private clearTimers(): void {
    this.stopPolling()
    this.clearLoadTimer()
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

  private sample(event: ClipSample["event"], position: number): void {
    if (!measuring()) return
    const win = window as unknown as {__clipPlayerSamples?: (ClipSample & {at: number})[]}
    ;(win.__clipPlayerSamples ??= []).push({event, position, at: this.clock.now()})
  }

  private update(patch: Partial<PlaybackState>): void {
    this.current = {...this.current, ...patch}
    this.onChange?.(this.current)
  }
}

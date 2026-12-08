// Simulated platform player: position advances with the (fake) clock, rate-aware, with
// configurable duration, available rates and error injection. Use with `vi.useFakeTimers()`.

import type {AdapterEvents, AdapterFactory, VideoAdapter} from "../../js/clip_player/controller"

export type FakeVideoOptions = {
  duration?: number | null
  rates?: number[]
  /** ms until `onReady` after `load`; `Infinity` never becomes ready. */
  readyAfterMs?: number
  /** Error code reported instead of becoming ready. */
  errorCode?: number | null
  /** Stop and report `ended` when the position reaches the load's end (like `endSeconds`). */
  honorEnd?: boolean
}

export class FakeVideo implements VideoAdapter {
  readonly calls: string[] = []
  readonly loads: {videoId: string; start: number; end: number; autoplay: boolean}[] = []
  destroyed = false
  rate = 1
  options: Required<FakeVideoOptions>
  private base = 0
  private since: number | null = null
  private end = Infinity
  private timer: ReturnType<typeof setTimeout> | null = null

  constructor(readonly events: AdapterEvents, options: FakeVideoOptions = {}) {
    this.options = {duration: 1200, rates: [0.5, 0.75, 1], readyAfterMs: 50, errorCode: null, honorEnd: false, ...options}
  }

  load(videoId: string, start: number, end: number, autoplay: boolean): void {
    this.calls.push("load")
    this.loads.push({videoId, start, end, autoplay})
    this.base = start
    this.since = null
    this.end = end
    if (this.timer) clearTimeout(this.timer)
    if (this.options.readyAfterMs === Infinity) return
    this.timer = setTimeout(() => {
      if (this.destroyed) return
      if (this.options.errorCode !== null) return this.events.onError(this.options.errorCode)
      this.events.onReady()
      if (autoplay) this.play()
      else this.events.onState("cued")
    }, this.options.readyAfterMs)
  }

  play(): void {
    this.calls.push("play")
    this.base = this.currentTime()
    this.since = Date.now()
    this.events.onState("playing")
  }

  pause(): void {
    this.calls.push("pause")
    this.base = this.currentTime()
    this.since = null
    this.events.onState("paused")
  }

  seek(seconds: number): void {
    this.calls.push(`seek:${seconds}`)
    this.base = seconds
    if (this.since !== null) this.since = Date.now()
  }

  currentTime(): number {
    if (this.since === null) return this.base
    return this.base + ((Date.now() - this.since) / 1000) * this.rate
  }

  /** Delivers `ended` (and freezes) when the load's end has been reached while playing. */
  checkEnd(): void {
    if (this.options.honorEnd && this.since !== null && this.currentTime() >= this.end) {
      this.base = this.end
      this.since = null
      this.events.onState("ended")
    }
  }

  duration(): number | null {
    return this.options.duration
  }

  availableRates(): number[] {
    return this.options.rates
  }

  setRate(rate: number): void {
    this.calls.push(`rate:${rate}`)
    this.base = this.currentTime()
    if (this.since !== null) this.since = Date.now()
    this.rate = rate
  }

  destroy(): void {
    this.calls.push("destroy")
    this.destroyed = true
    if (this.timer) clearTimeout(this.timer)
  }
}

/** A factory that records every adapter it creates. */
export function fakeFactory(options: FakeVideoOptions = {}) {
  const adapters: FakeVideo[] = []
  const factory: AdapterFactory = async (_host, events) => {
    const video = new FakeVideo(events, options)
    adapters.push(video)
    return video
  }
  return {factory, adapters, last: () => adapters[adapters.length - 1]}
}

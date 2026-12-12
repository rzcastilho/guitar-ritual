import type {AudioAdapter, AudioAdapterEvents, AudioAdapterFactory} from "../../js/audio_player/controller"

export type FakeAudioOptions = {
  duration?: number
  /** Milliseconds from `setSource` to `loadedmetadata`; `Infinity` = never. */
  metadataAfterMs?: number
  /** Milliseconds from `play()` to the `playing` event; `Infinity` = never. */
  playingAfterMs?: number
  /** `play()` rejects. */
  rejectPlay?: boolean
  /** `error` event instead of metadata. */
  error?: boolean
}

/** A scripted `<audio>`: the position advances with `Date.now()` while playing (fake timers). */
export class FakeAudio implements AudioAdapter {
  calls: string[] = []
  sources: string[] = []
  destroyed = false
  private base = 0
  private since: number | null = null
  private readonly options: Required<FakeAudioOptions>

  constructor(
    readonly events: AudioAdapterEvents,
    options: FakeAudioOptions = {},
  ) {
    this.options = {duration: 600, metadataAfterMs: 50, playingAfterMs: 50, rejectPlay: false, error: false, ...options}
  }

  setSource(url: string): void {
    this.calls.push("setSource")
    this.sources.push(url)
    if (this.options.metadataAfterMs === Infinity) return
    setTimeout(() => {
      if (this.destroyed) return
      if (this.options.error) return this.events.onError()
      this.events.onMetadata()
    }, this.options.metadataAfterMs)
  }

  seek(seconds: number): void {
    this.calls.push(`seek:${seconds}`)
    this.base = seconds
    if (this.since !== null) this.since = Date.now()
  }

  play(): Promise<void> {
    this.calls.push("play")
    if (this.options.rejectPlay) return Promise.reject(new Error("NotAllowedError"))
    if (this.options.playingAfterMs !== Infinity) {
      setTimeout(() => {
        if (this.destroyed) return
        this.base = this.currentTime()
        this.since = Date.now()
        this.events.onPlaying()
      }, this.options.playingAfterMs)
    }
    return Promise.resolve()
  }

  pause(): void {
    this.calls.push("pause")
    this.base = this.currentTime()
    this.since = null
  }

  currentTime(): number {
    return this.since === null ? this.base : this.base + (Date.now() - this.since) / 1000
  }

  duration(): number | null {
    return this.options.duration
  }

  rates: number[] = []

  setRate(rate: number): void {
    this.rates.push(rate)
  }

  destroy(): void {
    this.calls.push("destroy")
    this.destroyed = true
  }
}

export function fakeAudioFactory(options: FakeAudioOptions = {}) {
  const instances: FakeAudio[] = []
  const factory: AudioAdapterFactory = events => {
    const fake = new FakeAudio(events, options)
    instances.push(fake)
    return fake
  }
  return {factory, instances, last: () => instances[instances.length - 1]!}
}

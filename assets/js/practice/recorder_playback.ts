// Playback of the recorder (contracts/recorder-engine.md § 4; research R-09): one `<audio>`
// element, so only one source plays at a time. It plays the review take or a kept recording from
// an object URL that is revoked as soon as the source changes. It never asks for the microphone.

export type PlaybackSource = {kind: "take"} | {kind: "recording"; id: string}
export type PlaybackEvents = {
  onChange(): void
  /** The source cannot be decoded (`error` event or `NotSupportedError`). */
  onUnplayable(source: PlaybackSource): void
}

const sameSource = (a: PlaybackSource, b: PlaybackSource): boolean =>
  a.kind === b.kind && (a.kind === "take" || (b.kind === "recording" && a.id === b.id))

export class RecorderPlayback {
  private audio: HTMLAudioElement | null = null
  private url: string | null = null
  private source: PlaybackSource | null = null
  private ownsPlay = 0

  constructor(
    private readonly events: PlaybackEvents,
    private readonly createAudio: () => HTMLAudioElement = () => new Audio(),
  ) {}

  /** Plays `audio` from `source`, or pauses/resumes when it is the current source. */
  toggle(source: PlaybackSource, audio: Blob): void {
    const element = this.element()
    if (this.source && sameSource(this.source, source)) {
      if (element.paused) this.play(source)
      else {
        element.pause()
        this.events.onChange()
      }
      return
    }
    this.release()
    this.url = URL.createObjectURL(audio)
    this.source = source
    element.src = this.url
    this.play(source)
  }

  /** Pauses and revokes the object URL; nothing is current afterwards. */
  stop(): void {
    const had = this.source !== null
    this.release()
    if (had) this.events.onChange()
  }

  current(): PlaybackSource | null {
    return this.source
  }

  positionMs(): number {
    if (!this.audio || !this.source) return 0
    const seconds = this.audio.currentTime
    return Number.isFinite(seconds) ? Math.max(seconds, 0) * 1000 : 0
  }

  playing(): boolean {
    return this.audio !== null && this.source !== null && !this.audio.paused
  }

  destroy(): void {
    this.release()
    this.audio = null
  }

  private element(): HTMLAudioElement {
    if (this.audio) return this.audio
    const audio = this.createAudio()
    audio.addEventListener("ended", () => this.stop())
    audio.addEventListener("pause", () => this.events.onChange())
    audio.addEventListener("playing", () => this.events.onChange())
    audio.addEventListener("timeupdate", () => this.events.onChange())
    audio.addEventListener("error", () => {
      const source = this.source
      if (!source) return
      this.release()
      this.events.onUnplayable(source)
      this.events.onChange()
    })
    this.audio = audio
    return audio
  }

  private play(source: PlaybackSource): void {
    const element = this.element()
    const token = ++this.ownsPlay
    let started: Promise<void> | undefined
    try {
      started = element.play()
    } catch {
      started = undefined
    }
    started?.then(
      () => this.events.onChange(),
      (error: unknown) => {
        // A pause or a newer source interrupts the request (AbortError): not a failure.
        if (token !== this.ownsPlay || !this.source || !sameSource(this.source, source)) return
        if ((error as {name?: unknown} | null)?.name !== "NotSupportedError") return
        this.release()
        this.events.onUnplayable(source)
        this.events.onChange()
      },
    )
    this.events.onChange()
  }

  private release(): void {
    this.ownsPlay += 1
    this.source = null
    if (this.audio) {
      this.audio.pause()
      this.audio.removeAttribute("src")
    }
    if (this.url) URL.revokeObjectURL(this.url)
    this.url = null
  }
}

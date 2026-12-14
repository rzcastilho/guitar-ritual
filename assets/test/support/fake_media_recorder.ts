// A scripted MediaRecorder (specs/044-recorder/contracts/recorder-engine.md § 2, research R-01, R-05).
// Install it with `FakeMediaRecorder.install()`; chunks arrive on `start(timeslice)` through `feed`.

export type FakeTrack = {
  stopped: boolean
  onended: (() => void) | null
  stop(): void
}

/** A fake `MediaStreamTrack`; `end()` plays the device being unplugged. */
export function fakeTrack(): FakeTrack {
  const track: FakeTrack = {
    stopped: false,
    onended: null,
    stop() {
      track.stopped = true
    },
  }
  return track
}

export type FakeStream = {
  tracks: FakeTrack[]
  getTracks(): FakeTrack[]
}

export function fakeStream(track: FakeTrack = fakeTrack()): FakeStream {
  return {tracks: [track], getTracks: () => [track]}
}

export class FakeMediaRecorder {
  /** Mime types `isTypeSupported` accepts; static so tests can narrow it per case. */
  static supported = new Set<string>(["audio/webm;codecs=opus", "audio/mp4", "audio/ogg;codecs=opus"])
  /** Every recorder constructed since `install()`. */
  static instances: FakeMediaRecorder[] = []
  /** When true, `stop()` never fires `onstop` (exercises the 2 s safety timeout). */
  static swallowStop = false

  static isTypeSupported(type: string): boolean {
    return FakeMediaRecorder.supported.has(type)
  }

  /** Replaces `globalThis.MediaRecorder`; returns the restore function. */
  static install(): () => void {
    const target = globalThis as unknown as {MediaRecorder?: unknown}
    const previous = target.MediaRecorder
    FakeMediaRecorder.reset()
    target.MediaRecorder = FakeMediaRecorder
    return () => {
      target.MediaRecorder = previous
    }
  }

  static reset(): void {
    FakeMediaRecorder.supported = new Set(["audio/webm;codecs=opus", "audio/mp4", "audio/ogg;codecs=opus"])
    FakeMediaRecorder.instances = []
    FakeMediaRecorder.swallowStop = false
  }

  state: "inactive" | "recording" = "inactive"
  mimeType: string
  timeslice: number | undefined
  options: {mimeType?: string; audioBitsPerSecond?: number}
  ondataavailable: ((event: {data: Blob}) => void) | null = null
  onstart: (() => void) | null = null
  onstop: (() => void) | null = null
  onerror: (() => void) | null = null

  constructor(
    readonly stream: FakeStream,
    options: {mimeType?: string; audioBitsPerSecond?: number} = {},
  ) {
    this.options = options
    this.mimeType = options.mimeType ?? ""
    FakeMediaRecorder.instances.push(this)
  }

  start(timeslice?: number): void {
    this.timeslice = timeslice
    this.state = "recording"
    this.onstart?.()
  }

  /** Delivers one chunk, as the recorder would every `timeslice` ms. */
  feed(bytes = 4): void {
    this.ondataavailable?.({data: new Blob([new Uint8Array(bytes)], {type: this.mimeType})})
  }

  stop(): void {
    if (this.state === "inactive") return
    this.state = "inactive"
    if (FakeMediaRecorder.swallowStop) return
    this.onstop?.()
  }

  /** The input track ended (microphone unplugged); the recorder keeps the chunks it has. */
  endTrack(): void {
    for (const track of this.stream.tracks) track.onended?.()
  }
}

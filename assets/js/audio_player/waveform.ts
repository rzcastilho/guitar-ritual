// Best-effort waveform of an audio file (#70). Playback never depends on it: the `<audio>`
// element plays without CORS, and this is a separate `fetch` that only works when the host
// allows it. Any failure (CORS, too big, timeout, decode, offline) gives `null`, never throws,
// and the player shows its plain progress bar instead.

/** Normalised peaks in `[0, 1]`, one per bucket. */
export type Peaks = number[]

export const PEAK_COUNT = 400
export const MAX_BYTES = 30 * 1024 * 1024
export const TIMEOUT_MS = 15_000

export type WaveformDeps = {
  fetch?: typeof fetch
  /** Decodes the file bytes into channel samples. */
  decode?: (bytes: ArrayBuffer) => Promise<Float32Array[]>
  maxBytes?: number
  timeoutMs?: number
}

export type PeaksLoader = (url: string) => Promise<Peaks | null>

/** Max absolute sample per bucket over every channel, scaled so the loudest bucket is 1. */
export function downsample(channels: Float32Array[], buckets = PEAK_COUNT): Peaks {
  const length = channels.reduce((max, c) => Math.max(max, c.length), 0)
  if (length === 0 || buckets <= 0) return []
  const count = Math.min(buckets, length)
  const peaks = new Array<number>(count).fill(0)
  for (const channel of channels) {
    for (let b = 0; b < count; b++) {
      const from = Math.floor((b * channel.length) / count)
      const to = Math.floor(((b + 1) * channel.length) / count)
      let max = peaks[b]
      for (let i = from; i < to; i++) {
        const v = Math.abs(channel[i])
        if (v > max) max = v
      }
      peaks[b] = max
    }
  }
  const loudest = Math.max(...peaks)
  return loudest > 0 ? peaks.map(p => p / loudest) : peaks
}

async function decodeWithWebAudio(bytes: ArrayBuffer): Promise<Float32Array[]> {
  const Offline = globalThis.OfflineAudioContext
  if (!Offline) throw new Error("no audio decoding")
  const buffer = await new Offline(1, 1, 44_100).decodeAudioData(bytes)
  return Array.from({length: buffer.numberOfChannels}, (_, i) => buffer.getChannelData(i))
}

/** The bytes of `response`, or `null` past `max` (by `Content-Length` or by counting). */
async function readCapped(response: Response, max: number): Promise<ArrayBuffer | null> {
  const declared = Number(response.headers.get("content-length"))
  if (Number.isFinite(declared) && declared > max) return null
  const reader = response.body?.getReader()
  if (!reader) {
    const bytes = await response.arrayBuffer()
    return bytes.byteLength > max ? null : bytes
  }
  const chunks: Uint8Array[] = []
  let total = 0
  for (;;) {
    const {done, value} = await reader.read()
    if (done) break
    total += value.byteLength
    if (total > max) {
      await reader.cancel().catch(() => undefined)
      return null
    }
    chunks.push(value)
  }
  const out = new Uint8Array(total)
  let offset = 0
  for (const chunk of chunks) {
    out.set(chunk, offset)
    offset += chunk.byteLength
  }
  return out.buffer
}

/** A loader with its own in-memory cache: one request per URL, failures remembered too. */
export function createPeaksLoader(deps: WaveformDeps = {}): PeaksLoader {
  const cache = new Map<string, Promise<Peaks | null>>()
  const doFetch = deps.fetch ?? globalThis.fetch?.bind(globalThis)
  const decode = deps.decode ?? decodeWithWebAudio
  const max = deps.maxBytes ?? MAX_BYTES
  const timeoutMs = deps.timeoutMs ?? TIMEOUT_MS

  const load = async (url: string): Promise<Peaks | null> => {
    if (!doFetch) return null
    const controller = typeof AbortController === "function" ? new AbortController() : null
    const timer = setTimeout(() => controller?.abort(), timeoutMs)
    try {
      const response = await doFetch(url, {mode: "cors", credentials: "omit", signal: controller?.signal})
      if (!response.ok) return null
      const bytes = await readCapped(response, max)
      if (!bytes) return null
      const peaks = downsample(await decode(bytes))
      return peaks.length > 0 ? peaks : null
    } catch {
      return null
    } finally {
      clearTimeout(timer)
    }
  }

  return url => {
    let entry = cache.get(url)
    if (!entry) {
      entry = load(url)
      cache.set(url, entry)
    }
    return entry
  }
}

/** The loader shared by the practice player and the editor preview. */
export const sharedPeaksLoader: PeaksLoader = (() => {
  let loader: PeaksLoader | null = null
  return (url: string) => (loader ??= createPeaksLoader())(url)
})()

export type WaveformFrame = {
  /** Interval start and end in seconds; `end` `null` = the file end. */
  start: number
  end: number | null
  position: number
  /** File length in seconds, `null` while unknown. */
  duration: number | null
}

// Design tokens only (Principle VIII); a missing token falls back to the element's own text colour.
const token = (el: Element, name: string) => {
  const style = getComputedStyle(el)
  return style.getPropertyValue(name).trim() || style.color
}

/**
 * Draws `peaks` on `canvas`: the whole file muted, the interval in the secondary colour, the
 * played part in the accent colour, and a playhead at `position`. Colours are design tokens.
 */
export function drawWaveform(canvas: HTMLCanvasElement, peaks: Peaks, frame: WaveformFrame): void {
  const ctx = canvas.getContext?.("2d")
  if (!ctx || peaks.length === 0) return
  const ratio = globalThis.devicePixelRatio || 1
  const width = Math.max(Math.round(canvas.clientWidth * ratio), 1)
  const height = Math.max(Math.round(canvas.clientHeight * ratio), 1)
  if (canvas.width !== width) canvas.width = width
  if (canvas.height !== height) canvas.height = height

  const muted = token(canvas, "--fm-color-border-subtle")
  const interval = token(canvas, "--fm-color-text-tertiary")
  const accent = token(canvas, "--fm-color-accent-default")

  const duration = frame.duration ?? 0
  const at = (seconds: number) => (duration > 0 ? (seconds / duration) * width : 0)
  const from = at(frame.start)
  const to = frame.end === null || duration <= 0 ? width : at(Math.min(frame.end, duration))
  const head = duration > 0 ? at(Math.min(frame.position, duration)) : from

  ctx.clearRect(0, 0, width, height)
  const bar = width / peaks.length
  const mid = height / 2
  peaks.forEach((peak, i) => {
    const x = i * bar
    const center = x + bar / 2
    ctx.fillStyle = center < from || center > to ? muted : center <= head ? accent : interval
    const h = Math.max(peak * height, ratio)
    ctx.fillRect(x, mid - h / 2, Math.max(bar - ratio * 0.5, ratio * 0.5), h)
  })
  if (duration > 0) {
    ctx.fillStyle = accent
    ctx.fillRect(Math.min(head, width - ratio), 0, ratio * 1.5, height)
  }
}

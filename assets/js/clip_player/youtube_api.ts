// Lazy loader of the YouTube IFrame API script (R-01, R-06). Nothing is requested at import:
// the first call comes from `ClipController.select()`.

export const IFRAME_API_URL = "https://www.youtube.com/iframe_api"

const DEFAULT_TIMEOUT_MS = 10_000

/** The part of the platform namespace this feature uses. */
export type YTNamespace = {
  Player: new (host: HTMLElement | string, options: Record<string, unknown>) => YTPlayer
  PlayerState: {ENDED: number; PLAYING: number; PAUSED: number; BUFFERING: number; CUED: number}
}

export type YTPlayer = {
  loadVideoById(options: {videoId: string; startSeconds: number; endSeconds?: number}): void
  cueVideoById(options: {videoId: string; startSeconds: number; endSeconds?: number}): void
  playVideo(): void
  pauseVideo(): void
  seekTo(seconds: number, allowSeekAhead: boolean): void
  getCurrentTime(): number
  getDuration(): number
  getAvailablePlaybackRates(): number[]
  setPlaybackRate(rate: number): void
  destroy(): void
}

type ApiWindow = Window & {YT?: YTNamespace; onYouTubeIframeAPIReady?: () => void}

let pending: Promise<YTNamespace> | null = null

export function loadYouTubeApi(opts: {timeoutMs?: number; doc?: Document} = {}): Promise<YTNamespace> {
  if (pending) return pending
  const doc = opts.doc ?? document
  const win = (doc.defaultView ?? window) as ApiWindow
  const timeoutMs = opts.timeoutMs ?? DEFAULT_TIMEOUT_MS

  const attempt = new Promise<YTNamespace>((resolve, reject) => {
    if (win.YT?.Player) return resolve(win.YT)

    const previous = win.onYouTubeIframeAPIReady
    let settled = false
    const timer = setTimeout(() => fail(new Error("youtube api timeout")), timeoutMs)

    function fail(error: Error) {
      if (settled) return
      settled = true
      clearTimeout(timer)
      win.onYouTubeIframeAPIReady = previous
      reject(error)
    }

    win.onYouTubeIframeAPIReady = () => {
      previous?.()
      if (settled) return
      settled = true
      clearTimeout(timer)
      resolve(win.YT as YTNamespace)
    }

    const script = doc.createElement("script")
    script.src = IFRAME_API_URL
    script.async = true
    script.addEventListener("error", () => fail(new Error("youtube api script error")))
    doc.head.appendChild(script)
  })

  pending = attempt
  // A failed load is forgotten so "Try again" injects the script again.
  attempt.catch(() => {
    if (pending === attempt) pending = null
  })
  return attempt
}

/** Test hook: forget a failed/finished load so "Try again" re-injects. */
export function resetYouTubeApi(): void {
  pending = null
}

// Pure model of the clip player (data-model.md § 3): no DOM, no timers, no platform.

export type Clip = {key: string; videoId: string; start: number; end: number; name: string; loop: boolean}

export type Status = "idle" | "loading" | "ready" | "playing" | "paused" | "finished" | "failed"

export type Failure = "offline" | "removed" | "embedding" | "load"

export type Decision = "none" | "loop" | "finish" | "to_start"

export const SPEEDS = [0.5, 0.75, 1] as const

export type Speed = (typeof SPEEDS)[number]

// Same pattern as `VideoClip.video_id` on the server (FR-016).
const VIDEO_ID = /^[A-Za-z0-9_-]{11}$/

/** The end the player honors: the clip end, never past the video's real length. */
export function effectiveEnd(clip: Clip, duration: number | null): number {
  return duration !== null && duration > clip.start ? Math.min(clip.end, duration) : clip.end
}

export function clipLength(clip: Clip, duration: number | null): number {
  return effectiveEnd(clip, duration) - clip.start
}

/** Seconds played inside the clip, clamped to `[0, length]`. */
export function elapsed(position: number, clip: Clip, duration: number | null): number {
  return Math.min(Math.max(position - clip.start, 0), clipLength(clip, duration))
}

export function decide(
  status: Status,
  position: number,
  clip: Clip,
  duration: number | null,
  loop: boolean,
): Decision {
  if (status !== "playing") return "none"
  if (position >= effectiveEnd(clip, duration)) return loop ? "loop" : "finish"
  if (position < clip.start) return "to_start"
  return "none"
}

/** `12 → "0:12"`, `135 → "2:15"`. */
export function formatClipTime(seconds: number): string {
  const whole = Math.max(Math.floor(seconds), 0)
  const m = Math.floor(whole / 60)
  const s = whole % 60
  return `${m}:${String(s).padStart(2, "0")}`
}

/** The watch URL at the clip start, or `null` when the id is not a valid video id. */
export function watchUrl(videoId: string, start: number): string | null {
  if (!VIDEO_ID.test(videoId)) return null
  const t = Math.max(Math.floor(Number.isFinite(start) ? start : 0), 0)
  return `https://www.youtube.com/watch?v=${videoId}&t=${t}s`
}

/** Why a video cannot play (data-model.md `Video failure`): offline wins over any platform code. */
export function failureOf(errorCode: number, online = true): Failure {
  if (!online) return "offline"
  if (errorCode === 100) return "removed"
  if (errorCode === 101 || errorCode === 150) return "embedding"
  return "load"
}

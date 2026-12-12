// Pure model of the clip player (data-model.md § 3): no DOM, no timers, no platform.

export type Clip = {
  key: string
  videoId: string
  /** Seconds, `null` = from the beginning (#70). */
  start: number | null
  /** Seconds, `null` = until the end of the video (#70). */
  end: number | null
  /** The name shown: the clip's own, the video title or "Clip n" (resolved by the caller). */
  name: string
  loop: boolean
}

export type Status = "idle" | "loading" | "ready" | "playing" | "paused" | "finished" | "failed"

export type Failure = "offline" | "removed" | "embedding" | "load"

export type Decision = "none" | "loop" | "finish" | "to_start"

export const SPEEDS = [0.5, 0.75, 1] as const

export type Speed = (typeof SPEEDS)[number]

// Same pattern as `VideoClip.video_id` on the server (FR-016).
const VIDEO_ID = /^[A-Za-z0-9_-]{11}$/

export const startOf = (clip: Clip): number => clip.start ?? 0

/**
 * The end the player honors: the clip end, never past the video's real length. Without an end
 * it is the video length, `null` while that is unknown (same rule as an audio item).
 */
export function effectiveEnd(clip: Clip, duration: number | null): number | null {
  const real = duration !== null && Number.isFinite(duration) && duration > startOf(clip) ? duration : null
  if (clip.end === null) return real
  return real === null ? clip.end : Math.min(clip.end, real)
}

/** Length of the played interval, or `null` while the video length is unknown and there is no end. */
export function clipLength(clip: Clip, duration: number | null): number | null {
  const end = effectiveEnd(clip, duration)
  return end === null ? null : end - startOf(clip)
}

/** Seconds played inside the clip, clamped to `[0, length]` when the length is known. */
export function elapsed(position: number, clip: Clip, duration: number | null): number {
  const length = clipLength(clip, duration)
  const played = Math.max(position - startOf(clip), 0)
  return length === null ? played : Math.min(played, length)
}

export function decide(
  status: Status,
  position: number,
  clip: Clip,
  duration: number | null,
  loop: boolean,
): Decision {
  if (status !== "playing") return "none"
  const end = effectiveEnd(clip, duration)
  if (end !== null && position >= end) return loop ? "loop" : "finish"
  if (position < startOf(clip)) return "to_start"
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
export function watchUrl(videoId: string, start: number | null): string | null {
  if (!VIDEO_ID.test(videoId)) return null
  const t = Math.max(Math.floor(start !== null && Number.isFinite(start) ? start : 0), 0)
  return `https://www.youtube.com/watch?v=${videoId}&t=${t}s`
}

/** Why a video cannot play (data-model.md `Video failure`): offline wins over any platform code. */
export function failureOf(errorCode: number, online = true): Failure {
  if (!online) return "offline"
  if (errorCode === 100) return "removed"
  if (errorCode === 101 || errorCode === 150) return "embedding"
  return "load"
}

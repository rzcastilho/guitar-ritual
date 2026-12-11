// Pure model of the audio player (data-model.md § 8): no DOM, no timers, no platform.

import {t} from "../i18n/catalog"
import {formatClipTime} from "../clip_player/clip_model"

export type AudioKind = "backing" | "reference"

export type AudioItem = {
  key: string
  url: string
  /** Seconds, `null` = from the beginning. */
  start: number | null
  /** Seconds, `null` = until the end of the file. */
  end: number | null
  name: string | null
  kind: AudioKind
  domain: string
}

export type AudioStatus = "cued" | "loading" | "playing" | "paused" | "finished" | "failed"

export type AudioDecision = "continue" | "finish" | "to_start"

export const startOf = (item: AudioItem): number => item.start ?? 0

/** The end the player honors: the item end, never past the file's real length. */
export function effectiveEnd(item: AudioItem, duration: number | null): number | null {
  const real = duration !== null && Number.isFinite(duration) && duration > startOf(item) ? duration : null
  if (item.end === null) return real
  return real === null ? item.end : Math.min(item.end, real)
}

/** Length of the played interval, or `null` while the file length is unknown and there is no end. */
export function intervalLength(item: AudioItem, duration: number | null): number | null {
  const end = effectiveEnd(item, duration)
  return end === null ? null : end - startOf(item)
}

/** Seconds played inside the interval, clamped to `[0, length]` when the length is known. */
export function elapsedIn(position: number, item: AudioItem, duration: number | null): number {
  const length = intervalLength(item, duration)
  const played = Math.max(position - startOf(item), 0)
  return length === null ? played : Math.min(played, length)
}

/** `"1:00–2:30"`, `"from 1:00"`, `"until 2:30"` or `"whole audio"`. */
export function intervalText(item: AudioItem): string {
  const {start, end} = item
  if (start !== null && end !== null)
    return t("audio.interval.range", {start: formatClipTime(start), end: formatClipTime(end)})
  if (start !== null) return t("audio.interval.from", {start: formatClipTime(start)})
  if (end !== null) return t("audio.interval.until", {end: formatClipTime(end)})
  return t("audio.interval.whole")
}

/** The name, or the domain when there is none. */
export function displayName(item: AudioItem): string {
  return item.name ?? item.domain
}

/** Only `https:` links are ever set as `src` or `href` (P12), whatever was stored. */
export function safeUrl(url: string): string | null {
  try {
    return new URL(url).protocol === "https:" ? url : null
  } catch {
    return null
  }
}

/** What to do with the current position of a playing item (P3, P4, P5). */
export function decide(position: number, item: AudioItem, duration: number | null): AudioDecision {
  const end = effectiveEnd(item, duration)
  if (end !== null && position >= end) return "finish"
  if (position < startOf(item)) return "to_start"
  return "continue"
}

/** `0:12 / 0:30`, or `0:12 / –` while the length is unknown. */
export function positionText(position: number, item: AudioItem, duration: number | null): string {
  const length = intervalLength(item, duration)
  return t("audio_player.position", {
    elapsed: formatClipTime(elapsedIn(position, item, duration)),
    length: length === null ? "–" : formatClipTime(length),
  })
}

// Pure rules of the clip recorder (contracts/recorder-engine.md § 1): the take limit, the container
// choice and the texts of the elapsed counter. No DOM, no clock.

import {formatClipTime} from "../clip_player/clip_model"

/** The longest take, in milliseconds (`data-model.md Recording.duration_ms`). */
export const MAX_TAKE_MS = 120_000

/** Containers tried in order (research R-02); the browser default `""` follows when none is accepted. */
export const MIME_CANDIDATES = [
  "audio/webm;codecs=opus",
  "audio/mp4;codecs=mp4a.40.2",
  "audio/mp4",
  "audio/ogg;codecs=opus",
]

export function chooseMimeType(isSupported: (type: string) => boolean): string {
  return MIME_CANDIDATES.find(type => isSupported(type)) ?? ""
}

/** `42_000 → "0:42"`; under one second reads "0:00". */
export function elapsedText(ms: number): string {
  return formatClipTime(Math.floor(ms / 1000))
}

/** `120_000 → "2:00"`. */
export function limitText(limitMs: number): string {
  return elapsedText(limitMs)
}

/** The share of the limit used, clamped to 0..1 (the 6-point bar). */
export function limitFraction(ms: number, limitMs: number): number {
  if (!(limitMs > 0)) return 0
  return Math.min(Math.max(ms / limitMs, 0), 1)
}

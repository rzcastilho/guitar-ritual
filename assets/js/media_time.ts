// Interval wording shared by videos and audios (#70): both take an optional start and end.

import {t} from "./i18n/catalog"
import {formatClipTime} from "./clip_player/clip_model"

/** `"1:00–2:30"`, `"from 1:00"`, `"until 2:30"`, or the medium's "whole" text from `wholeKey`. */
export function mediaIntervalText(start: number | null, end: number | null, wholeKey: string): string {
  if (start !== null && end !== null)
    return t("audio.interval.range", {start: formatClipTime(start), end: formatClipTime(end)})
  if (start !== null) return t("audio.interval.from", {start: formatClipTime(start)})
  if (end !== null) return t("audio.interval.until", {end: formatClipTime(end)})
  return t(wholeKey)
}

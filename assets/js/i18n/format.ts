import {t, tn} from "./catalog"

/**
 * The client's one formatter for durations (04-patterns.md § 5.3; constitution VIII, rule 3).
 * The server twin is `FretmonkWeb.Duration`; both read `duration.minutes` and `duration.hours`.
 */

/** A block duration: always a number and "min" ("15 min", "90 min"). */
export function formatBlock(minutes: number): string {
  return tn("duration.minutes", minutes)
}

/** A total: "45 min" below an hour, "3h 05" from an hour on. */
export function formatTotal(minutes: number): string {
  if (minutes < 60) return formatBlock(minutes)
  return t("duration.hours", {
    hours: String(Math.floor(minutes / 60)),
    minutes: String(minutes % 60).padStart(2, "0"),
  })
}

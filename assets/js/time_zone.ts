import type {DayNumber} from "./plan/model"

const FALLBACK_TIME_ZONE = "America/Sao_Paulo"

const WEEKDAYS: Record<string, DayNumber> = {Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6, Sun: 7}

/** A calendar date in the user's zone and its weekday (Monday = 1). */
export type LocalDate = {date: string; weekday: DayNumber}

function weekdayIn(now: Date, timeZone: string): DayNumber | undefined {
  const short = new Intl.DateTimeFormat("en-US", {timeZone, weekday: "short"}).format(now)
  return WEEKDAYS[short]
}

function isoDateIn(now: Date, timeZone: string): string {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(now)
  const part = (type: string) => parts.find(p => p.type === type)?.value ?? ""
  return `${part("year")}-${part("month")}-${part("day")}`
}

/**
 * The date and weekday of `now` in `timeZone`, falling back to America/Sao_Paulo when the
 * zone is empty or unknown (R-03, R-07). Only an unusable fallback yields Monday.
 */
export function localDateFor(
  now: Date = new Date(),
  timeZone: string | undefined = Intl.DateTimeFormat().resolvedOptions().timeZone,
): LocalDate {
  for (const zone of [timeZone, FALLBACK_TIME_ZONE]) {
    if (!zone) continue
    try {
      const weekday = weekdayIn(now, zone)
      if (weekday) return {date: isoDateIn(now, zone), weekday}
    } catch (error) {
      if (!(error instanceof RangeError)) throw error
    }
  }
  return {date: now.toISOString().slice(0, 10), weekday: 1}
}

/**
 * Today's day number (Monday = 1) in the browser's time zone, falling back to
 * America/Sao_Paulo when the zone is empty or unknown (R-07).
 */
export function todayFor(
  now: Date = new Date(),
  timeZone: string | undefined = Intl.DateTimeFormat().resolvedOptions().timeZone,
): DayNumber {
  return localDateFor(now, timeZone).weekday
}

/**
 * `now` as ISO-8601 with the offset `timeZone` has at that instant (`2026-12-08T10:04:05.123-03:00`),
 * so a logged entry keeps the wall-clock time the user saw. Falls back like `localDateFor`.
 */
export function isoWithOffset(
  now: Date = new Date(),
  timeZone: string | undefined = Intl.DateTimeFormat().resolvedOptions().timeZone,
): string {
  for (const zone of [timeZone, FALLBACK_TIME_ZONE]) {
    if (!zone) continue
    try {
      const parts = new Intl.DateTimeFormat("en-US", {
        timeZone: zone,
        hourCycle: "h23",
        year: "numeric",
        month: "2-digit",
        day: "2-digit",
        hour: "2-digit",
        minute: "2-digit",
        second: "2-digit",
      }).formatToParts(now)
      const n = (type: string) => Number(parts.find(p => p.type === type)?.value ?? "0")
      const wall = Date.UTC(n("year"), n("month") - 1, n("day"), n("hour"), n("minute"), n("second"))
      const offsetMinutes = Math.round((wall - (now.getTime() - now.getMilliseconds())) / 60000)
      const sign = offsetMinutes < 0 ? "-" : "+"
      const abs = Math.abs(offsetMinutes)
      const pad = (value: number, width = 2) => String(value).padStart(width, "0")
      const local = new Date(wall + now.getMilliseconds()).toISOString().slice(0, 23)
      return `${local}${sign}${pad(Math.floor(abs / 60))}:${pad(abs % 60)}`
    } catch (error) {
      if (!(error instanceof RangeError)) throw error
    }
  }
  return now.toISOString()
}

/**
 * LiveSocket connect params of the progress screen: the device zone (`""` when unavailable) and
 * today's date in it, so the server can resolve the user's calendar week.
 */
export function connectZoneParams(now: Date = new Date()): {time_zone: string; today: string} {
  let timeZone = ""
  try {
    timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone ?? ""
  } catch (error) {
    if (!(error instanceof RangeError)) throw error
  }
  return {time_zone: timeZone, today: localDateFor(now, timeZone || undefined).date}
}

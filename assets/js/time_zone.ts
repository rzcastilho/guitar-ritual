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

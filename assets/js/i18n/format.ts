import {currentLocale, t, tn} from "./catalog"
import {accidental, octaveOf, type Spelling} from "../music/theory"

/**
 * The client's one formatter for durations, numbers, dates and ordinals (04-patterns.md § 5.3;
 * constitution VIII, rule 3). The server twins are `FretmonkWeb.Duration` and
 * `FretmonkWeb.Format`; durations read `duration.minutes` and `duration.hours`, ordinals read
 * `format.ordinal`. Numbers and dates go through `Intl` with the document language.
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

/** A tempo range: "92→120 bpm" (04-patterns.md § 5.3; client twin of the server's `exercise.tempo_range`). */
export function formatTempoRange(start: number, target: number): string {
  return t("format.tempo_range", {start: String(start), target: String(target)})
}

/** A decimal with exactly `digits` fraction digits: "81.5" in en-US, "81,5" in pt-BR. */
export function formatDecimal(value: number, digits: number): string {
  return new Intl.NumberFormat(currentLocale(), {
    minimumFractionDigits: digits,
    maximumFractionDigits: digits,
  }).format(value)
}

/** A frequency with one decimal: "82.4 Hz" in en-US, "82,4 Hz" in pt-BR (client only, no server twin). */
export function formatFrequency(hz: number): string {
  return t("tuner.frequency", {value: formatDecimal(hz, 1)})
}

/** A note with its octave: "E2", "E♭2", "D♯3" (client only, no server twin). */
export function formatNoteName(midi: number, spelling: Spelling): string {
  const {letter, symbol} = accidental(midi, spelling)
  return t("note_reader.note", {note: `${letter.toUpperCase()}${symbol}`, octave: String(octaveOf(midi))})
}

/** A fixed-do solfege note with its octave: "Mi 2", "Mi♭ 2", "Ré♯ 3" (client only, no server twin). */
export function formatSolfegeName(midi: number, spelling: Spelling): string {
  const {letter, symbol} = accidental(midi, spelling)
  return t("note_reader.solfege_name", {
    syllable: t(`note_reader.solfege.${letter}`),
    accidental: symbol,
    octave: String(octaveOf(midi)),
  })
}

/**
 * Whole cents with their sign: "+20 cents", "−20 cents" (U+2212), "0 cents" (client only, no server
 * twin). The plural follows the absolute value.
 */
export function formatCents(rounded: number): string {
  const size = Math.abs(rounded)
  const sign = rounded > 0 ? "+" : rounded < 0 ? "\u2212" : ""
  return tn("note_reader.cents", size, {cents: `${sign}${size}`})
}

/** Whether the language shows the solfege line: the catalog flag `note_reader.show_solfege` is not empty. */
export function showsSolfege(): boolean {
  return t("note_reader.show_solfege") !== ""
}

/** A playback rate with at most two fraction digits: "0.75×" in en-US, "0,75×" in pt-BR. */
export function formatSpeed(rate: number): string {
  const speed = new Intl.NumberFormat(currentLocale(), {maximumFractionDigits: 2}).format(rate)
  return t("clip_player.speed.option", {speed})
}

/** Time of day: "2:32 PM" in en-US, "14:32" in pt-BR. */
export function formatTime(date: Date, timeZone?: string): string {
  return new Intl.DateTimeFormat(currentLocale(), {hour: "numeric", minute: "2-digit", timeZone}).format(date)
}

/** Day and month: "Dec 12" in en-US, "12 de dez." in pt-BR. */
export function formatDayMonth(date: Date, timeZone?: string): string {
  return new Intl.DateTimeFormat(currentLocale(), {month: "short", day: "numeric", timeZone}).format(date)
}

function calendarDay(date: Date, timeZone?: string): string {
  return new Intl.DateTimeFormat("en-CA", {year: "numeric", month: "2-digit", day: "2-digit", timeZone}).format(date)
}

/**
 * Day and time: "Today, 2:32 PM" / "Yesterday, 2:32 PM" (pt-BR "Hoje, 14:32"), else the day and
 * month with the time ("Dec 12, 2:32 PM"). `now` is injectable for tests.
 */
export function formatRelativeDay(date: Date, now: Date = new Date(), timeZone?: string): string {
  const time = formatTime(date, timeZone)
  const day = calendarDay(date, timeZone)
  if (day === calendarDay(now, timeZone)) return t("format.relative.today", {time})
  const yesterday = new Date(now.getTime() - 24 * 60 * 60 * 1000)
  if (day === calendarDay(yesterday, timeZone)) return t("format.relative.yesterday", {time})
  return t("format.relative.other", {day: formatDayMonth(date, timeZone), time})
}

/** An ordinal number: "3rd" in en-US, "3ª" in pt-BR. */
export function formatOrdinal(n: number): string {
  return tn("format.ordinal", n, {}, "ordinal")
}

/**
 * A recording's start: the localized medium date, a spaced middle dot, then the localized short
 * time ("Dec 14, 2026 · 7:42 PM", pt-BR "14 de dez. de 2026 · 19:42"). Client only, no server twin.
 */
export function formatRecordedAt(epochMs: number, timeZone?: string): string {
  const date = new Date(epochMs)
  const day = new Intl.DateTimeFormat(currentLocale(), {dateStyle: "medium", timeZone}).format(date)
  return `${day} · ${formatTime(date, timeZone)}`
}

const SIX_DAYS_MS = 6 * 24 * 60 * 60 * 1000

/**
 * When the kept plan was last confirmed (065, FR-014): the weekday and time within six days
 * ("Tuesday · 2:32 PM"), the date and time after ("Dec 14, 2026 · 2:32 PM"). Rendered in the zone
 * and language the plan was kept in, not the device's current ones. Client only, no server twin.
 */
export function formatConfirmedAt(iso: string, now: Date, locale: string, timeZone?: string): string {
  const date = new Date(iso)
  const time = new Intl.DateTimeFormat(locale, {hour: "numeric", minute: "2-digit", timeZone}).format(date)
  const recent = now.getTime() - date.getTime() <= SIX_DAYS_MS
  const day = new Intl.DateTimeFormat(locale, recent ? {weekday: "long", timeZone} : {dateStyle: "medium", timeZone}).format(date)
  return `${day} · ${time}`
}

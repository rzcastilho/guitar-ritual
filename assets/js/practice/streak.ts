// The week streak on the session summary (062, data-model.md § 3.1, contracts/ui-streak.md § 2).
// `projectStreak` is pure: it lays the sessions the device knows about over the last snapshot
// the server sent, so the summary counts the session just finished online or offline. The
// server's own figures replace the projection once the fact is confirmed (FR-023).

import {t, tn} from "../i18n/catalog"
import {el} from "./render"

/** What the server sends in the `load` and `streak` replies (data-model.md § 3). */
export type StreakSnapshot = {
  /** Monday of the week the snapshot was computed for. */
  week: string
  /** Weekdays (1–7) of `week` with a session. */
  practiced: number[]
  run_before: number
  longest: number
  last_run: number
  ever: boolean
}

export type StreakDay = {weekday: number; practiced: boolean; today: boolean}

export type StreakView =
  | {kind: "figures"; current: number; longest: number; days: StreakDay[]}
  | {kind: "saved"}

const DAY_MS = 86_400_000
const DAY_KEYS = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]

/** Days since the epoch of an ISO date; `NaN` when malformed. */
function dayNumber(iso: string): number {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso)
  if (!match) return Number.NaN
  return Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3])) / DAY_MS
}

/** Monday (as a day number) of the week that holds `day`. */
function mondayOf(day: number): number {
  return day - ((((day + 3) % 7) + 7) % 7)
}

/** Weekdays (1–7) of the dates that fall in the week starting on `monday`. */
function weekdaysIn(monday: number, dates: Iterable<string>): Set<number> {
  const found = new Set<number>()
  for (const date of dates) {
    const offset = dayNumber(date) - monday
    if (offset >= 0 && offset <= 6) found.add(offset + 1)
  }
  return found
}

/**
 * The summary figures for a session finished on `today` (device date). `localDates` are the
 * dates of the `session_completed` facts still in the outbox; today is always counted.
 * Without a usable snapshot the answer is `saved`: never a guessed number.
 */
export function projectStreak(snapshot: StreakSnapshot | null, today: string, localDates: string[]): StreakView {
  const todayNumber = dayNumber(today)
  if (!snapshot || Number.isNaN(todayNumber)) return {kind: "saved"}

  const monday = mondayOf(todayNumber)
  const gap = monday - dayNumber(snapshot.week)
  if (Number.isNaN(gap) || (gap !== 0 && gap !== 7)) return {kind: "saved"}

  const local = new Set([...localDates, today])
  const thisWeek = weekdaysIn(monday, local)
  let current: number
  if (gap === 0) {
    current = snapshot.run_before + 1
    for (const weekday of snapshot.practiced) thisWeek.add(weekday)
  } else {
    const previousCounted = snapshot.practiced.length > 0 || weekdaysIn(monday - 7, local).size > 0
    current = (previousCounted ? snapshot.run_before + 1 : 0) + 1
  }

  const todayWeekday = todayNumber - monday + 1
  return {
    kind: "figures",
    current,
    longest: Math.max(snapshot.longest, current),
    days: DAY_KEYS.map((_, index) => ({
      weekday: index + 1,
      practiced: thisWeek.has(index + 1),
      today: index + 1 === todayWeekday,
    })),
  }
}

function dayState(day: StreakDay): string {
  if (day.today) return t(day.practiced ? "practice.summary.streak.day.today_practiced" : "practice.summary.streak.day.today")
  return day.practiced ? t("practice.summary.streak.day.practiced") : ""
}

/** The `#practice-summary-streak` block for `view`; the same ids every time it is redrawn. */
export function renderStreak(view: StreakView, _density: "compact"): HTMLElement {
  const root = el("div", {id: "practice-summary-streak", class: "week-streak week-streak-compact", "data-kind": view.kind})
  if (view.kind === "saved") {
    root.append(el("p", {id: "practice-summary-streak-saved", class: "week-streak-saved"}, t("practice.summary.streak.saved")))
    return root
  }

  const days = el("ol", {
    id: "practice-summary-streak-days",
    class: "week-streak-days",
    "aria-label": t("practice.summary.streak.days"),
  })
  for (const day of view.days) {
    const name = t(`plan.day.${DAY_KEYS[day.weekday - 1]}`)
    const item = el("li", {
      id: `practice-summary-streak-day-${day.weekday}`,
      class: "week-streak-day",
      "data-practiced": String(day.practiced),
      "data-today": String(day.today),
    })
    const mark = el("span", {class: "week-streak-mark", "aria-hidden": "true"})
    if (day.practiced) mark.textContent = "✓"
    const state = dayState(day)
    item.append(
      mark,
      el("span", {class: "week-streak-day-label", "aria-hidden": "true"}, day.today ? t("practice.summary.streak.day.today") : name.slice(0, 3)),
      el("span", {class: "practice-visually-hidden"}, state ? `${name}, ${state}` : name),
    )
    days.append(item)
  }

  root.append(
    el("p", {id: "practice-summary-streak-current", class: "week-streak-current"}, tn("practice.summary.streak.current", view.current)),
    el("p", {id: "practice-summary-streak-longest", class: "week-streak-longest"}, tn("practice.summary.streak.longest", view.longest)),
    days,
  )
  return root
}

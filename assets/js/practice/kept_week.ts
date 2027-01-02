// The kept week (065, data-model.md § 1): the signed-in account's plan for the week that holds
// today, refreshed from `GET /practice/week` and kept in IndexedDB so the practice can start with
// no connection. The record is replaced only by a complete `200` of the current owner; every other
// outcome leaves it as it was (FR-002). Text inside it is user text and is rendered as plain text
// only (FR-025).

import type {LoadReply} from "./engine"
import {currentOwnerId} from "../session_owner"
import {localDateFor} from "../time_zone"
import {SIGN_OUT_OWED, sharedStore, type PracticeStore} from "./store"
import type {StreakSnapshot} from "./streak"

/** Payload version of the record; a record of another version is ignored, not migrated. */
export const KEPT_WEEK_SCHEMA = 1

export {SIGN_OUT_OWED}

/** The `ok` shape of a `load` reply, without the streak (kept week § 1 `KeptDay.opening`). */
export type KeptOpening = Omit<Extract<LoadReply, {status: "ok"}>, "streak">

export type KeptDay = {
  date: string
  weekday: number
  status: "ok" | "empty" | "no_plan"
  opening: KeptOpening | null
}

export type KeptWeek = {
  owner_id: string
  week_start: string
  week_end: string
  confirmed_at: string
  locale: "en" | "pt-BR"
  time_zone: string
  days: KeptDay[]
  streak: StreakSnapshot | null
  csrf_token: string
  /** Kept takes allowed per exercise (068, R-08); absent when the account has no limit. */
  max_kept_takes?: number
  /** The Pro tools the account lacked when the week was kept (069, FR-018); absent means none locked. */
  locked_tools?: string[]
  schema: number
}

export type FetchLike = (input: string, init?: RequestInit) => Promise<Response>

type Options = {store?: PracticeStore; fetch?: FetchLike}

async function storeOf(options: Options): Promise<PracticeStore> {
  return options.store ?? (await sharedStore()).store
}

function isKeptWeek(value: unknown): value is KeptWeek {
  if (typeof value !== "object" || value === null) return false
  const week = value as Partial<KeptWeek>
  return (
    week.schema === KEPT_WEEK_SCHEMA &&
    typeof week.owner_id === "string" &&
    typeof week.week_start === "string" &&
    typeof week.week_end === "string" &&
    typeof week.confirmed_at === "string" &&
    Array.isArray(week.days)
  )
}

/**
 * Asks the server for the week holding `date`. Resolves to the parsed `200` body, or `null` for
 * any other outcome (401, 422, 503, network error, unreadable body): the caller keeps what it has.
 */
export async function fetchKeptWeek(
  date: string,
  timeZone: string,
  options: Options = {},
): Promise<KeptWeek | null> {
  const doFetch: FetchLike = options.fetch ?? ((...args) => fetch(...args))
  const query = new URLSearchParams({date, tz: timeZone})
  try {
    const response = await doFetch(`/practice/week?${query}`, {
      headers: {accept: "application/json"},
      credentials: "same-origin",
      cache: "no-store",
    })
    if (response.status !== 200) return null
    const body: unknown = await response.json()
    return isKeptWeek(body) ? body : null
  } catch {
    return null
  }
}

// A confirmed sign-out removes the account's data from the device and then leaves the page. A
// refresh still in flight must not write the plan back in between (FR-017).
let sealed = false

/** From now on nothing is written to the kept weeks of this page; called by a confirmed sign-out. */
export function sealKeptWeek(): void {
  sealed = true
}

/**
 * Replaces the kept week only when `week.owner_id` is the current owner; also mirrors the streak
 * into the `streaks` store. Returns whether the record was written.
 */
export async function saveKeptWeek(
  week: KeptWeek | null,
  currentOwnerId: string | null,
  options: Options = {},
): Promise<boolean> {
  if (!week || !currentOwnerId || week.owner_id !== currentOwnerId || week.schema !== KEPT_WEEK_SCHEMA) {
    return false
  }
  const store = await storeOf(options)
  // Checked after the wait, right before each write is requested, so a write is always queued
  // ahead of the sign-out's removal or not at all.
  if (sealed) return false
  await store.putKeptWeek(week)
  if (week.streak && !sealed) await store.putStreak(week.owner_id, week.streak)
  return true
}

/** The kept week of `ownerId`, or `undefined` when absent or of another schema. */
export async function readKeptWeek(ownerId: string, options: Options = {}): Promise<KeptWeek | undefined> {
  const found = await (await storeOf(options)).getKeptWeek(ownerId)
  return isKeptWeek(found) ? found : undefined
}

/** Drops every other account's kept week (another account signed in, FR-020). */
export async function removeOthers(currentOwnerId: string, options: Options = {}): Promise<void> {
  await (await storeOf(options)).deleteOtherKeptWeeks(currentOwnerId)
}

/** The sign-out marker of the device, if a sign-out is still owed (FR-019). */
export async function readOwedMarker(options: Options = {}) {
  return (await storeOf(options)).getDevice(SIGN_OUT_OWED)
}

/**
 * Whether the kept week can start today's practice with no connection (data-model.md § 1):
 * same owner, no owed sign-out, today inside the kept week, a known schema.
 */
export function usableForToday(
  week: KeptWeek | undefined | null,
  ownerId: string | null,
  todayInZone: string,
  owedMarker: unknown,
): boolean {
  if (!week || !ownerId || owedMarker) return false
  if (week.schema !== KEPT_WEEK_SCHEMA || week.owner_id !== ownerId) return false
  return week.week_start <= todayInZone && todayInZone <= week.week_end
}

/** Wait before a refresh runs: page loads that follow each other make one request (R-07). */
export const REFRESH_DEBOUNCE_MS = 2000

type RefreshOptions = Options & {
  /** The owner of the page; the signed-in user of `body[data-user-id]` by default. */
  ownerId?: () => string | null
  online?: () => boolean
  now?: () => Date
  /** The device's IANA zone. */
  timeZone?: () => string | undefined
  /** Runs `task` when the browser is idle; the window's `requestIdleCallback` by default. */
  idle?: (task: () => void) => void
  delayMs?: number
  /** Called after the attempt with whether the record was written (tests). */
  done?: (written: boolean) => void
}

let refreshTimer: ReturnType<typeof setTimeout> | undefined

function whenIdle(task: () => void): void {
  if (typeof window !== "undefined" && "requestIdleCallback" in window) window.requestIdleCallback(() => task())
  else task()
}

/**
 * Refreshes the kept week in the background: debounced, at idle time, `cache: "no-store"`, only
 * for a signed-in owner who is online. It never throws and never touches the practice (FR-002):
 * a failed or refused answer leaves the record as it was.
 */
export function refreshKeptWeek(options: RefreshOptions = {}): void {
  clearTimeout(refreshTimer)
  refreshTimer = setTimeout(() => {
    const run = async () => {
      let written = false
      try {
        const owner = (options.ownerId ?? (() => currentOwnerId()))()
        const online = options.online ?? (() => typeof navigator === "undefined" || navigator.onLine !== false)
        if (owner && online()) {
          const zone = (options.timeZone ?? (() => Intl.DateTimeFormat().resolvedOptions().timeZone))()
          const today = localDateFor((options.now ?? (() => new Date()))(), zone)
          const week = await fetchKeptWeek(today.date, zone ?? "", options)
          written = await saveKeptWeek(week, owner, options)
        }
      } catch {
        /* a refresh that fails changes nothing */
      }
      options.done?.(written)
    }
    ;(options.idle ?? whenIdle)(() => void run())
  }, options.delayMs ?? REFRESH_DEBOUNCE_MS)
}

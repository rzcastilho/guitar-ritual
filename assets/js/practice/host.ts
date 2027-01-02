// What the practice engine needs from whoever runs it (065, research R-05): the day's content, the
// rest-day choice, the streak, and a signal that the connection is back. The LiveView hook is one
// host (`liveViewHost`); the offline shell answers from the kept week with the same interface, so
// one engine draws both and the timing code is the same in both (constitution Principle III).

import {t} from "../i18n/catalog"
import {formatConfirmedAt} from "../i18n/format"
import {parseLockedTools, type Capability} from "../pro_tools"
import type {DayReply, EngineIO, LoadReply} from "./engine"
import type {KeptDay, KeptWeek} from "./kept_week"
import {parseMaxKeptTakes} from "./recorder_model"
import type {PracticeStore} from "./store"
import type {StreakSnapshot} from "./streak"

/** The `streak` reply of the practice protocol (contracts/practice-streak-protocol.md § 2). */
export type StreakReply = {status: "ok"; streak: StreakSnapshot | null} | {status: "invalid" | "retry"}

export interface PracticeHost {
  /** The answers come from the kept week on this device, not from the server (065). */
  readonly keptPlan?: boolean
  /** The "Plan from …" text of a kept plan; undefined when the plan is live (065, FR-014). */
  planFrom?(): string | undefined
  /** The kept-takes limit the host knows (068): the kept week's; the live page reads the element's attribute. */
  maxKeptTakes?(): number | undefined
  /** The Pro tools the host knows are locked (069): the kept week's; the live page reads the element's attribute. */
  lockedTools?(): ReadonlySet<Capability>
  /** Today's opening for the device date. */
  load(date: string, weekday: number, onReply: (reply: LoadReply) => void): void
  /** Rest-day choice: the blocks of another weekday for the same device date. */
  loadDay(date: string, weekday: number, onReply: (reply: DayReply) => void): void
  /** The week streak after a completed session. */
  streak(date: string, onReply: (reply: StreakReply) => void): void
  /** Calls `callback` whenever the connection to the host is back; returns the way to stop. */
  onConnection(callback: () => void): () => void
}

/** The part of a LiveView hook the host needs. */
export type PushEventHook = {
  pushEvent: (event: string, payload: object, onReply: (reply: unknown) => void) => void
}

/** The LiveView host and the hook callback that signals a rejoin. */
export type LiveViewHost = PracticeHost & {reconnected(): void}

/** The host of the `PracticeEngine` hook: the same `pushEvent` calls the engine always made. */
export function liveViewHost(hook: PushEventHook): LiveViewHost {
  const listeners = new Set<() => void>()
  return {
    load: (date, weekday, onReply) =>
      hook.pushEvent("load", {date, weekday}, reply => onReply(reply as LoadReply)),
    loadDay: (date, weekday, onReply) =>
      hook.pushEvent("load_day", {date, weekday}, reply => onReply(reply as DayReply)),
    streak: (date, onReply) => hook.pushEvent("streak", {date}, reply => onReply(reply as StreakReply)),
    onConnection(callback) {
      listeners.add(callback)
      return () => void listeners.delete(callback)
    },
    reconnected() {
      for (const listener of [...listeners]) listener()
    },
  }
}

/** The offline shell's host: its week can be swapped for a newer one (US3). */
export type KeptWeekHost = PracticeHost & {replaceWeek(week: KeptWeek): void}

/** The engine's `io` over a host: `load`, `load_day` and `streak` events become host calls. */
export function engineIO(host: PracticeHost): EngineIO {
  return {
    push(event, payload, onReply) {
      const {date, weekday} = payload as {date: string; weekday: number}
      switch (event) {
        case "load":
          return host.load(date, weekday, reply => onReply(reply as LoadReply & DayReply))
        case "load_day":
          return host.loadDay(date, weekday, reply => onReply(reply as LoadReply & DayReply))
        case "streak":
          return host.streak(date, reply => onReply(reply as unknown as LoadReply & DayReply))
        default:
          throw new Error(`unknown practice event: ${event}`)
      }
    },
  }
}

/** The `load` reply of a day nothing is planned on: the same one the server sends for it. */
function emptyOpening(weekday: number): LoadReply {
  return {
    status: "ok",
    plan_id: null,
    plans: [],
    today_weekday: weekday,
    rest_day: true,
    day_counts: {},
    practiced_weekday: null,
    blocks: [],
    state: null,
    tempo_entries: [],
  }
}

/**
 * The opening of a day with the device's own day state laid over the server's (data-model.md § 4,
 * FR-031): the record of `(owner, date, weekday)` in `day_states` wins when its `saved_at` is newer
 * than the one the kept week holds, so a reload offline resumes the session where it stopped.
 */
async function withDeviceState(
  opening: LoadReply,
  store: PracticeStore,
  ownerId: string,
  date: string,
  weekday: number,
): Promise<LoadReply> {
  if (opening.status !== "ok") return opening
  try {
    const local = await store.getDayState(ownerId, date, weekday)
    const server = opening.state
    if (!local || (server && Date.parse(server.saved_at) >= Date.parse(local.saved_at))) return opening
    return {
      ...opening,
      state: {
        focus_block_id: local.focus_block_id,
        blocks: local.blocks,
        saved_at: local.saved_at,
        counted_block_ids: local.counted_block_ids,
        running_since: local.running_since,
      },
    }
  } catch {
    return opening
  }
}

/**
 * The host of the offline shell (065, R-05): every answer comes from the kept week, in the shape
 * the server's reply has, so the engine cannot tell the two apart. With a `store`, today's opening
 * also carries the device's own newer day state (FR-031).
 */
export function keptWeekHost(week: KeptWeek, options: {store?: PracticeStore} = {}): KeptWeekHost {
  const byDate = (date: string): KeptDay | undefined => week.days.find(day => day.date === date)
  const byWeekday = (weekday: number): KeptDay | undefined => week.days.find(day => day.weekday === weekday)

  return {
    keptPlan: true,
    replaceWeek(next) {
      week = next
    },
    maxKeptTakes() {
      return parseMaxKeptTakes(week.max_kept_takes)
    },
    lockedTools() {
      return parseLockedTools(week.locked_tools)
    },
    planFrom() {
      const when = formatConfirmedAt(week.confirmed_at, new Date(), week.locale === "en" ? "en-US" : "pt-BR", week.time_zone)
      return t("practice.offline.plan_from", {when})
    },
    load(date, weekday, onReply) {
      const day = byDate(date)
      if (!day) return onReply({status: "invalid"})
      switch (day.status) {
        case "no_plan":
          return onReply({status: "no_plan"})
        case "empty":
          return onReply(emptyOpening(weekday))
        case "ok": {
          // The last streak the server gave: the summary offline projects over it (FR-033).
          const opening: LoadReply = day.opening
            ? {...day.opening, status: "ok", streak: week.streak}
            : emptyOpening(weekday)
          const {store} = options
          if (!store) return onReply(opening)
          void withDeviceState(opening, store, week.owner_id, date, weekday).then(onReply)
          return
        }
      }
    },
    loadDay(date, weekday, onReply) {
      const day = byWeekday(weekday)
      if (!day || !byDate(date)) return onReply({status: "invalid"})
      if (day.status === "no_plan") return onReply({status: "no_plan"})
      const opening = day.opening
      if (day.status === "empty" || !opening || opening.blocks.length === 0) return onReply({status: "empty"})
      onReply({
        status: "ok",
        plan_id: opening.plan_id,
        plans: opening.plans,
        practiced_weekday: weekday,
        blocks: opening.blocks,
        state: opening.state,
        tempo_entries: opening.tempo_entries,
      })
    },
    streak: (_date, onReply) => onReply({status: "ok", streak: week.streak}),
    onConnection(callback) {
      window.addEventListener("online", callback)
      return () => window.removeEventListener("online", callback)
    },
  }
}

// The offline app shell (065, contracts/service-worker-offline.md § Shell boot decision): the
// cached `/offline` document the worker serves when `/practice` does not answer. With a kept week
// that covers today it starts the practice engine on the kept-week host; otherwise it leaves the
// offline notice as it is. Nothing here reaches the network.

import {t} from "./i18n/catalog"
import {mountPracticeEngine, type Engine} from "./practice/engine"
import {startOutbox} from "./practice/outbox"
import {sharedStore} from "./practice/store"
import {keptWeekHost, type KeptWeekHost} from "./practice/host"
import {readKeptWeek, readOwedMarker, refreshKeptWeek, usableForToday, type KeptWeek} from "./practice/kept_week"
import {createPlanReplacer} from "./practice/replace_plan"
import {setShellSession, storedOwnerId} from "./session_owner"
import {localDateFor} from "./time_zone"

export type BootDecision =
  /** Mount the practice engine on the kept week. */
  | {kind: "practice"}
  /** Keep the notice; `backToPractice` adds the link to `/practice` (a kept plan covers today). */
  | {kind: "notice"; backToPractice: boolean}

export type BootInput = {
  path: string
  week: KeptWeek | undefined | null
  ownerId: string | null
  /** The date in the kept week's zone. */
  today: string
  owedMarker: unknown
}

/** The decision table of the contract; pure, so it is tested without a document. */
export function bootDecision({path, week, ownerId, today, owedMarker}: BootInput): BootDecision {
  if (!usableForToday(week, ownerId, today, owedMarker)) return {kind: "notice", backToPractice: false}
  const day = week?.days.find(d => d.date === today)
  // A week kept with no active plan has nothing to open: the notice, without the link.
  if (!day || day.status === "no_plan") return {kind: "notice", backToPractice: false}
  return path === "/practice" ? {kind: "practice"} : {kind: "notice", backToPractice: true}
}

/** The new plan shows within seconds of the connection returning (SC-009). */
const REFRESH_AFTER_ONLINE_MS = 500

function languageOf(week: KeptWeek): string {
  return week.locale === "en" ? "en-US" : "pt-BR"
}

function show(id: string, visible: boolean): void {
  const node = document.getElementById(id)
  if (node) node.hidden = !visible
}

/** Starts the shell: reads the device, decides, and draws the practice or the notice. */
export async function bootOfflineShell(path: string = window.location.pathname): Promise<BootDecision> {
  const ownerId = storedOwnerId()
  let week: KeptWeek | undefined
  let owedMarker: unknown
  try {
    week = ownerId ? await readKeptWeek(ownerId) : undefined
    owedMarker = await readOwedMarker()
  } catch {
    // Storage that cannot be read is the same as no kept week.
    week = undefined
  }

  const today = localDateFor(new Date(), week?.time_zone).date
  const decision = bootDecision({path, week, ownerId, today, owedMarker})

  if (decision.kind === "notice") {
    show("offline-notice-back-to-practice", decision.backToPractice)
    // The way back is then the page's only accent fill; "Try again" becomes a text link.
    const notice = document.getElementById("offline-notice")
    if (decision.backToPractice) notice?.setAttribute("data-back-to-practice", "")
    else notice?.removeAttribute("data-back-to-practice")
    return decision
  }

  // `decision.kind === "practice"` implies the week exists.
  const kept = week as KeptWeek
  document.documentElement.lang = languageOf(kept)
  const root = document.getElementById("practice-offline-root")
  if (!root) return {kind: "notice", backToPractice: false}

  if (!document.getElementById("practice-heading")) {
    const heading = document.createElement("h1")
    heading.id = "practice-heading"
    heading.textContent = t("practice.heading")
    document.getElementById("practice-offline")?.prepend(heading)
  }
  show("offline-notice", false)
  show("practice-offline", true)
  // The shell has no account markup: the kept week names the owner and the token for the facts
  // (R-06), so the engine mirrors the day and the outbox keeps and sends what is done offline.
  setShellSession({ownerId: kept.owner_id, csrfToken: kept.csrf_token})
  let store
  try {
    store = (await sharedStore()).store
  } catch {
    store = undefined
  }
  const host = keptWeekHost(kept, {store})
  const mounted = await mountPracticeEngine(root, host)
  await startOutbox().catch(() => {})
  if (mounted) keepPlanFresh(kept, host, mounted.engine)
  return decision
}

/**
 * The connection is back (065, R-06): the kept week is refreshed, and a newer plan replaces the
 * shown one in place once no block, metronome, tuner or recorder is running. Nothing reloads.
 */
function keepPlanFresh(kept: KeptWeek, host: KeptWeekHost, engine: Engine): void {
  let shown = kept
  const replacer = createPlanReplacer({
    busy: () => engine.busy(),
    current: () => shown,
    apply(week) {
      shown = week
      host.replaceWeek(week)
      void engine.replacePlan()
    },
  })
  window.addEventListener("online", () => {
    refreshKeptWeek({
      delayMs: REFRESH_AFTER_ONLINE_MS,
      done: written => {
        if (!written) return
        void readKeptWeek(kept.owner_id)
          .then(week => {
            // The refresh issued a fresh token for the facts the outbox sends (R-06).
            if (week) setShellSession({ownerId: week.owner_id, csrfToken: week.csrf_token})
            replacer.offer(week)
          })
          .catch(() => {})
      },
    })
  })
}

/** Runs the shell when the document is the offline shell. */
export function initOfflineShell(): void {
  if (!document.body.hasAttribute("data-offline-shell")) return
  void bootOfflineShell()
}

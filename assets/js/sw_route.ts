// The routing table of the service worker as a pure function (065, contracts/service-worker-
// offline.md § Navigation routing). `sw.ts` applies the decision; nothing here touches the network
// or a cache, so the table is tested without a worker.

/** How long `/practice` waits for the network before the cached shell is shown (FR-001). */
export const PRACTICE_RACE_MS = 5000

export type RouteRequest = {
  method: string
  /** `request.mode`; only `"navigate"` is a page navigation. */
  mode: string
  /** Absolute URL of the request. */
  url: string
  /** Origin of the worker. */
  origin: string
}

export type RouteState = {
  /** A `device.sign_out_owed` marker exists (FR-019). */
  signOutOwed: boolean
}

export type Route =
  /** Not a page the worker handles: let the browser do it. */
  | {kind: "ignore"}
  /** Same-origin GET that is not a navigation: the cached copy when there is one, else the network. */
  | {kind: "cache-first"}
  /** Network answer; on error the cached shell. */
  | {kind: "network-or-shell"}
  /** `/practice`: the network answer within `ms`, else the cached shell (a late answer is discarded). */
  | {kind: "race", ms: number}
  /** An owed sign-out first: `POST /sign-out/device`, delete the marker, then `then`. */
  | {kind: "sign-out-first", then: "network-or-shell"}

/** Decides how the worker answers `request` given what the device holds. */
export function swRoute(request: RouteRequest, state: RouteState): Route {
  if (request.method !== "GET") return {kind: "ignore"}

  if (request.mode !== "navigate") {
    return new URL(request.url).origin === request.origin ? {kind: "cache-first"} : {kind: "ignore"}
  }

  if (state.signOutOwed) return {kind: "sign-out-first", then: "network-or-shell"}

  return new URL(request.url).pathname === "/practice"
    ? {kind: "race", ms: PRACTICE_RACE_MS}
    : {kind: "network-or-shell"}
}

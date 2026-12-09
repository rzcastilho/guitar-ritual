# Data Model: Loading, Saving and Offline States

**Feature**: `012-system-states` | **Date**: 2026-12-08

This feature adds **no database table, column or migration** and changes no stored data. Its
entities are client-side state machines plus catalog entries and test seams. Storage that already
exists (the plan's in-memory `SyncQueue`, the practice IndexedDB outbox) is observed, never changed
(FR-015).

## 1. Save state (per indicator)

One instance per indicator: `plan` (`#plan-save-indicator`), `exercise` (`#exercise-save-indicator`),
`tempo` (`#tempo-log-save-indicator`), and the existing `theme` control (`#theme-save-status`).

| Field | Type | Notes |
|---|---|---|
| `state` | `"idle" \| "saving" \| "saved" \| "not_saved"` | `idle` renders nothing (empty region). |
| `savedTimer` | timer \| null | Set on `saved`; fires after exactly `SAVED_VISIBLE_MS = 3000` → `idle`. |
| `onRetry` | `() => void` | Host action for "Try again" (see contracts/client-modules.md § 1). |

**Transitions**

| From | Event | To | Side effect |
|---|---|---|---|
| any | `saving()` | `saving` | cancels `savedTimer` |
| `saving` / `not_saved` / `idle` | `saved()` | `saved` | (re)starts the 3 s timer |
| `saved` | timer fires | `idle` | — |
| any | `notSaved()` | `not_saved` | cancels `savedTimer`; text node `role="alert"` |
| `not_saved` | 3 s pass | `not_saved` | none — persists until a save succeeds (US1-4) |
| `not_saved` | "Try again" | (host decides) | host resends → normally `saving()` |
| any | `clear()` | `idle` | used when a validation/conflict message takes over |

**Host mapping** (who calls what):

| Host | `saving()` | `saved()` | `notSaved()` | `clear()` |
|---|---|---|---|---|
| Plan (`SyncQueue.onActivity`) | `sending` | `idle` after the queue empties with `ok` | `failed` while `navigator.onLine` | `invalid`/`full`/`gone`/`unavailable` rejection |
| Exercise editor (hook) | submit while connected and online | `exercise:save_result` `saved` | result `failed`; 10 s without result; submit while offline/disconnected | result `invalid`/`stale`/`deleted_elsewhere` |
| Tempo log (engine ← outbox) | `sending` of a `tempo_*` fact | `outcome: sent` and no `tempo_*` fact of the owner left | `outcome: retry` while `navigator.onLine` | `outcome: held` / `dropped` |
| Theme (011, unchanged rules) | after 300 ms without reply | reply `ok:true` | reply `ok:false`, 5 s timeout, push failure | — |

Invariant: while offline (`navigator.onLine === false`) the plan and tempo hosts never call
`notSaved()`; their items take the pending form instead (§ 3).

## 2. Connection state (one per page)

Owned by `assets/js/states/connection.ts`.

| Field | Type | Notes |
|---|---|---|
| `offline` | boolean | `true` on window `offline`, or socket `onError` while `navigator.onLine === false`; `false` on window `online` or socket `onOpen`. Unchanged detection from `offline_indicator.ts`. |
| `context` | `"practice" \| "plan" \| "general"` | From `#offline-banner[data-offline-context]`, set by the layout from `current_destination` (`:practice`, `:plan`, anything else / public pages). |
| `sources` | `Map<string, () => number>` | Pending-count sources: `outbox` (all signed-in pages), `plan` (while `PlanBoard` is mounted). |
| `waiting` | integer ≥ 0 | Sum of the sources; recomputed on `pendingChanged()`. |

Rendering rules: banner `hidden` ⇔ `!offline`; tag `hidden` ⇔ `waiting === 0`; tag text
`tn("offline.pending", waiting)`. Banner texts come only from the client catalog (§ 6), set by
`connection.ts`: `.offline-banner-title` ← `t("offline.title")`, `.offline-banner-detail` ←
`t("offline.text.<context>")`. The server renders these elements empty (no offline Gettext ids).

**Counting** (FR-009): each outbox record of the signed-in owner counts as one (`block_completed`,
`tempo_logged`, `tempo_deleted`, `session_completed`, `day_state`); on the plan screen, each queued
`SyncQueue` change plus each notes value still debouncing counts as one. A coalesced `day_state`
replaces its predecessor in the outbox, so it is never counted twice (SC-005).

## 3. Pending entry (rendering attribute)

Not stored by this feature; derived from existing queues.

| On-screen item | Source of truth | Pending when |
|---|---|---|
| Plan block `#block-<id>` | `SyncQueue.pending()` references `block_id` | queue is in its unsaved state (after a failure, disconnected/offline, or re-applied after reload) |
| Plan day `#day-<n>` | a pending change of a block on that day, or an `add` to that day | same |
| Practice block row | outbox record with that `block_id` (or inside `blocks[]`) | record present |
| Tempo token `#tempo-entry-<id>` / summary tempo line | `TempoEntry.pending` (outbox `pendingEntryIds()`) | record present — survives reload (IndexedDB) |

Rendering: `data-pending="true"` + `.pending-meta` text `offline.item_pending` appended to the
item's metadata line; removed when confirmed (contracts/ui-states.md § 5).

## 4. Load state (per region)

Owned by `LoadState` (`assets/js/states/load_state.ts`).

| Field | Type | Notes |
|---|---|---|
| `phase` | `"idle" \| "pending" \| "skeleton" \| "failed"` | `pending` = started, skeleton not yet shown. |
| `skeletonTimer` | timer | `SKELETON_DELAY_MS = 300`. |
| `timeoutTimer` | timer | `LOAD_TIMEOUT_MS = 10_000`. |
| `attempt` | integer | Incremented by `start()`; late replies of an older attempt are ignored. |

| From | Event | To |
|---|---|---|
| `idle` / `failed` | `start()` | `pending` (sets `aria-busy="true"`, `aria-label`) |
| `pending` | 300 ms | `skeleton` |
| `pending` / `skeleton` | `succeed()` | `idle` (busy removed, content shown) |
| `pending` / `skeleton` | `fail()` or 10 s | `failed` (failure block, busy removed) |
| `failed` | "Try again" | host restarts → `start()` |

Regions: `#exercises-region` (list rows, name `state.loading.exercises`), `#plan-board` (list
rows, `state.loading.plan`), `#practice-engine` (card, `state.loading.session`).

## 5. Video failure

`Failure = "offline" | "removed" | "embedding" | "load"` (`assets/js/clip_player/clip_model.ts`).

| Input | Failure |
|---|---|
| any error while `navigator.onLine === false` | `offline` |
| player error 100 | `removed` |
| player error 101 or 150 | `embedding` |
| any other code (2, 5), script load failure, load timeout | `load` (retry button kept) |

## 6. Catalog entries

Client (`assets/js/i18n/locales/{pt-BR,en}.json`), all in both languages:

| Key | en | Kind |
|---|---|---|
| `offline.title` | You're offline. | string |
| `offline.text.practice` | Timer and metronome keep working. Videos come back with the connection. | string |
| `offline.text.plan` | Your plan changes are kept on this screen and saved when the connection returns. | string |
| `offline.text.general` | What's on screen stays available. Saving and videos come back with the connection. | string |
| `offline.pending` | one: `{count} entry waiting to sync` / other: `{count} entries waiting to sync` | plural |
| `offline.item_pending` | not saved yet | string |
| `state.loading.exercises` / `.plan` / `.session` | Loading exercises / Loading your plan / Loading the session | string |
| `state.load_failed.exercises.title` | Couldn't load your exercises. | string |
| `state.load_failed.plan.title` | Couldn't load your plan. | string |
| `state.load_failed.session.title` | Couldn't load today's session. | string |
| `state.load_failed.text` | Check your connection and try again. | string |
| `media.video.unavailable.title` | This video can't be played here. | string |
| `media.video.reason.offline` | You're offline. It will play when the connection returns. | string |
| `media.video.reason.removed` | The video was removed or made private. | string |
| `media.video.reason.embedding` | The owner doesn't allow it to play on other sites. | string |
| `media.video.reason.load` | It didn't load. | string |
| `media.video.open_on_youtube` | Open on YouTube | string |
| `state.saving`, `state.saved`, `state.not_saved`, `common.retry` | (existing, reused) | string |

Server Gettext (`priv/gettext/default.pot`, `en`, `pt_BR`): `state.loading.exercises`,
`state.load_failed.exercises.title`, `state.load_failed.text`, `common.retry` (exercise list,
server-rendered). Obsolete keys removed are listed in research.md R-09.

## 7. Test seams (test builds only)

| Seam | Key | Effect |
|---|---|---|
| `POST /__test__/loads/fail-next` `screen=exercises\|plan\|practice` | `{:load, screen}` | next load of that screen raises `DBConnection.ConnectionError` once (→ failure reply / state) |
| `POST /__test__/loads/delay-next` `screen`, `ms` (≤ 15000) | `{:load_delay, screen}` | next load of that screen sleeps `ms` before answering, once |
| existing `fail-next-save`, `fail-next-change`, `fail-next-fact` | — | drive Not saved on the three indicators |

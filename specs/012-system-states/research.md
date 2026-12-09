# Research: Loading, Saving and Offline States

**Feature**: `012-system-states` (breakdown `008-design-system/003-system-states`) | **Date**: 2026-12-08

The Technical Context of [plan.md](./plan.md) had no `NEEDS CLARIFICATION` left after reading the
spec's clarification session and the code built by slices 001–011. Each decision below resolves a
"how" question that the spec leaves to the plan. Every decision was taken from what the code does
today (file references are repository-relative).

## Starting point (what exists today)

| Concern | Today | File |
|---|---|---|
| Offline indicator | Empty `#offline-indicator` at the top of `<body>` (above the top bar), filled with `offline.indicator` on `offline` / socket error while `navigator.onLine === false`, hidden on `online` / socket open | `lib/guitar_ritual_web/components/layouts/root.html.heex`, `assets/js/offline_indicator.ts` |
| Plan saving | In-memory `SyncQueue`: one change at a time, 10 s reply timeout, back-off `1,2,4,8,16,30` s, `onStatus("unsaved" \| "resending" \| "saved")` written as text into `#plan-status`; queued blocks/days get a `.plan-unsaved` marker | `assets/js/plan/sync.ts`, `assets/js/plan/board.ts` |
| Plan load | `PlanBoard` pushes `load`; no timeout, no failure state, no server rescue | `assets/js/plan/board.ts`, `lib/guitar_ritual_web/live/plan_live.ex` |
| Exercise editor save | LiveView `phx-submit="save"`; `save_state: :failed` renders `exercise.save.failed` in `#exercise-alert`; success renders `exercise.saved` in `#exercise-status`; offline submit is intercepted by the `ExerciseEditor` hook and shows the same failed text from a `<template>` | `lib/guitar_ritual_web/live/exercise_editor_live.ex`, `assets/js/exercise_editor.ts` |
| Exercise list | Server-rendered stream; search/category `phx-change` → `push_patch` → `handle_params` re-queries; no failure handling (a DB error crashes the LiveView) | `lib/guitar_ritual_web/live/exercises_live.ex` |
| Practice load | `PracticeEngine` pushes `load`; `retry` reply → "Retrying…" notice and automatic back-off; initial text `practice.loading` | `assets/js/practice/engine.ts`, `lib/guitar_ritual_web/live/practice_live.ex` |
| Practice facts | IndexedDB outbox, `POST /practice/facts`, 10 s timeout, same back-off; emits `{type: "change", pending, held}`; tempo entries carry `pending` and render `practice.tempo_log.pending`; blocks render `.practice-pending-mark`; header `#practice-sync` "Waiting to send (n)" | `assets/js/practice/outbox.ts`, `assets/js/practice/tempo_log.ts`, `assets/js/practice/engine.ts` |
| Video failure | `Failure = "unavailable" \| "load"`; codes 2/100/101/150 → unavailable; failure box with one text and a retry button (retry only for `load`) | `assets/js/clip_player/clip_model.ts`, `assets/js/clip_player/view.ts` |
| Save indicator look | Already built for the theme control (slice 011): spinner / check / warning, `state.saving`, `state.saved`, `state.not_saved`, `common.retry`, `.theme-save-*` CSS, reduced-motion static spinner | `assets/js/theme.ts`, `assets/css/app.css` |
| Fault seams | `FaultInjection.fail_next!/1` + `/__test__/*` routes compiled only with `:test_routes` | `lib/guitar_ritual/exercises/fault_injection.ex`, `lib/guitar_ritual_web/router.ex` |

## R-01 — One client module for every save indicator

- **Decision**: Extract the indicator rendering that `assets/js/theme.ts` already has into
  `assets/js/states/save_indicator.ts`: a `SaveIndicator` controller with `saving()`, `saved()`,
  `notSaved()`, `clear()`, `attach(el)` and an `onRetry` callback. It owns the 3 s "Saved" timer
  (restarted on every `saved()`, cancelled by `saving()`/`notSaved()`), keeps the current state so a
  host that redraws its DOM (the tempo log) can re-attach it, and renders the DOM fixed in
  [contracts/ui-states.md](./contracts/ui-states.md) § 3. The theme control is migrated to it and
  keeps its own 300 ms "Saving…" delay and 5 s timeout from slice 011.
- **Rationale**: FR-013 requires one look on every screen; the look, strings, icons and the
  reduced-motion rule already exist and were reviewed in 011. One controller makes the "exactly
  3 s", "restart on new save" and "Not saved persists" rules testable once with Vitest fake timers.
- **Alternatives considered**: a HEEx function component per screen (the plan and the tempo log
  are drawn by client hooks under `phx-update="ignore"`, so the server cannot render their state);
  copying `theme.ts` code three times (drift).

## R-02 — Plan: one indicator in the header line, driven by the existing `SyncQueue`

- **Decision**: `#plan-save-indicator` (`role="status"`, `phx-update="ignore"`) sits in the plan
  `page_header` aside next to `#plan-summary`. `SyncQueue` gains a single observation callback
  `onActivity("sending" | "idle" | "failed")` and a public `retryNow()` (the existing private method,
  exposed). Mapping:
  - `sending` (a change goes in flight) → **Saving…**
  - `idle` after an `ok` that empties the queue → **Saved** (3 s)
  - `failed` (reply timeout, `retry` reply, or the push throws) **while `navigator.onLine` is
    true** → **Not saved** + "Try again". The automatic back-off keeps running unchanged (FR-015).
  - socket drop or any failure **while `navigator.onLine` is false** → indicator untouched; the
    queued blocks/days take the pending form (R-06) and are counted in the banner (R-05). On
    reconnect the existing `reconnected()` resend makes the indicator go Saving… → Saved.
  - "Try again" → `flushNotes()` then `retryNow()`: skips the back-off and sends the latest content
    on screen (debounced notes typed after the failure are flushed first).
- **"Refusal" scope (headless assumption)**: the clarification lists "server error, refusal or no
  reply". A `retry` reply (the server refused to apply because of its own failure) and a rejected
  push are refusals and show **Not saved**. Validation outcomes (`invalid`, `full`, `gone`,
  `unavailable`) keep their existing specific messages in `#plan-alert` / on the field and clear
  the indicator, because resending them can never succeed and FR-016 asks for messages that say
  what happened. *Rejected*: showing "Not saved … Try again" for validation refusals (a retry
  button that can never work).
- **Rationale**: the queue already sends in order and keeps a failed head in place, so "a later
  Saved of an older save never hides a failure" holds by construction: `idle` fires only when the
  whole queue is confirmed. The text announcements written into `#plan-status`
  (`plan.status.unsaved/resending/all_saved`) are replaced by the indicator's own polite region;
  `#plan-alert` stays for rejections.
- **Alternatives considered**: one indicator per block (rejected by the clarification); a new
  queue (FR-015 forbids changing queueing).

## R-03 — Exercise editor: indicator next to Save, owned by the `ExerciseEditor` hook

- **Decision**: `#exercise-save-indicator` (`phx-update="ignore"`) is placed in `.form-actions`
  right after `#save-exercise`. The hook shows **Saving…** on the form's submit (when connected and
  online), starts a 10 s timer, and the server answers every save attempt with
  `push_event("exercise:save_result", %{status: ...})` ([contracts/live-events.md](./contracts/live-events.md) § 2):
  `saved` → **Saved**; `failed` (the existing `:failed` branch: DB error) → **Not saved**;
  `invalid`, `stale`, `deleted_elsewhere` → indicator cleared (field errors and the existing
  conflict dialogs speak). No reply in 10 s → **Not saved**. Submit while offline or disconnected
  (the existing interception) → **Not saved** instead of the `<template>` alert text; every field
  stays as typed. "Try again" → `form.requestSubmit()` with the current field values.
- **What it replaces**: the `exercise.save.failed` paragraph in `#exercise-alert`, the
  `#exercise-offline-message` template and the `exercise.saved` paragraph in `#exercise-status`.
  The duplicate-name warning stays in `#exercise-status`. The clarification mentions an existing
  "view exercises" link after save; the code has none (it renders `exercise.saved` only), so the
  existing `#back-to-list` link is what "stays as it is today". `phx-disable-with` on the button
  stays.
- **Rationale**: the editor saves on an explicit submit (no queue), so a hook-side controller with a
  server result event is the smallest change that gives the same states and timing as the plan.
- **Alternatives considered**: server-rendered indicator with `Process.send_after/3` for the 3 s
  clear (cannot show "Saving…" before the reply nor detect "no reply", and would be a second
  implementation of the same timing).

## R-04 — Tempo log: indicator next to the log button, driven by outbox observation events

- **Decision**: `#tempo-log-save-indicator` is rendered inside `#tempo-log` right after
  `#tempo-log-add`. The `Outbox` emits two additional observation events — `{type: "sending",
  fact}` before each `send` and `{type: "outcome", fact, outcome}` after it — without changing
  when or how facts are sent. The engine keeps one `SaveIndicator` for the tempo log:
  - a `tempo_logged`/`tempo_deleted` fact starts sending → **Saving…**
  - it is confirmed (`sent`) and no `tempo_*` fact of the owner remains → **Saved** (3 s)
  - outcome `retry` while `navigator.onLine` → **Not saved** + "Try again" (`outbox.retryNow()`)
  - `retry` while offline → indicator untouched; tempo tokens take the pending form; banner counts.
  - `held` (401/403) keeps its existing sign-in notice; `dropped` (422/413) keeps its existing
    rejection alert; both clear the indicator.
  The engine re-attaches the indicator after every `refreshTempoViews()` redraw.
- **Rationale**: the outbox is shared by every page and a Web Lock; observation-only events keep
  FR-015 intact. Other fact kinds (block completed, session completed, day state) have no indicator
  of their own (the spec names only the tempo log) and are visible through the pending form and the
  banner count.
- **Alternatives considered**: polling the store (lags, no "Saving…"), giving every fact kind an
  indicator (out of scope).

## R-05 — Offline banner below the top bar, one client module, per-screen text, waiting tag

- **Decision**: Replace `#offline-indicator` (root layout) with `#offline-banner`, rendered by
  `Layouts.frame/1` and `Layouts.public/1` directly after `</header>` inside `.gr-container`,
  `hidden`, `role="status"`, `aria-live="polite"`, `phx-update="ignore"`, with
  `data-offline-context="plan" | "practice" | "general"` derived from `current_destination`
  (LiveView still patches attributes of an ignored container on navigation). The module
  `assets/js/states/connection.ts` replaces `assets/js/offline_indicator.ts`, keeping its detection
  exactly (window `offline`/`online`; socket `onError` while `navigator.onLine === false`; socket
  `onOpen`), re-finds the element on `phx:page-loading-stop`, and renders title, context text and
  the tag ([contracts/ui-states.md](./contracts/ui-states.md) § 4). No debounce, no close button.
- **Waiting count**: a small registry in the same module, `registerPendingSource(id, count)` +
  `pendingChanged()`. Sources: the outbox (registered by `startOutbox()` on every signed-in page;
  counts the signed-in owner's records — a new `ownerPending` field computed in the existing
  `update()`), and the plan board while mounted (`sync.pending().length` + notes waiting to be
  sent). Tag text `offline.pending` with `tn` plurals; hidden at 0.
- **Rationale**: the banner must sit below the top bar (P § 3.2) but the root layout renders above
  it; both layouts already own the header. Event-driven updates meet the 1 s budget (SC-004).
- **Alternatives considered**: keep the element in the root and position it with CSS (wrong DOM
  order for reading and focus); a LiveView-rendered banner (cannot see `navigator.onLine` and would
  vanish exactly when the socket drops).

## R-06 — Pending form: one CSS rule, applied by every client renderer; dashed reserved

- **Decision**: An item not yet confirmed by the server gets `data-pending="true"`; CSS gives it
  `border: 2px dashed var(--gr-color-border-neutral-emphasis)` without changing size (the normal
  border width is compensated with padding so the shape is identical), and a
  `<span class="pending-meta">` with `offline.item_pending` ("not saved yet") appended to its
  metadata line, joined with the spaced middle dot. Applied to: plan `.plan-block` and `.plan-day`
  (replacing `.plan-unsaved` markers), practice block rows (replacing `.practice-pending-mark`),
  tempo tokens `.tempo-entry` and the summary's tempo lines (replacing `.tempo-entry-pending`).
- **When an item counts as pending**: plan — a queued change exists *and* the queue is in its
  unsaved state (after a failure, while disconnected/offline, or re-applied after a reload); a
  change confirmed on its first attempt never flashes the form. Practice — the outbox still holds a
  fact for it (persisted in IndexedDB, so the form survives an offline reload).
- **Dashed audit**: five existing rules use dashed borders and are changed: invalid inputs
  (`app.css` ~l.570 → solid 3px danger, the error text and icon already carry the meaning),
  template origin badge (~l.657 → solid border on `bg.selected`), clip thumbnail placeholder
  (~l.934 → solid `border.control`), rest day `.plan-day[data-rest]` (~l.1112 → solid; the "Rest
  day" label carries it), disabled block action (~l.1399 → solid, secondary text, already
  `aria-disabled`). A stylesheet test asserts `dashed` appears only in the pending rule.
- **Rationale**: FR-011 and P § 3.2 "dashed means not on the server yet everywhere and nothing
  else"; 04 § 4.5 requires the words, not the border alone.
- **Alternatives considered**: dotted borders for the old uses (visually too close to dashed, would
  defeat the rule).

## R-07 — Load states: one controller, three screens

- **Decision**: `assets/js/states/load_state.ts` exports `SKELETON_DELAY_MS = 300`,
  `LOAD_TIMEOUT_MS = 10_000` and a `LoadState` controller: `start()` (clears any failure, arms the
  300 ms skeleton timer and the 10 s timeout, sets `aria-busy="true"` + `aria-label` on the region),
  `succeed()` (removes skeleton/busy; content replaces it), `fail()` (renders the failure block).
  Skeleton DOM builders in `assets/js/states/skeleton.ts` (list rows and card), all shapes
  `aria-hidden="true"`, no animation. Server-side equivalents are function components in a new
  `lib/guitar_ritual_web/components/state_components.ex` (`list_skeleton/1`, `load_failed/1`) for
  the server-rendered exercise list.
  - **Exercise list**: a new `ExerciseList` hook on `#exercises-region` starts the load on the
    filter form's input/change (the `phx-change` that becomes a `push_patch`) and on
    `reconnected()`; the server pushes `exercises:loaded` with `status: "ok" | "failed"` at the end
    of every connected `handle_params` and of `retry_load`. `handle_params` rescues
    `DBConnection.ConnectionError` / `Postgrex.Error`, assigns `load_failed?: true` and renders
    `#exercises-load-failed` in place of the list (not an error page). "Try again" →
    `phx-click="retry_load"`. The first (dead + connected) render already has content → no
    skeleton (US3-6).
  - **Plan**: `Board.load()` runs inside `LoadState` on `#plan-board`; `PlanLive` `load` gains a
    rescue → `%{status: "retry"}`; `retry` reply or timeout → failure; "Try again" → `load()`.
    Reconnect reloads keep the current board on screen (the board is already drawn; only a first
    load shows the skeleton).
  - **Practice session**: `Engine.load()` runs inside `LoadState` on `#practice-engine`, card
    skeleton instead of the `practice.loading` text; a `retry` reply or the 10 s timeout shows the
    failure state; the existing automatic back-off retry keeps running behind it (not removed, to
    stay within FR-015's spirit), and "Try again" cancels the wait and loads now. The `load_day`
    (rest-day choice) path keeps its existing alert behavior.
- **Rationale**: identical rules (delay, timeout, a11y) in one place; SC-002 ("by 300 ms plus one
  frame") is met by a single `setTimeout`.
- **Alternatives considered**: CSS-only delay with `phx-*-loading` classes (does not cover client
  hook loads nor the 10 s failure); `phx:page-loading-*` events (not fired for `phx-change`
  replies that patch).

## R-08 — Video that cannot play: four reasons from the failure

- **Decision**: `Failure` becomes `"offline" | "removed" | "embedding" | "load"`;
  `failureOf(code, online)`: `online === false` → `offline`; `100` → `removed` (not found / private);
  `101`, `150` → `embedding`; anything else (2, 5, player script failure, load timeout) → `load`.
  The failure box inside the existing 16:9 `.clip-player-video.gr-media` area shows an icon, title
  `media.video.unavailable.title` (weight 600), the reason `media.video.reason.<failure>` in
  `text.secondary`, the existing retry button only for `load`, and an "Open on YouTube" link built
  with the existing `watchUrl(videoId, start)` (`target="_blank" rel="noopener noreferrer"`).
- **Rationale**: the YouTube IFrame API error codes distinguish exactly these cases; the clip
  address helper already exists and validates the id.
- **Alternatives considered**: a generic reason for all cases (the spec fixes four).

## R-09 — Texts: client catalog for client-drawn states, Gettext for server-drawn ones

- **Decision**: New/renamed client keys in `assets/js/i18n/locales/{pt-BR,en}.json`
  (`offline.title`, `offline.text.{practice,plan,general}`, `offline.pending` {one, other},
  `offline.item_pending`, `state.loading.{exercises,plan,session}`,
  `state.load_failed.{exercises,plan,session}.title`, `state.load_failed.text`,
  `media.video.unavailable.title`, `media.video.reason.{offline,removed,embedding,load}`,
  `media.video.open_on_youtube`); `state.saving/saved/not_saved` and `common.retry` are reused.
  Server Gettext ids for the server-rendered list states (`state.loading.exercises`,
  `state.load_failed.exercises.title`, `state.load_failed.text`, `common.retry`). Obsolete keys
  removed in the same change: `offline.indicator`, `offline.pending_retry`, `plan.unsaved`,
  `plan.status.unsaved/resending/all_saved`, `practice.tempo_log.pending`,
  `practice.block.pending_mark`, `practice.load.retrying` (if unused after R-07),
  `clip_player.failure.*`, `exercise.saved`, `exercise.save.failed`. The coverage tests
  (`test/guitar_ritual_web/catalog_coverage_test.exs`, `assets/test/catalog.test.ts`) are updated.
- **Rationale**: Principle V; every key exists in both languages in the same change; plurals via
  the existing `tn` / `ngettext`.

## R-10 — Announcements

- **Decision**: Each indicator container is `role="status"` (polite); the "Not saved" text node
  carries `role="alert"` (immediate), as the 011 control does. The banner is `role="status"`; only
  its appearance is announced (its text is set once when shown; the tag updates are not
  re-announced beyond the polite region's normal behavior). Skeleton regions: `aria-busy="true"`
  and `aria-label` = `state.loading.*`; shapes `aria-hidden`. The failure title is focusable
  (`tabindex="-1"`) but focus is not moved (the user did not act).
- **Rationale**: 04 § 4.4 table; FR-006.

## R-11 — Reduced motion and widths

- **Decision**: The spinner animation is wrapped in `@media (prefers-reduced-motion: no-preference)`
  (a static ring otherwise); no shimmer exists; banner and indicator wrap their text (flex-wrap,
  the tag drops below the text under 480 px). Verified by Playwright at 320 and 1440 in pt-BR.
- **Rationale**: FR-014, the edge cases on Portuguese text length.

## R-12 — Test seams for loads

- **Decision**: Two test-only routes, compiled only with `:test_routes`:
  `POST /__test__/loads/fail-next` (`screen=exercises|plan|practice`) arms
  `FaultInjection.fail_next!({:load, screen})`, and `POST /__test__/loads/delay-next`
  (`screen`, `ms` ≤ 15000) stores a one-shot delay read by `FaultInjection.maybe_delay!({:load, screen})`
  (sleeps in test builds; a no-op function in production builds, like the existing seam). Saves
  reuse the existing seams `fail-next-save`, `fail-next-change`, `fail-next-fact`.
- **Rationale**: Playwright needs a real slow load (> 300 ms) and a real failure; Vitest covers the
  timers with fake clocks; the 10 s case is driven with Playwright's `page.clock`.
- **Alternatives considered**: `liveSocket.enableLatencySim` (delays every message, including the
  ones the test relies on).

## R-13 — Dependencies and versions

- **Decision**: No new Hex or npm package. Elixir 1.20.5 / OTP 28.5.0.9 / Node 24.23.0 from
  `mise.toml`; Phoenix ~> 1.8, LiveView ~> 1.1, Gettext, Oban unchanged; PostgreSQL 18 via
  `compose.yaml`; `@playwright/test` stays pinned to `1.65.2` (the version in `.autonomous.toml`);
  Vitest + happy-dom already in `assets/package.json`.
- **Rationale**: Principle VI (simplest solution) and the constitution's tooling rule.

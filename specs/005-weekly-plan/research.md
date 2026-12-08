# Research: Weekly plan in blocks

**Feature**: `005-weekly-plan` | **Date**: 2026-12-08 | **Plan**: [plan.md](./plan.md)

The Technical Context had no open `NEEDS CLARIFICATION` items after the clarify session; the
questions below are the design unknowns that the spec leaves to the plan. Each entry records the
decision, the rationale and the alternatives rejected. The stack is unchanged from 001–004:
Elixir 1.20.5 / OTP 28.5.0.9 / Node 24.23.0 from `mise.toml`, Phoenix 1.8, Phoenix LiveView 1.2.15
(`mix.lock`), PostgreSQL 18 as compose service `db`, Oban 2.20, Vitest, Playwright 1.65.2.

---

## R-01 — Context boundary

**Decision**: New context `GuitarRitual.Plans` (component "plans" of the logical architecture),
modules `Plans.Plan`, `Plans.Block`, `Plans.Change` (ledger row), `Plans.Tool`, `Plans.Day`,
`Plans.Workers.PruneChanges`. `GuitarRitual.Exercises` gains nothing beyond what the editor needs
for the deletion count, which it reads through `Plans.count_blocks_using_exercise/2` (the plans
context depends on exercises, never the reverse at the schema level; the editor LiveView calls both).

**Rationale**: Constitution stack row "Backend: contexts by component". Plans are a separate
aggregate with their own ownership checks and lifecycle (ready-made plans arrive in wave 002).

**Alternatives**: Put blocks in `Exercises` — rejected, mixes two aggregates and makes 002-ready-made
plans awkward.

## R-02 — Where the week is rendered: client board hook vs. server-rendered LiveView

**Decision**: The Plan screen is a LiveView (`GuitarRitualWeb.PlanLive`) that renders the header,
empty state, library panel, status regions and the leave dialog server-side. The week itself
(seven days, blocks, totals, selected-block panel) is rendered by a TypeScript hook `PlanBoard` on a
container with `phx-update="ignore"`, from an in-memory model that is seeded by the server and
changed optimistically by the user's actions. Pure logic lives in `assets/js/plan/model.ts`
(state, reducer, totals, availability, validation, formatting), the queue in
`assets/js/plan/sync.ts`, DOM rendering and event wiring in `assets/js/plan/board.ts`.

**Rationale**: FR-014/FR-015 require that every change appears immediately *and* stays on screen
while the connection is down. A server-rendered LiveView cannot render anything while disconnected,
so the offline scenarios (US4-1, SC-003, "two quick changes while offline") are impossible without a
client model. The constitution already prescribes this shape for editors with "immediate response
and background saving" (tablature/fretboard row) and keeps the server as the source of truth
(Principle II): the client only holds unconfirmed changes, never durable state.

**Alternatives**:
- Pure LiveView with optimistic `phx-*` JS commands — rejected: JS commands cannot add a block,
  recompute totals or hold a queue offline.
- Client renders everything including the library — rejected: duplicates the 003 search
  normalisation in TypeScript; the server already filters 500 rows in < 100 ms.

## R-03 — Change protocol and at-most-once application

**Decision**: Each user action becomes a *change* `{id, op, ...args}` with a client-generated UUID
v4 `id` (`crypto.randomUUID()`). The hook sends changes with `pushEvent("change", change)` one at a
time, in order (the next is sent only after the previous is acknowledged). The server applies each
change in one transaction that (1) locks the user's plan row `FOR UPDATE`, (2) inserts the id into
`plan_changes` with `ON CONFLICT DO NOTHING`, and if the id already existed returns `ok` without
re-applying, (3) applies the op. Replies: `ok` (with the canonical block when relevant), `invalid`
(field errors; the client reverts that field, nothing is resent), `gone` (block/exercise no longer
exists; discarded with a notice, never retried), `full` (day has 30 blocks; reverted with a
message), `retry` (server failure; stays pending). Full contract:
[contracts/plan-sync-protocol.md](./contracts/plan-sync-protocol.md).

**Rationale**: FR-015 "applied at most once" and SC-003 "no duplicates". Moves (swap with neighbor)
are not naturally idempotent, so a ledger is needed; one table plus a unique key is the simplest
durable dedupe. Locking the plan row serialises concurrent tabs per user, so positional changes apply
"to the order stored at the time they reach the server" (FR-023) without gaps or collisions.
Sending one at a time keeps ordering trivial; at ≤ 210 blocks and human-speed edits the latency is
irrelevant.

**Alternatives**:
- Batch replay of the whole local state (last snapshot wins) — rejected: overwrites other tabs'
  positional changes and loses per-field last-write-wins.
- Version vectors / CRDT — rejected: far beyond the one-node, 1,000-user scale (Principle VI).
- Rely on client block ids only for idempotency — insufficient for moves.

## R-04 — Client-generated block ids

**Decision**: `add` and `duplicate` carry the new block's UUID generated on the client; the server
validates it with `Ecto.UUID.cast/1` and inserts it as the primary key. Later changes on that block
(edit, move) can be queued before the add is confirmed.

**Rationale**: Offline the user can add a block and immediately edit it; those changes must reference
the block before the server ever saw it. Primary-key collision on a foreign user's id is impossible
in practice (122 random bits) and, if it happened, the insert fails and replies `gone`
— never touching the other row.

**Alternatives**: Temporary client ids remapped on ack — rejected: remapping every queued change is
error-prone.

## R-05 — Retry and connection handling

**Decision**: `sync.ts` keeps the queue only in memory (spec: unsaved plan changes are not kept on
the device). States per change: `pending` → `inflight` → removed on `ok/invalid/gone/full`.
A change is *unsaved* when its reply was `retry`, its push timed out (10 s), or the socket is
disconnected. On `disconnected()` the in-flight change returns to the head of the queue; on
`reconnected()` the hook reloads the snapshot (R-07), re-applies the pending changes locally on top
of it, and resends them in order. After a `retry` reply while connected, resend uses backoff
1 s, 2 s, 4 s, 8 s, 16 s, 30 s, 30 s … (capped at 30 s, FR-015); any `ok` resets the backoff. The
browser's `online` event triggers an immediate attempt. Server-side, `PlanLive` rescues
`DBConnection.ConnectionError` and `Postgrex.Error` around the context call and replies `retry`, so a
database hiccup does not crash the LiveView.

**Rationale**: Matches the clarified FR-015 (resend on reconnection; increasing intervals ≤ 30 s
after a server failure). The ledger (R-03) makes resending a change whose ack was lost harmless.

**Alternatives**: IndexedDB persistence — rejected by the clarification (practice facts only; plans
are server-sourced). Oban on the client side does not apply; Oban on the server is not needed because
writes are synchronous.

## R-06 — Ledger retention

**Decision**: `plan_changes(id uuid PK, user_id, inserted_at)` with an Oban cron worker
`GuitarRitual.Plans.Workers.PruneChanges` daily at 03:30 deleting rows older than 7 days; the cron
entry is added to `config/config.exs` only (test config keeps `testing: :manual` without cron, as
for `PruneSessions`).

**Rationale**: Unsaved changes live only in an open screen; a resend older than a few minutes is
rare and older than 7 days practically impossible. Oban is the stack's background-job tool.

**Alternatives**: Keep forever — unbounded growth (~tens of rows/user/day). TTL via partitions —
overkill.

## R-07 — Loading the snapshot and "today"

**Decision**: The hook pulls the stored plan with `pushEvent("load", {}, reply)` in `mounted()` and
again in `reconnected()`. The reply is the plan snapshot (blocks ordered by day/position, each with
the exercise's current name and category). "Today" is computed on the client when the snapshot is
applied: `Intl.DateTimeFormat("en-US", {timeZone, weekday: "short"})` with
`timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone`, falling back to
`"America/Sao_Paulo"` when that is empty or makes the formatter throw `RangeError`. Monday = day 1 …
Sunday = day 7. Recomputed only on load and reconnection (spec: does not move at midnight).

**Rationale**: The zone is "the one reported by the browser" and is not stored; the browser's ICU data
already knows every zone, whereas server-side conversion would need a new time-zone database
dependency (Elixir ships only UTC). Pulling (instead of `push_event` from mount) is deterministic on
both first mount and remount.

**Alternatives**: Send the zone in LiveSocket `params` and compute on the server — rejected: adds a
`tz`/`tzdata` dependency for one weekday. Snapshot in a `data-` attribute — rejected: the ignored
container's attributes change on remount but no hook callback signals it reliably.

## R-08 — Block ordering storage

**Decision**: `plan_blocks.day smallint (1..7)` and `position smallint (0..29)`, unique
`(plan_id, day, position)` as a `DEFERRABLE INITIALLY DEFERRED` constraint (same technique as
`video_clips`). Every positional op rewrites the affected day(s) to contiguous positions 0..n−1 inside
the locked transaction.

**Rationale**: Contiguous integer positions make "first/last", "end of day" and the 30-block cap
(`position BETWEEN 0 AND 29` check) trivial and verifiable in SQL. At ≤ 30 rows per day rewriting
is cheap.

**Alternatives**: Fractional/lexicographic ranks — unneeded at this size.

## R-09 — Creating the plan idempotently

**Decision**: `Plans.create_plan(scope)` inserts with `on_conflict: :nothing, conflict_target:
:user_id` against a unique index on `plans.user_id`, then reads the user's plan. The name is the
Gettext text of `plan.default_name` resolved at creation (pt-BR "Meu plano") and stored; origin is
`:own`. Two clicks or two tabs → one row.

**Rationale**: FR-001; the unique index makes "one plan per user in this wave" a database fact.
Wave 002 (multiple plans) will replace the unique index with an "active plan" pointer by migration.

**Alternatives**: Check-then-insert — racy.

## R-10 — Validation, mirrored on both sides

**Decision**: Server: `Block.changeset/2` with `validate_inclusion(:duration_minutes, 5..120//5)`,
`validate_number` 40–240 for each tempo (independent), `validate_length(:notes, max: 2000, count:
:codepoints)`, and DB `CHECK` constraints mirroring each rule (`plan_blocks_duration_valid`,
`..._start_bpm_valid`, `..._target_bpm_valid`, `..._notes_length`, `..._tools_valid`,
`..._position_range`, `..._day_range`). Error messages are the existing 003 catalog keys where the
rule is identical (`exercise.error.duration_invalid`, `exercise.error.tempo_range`,
`exercise.error.tempo_whole_number`) and new `plan.error.notes_too_long`. Client: `model.ts`
validates the same rules before enqueuing (so a refused value is never sent) and counts notes by code
points (`[...text].length`). Tools: the server's `set_tool` op accepts only `"metronome"` in this
feature (`Plans.Tool.settable/0`); the column accepts the four DM-8 values.

**Rationale**: FR-021 (server-side), FR-007/FR-009 ranges, and the spec's "refused value is never
resent". Reusing 003's messages keeps one wording for the same rule.

## R-11 — Exercise deletion impact

**Decision**: `plan_blocks.exercise_id REFERENCES exercises ON DELETE CASCADE`. The existing
`Exercises.delete_exercise/2` (single `DELETE`) therefore removes the exercise and all its blocks in
one statement — all or nothing. `ExerciseEditorLive`'s `request_delete` handler now assigns
`block_count = Plans.count_blocks_using_exercise(scope, id)`; the dialog body appends
`ngettext("plan.used_in_blocks", …, n)` ("usado em 1 bloco" / "usado em N blocos") when n ≥ 1.

**Rationale**: FR-018 and SC-007; the cascade guarantees "blocks using it at that moment are
removed" even if the count changed after the dialog opened.

**Alternatives**: Delete blocks in an `Ecto.Multi` — same effect, more code.

## R-12 — Library panel

**Decision**: Server-rendered in `PlanLive` with the same `Exercises.list_exercises(scope, q:,
category:)` as the Exercises screen (search debounced 200 ms, single `<select>` category filter with
"All categories", stream reset on change, "Clear filters" on no match, invitation on empty
library). The query is kept in assigns only (not the address). Each item is a `<button>` with
`data-exercise-id`, `data-name`, `data-category`, `data-duration`, `data-start-bpm`,
`data-target-bpm`; a click/Enter/Space is handled by the board through event delegation, which
creates the block locally. Because the selected day is client state, the `PlanLibrary` hook
re-labels the buttons (`aria-label` = "Adicionar {exercise} a {day}") on mount, on `updated()` after
each stream patch and when the selected day changes. While disconnected, the last shown list stays
usable for adding; search needs the connection (announced by the existing offline banner).

**Rationale**: FR-006 "same matching as the Exercises screen" without duplicating `NameKey` in TS.

## R-13 — Leaving with unsaved changes

**Decision**: (a) `PlanLive` moves to its own `live_session :plan` (same `on_mount` hooks), so every
navigation in or out of the Plan screen — menu links, "Practice today", the library shortcut,
browser back/forward — is a full document navigation, which the browser guards with `beforeunload`
when the queue holds unsaved changes. (b) For in-page link clicks and the sign-out form, the board
reuses the 003 interception (capture-phase click → catalog `<dialog>` "Stay" / "Leave anyway"). The
interception and `beforeunload` code is extracted from `exercise_editor.ts` into
`assets/js/leave_guard.ts` (`installLeaveGuard({isDirty, dialogId})`) and used by both hooks; the
existing `exercise_editor.test.ts` suite is the regression net.

"Dirty" for the guard = the queue has at least one change not yet acknowledged (pending, in-flight
or failed). A change waiting for its 1 s notes debounce counts as pending.

**Rationale**: FR-015 / SC-004 "always" — LiveView's own `popstate` navigation within a
`live_session` fires no `beforeunload` and cannot be cancelled; crossing a `live_session` boundary
forces a document load, the only interception point browsers guarantee. Same reasoning 003 used for
the editor.

**Alternatives**: History-state sentinels — fragile with LiveView's own `popstate` handler.

## R-14 — Library shortcut returning to the Plan screen

**Decision**: The shortcut links to `/exercises/new?from=plan`. `ExerciseEditorLive` keeps a
`from` assign (only the literal `"plan"` is recognised; anything else is ignored). With
`from=plan`, "Back"/"Cancel" link to `/plan` and a successful first save `push_navigate`s to `/plan`
instead of patching to `/exercises/:id`. No block is created.

**Rationale**: Clarification "After saving or cancelling, the user returns to the Plan screen". A
fixed token (not a path) avoids open redirects.

## R-15 — Totals, thresholds and formatting

**Decision**: `model.ts` computes `dayTotal(day)`, `weekTotal`, `studyDays` (days with ≥ 1 block)
and `overLimit(day) = dayTotal > 240`. `formatMinutes(m)` → `tn("plan.minutes", m)` below 60,
otherwise `t("plan.hours_minutes", {h, m})` with plural-aware parts (`plan.hours` and
`plan.minutes`) so "1 h", "2 h 5 min" read correctly. The over-limit total gets a
`hero-exclamation-triangle` icon (aria-hidden) plus visible text "mais de 4 h". The server has a
matching `Plans.totals/1` used only in tests as the oracle for SC-002.

## R-16 — Rendering untrusted text

**Decision**: The board sets exercise names and notes with `textContent` / `value` only, never
`innerHTML` with user data; templates for the static structure are built with
`document.createElement`. Notes render in a `<textarea>` (editing) and nowhere else in this feature.
A Vitest case renders an XSS-shaped name and asserts no element is created; a Playwright case
repeats it end to end.

**Rationale**: Principle IV; the board is the first screen rendering user text from TypeScript.

## R-17 — Accessibility structure

**Decision**: The week is a list of seven `<section>` regions (one per day, `aria-labelledby` the day
heading); each day has a day-select `<button aria-pressed>` with today marked by a visible
"hoje" badge and `aria-current="date"`; blocks are `<li>` with a select `<button aria-pressed>`.
The selected-block panel is a labelled region with `<.input>`-equivalent fields built by the hook
(label + `aria-describedby` error), the metronome as a `<button aria-pressed>` toggle, and action
buttons that use `aria-disabled="true"` (focusable, announced as unavailable; activation ignored)
rather than `disabled`. Two live regions: `#plan-status` (polite: saved/unsaved/resent/gone notices)
and `#plan-alert` (assertive: refused values, full day). "Not saved" markers are icon + text. After
removal, focus moves to the day's select button. 44 px targets; grid collapses to one column below
1024 px with the library below the week; `prefers-reduced-motion` disables transitions.

## R-18 — Testing strategy

**Decision**:
- ExUnit: `Plans` context (create idempotency, every op, positions contiguous, 30 cap, validations
  table, ledger dedupe, `gone` cases, ownership matrix including foreign exercise, cascade count),
  DB constraint tests, `PruneChanges` worker, `PlanLive` (empty state, create twice, `load` reply,
  `change` reply statuses via `render_hook` + `assert_reply`, library search/filter/empty/no-match,
  `retry` via `FaultInjection`), editor deletion count and `from=plan` return.
- Vitest (happy-dom): `model.ts` (all ops, availability matrix, totals/format, validation, today
  with fallback), `sync.ts` (ordering, one-in-flight, backoff ≤ 30 s, reconnect rebase, ack loss
  → resend, `invalid`/`gone`/`full` handling), `board.ts` rendering/a11y attributes/XSS,
  `leave_guard.ts`.
- Playwright 1.65.2 (+ `@axe-core/playwright`): one spec file per user story plus resilience
  (`context.setOffline`, fault route), leave warning, time zone (`timezoneId` +
  `page.clock.setFixedTime`), a11y at 320/1280 px, keyboard-only walk.

The fault seam: `GuitarRitual.Exercises.FaultInjection` is generalised by key so
`Plans.apply_change/2` can call `FaultInjection.maybe_fail!(:plan_change)`; the existing
`/__test__/exercises/fail-next-save` keeps its behaviour and a new
`/__test__/plans/fail-next-change` arms the plan key (compiled only with `:test_routes`).

## R-19 — Logging and parameters

**Decision**: `filter_parameters` gains `"notes"`; all `Plans` Repo calls use `log: false` like
`Exercises`; the `change` event payload is never logged; no measurement events in this feature.

**Rationale**: Principle IV ("usage measurement must not contain notes or plans").

## R-20 — Dependencies

**Decision**: None added. `crypto.randomUUID`, `Intl.DateTimeFormat`, `Intl.PluralRules`,
`<dialog>` are baseline in the supported browsers; server uses Ecto, Oban and Gettext already
present. `mix.lock`, `assets/package-lock.json` and `e2e/package-lock.json` unchanged.

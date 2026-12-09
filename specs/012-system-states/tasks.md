---

description: "Task list for Loading, Saving and Offline States"
---

# Tasks: Loading, Saving and Offline States

**Input**: Design documents from `/specs/012-system-states/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ui-states.md, contracts/live-events.md, contracts/client-modules.md, quickstart.md

**Tests**: Included. The constitution's quality gates require ExUnit, Vitest and Playwright coverage for every acceptance scenario (plan.md Constitution Check, quickstart.md § 2–4). Test tasks come before the implementation they cover; write them first and confirm they fail.

**Organization**: Tasks are grouped by user story. Stories: US1 save indicators (P1), US2 offline banner and pending form (P1), US3 skeleton and load failure (P2), US4 unplayable video (P3).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US4; omitted in Setup, Foundational and Polish
- Paths are relative to the repository root. Field citations point to `specs/012-system-states/data-model.md` (written `data-model.md`) by `Entity.field`; the canonical constraints live there and are not restated.

## Path Conventions

Single Phoenix/LiveView project: server in `lib/guitar_ritual*/`, tests in `test/`; client in `assets/js/` with Vitest in `assets/test/`; styles in `assets/css/app.css`; Playwright in `e2e/tests/` and `e2e/support/`.

---

## Phase 1: Setup

**Purpose**: Scaffolding shared by every story. No new dependency, no migration.

- [X] T001 Create the `assets/js/states/` directory with empty module files `save_indicator.ts`, `load_state.ts`, `skeleton.ts`, `connection.ts` exporting the signatures in `specs/012-system-states/contracts/client-modules.md` §§ 1–3 (bodies `throw new Error("not implemented")`) so tests can import them
- [X] T002 [P] Add the new client catalog keys to `assets/js/i18n/locales/en.json` and `assets/js/i18n/locales/pt-BR.json` exactly as listed in data-model.md § 6 (`offline.*`, `state.loading.*`, `state.load_failed.*`, `media.video.*`); keep existing keys until their users are migrated (obsolete keys are removed in T060)
- [X] T003 [P] Add the server Gettext ids `state.loading.exercises`, `state.load_failed.exercises.title`, `state.load_failed.text`, `common.retry` to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` (data-model.md § 6, last paragraph)
- [X] T004 [P] Create `e2e/support/states.ts` with helpers to arm the load seams (`POST /__test__/loads/fail-next`, `/__test__/loads/delay-next`), wait for an indicator `data-state`, and toggle offline via `context.setOffline` (contracts/live-events.md § 6; quickstart.md § 4)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Shared client modules, shared CSS, the banner relocation and the server test seams that every story uses.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

### Tests first

- [X] T005 [P] Vitest for `SaveIndicator` in `assets/test/save_indicator.test.ts`: "Saved" present at 2999 ms and gone at 3000 ms; `saving()` then `saved()` restarts the timer; "Not saved" still present after 10 s; "Try again" calls `onRetry`; the Not saved text node has `role="alert"`; `clear()` empties the region (data-model.md `Save state.state`, `Save state.savedTimer`; contracts/ui-states.md § 3)
- [X] T006 [P] Vitest for `LoadState` in `assets/test/load_state.test.ts`: nothing at 299 ms, skeleton at 300 ms, success at 200 ms never attaches it; 10 s → failure block; a late reply of an older attempt is ignored; region has `aria-busy` and `aria-label` while loading; skeleton shapes `aria-hidden` (data-model.md `Load state.phase`, `Load state.attempt`)
- [X] T007 [P] Vitest for `connection` in `assets/test/connection.test.ts` replacing `assets/test/offline_indicator.test.ts`: `offline` event shows the banner with the context text from `data-offline-context`; tag hidden at 0, "1 entry waiting to sync" / "2 entries waiting to sync" in en and pt-BR; online hides; socket error while online keeps it hidden; `registerPendingSource` / `pendingChanged` sum sources (data-model.md `Connection state.context`, `Connection state.sources`, `Connection state.waiting`)
- [X] T008 [P] ExUnit for `GuitarRitualWeb.StateComponents` in `test/guitar_ritual_web/state_components_test.exs`: `list_skeleton/1`, `load_failed/1` (ids `#<screen>-load-failed`, `#<screen>-load-retry`, title, text) and `offline_banner/1` (`#offline-banner`, `data-offline-context`, `#offline-pending`, `hidden`) render the structure of contracts/ui-states.md §§ 1, 2, 4
- [X] T009 [P] ExUnit for the banner placement in `test/guitar_ritual_web/shell_components_test.exs`: `#offline-banner` follows `#top-bar` in both `Layouts.frame/1` and `Layouts.public/1`; `data-offline-context` is `plan` on `/plan`, `practice` on `/practice`, `general` elsewhere; the root layout no longer renders `#offline-indicator` and still renders `#server-error`
- [X] T010 [P] ExUnit for the load seams in `test/guitar_ritual/exercises/fault_injection_test.exs` and `test/guitar_ritual_web/controllers/test_support_controller_test.exs`: `fail_next!({:load, screen})` raises `DBConnection.ConnectionError` once; `maybe_delay!({:load, screen})` sleeps once; both routes answer 204, and 422 for invalid `screen` or `ms` outside 0–15000

### Implementation

- [X] T011 [P] Implement `SaveIndicator` and `renderIndicator` in `assets/js/states/save_indicator.ts`, with `SAVED_VISIBLE_MS = 3000` driving `Save state.savedTimer` (set on `saved`, back to `idle` after exactly 3000 ms, cancelled by `saving()`/`notSaved()`/`clear()` per data-model.md § 1), transitions per data-model.md `Save state.state`, the host-supplied `Save state.onRetry` wired to the "Try again" button, and the DOM of contracts/ui-states.md § 3 (`phx-update="ignore"` container, `data-state`, spinner, check and warning icons, retry button id from `retryId`)
- [X] T012 [P] Implement `listSkeleton`, `cardSkeleton`, `loadFailed` in `assets/js/states/skeleton.ts` per contracts/ui-states.md §§ 1–2 (varying bar widths from a fixed list, `aria-hidden` shapes, `tabindex="-1"` title, `secondary-button` retry)
- [X] T013 Implement `LoadState` with `SKELETON_DELAY_MS = 300` and `LOAD_TIMEOUT_MS = 10_000` in `assets/js/states/load_state.ts` per data-model.md `Load state.phase`, `Load state.skeletonTimer`, `Load state.timeoutTimer`, `Load state.attempt` (depends on T012)
- [X] T014 Implement `initConnection`, `isOffline`, `registerPendingSource`, `pendingChanged` in `assets/js/states/connection.ts`, moving the detection logic from `assets/js/offline_indicator.ts` unchanged and rendering banner visibility, context and tag per data-model.md `Connection state.offline`, `Connection state.context`, `Connection state.waiting`, and filling the banner texts from the client catalog (`.offline-banner-title` ← `t("offline.title")`, `.offline-banner-detail` ← `t("offline.text.<context>")`, `#offline-pending` ← `tn("offline.pending", waiting)`) per data-model.md § 2 rendering rules
- [X] T015 Wire `assets/js/app.ts` to call `initConnection(liveSocket.getSocket())` instead of `initOfflineIndicator`, delete `assets/js/offline_indicator.ts` and `assets/test/offline_indicator.test.ts` (depends on T014)
- [X] T016 [P] Create `lib/guitar_ritual_web/components/state_components.ex` with `list_skeleton/1`, `load_failed/1`, `offline_banner/1` (HEEx per contracts/ui-states.md §§ 1, 2, 4; `list_skeleton/1` and `load_failed/1` texts from the server Gettext ids of T003; `offline_banner/1` renders `.offline-banner-title`, `.offline-banner-detail` and `#offline-pending` **empty** — no hard-coded or Gettext offline text — because they are filled client-side by T014 from the `offline.*` client catalog keys of T002; offline icon via `<.icon>`)
- [X] T017 Render `offline_banner/1` directly after the top bar in `Layouts.frame/1` and `Layouts.public/1` in `lib/guitar_ritual_web/components/layouts.ex`, deriving the context from `current_destination`, and remove `#offline-indicator` from `lib/guitar_ritual_web/components/layouts/root.html.heex` (depends on T016)
- [X] T018 [P] Add the load seams to `lib/guitar_ritual/exercises/fault_injection.ex`: `{:load, screen}` fail-once and one-shot `maybe_delay!/1`, both compile-time no-ops when `:test_routes` is false
- [X] T019 Add `fail_next_load` and `delay_next_load` actions to `lib/guitar_ritual_web/controllers/test_support_controller.ex` and the routes `POST /__test__/loads/fail-next` and `/__test__/loads/delay-next` to `lib/guitar_ritual_web/router.ex` inside the `test_routes` scope (depends on T018)
- [X] T020 [P] Add the shared CSS to `assets/css/app.css`: `.skeleton*` shapes (no animation), `.load-failed*`, `.save-indicator` (extracted from the `theme-save-*` rules, reduced-motion static spinner inside `prefers-reduced-motion: no-preference`), `.offline-banner*`, `.tag.offline-pending`; keep `@import "tailwindcss" source(none)` and never use `@apply`; `tokens.css` untouched
- [X] T021 Render the theme control through `renderIndicator` in `assets/js/theme.ts` (behavior and `#theme-save-status`/`#theme-save-retry` ids unchanged) and update `assets/test/theme.test.ts` (depends on T011, T020)

**Checkpoint**: Shared modules, banner shell and seams are ready; user stories can begin.

---

## Phase 3: User Story 1 - Know whether my work is saved (Priority: P1) 🎯 MVP

**Goal**: Plan, exercise editor and tempo log each show Saving… / Saved (3 s) / Not saved + Try again; nothing typed is ever discarded.

**Independent Test**: Edit a plan block with the save forced to fail: the block keeps the text, the indicator shows Not saved with Try again, and Try again after recovery shows Saved.

### Tests for User Story 1

- [X] T022 [P] [US1] Vitest in `assets/test/plan_sync.test.ts`: `onActivity` emits `sending → idle` on ok and `failed` on timeout or `retry`; `retryNow()` is public and skips the back-off; `isUnsaved()` gates correctly; send order and back-off values unchanged
- [X] T023 [P] [US1] Vitest in `assets/test/plan_board.test.ts`: online failure → `#plan-save-indicator` Not saved, block keeps typed value; offline failure → no Not saved; Try again → Saving → Saved; validation rejections (`invalid`, `full`, `gone`, `unavailable`) clear the indicator
- [X] T024 [P] [US1] Vitest in `assets/test/practice_outbox.test.ts` and `assets/test/practice_tempo_log.test.ts`: `sending` and `outcome` events emitted in order, existing outbox tests unchanged; tempo indicator Not saved on `retry` while online, cleared on `held`/`dropped`, Saved after the last `tempo_*` fact is sent
- [X] T025 [P] [US1] Vitest in `assets/test/exercise_editor.test.ts`: `exercise:save_result` `saved` → Saved; `failed` → Not saved with fields unchanged; `invalid`/`stale`/`deleted_elsewhere` → cleared; 10 s without a result → Not saved; submit while offline/disconnected → Not saved; Try again → `requestSubmit()`
- [X] T026 [P] [US1] ExUnit in `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: `assert_push_event "exercise:save_result"` with `saved` on success, `failed` with `fail_next_save!` (form values unchanged), `invalid` on changeset errors, `stale` and `deleted_elsewhere`; `#exercise-save-indicator` follows `#save-exercise`; the saved/failed paragraphs are gone and the duplicate-name warning stays
- [X] T027 [P] [US1] Playwright `e2e/tests/system-states-save.spec.ts`: plan Saving→Saved gone after 3 s (`page.clock`); `fail-next-change` → text kept, `data-pending`, Not saved still shown after 3 s, `#plan-save-retry` → Saved; editor offline Save → Not saved then online Try again → Saved; `fail-next-save` and `fail-next-fact` → Not saved + Try again on `#exercise-save-indicator` and `#tempo-log-save-indicator`; offline plan edit → no Not saved, reconnect → Saving → Saved (covers US1-1 … US1-7, SC-001)

### Implementation for User Story 1

- [X] T028 [US1] Add `onActivity` option, public `retryNow()` and `isUnsaved()` to `SyncQueue` in `assets/js/plan/sync.ts` per contracts/client-modules.md § 5, observation only (depends on T022)
- [X] T029 [US1] In `assets/js/plan/board.ts` create the `SaveIndicator` on `#plan-save-indicator`, map `SyncQueue.onActivity` and rejection statuses per data-model.md § 1 host mapping (`Save state.state`), drop the `onStatus` / `#plan-status` writes, retry via `retryNow()` (depends on T011, T028)
- [X] T030 [US1] Add `#plan-save-indicator` (`phx-update="ignore"`) to the plan `page_header` aside before `#plan-summary` in `lib/guitar_ritual_web/live/plan_live.ex` (and `lib/guitar_ritual_web/components/plan_components.ex` if the header needs a slot) and remove the old `#plan-status` text
- [X] T031 [P] [US1] Add `sending` and `outcome` events and `ownerPending` to the `change` event in `assets/js/practice/outbox.ts` per contracts/client-modules.md § 4, without altering ordering, locking, timeouts, back-off, coalescing or removal (depends on T024)
- [X] T032 [US1] In `assets/js/practice/engine.ts` create the tempo-log `SaveIndicator` on `#tempo-log-save-indicator` (inside `#tempo-log` right after `#tempo-log-add`), map outbox events per data-model.md § 1 host mapping, retry resends immediately (depends on T011, T031)
- [X] T033 [US1] Push `exercise:save_result` from `attempt_save/3` for `save`, `overwrite`, `save_as_new` in `lib/guitar_ritual_web/live/exercise_editor_live.ex`, add `#exercise-save-indicator` after `#save-exercise`, remove the `@save_state == :failed` and `@saved?` paragraphs and their obsolete Gettext keys usage (depends on T026)
- [X] T034 [US1] Drive `#exercise-save-indicator` from `assets/js/exercise_editor.ts`: Saving on submit while connected and online, `exercise:save_result` handling, 10 s timeout, offline/disconnected submit → Not saved with fields untouched, Try again → `requestSubmit()` (depends on T011, T025, T033)

**Checkpoint**: US1 is fully functional and independently testable (MVP).

---

## Phase 4: User Story 2 - Keep practicing when the connection drops (Priority: P1)

**Goal**: A neutral banner with per-screen text and a waiting-entries tag; offline-changed items take the dashed pending form until confirmed.

**Independent Test**: Go offline in a session, log a clean tempo; banner, "1 entry waiting to sync" and a dashed "not saved yet" token appear; reconnect clears all three.

### Tests for User Story 2

- [X] T035 [P] [US2] Vitest in `assets/test/plan_board.test.ts` and `assets/test/practice_engine.test.ts`: `data-pending="true"` and `.pending-meta` ("not saved yet") on plan blocks/days with queued changes and on practice rows and tempo tokens with an outbox record; removed on confirmation; pending sources registered/unregistered and counted once per coalesced `day_state` (data-model.md § 3 Pending entry, `Connection state.sources`)
- [X] T036 [P] [US2] Vitest in `assets/test/practice_outbox.test.ts`: `ownerPending` counts only the signed-in owner's records; `registerPendingSource("outbox", …)` called by `startOutbox()`
- [X] T037 [P] [US2] ExUnit in `test/guitar_ritual_web/stylesheet_tokens_test.exs`: `dashed` appears only in the pending rule of `assets/css/app.css`; the spinner animation sits inside `prefers-reduced-motion: no-preference`
- [X] T038 [P] [US2] Playwright `e2e/tests/system-states-offline.spec.ts` and update `e2e/tests/practice-tempo-offline.spec.ts`, `e2e/tests/offline.spec.ts`: banner visible under 1 s below `#top-bar` with practice/plan/general text and hidden under 1 s after reconnect; clean tempo offline → dashed token + "1 entry waiting to sync", block completion → "2 entries waiting to sync", reconnect clears everything with exactly one server entry per fact; tag hidden at zero; reload with stored facts keeps the pending token (US2-1 … US2-7, SC-004, SC-005)

### Implementation for User Story 2

- [X] T039 [US2] Register the `outbox` pending source in `startOutbox()` in `assets/js/practice/outbox.ts` and call `pendingChanged()` on change events (data-model.md `Connection state.sources`) (depends on T014, T031)
- [X] T040 [US2] Register/unregister the `plan` pending source (queued changes plus debouncing notes) in `PlanBoard.mounted`/`destroyed` in `assets/js/plan/board.ts` (data-model.md `Connection state.sources`), and render `data-pending` plus `.pending-meta` on `.plan-block` and `.plan-day` while `SyncQueue.isUnsaved()` references them (depends on T028, T029, T035)
- [X] T041 [US2] In `assets/js/practice/engine.ts` render `data-pending` plus `.pending-meta` on `#practice-blocks > li`, `.tempo-entry` tokens and summary tempo lines from outbox `pendingEntryIds()`; restyle `#practice-sync` as the outline tag with `offline.pending`, shown only online and hidden while the banner shows the count (depends on T032, T035)
- [X] T042 [US2] Add the pending rule (2-point dashed `border.neutral-emphasis`, padding compensated so the outer size is unchanged) and `.pending-meta` to `assets/css/app.css`, and convert the five other dashed rules to solid (research.md R-06)
- [X] T043 [US2] Verify FR-015 stays intact: run `mix test` and `npm --prefix assets test` and confirm no change to queue order, back-off or resend in `assets/js/plan/sync.ts` and `assets/js/practice/outbox.ts` beyond observation hooks (no code change expected)

**Checkpoint**: US1 and US2 both work independently.

---

## Phase 5: User Story 3 - See placeholders while content loads and clear errors when it fails (Priority: P2)

**Goal**: Delayed skeleton and a never-empty failure block with Try again on the exercise list, plan and practice session.

**Independent Test**: Delay the exercise list load beyond 300 ms and see the skeleton; make it fail and see the sentence plus Try again.

### Tests for User Story 3

- [X] T044 [P] [US3] ExUnit in `test/guitar_ritual_web/live/exercises_live_test.exs`: with `fail_next!({:load, "exercises"})` a filter change renders `#exercises-load-failed` and `#exercises-load-retry` inside the frame (no 500); `retry_load` renders rows again; both `assert_push_event "exercises:loaded"` with `ok`/`failed`
- [X] T045 [P] [US3] ExUnit in `test/guitar_ritual_web/live/plan_live_test.exs` and `test/guitar_ritual_web/live/practice_live_test.exs`: `load` with the load seam armed replies `%{status: "retry"}` for the plan; practice `load` honors the fail and delay seams
- [X] T046 [P] [US3] Vitest in `assets/test/exercise_list.test.ts`, `assets/test/plan_board.test.ts`, `assets/test/practice_engine.test.ts`: the `ExerciseList` hook starts `LoadState` on filter input/change and `reconnected()` and resolves on `exercises:loaded`; plan and practice wrap `load` in `LoadState` (skeleton at 300 ms, failure on `retry` or 10 s, Try again restarts); practice keeps its automatic back-off behind the failure block
- [X] T047 [P] [US3] Playwright `e2e/tests/system-states-load.spec.ts` and update `e2e/tests/exercises-resilience.spec.ts`, `e2e/tests/plan-resilience.spec.ts`: `delay-next` 1000 ms → `#exercises-region[aria-busy=true]` with skeleton by 300 ms plus a frame; 100 ms → skeleton never attached; `fail-next` on exercises/plan/practice → title, text, Try again → content; `delay-next` 15000 ms with `page.clock` 10 s → failure; first visit of `/exercises` → no skeleton (US3-1 … US3-6, SC-002, SC-003)

### Implementation for User Story 3

- [X] T048 [US3] In `lib/guitar_ritual_web/live/exercises_live.ex` wrap the list in `#exercises-region`, rescue `DBConnection.ConnectionError`/`Postgrex.Error` into `load_failed?: true` rendering `load_failed/1` in place of `#exercises`, call `FaultInjection.maybe_fail!/maybe_delay!({:load, "exercises"})`, push `exercises:loaded` at the end of connected `handle_params/3` and add the `retry_load` event (contracts/live-events.md § 1) (depends on T016, T018, T044)
- [X] T049 [P] [US3] Create the `ExerciseList` hook in `assets/js/exercise_list.ts` (`LoadState` on `#exercises-region` with `listSkeleton(6)`, start on filter input/change and `reconnected()`, resolve on `exercises:loaded`, `pushEvent("retry_load")` after the client 10 s timeout) and register it in `assets/js/app.ts` (depends on T013, T046, T048)
- [X] T050 [US3] Rescue DB errors in `PlanLive` `load` to reply `%{status: "retry"}` and honor the load seams in `lib/guitar_ritual_web/live/plan_live.ex` (contracts/live-events.md § 3) (depends on T018, T045)
- [X] T051 [US3] In `assets/js/plan/board.ts` wrap `load()` in `LoadState` with `listSkeleton(7)` on `#plan-board`, treat `retry` and 10 s as failed, `#plan-load-retry` calls `Board.load()` (depends on T013, T046, T050)
- [X] T052 [US3] Honor the load seams in the `load` path of `lib/guitar_ritual_web/live/practice_live.ex` and replace the `practice-loading` text with the skeleton region (depends on T018, T045)
- [X] T053 [US3] In `assets/js/practice/engine.ts` wrap `load()` in `LoadState` with `cardSkeleton()` on `#practice-engine`, `#practice-load-retry` calls `load()` immediately cancelling the pending back-off (depends on T013, T046, T052)

**Checkpoint**: US1, US2 and US3 work independently.

---

## Phase 6: User Story 4 - Video that cannot play (Priority: P3)

**Goal**: The 16:9 area keeps its size and shows the title, a specific reason and "Open on YouTube".

**Independent Test**: Trigger player errors 100, 150, 5 and offline; check the box, reason, retry only for load, and the link target.

### Tests for User Story 4

- [X] T054 [P] [US4] Vitest in `assets/test/clip_model.test.ts`: `failureOf` maps 100 → `removed`, 101/150 → `embedding`, 2/5/script/timeout → `load`, any code while offline → `offline` (data-model.md `Video failure.Failure`)
- [X] T055 [P] [US4] Vitest in `assets/test/clip_view.test.ts` and `assets/test/clip_controller.test.ts`: failure box contains icon, title, matching reason, `#<prefix>-retry` only for `load`, `#<prefix>-open-youtube` with the `watchUrl` href and `rel="noopener noreferrer"`, link omitted when `watchUrl` is `null`, polite announcement of title plus reason
- [X] T056 [P] [US4] Update Playwright `e2e/tests/practice-clips-failures.spec.ts` (fake IFrame API, codes 100/150/5 and offline): 16:9 box kept, title, matching reason, retry only for load, link href equals the clip watch URL (US4-1 … US4-4)

### Implementation for User Story 4

- [X] T057 [US4] Change `Failure` to `offline | removed | embedding | load` and implement `failureOf(errorCode, online?)` in `assets/js/clip_player/clip_model.ts` per data-model.md `Video failure.Failure` and contracts/client-modules.md § 6 (depends on T054)
- [X] T058 [US4] Render the failure box of contracts/ui-states.md § 6 in `assets/js/clip_player/view.ts` and wire classification, retry (load only) and announcement in `assets/js/clip_player/controller.ts` (depends on T055, T057)
- [X] T059 [P] [US4] Add the `.clip-failure*` rules for the 16:9 media area to `assets/css/app.css` using the media-scope tokens

**Checkpoint**: All user stories are independently functional.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T060 Remove the obsolete client keys (`offline.indicator`, `offline.pending_retry`, `plan.unsaved`, `plan.status.*`, `practice.tempo_log.pending`, `practice.block.pending_mark`, `practice.load.retrying` if unused, `clip_player.failure.*`) from `assets/js/i18n/locales/{en,pt-BR}.json` and the Gettext ids `exercise.saved`, `exercise.save.failed` from `priv/gettext/default.pot` and both `.po` files; update `assets/test/catalog.test.ts`, `test/guitar_ritual_web/catalog_test.exs`, `test/guitar_ritual_web/catalog_coverage_test.exs` (research.md R-09)
- [X] T061 [P] Update `e2e/tests/a11y.spec.ts`: axe zero violations in dark and light on list skeleton, list failure, plan failure, session skeleton and failure, each indicator state, banner with tag, pending items, video failure (contracts/ui-states.md § 7)
- [X] T062 [P] Update `e2e/tests/layout.spec.ts` and `e2e/tests/motion.spec.ts`: 320 and 1920 wide in pt-BR with no horizontal scroll; reduced motion leaves the spinner static and no state transitions
- [X] T063 Update the remaining existing suites that asserted replaced markers or texts (`plan_live_test.exs`, `practice_live_test.exs`, `exercises_live_test.exs`, other Vitest and Playwright specs referencing `#offline-indicator`, `#plan-status`, `practice-loading`, `#practice-sync` text) so all 001–011 tests pass
- [X] T064 Run `scripts/check.sh` and fix every failure (format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright) per quickstart.md § 1
- [X] T065 Run `mix precommit` and fix every pending issue
- [X] T066 Walk through quickstart.md §§ 2–4 and confirm each listed outcome is covered by a passing test

### Pre-merge manual verification

Human-only checks (not tasks), results go in the PR description (quickstart.md § 5):

- Visual review of every state against the design's "States" board in dark and light.
- SC-007 comprehension check of the plan's "Not saved" state with a first-time user.
- Real YouTube check of a removed video and an embedding-disabled video, including the "Open on YouTube" link.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none.
- **Foundational (Phase 2)**: after Setup; blocks all stories.
- **US1 and US2 (P1)**: after Foundational. US2 builds on US1's `SyncQueue.isUnsaved()` (T028), the plan indicator wiring in `board.ts` (T029) and the outbox events (T031), so run US1 first, then US2.
- **US3 (P2)**: after Foundational; independent of US1/US2 except that T051 and T053 edit the same files (`board.ts`, `engine.ts`), so sequence them after T040/T041 when working alone.
- **US4 (P3)**: after Foundational; fully independent of the other stories.
- **Polish**: after the stories you intend to ship.

### Within Each Story

Tests first (and failing), then client/server modules, then wiring, then CSS and e2e verification.

### Key Task Dependencies

- T013 → T012; T017 → T016; T019 → T018; T021 → T011, T020; T015 → T014.
- T029 → T011, T028; T032 → T011, T031; T034 → T011, T033.
- T049 → T013, T048; T051 → T013, T050; T053 → T013, T052.
- T058 → T057; T060 after T033, T041, T058.

## Parallel Opportunities

- Phase 1: T002, T003, T004 together.
- Phase 2 tests T005–T010 together; implementation T011, T012, T016, T018, T020 together (different files).
- US1 tests T022–T027 together; T031 can run beside T028/T033.
- US3 tests T044–T047 together; T049 beside T050.
- US4 tests T054–T056 and T059 together, and US4 as a whole can run in parallel with US3.
- Polish T061 and T062 together.

### Parallel Example: User Story 1

```text
Task: "Vitest in assets/test/plan_sync.test.ts (T022)"
Task: "Vitest in assets/test/exercise_editor.test.ts (T025)"
Task: "ExUnit in test/guitar_ritual_web/live/exercise_editor_live_test.exs (T026)"
Task: "Playwright e2e/tests/system-states-save.spec.ts (T027)"
```

## Implementation Strategy

### MVP First (User Story 1)

1. Phase 1 Setup, Phase 2 Foundational.
2. Phase 3 (US1): save indicators on plan, editor and tempo log.
3. Stop and validate with the US1 Independent Test and T027.

### Incremental Delivery

1. Foundation → US1 (MVP) → US2 (banner + pending form) → US3 (skeleton + failure) → US4 (video failure) → Polish.
2. Each story adds value without breaking the previous ones; the existing suites stay green (T063).

## Notes

- [P] tasks touch different files with no incomplete dependencies.
- `assets/js/plan/board.ts`, `assets/js/practice/engine.ts` and `assets/css/app.css` are touched by several stories; do not run those tasks in parallel with each other.
- FR-015: only observation hooks are added to the queue and outbox; resend behavior must not change.
- Commit after each task or logical group.

---

description: "Task list for feature-use signals for the team"
---

# Tasks: Feature-use signals for the team

**Input**: Design documents from `/specs/058-feature-use-signals/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (`feature-use-api.md`, `team-metrics-feature-use.md`, `client-feature-use.md`), quickstart.md

**Tests**: Included. The plan (Constitution Check, research R-12) and quickstart require ExUnit, Vitest and one targeted Playwright spec. Browser specs run only with `npm --prefix e2e run test:only -- <pattern>`; never the full suite (AGENTS.md).

**Organization**: Grouped by user story. US1 and US2 are P1, US3 and US4 are P2.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: parallelizable (different files, no dependency on an incomplete task)
- **[Story]**: US1 to US4, from spec.md
- Constrained fields cite `data-model.md` and `Entity.field`; those definitions are canonical.

## Path Conventions

Single Phoenix app: `lib/fretmonk/`, `lib/fretmonk_web/`, `priv/`, `assets/js/`, `assets/test/`, `test/`, `e2e/tests/` (see plan.md Project Structure).

---

## Phase 1: Setup

**Purpose**: confirm the environment; no new dependency (plan.md Technical Context).

- [X] T001 Verify the toolchain per `specs/058-feature-use-signals/quickstart.md` Prerequisites (`docker compose up -d --wait db`, `mix setup`, `npm --prefix assets ci`, `npm --prefix e2e ci`) and that `mix test` and `npm --prefix assets test` start green before any change

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: table, schema, closed feature list, the single write function, anonymization. Every story reads or writes these.

**⚠️ CRITICAL**: no user story work can begin until this phase is complete.

- [X] T002 Generate the migration with `mix ecto.gen.migration create_feature_use_events` and fill `priv/repo/migrations/<timestamp>_create_feature_use_events.exs`: create table `feature_use_events` with the columns, types, nullability and composite primary key of `data-model.md` `feature_use_events.account_id`, `feature_use_events.feature`, `feature_use_events.date` (no foreign key, no check constraint, no other column), index `feature_use_events_date_index` on `(date)`, and `CREATE OR REPLACE FUNCTION usage_events_anonymize()` that updates both `usage_events` and `feature_use_events` with the **same** new random id (`data-model.md` § Anonymization); keep the `BEFORE DELETE ON users` trigger unchanged; reversible `down`
- [X] T003 [P] Create the Ecto schema `Fretmonk.Metrics.FeatureUse` in `lib/fretmonk/metrics/feature_use.ex` (`@primary_key false`; `account_id`, `feature`, `date` per `data-model.md` `FeatureUse.account_id`, `FeatureUse.feature`, `FeatureUse.date`, all primary-key fields, `feature` as `Ecto.Enum` over `Fretmonk.Metrics.features/0`)
- [X] T004 Add to `lib/fretmonk/metrics.ex`: `features/0` (the nine names in the order of `data-model.md` § 2) and `record_feature_use/4` (`account_id, feature, date, today`) returning `:stored | :duplicate | :ignored`, applying the validation table of `data-model.md` § Validation rules (feature in closed list, ISO date, window `today − 30 ≤ date ≤ today + 1` on `Fretmonk.Clock` UTC date, `users` row locked `FOR KEY SHARE` in the insert transaction, `on_conflict: :nothing`); never `String.to_atom/1`; depends on T002, T003
- [X] T005 [P] Write `test/fretmonk/metrics/feature_use_test.exs`: nine names stored, unknown name `:ignored`, bad date `:ignored`, window edges (D−30 and D+1 stored; D−31 and D+2 ignored), same triple twice gives `:duplicate` with one row, removed account `:ignored`, the stored row holds only `FeatureUse.account_id`, `FeatureUse.feature`, `FeatureUse.date` (FR-002/003/008, `quickstart.md` check 1)
- [X] T006 [P] Extend `test/fretmonk/metrics/anonymization_test.exs` (and `test/fretmonk/accounts/delete_account_test.exs` if it covers deletion) so deleting an account re-keys `usage_events` **and** `feature_use_events` with one shared random id, features and dates unchanged (FR-013, SC-007)

**Checkpoint**: `mix test test/fretmonk/metrics` green; the table, write function and anonymization exist.

---

## Phase 3: User Story 1 - Using an advanced feature records one anonymous fact per day (Priority: P1) 🎯 MVP

**Goal**: each of the nine uses stores at most one row per account, feature and day, holding only account, feature and date.

**Independent Test**: signed in, run the speed trainer five times, then Note Reader: exactly one `speed_trainer` row and one `note_reader` row for the day; signed out records nothing (`quickstart.md` check 10, manual scenario 1 and 3).

### Tests for User Story 1

- [X] T007 [P] [US1] Write `test/fretmonk_web/controllers/feature_use_controller_test.exs`: `204` for stored, duplicate and ignored (unknown feature, implausible date); `401 {"status":"unauthorized"}` signed out; `413 {"status":"invalid"}` over 1024 bytes; extra body fields (account id, exercise id, tempo) never stored; the account always comes from `current_scope.user.id` (FR-005, `contracts/feature-use-api.md`)
- [X] T008 [P] [US1] Write `assets/test/feature_use.test.ts` for the core queue: G1 (synchronous return, throwing store or fetch never reaches the caller), G2 (no owner, nothing stored or sent), G3 (burst of 20 calls gives one record), G4 (date from `localDateFor(now, deviceZone)` at call time, never rewritten, midnight crossing), G10 (body exactly `{"feature","date"}`), `204` marks `sent`; uses the `FeatureUseQueue` seam with injected store, fetch, clock, zone and owner
- [X] T009 [P] [US1] Add trigger cases to `assets/test/practice_engine.test.ts` and `assets/test/practice_speed_trainer.test.ts` (`speed_trainer` on run start with the program enabled, not otherwise; `multiple_active_plans` only when the loaded session has `plans.length > 1`), to `assets/test/note_reader_controller.test.ts` (fires once listening begins, not on opening the panel or on denied microphone), to `assets/test/recorder_capture.test.ts` (after `MediaRecorder.start` succeeds, still counts when the take is discarded)
- [X] T010 [P] [US1] Add trigger cases to `assets/test/audio_controller.test.ts` (`backing_audio` on playback start; `speed_control` only when playing with rate ≠ 1, on play start or `setRate` while playing), `assets/test/clip_controller.test.ts` (`speed_control`, same rule), `assets/test/tablature_switcher.test.ts` (`tab_variation_switching` only when the user picks a different index; not on initial render or `variation_memory` restore), `assets/test/fretboard_editor.test.ts` (`fretboard_editing` only when `next` differs through a user edit; viewing regions, CAGED shapes or drawings records nothing)
- [X] T011 [P] [US1] Extend `test/fretmonk_web/live/progress_live_test.exs`: viewing the 3rd previous week schedules nothing; the 4th previous week schedules exactly one `Fretmonk.Metrics.Workers.RecordFeatureUse` job for `:older_history`; repeated navigation in one LiveView schedules at most one job per day; running the job stores the row (`quickstart.md` check 6)

### Implementation for User Story 1

- [X] T012 [US1] Create `lib/fretmonk_web/controllers/feature_use_controller.ex` (`create/2` calls `Fretmonk.Metrics.record_feature_use/4` with the scope's user id and the server UTC date, answers `204` for `:stored | :duplicate | :ignored`, `413` over 1024 bytes of `content-length`, `503 {"status":"unavailable"}` on database failure) and add `POST /metrics/feature-use` with `log: false` to the `:practice_json` pipeline in `lib/fretmonk_web/router.ex` next to `POST /practice/facts`; depends on T004
- [X] T013 [P] [US1] Create the Oban worker `lib/fretmonk/metrics/workers/record_feature_use.ex` (queue `:metrics`, `unique` on account, feature and date for 24 h, capped backoff like `RecordEvent`, calls `record_feature_use/4`) and add `record_feature_use_later/3` to `lib/fretmonk/metrics.ex` that inserts the job and always returns `:ok`; depends on T004
- [X] T014 [US1] Add the `older_history` trigger to `lib/fretmonk_web/live/progress_live.ex`: after a week loads, when `monday ≤ base.monday − 28` and assign `older_history_recorded_on` is not `base.today`, call `Fretmonk.Metrics.record_feature_use_later(user_id, :older_history, base.today)` and set the assign; no UI change, no wait; depends on T013
- [X] T015 [US1] Create `assets/js/feature_use.ts` core: `FeatureName` union, `recordFeatureUse` (synchronous, detached promise, every rejection caught), `startFeatureUse`, `FeatureUseQueue` class with the device record of `data-model.md` § 3 (`FeatureUseRecord.key`, `owner`, `feature`, `date`, `state`, `createdAt`; IndexedDB `fretmonk-feature-use` v1 store `events`), owner gate via `currentOwnerId()` from `assets/js/session_owner.ts`, date via `assets/js/time_zone.ts`, one send at a time oldest first, CSRF header as in the practice fact sender, `204` marks `sent`; registers **no** pending source (G9); implements G1 to G4 and G10 of `contracts/client-feature-use.md`
- [X] T016 [US1] Wire `startFeatureUse()` into every page in `assets/js/app.ts` (prunes even when signed out)
- [X] T017 [P] [US1] Add `recordFeatureUse("speed_trainer")` and `recordFeatureUse("multiple_active_plans")` at run and session start in `assets/js/practice/engine.ts` per `contracts/client-feature-use.md` § Trigger sites
- [X] T018 [P] [US1] Add `recordFeatureUse("note_reader")` in `start()` of `assets/js/practice/note_reader.ts` once listening begins (microphone granted)
- [X] T019 [P] [US1] Add `recordFeatureUse("recorder")` in `assets/js/practice/recorder_capture.ts` after `MediaRecorder.start` succeeds; recordings stay on the device (FR-015)
- [X] T020 [P] [US1] Add `backing_audio` (in `startPlayback()`) and `speed_control` (playing and rate ≠ 1, on play start or `setRate` while playing) calls in `assets/js/audio_player/controller.ts`; fires on every screen that hosts the player
- [X] T021 [P] [US1] Add the `speed_control` call (same rule as T020) in `assets/js/clip_player/controller.ts`
- [X] T022 [P] [US1] Add `recordFeatureUse("tab_variation_switching")` in `choose(index)` of `assets/js/tablature/switcher.ts` when the index differs; excludes initial render and `variation_memory` restore
- [X] T023 [P] [US1] Add `recordFeatureUse("fretboard_editing")` in `apply(next)` of `assets/js/fretboard/editor.ts` for a user edit that changes state; the chord box editor in `assets/js/chords/` is **not** touched

**Checkpoint**: US1 independently testable: `mix test test/fretmonk_web test/fretmonk/metrics`, `npm --prefix assets test`; MVP complete.

---

## Phase 4: User Story 2 - Practice is unaffected offline and when recording fails (Priority: P1)

**Goal**: offline use keeps the event on the device and sends it once, with the day of use; any failure is silent and loses nothing; events never go to another account.

**Independent Test**: offline, use Note Reader and speed trainer: no message; reconnect: one row each with the day of use, no duplicates; make the server fail: recorder works, nothing visible, nothing stored (`quickstart.md` check 10).

### Tests for User Story 2

- [X] T024 [P] [US2] Extend `assets/test/feature_use.test.ts` for G5 to G9 and `data-model.md` § 3 transitions: one sender across tabs (Web Lock, visible-tab fallback), only the signed-in owner's records sent, other owners' (and all when signed out) deleted on start (FR-018), `401/403` held, `5xx/408/429/network` retried with `BACKOFF_SECONDS`, `413` and other `4xx` marked `sent`, `online` and `visibilitychange` trigger a send, pruning (`pending` older than today − 31, `sent` older than today − 2), quota or IndexedDB failure falls back to memory or drops silently, nothing registered with `registerPendingSource`
- [X] T025 [P] [US2] Extend `assets/test/account_delete.test.ts`: `discardOwnerData` also calls `discardFeatureUse(ownerId)` as a third best-effort step whose failure does not block the others
- [X] T026 [P] [US2] Extend `test/fretmonk_web/controllers/feature_use_controller_test.exs` and `test/fretmonk_web/controllers/test_support_controller_test.exs`: with the `:feature_use_write` seam armed the next write answers `503` once then recovers; `GET /__test__/metrics/feature-use` lists only the signed-in account's rows (`feature`, `date`, `mine: true`, no id)

### Implementation for User Story 2

- [X] T027 [US2] Complete `assets/js/feature_use.ts` for G5 to G9: Web Lock `fretmonk-feature-use` single sender, status handling and retry steps from `contracts/feature-use-api.md` § Responses using `BACKOFF_SECONDS` from `assets/js/plan/sync.ts`, `online`/`visibilitychange` listeners, record states and pruning of `data-model.md` § 3, discard of records whose `owner` differs from `currentOwnerId()` on start, in-memory fallback on write failure, and export `discardFeatureUse(ownerId)`; depends on T015
- [X] T028 [P] [US2] Add `discardFeatureUse(ownerId)` as a third best-effort step in `discardOwnerData` in `assets/js/account_delete.ts`; depends on T027
- [X] T029 [P] [US2] Add the `:feature_use_write` fault key in `lib/fretmonk/exercises/fault_injection.ex`, make `FeatureUseController` answer `503` once when armed, and add `GET /__test__/metrics/feature-use` and `POST /__test__/metrics/fail-next-feature-use` to `lib/fretmonk_web/router.ex` and `lib/fretmonk_web/controllers/test_support_controller.ex` (compiled only where the other `/__test__` routes are); depends on T012
- [X] T030 [US2] Write `e2e/tests/feature-use.spec.ts` (lands in group `shell`): speed trainer five times gives one row; Note Reader offline gives no message and one row dated the day of use after reconnect; fault seam armed: recorder works, no message, then the retry stores one row; signed out records nothing (`quickstart.md` check 10); run `npm --prefix e2e run test:only -- feature-use`; depends on T029, T017, T018, T019, T027

**Checkpoint**: US1 and US2 both work; `npm --prefix e2e run test:only -- feature-use` green.

---

## Phase 5: User Story 3 - The team reads, per feature and week, how many accounts used it (Priority: P2)

**Goal**: `GET /team/metrics` returns `feature_use.weeks`: 12 weeks × 9 features, counts and shares, Team identity only.

**Independent Test**: seed known events and sessions, request with a valid Team identity, compare all figures to hand-calculated values; refused without identity (`quickstart.md` checks 2 and 5).

### Tests for User Story 3

- [X] T031 [P] [US3] Write `test/fretmonk/metrics/feature_use_metrics_test.exs`: 12 × 9 = 108 cells newest first, zero cells present, `nil` share and `0` count only when no active account, active = union of completed-session and feature-use accounts (share never above 100), half-up rounding (4 of 20 gives 20.0, 1 of 3 gives 33.3), weeks before the feature shipped are zero, the four existing signals unchanged and not counting `feature_use_events`, reading writes nothing, past figures unchanged after an account is removed (SC-005/006/007)
- [X] T032 [P] [US3] Extend `test/fretmonk_web/controllers/team_metrics_controller_test.exs`: `feature_use` member shape of `contracts/team-metrics-feature-use.md`, no identifier anywhere, `401` for missing, invalid, revoked identity or a user session only, existing members byte for byte unchanged

### Implementation for User Story 3

- [X] T033 [US3] Extend `Fretmonk.Metrics.signals/1` in `lib/fretmonk/metrics.ex` with `feature_use: %{weeks: [...]}` per `data-model.md` § 4 and research R-10: one SQL query over the 12 Mondays (same series as `consistency`) × `unnest` of `features/0` with ordinality, `active_accounts` as the union of `session_completed` rows in `usage_events` and `feature_use_events` rows, `share_percent` via the existing `percent/2` half-up helper, `nil` only when `active_accounts = 0`; the four existing signals do not read the new table; depends on T004
- [X] T034 [US3] Add the `feature_use` member in `lib/fretmonk_web/controllers/team_metrics_json.ex` (`Decimal` through existing `number/1`, dates through `Date.to_iso8601/1`, order of `features/0`); depends on T033

**Checkpoint**: US3 independently testable with seeded rows; no dependency on the client.

---

## Phase 6: User Story 4 - The privacy page says what is recorded, and deleting an account unlinks it (Priority: P2)

**Goal**: privacy page in PT and EN names the nine features, date, once per day, no content, audio never leaves the device; deletion anonymizes (done in T002, verified in T006).

**Independent Test**: open `/privacy` in both locales and find the paragraph; delete an account and confirm no row carries its id (`quickstart.md` checks 3 and 7).

### Tests for User Story 4

- [X] T035 [P] [US4] Extend `test/fretmonk_web/controllers/page_controller_test.exs`: `#privacy-feature-use` exists in `pt_BR` and `en`, contains all nine feature names of that language and the audio-stays-on-device statement; `#privacy-usage-measurement` unchanged
- [X] T036 [P] [US4] Extend `test/fretmonk/data_export_test.exs`: the personal data export does not include `feature_use_events` rows (same as `usage_events`)

### Implementation for User Story 4

- [X] T037 [US4] Add paragraph `#privacy-feature-use` after `#privacy-usage-measurement` in `lib/fretmonk_web/controllers/page_html/privacy.html.heex`: one Gettext sentence with a `%{features}` binding filled with the nine names, each its own Gettext string, joined in the page language; states once per day per feature, only account, feature and date, no audio, notes, tempos or content, audio never leaves the device, and that deleting the account removes the link to the person; uses the existing `.prose-page p` style, no new CSS (research R-11)
- [X] T038 [US4] Run `mix gettext.extract --merge` and fill the new msgids in `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` (privacy sentence and nine feature names, all strings in both languages); depends on T037
- [X] T039 [US4] Check catalog consistency: run `mix gettext.extract --check-up-to-date` and fix any drift; depends on T038

**Checkpoint**: all four stories work independently.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T040 [P] Run the regression specs `npm --prefix e2e run test:only -- practice-metronome-timing practice-recorder-privacy practice-note-reader-privacy account-delete` and fix any break caused by the new call sites (constitution III)
- [X] T041 [P] Run `npm --prefix e2e run check:groups -- --union` and confirm `e2e/tests/feature-use.spec.ts` runs in exactly one group and `shell` stays at or under 400 tests; if over, rename the spec to another group's prefix per `e2e/groups.json` and `e2e/playwright.config.ts`
- [X] T042 Run `mix precommit` and `scripts/check.sh fast`; fix every pending issue (format, warnings, gettext up to date, ExUnit, typecheck, Vitest, group check); do **not** run the full browser suite

---

## Dependencies & Execution Order

### Phase dependencies

- Setup (T001) → Foundational (T002–T006) → user stories → Polish.
- Foundational blocks everything. T004 needs T002 and T003; T005/T006 need T004/T002.
- US1 (P1) and US3 (P2) depend only on Foundational and can proceed in parallel. US2 builds on US1's `assets/js/feature_use.ts` (T015 → T027) and server controller (T012 → T029). US4 depends only on Foundational for deletion and is independent of the others.

### Story completion order

`Foundational → US1 (MVP) → US2` ; `Foundational → US3` ; `Foundational → US4` (US3 and US4 may run beside US1).

### Within a story

Tests first (they fail until implementation), then server write path, then client module, then call sites.

### Parallel opportunities

- Foundational: T003 ‖ T002; T005 ‖ T006 once T004 is done.
- US1: tests T007–T011 all `[P]`; T012 ‖ T013; call sites T017–T023 are all different files (after T015).
- US2: T024 ‖ T025 ‖ T026; T028 ‖ T029.
- US3: T031 ‖ T032. US4: T035 ‖ T036.
- Polish: T040 ‖ T041.

#### Example: US1 call sites (after T015)

```text
T017 assets/js/practice/engine.ts
T018 assets/js/practice/note_reader.ts
T019 assets/js/practice/recorder_capture.ts
T020 assets/js/audio_player/controller.ts
T021 assets/js/clip_player/controller.ts
T022 assets/js/tablature/switcher.ts
T023 assets/js/fretboard/editor.ts
```

---

## Implementation Strategy

### MVP first (US1)

1. Setup + Foundational (T001–T006).
2. US1 (T007–T023): events are stored, deduped, date-bound, owner-scoped on the server, sent by the basic client queue.
3. Stop and validate with `mix test` and `npm --prefix assets test`.

### Incremental delivery

1. US2 hardens offline and failure behavior (required before release; P1).
2. US3 gives the team the figures (can ship right after US1).
3. US4 adds the privacy text (must ship with, or before, release of US1 to production: honest privacy practice).
4. Polish gate: T042.

### Notes

- Never put an `await` on a path a user waits for; `recordFeatureUse` returns synchronously (FR-006).
- `usage_events` and the four existing signals stay untouched (FR-012).
- All UI text comes from Gettext in PT and EN; repo artifacts in en-US.

### Pre-merge manual verification

Operator steps, not tasks: they need a person judging the running app, so they gate merging the pull request and are deliberately not checkboxes (constitution, Development Workflow). Do not re-add them as tasks, do not record a "pending" result, and do not raise `## NEEDS HUMAN` for them. Quickstart automated checks 1-12 already cover the same behavior.

- Read `/privacy` and `/pt-BR/privacy` at 1440 and 320 points wide: the `#privacy-feature-use` paragraph is readable and unclipped at both widths (plan.md § Screens touched). Record the result as a comment on the feature's pull request.
- Optional smoke walkthrough of the "Manual scenario (dev server)" steps 1-5 in `specs/058-feature-use-signals/quickstart.md` (rows, offline send, `older_history` boundary, metrics call, deletion). Record the result and any deviation as a comment on the feature's pull request.

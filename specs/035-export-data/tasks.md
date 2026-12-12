---

description: "Task list for Export my data (035-export-data)"
---

# Tasks: Export my data

**Input**: Design documents from `/specs/035-export-data/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-12), data-model.md, contracts/ (export-file.md, http-export.md, ui-export-screen.md), quickstart.md

**Tests**: Included. plan.md and research.md R-12 call for ExUnit, Vitest and Playwright tests, and the constitution requires automated tests for server domain logic.

**Organization**: Tasks are grouped by user story. The builder, the HTTP route and the screen are shared, so they are built in US1 (the MVP). US4, US2 and US3 then add and prove their own behavior on top.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: US1 (download a copy, P1), US4 (only my own data, P1), US2 (empty account, P2), US3 (recover from failure, P2)
- Field citations use `data-model.md` and the exact `Entity.field` (Entity = the section in § 2, e.g. `exercises.tuning`).

## Path Conventions

Phoenix monolith (plan.md "Project Structure"): `lib/fretmonk/`, `lib/fretmonk_web/`, `assets/js/`, `assets/test/`, `test/`, `e2e/`, `priv/gettext/`, `docs/system-design/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Catalog keys and shared test data that every story needs.

- [X] T001 Add all `account.export.*` keys from contracts/ui-export-screen.md § 4 (menu, title, subtitle, back, contents heading + 5 items, exclusions heading + recordings + internal, action, busy, done, error title/body, retry, offline, page_title) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`. Texts per contracts/ui-export-screen.md § 2 and research.md R-10; run `mix gettext.extract --merge` and confirm the catalog parity test passes.
- [X] T002 [P] Inspect `test/support/` fixtures and extend them (e.g. `test/support/fixtures/`) with helpers to create, for one user: exercises with clips, audio items, tablature notes and fretboard; plans with blocks; tempo entries (including a soft-deleted one, `practice_tempo_entries.deleted_at`); completed sessions (including one whose plan is deleted). Reuse existing helpers where present.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Seams and routing that all stories rely on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Add the `:data_export` key to `lib/fretmonk/exercises/fault_injection.ex` so `fail_next!/2`, `maybe_fail!/2` and a delay hook work per user id (no API change, research.md R-09). No-op outside test/e2e builds.
- [X] T004 Add to `lib/fretmonk_web/router.ex` the `:export_download` pipeline (accepts json, fetch_session, protect_from_forgery, fetch_current_scope, put_locale), `post "/account/export", DataExportController, :create`, and `live "/account/export", DataExportLive` inside the existing authenticated `live_session :frame`, per contracts/http-export.md § 1–2. Create minimal stubs of `lib/fretmonk_web/controllers/data_export_controller.ex` and `lib/fretmonk_web/live/data_export_live.ex` so the app compiles.
- [X] T005 [P] Add the test-only seams `POST /__test__/account/fail-next-export` and `POST /__test__/account/delay-next-export?ms=N` to the `/__test__` scope in `lib/fretmonk_web/router.ex` and as `fail_next_export/2`, `delay_next_export/2` in `lib/fretmonk_web/controllers/test_support_controller.ex`, using `FaultInjection` (contracts/http-export.md § 3).

**Checkpoint**: Routes exist, seams exist, catalogs have the keys.

---

## Phase 3: User Story 1 - Download a copy of all my data (Priority: P1) 🎯 MVP

**Goal**: A signed-in user opens the account menu, goes to the export screen, presses one button and downloads `fretmonk-data-YYYY-MM-DD.json` with account, exercises, plans, tempo log and sessions.

**Independent Test**: Sign in as a user with 40 exercises, 3 plans, tempo entries and sessions; export; the file lists everything with its material (spec US1, SC-002).

### Tests for User Story 1

- [X] T006 [P] [US1] Write `test/fretmonk/data_export_test.exs` (builder): full document for a seeded user (40 exercises with all material, 3 plans, tempo entries with one deleted, sessions with one whose plan was deleted); top-level key order `format_version`, `generated_at`, `account`, `exercises`, `plans`, `tempo_log`, `sessions`; ISO 8601 UTC timestamps and `YYYY-MM-DD` dates; accents and emoji intact; `filename/1` UTC date; gallery origin author shown as the catalog text in the account language (R-05); video address is the full watch URL (R-06); row counts and `updated_at` unchanged after `build/2` (FR-017); 500 exercises + 1,825 sessions built under a generous bound (SC-003).
- [X] T007 [P] [US1] Write `test/fretmonk_web/controllers/data_export_controller_test.exs`: signed-in POST returns 200 with `content-type: application/json; charset=utf-8`, `content-disposition: attachment; filename="fretmonk-data-YYYY-MM-DD.json"`, `cache-control: no-store, private`, `x-content-type-options: nosniff`; extra params/path are ignored; a GET on the POST path does not return a file.
- [X] T008 [P] [US1] Write `test/fretmonk_web/live/data_export_live_test.exs`: ids `#data-export`, `#data-export-title`, `#data-export-back`, `#data-export-contents` with the five `#data-export-includes-*` items, `#data-export-exclusions` containing `#data-export-excludes-recordings`, `#data-export-form`, `#data-export-submit`; opening the screen generates nothing (FR-003); texts render in pt-BR and en-US; the account menu renders `#account-export-link`.
- [X] T009 [P] [US1] Write `assets/test/data_export.test.ts` (Vitest + happy-dom, fake `fetch`): success path saves a Blob with the filename from `content-disposition` (fallback `fretmonk-data-<UTC today>.json`), a second submit while busy is ignored, state transitions idle → busy → idle, `data-busy-text`/`data-done-text` announced in `#data-export-status`.
- [X] T010 [P] [US1] Write `e2e/tests/data-export.spec.ts` US1 case: sign in, open account menu, click `#account-export-link`, click `#data-export-submit`, capture `page.waitForEvent("download")`, parse the JSON and assert counts and key order; assert at most 3 interactions (SC-001); add layout checks at 320 and 1440 (no horizontal overflow, 44-point targets, one accent-filled control).

### Implementation for User Story 1

- [X] T011 [US1] Implement `Fretmonk.DataExport` in `lib/fretmonk/data_export.ex`: `build(scope, now)` inside one read-only, repeatable-read `Repo.transaction` (R-03), calling `FaultInjection.maybe_fail!(:data_export, user_id)`; `encode/1` with `Jason.encode_to_iodata!(doc, pretty: true)` over `Jason.OrderedObject`; `filename/1`. Start with `format_version`, `generated_at` (`Fretmonk.Clock`, second precision) per data-model.md § 1 and the section order of contracts/export-file.md.
- [X] T012 [US1] In `lib/fretmonk/data_export.ex` build `account` from the scope's user: data-model.md `users.name`, `users.email`, `users.photo_url`, `users.locale`, `users.theme`, `users.animate_session_end`, `users.provider`, `users.inserted_at`; never `provider_uid`, `id`, `last_access_at`, `welcomed_at` (§ 2.1).
- [X] T013 [US1] In `lib/fretmonk/data_export.ex` build `exercises` per data-model.md § 2.2, query on `exercises.user_id`, preloading clips and audio items ordered by `position`; map `exercises.category`, `exercises.tuning`, `exercises.tab_signature`, `exercises.tab_measures`, `exercises.tab_notes`, `exercises.fretboard`, `video_clips.video_id` (via `YoutubeLink.watch_url/1`), `audio_items.kind`, `exercises.default_duration_minutes` (integer), `exercises.default_start_bpm` / `exercises.default_target_bpm` (integer or `null`), `exercises.instructions` (verbatim, may be `""`) per data-model.md § 2.2, and the origin rule for `exercises.source_title` / `exercises.source_author` (author shown through the `gallery.author.team` catalog text, R-05). Order `name_key, inserted_at, id`; omit internal keys listed in § 2.2 "Excluded".
- [X] T014 [US1] In `lib/fretmonk/data_export.ex` build `plans` per data-model.md § 2.3: `plans.name`, `plans.active`, `plans.origin` → `origin_kind`, `plans.source_title` / `plans.source_author`, blocks by `plan_blocks.day, plan_blocks.position` with `plan_blocks.tools`, `plan_blocks.notes` and `plan_blocks.duration_minutes`, `plan_blocks.start_bpm`, `plan_blocks.target_bpm` (integers, bpm may be `null`, data-model.md § 2.3), `weekday_name` codes, `exercise_name` localized through `Templates.localize/3`, and `plan_blocks.exercise_id` set only when the joined exercise has `user_id = scope.user.id`, otherwise `null` with no material exported (data-model.md § 2.3, R-04).
- [X] T015 [US1] In `lib/fretmonk/data_export.ex` build `tempo_log` from `practice_tempo_entries` excluding `practice_tempo_entries.deleted_at` not null, with `practice_tempo_entries.exercise_name`, `practice_tempo_entries.bpm`, `practice_tempo_entries.logged_at` and `exercise_id` only for exported exercises (§ 2.4); and `sessions` from `practice_sessions` with `practice_sessions.date`, `practice_sessions.weekday`, `practice_sessions.minutes`, `practice_sessions.block_count` and `plan_name` via a same-user left join on `plans.name` (§ 2.5). Depends on T011.
- [X] T016 [US1] Implement `create/2` in `lib/fretmonk_web/controllers/data_export_controller.ex`: owner only from `conn.assigns.current_scope.user`, no params read; `Fretmonk.DataExport.build/encode/filename`; send 200 with the headers of contracts/http-export.md § 2; log `data_export generated user_id= bytes= ms=` without the body (R-11). Honor the delay seam. Depends on T011–T015.
- [X] T017 [P] [US1] Add `#account-export-link` (full-width outline link to `/account/export`, 44-point target) in `lib/fretmonk_web/components/account_menu.ex` above sign-out, per contracts/ui-export-screen.md § 1.
- [X] T018 [US1] Implement `DataExportLive` in `lib/fretmonk_web/live/data_export_live.ex` with `<Layouts.app>`, page header with back link to `/plan`, the contents and exclusions cards, the `#data-export-form` (CSRF input, `phx-hook="DataExport"`, `data-signin-url`, `JS.ignore_attributes` on hook-owned attributes), the single accent `#data-export-submit`, `#data-export-status`, `#data-export-busy`, `#data-export-error` with `#data-export-retry`, and `#data-export-offline`, exactly per contracts/ui-export-screen.md § 2 and § 5. All text through gettext.
- [X] T019 [P] [US1] Add export screen styles (tokens `--fm-*` only, no `@apply`, reduced-motion spinner fallback) to `assets/css/app.css` only where existing classes do not cover them.
- [X] T020 [US1] Implement the `DataExport` hook in `assets/js/data_export.ts` (state machine idle/busy/failed/offline, fetch POST with `x-csrf-token`, Blob download via temporary `<a download>`, announce busy/done, export pure transitions for tests) per contracts/ui-export-screen.md § 3, and register it in `assets/js/app.ts`.
- [X] T021 [P] [US1] Add `/account/export` to `e2e/support/screens.ts` and to the runtime conformance audit in `e2e/support/conformance.ts`; add the registry row with the provisional status "Deviations recorded (provisional: 1440/320 comparison pending operator pre-merge verification)" and no picture and the § 8 composition to `docs/system-design/06-screens.md`; list the "Export my data" action in § 6.3 of `docs/system-design/02-components.md`. `test/fretmonk_web/screen_registry_test.exs` must pass.

**Checkpoint**: US1 works end to end and is the shippable MVP.

---

## Phase 4: User Story 4 - Only my own data (Priority: P1)

**Goal**: Each user can export only their own data; signed-out visitors and other users get nothing.

**Independent Test**: As user B, try every way to obtain A's export; nothing of A appears (SC-004, SC-007).

- [X] T022 [P] [US4] Extend `test/fretmonk/data_export_test.exs` with an ownership case: plant a second user with the same names, a shared team template used in both plans, and assert none of that user's ids, email or content appear; assert `provider_uid`, session tokens, plan changes, usage events, day state and recordings never appear (FR-016, FR-020, contracts/export-file.md "Never present").
- [X] T023 [P] [US4] Extend `test/fretmonk_web/controllers/data_export_controller_test.exs`: signed-out POST returns 401 with `{"status":"unauthorized"}` and `cache-control: no-store`; POST without CSRF returns 403 with no data; a `user_id` in params, body or query is ignored and the signed-in user's own file is returned.
- [X] T024 [P] [US4] Extend `test/fretmonk_web/live/data_export_live_test.exs`: signed-out GET redirects to `/sign-in?return_to=%2Faccount%2Fexport`.
- [X] T025 [US4] Make the controller answer `401` JSON for signed-out requests in `lib/fretmonk_web/controllers/data_export_controller.ex` (no redirect) and make the hook in `assets/js/data_export.ts` navigate to `data-signin-url` on a 401 (FR-012, expired-session edge case). Add the 401 navigation case to `assets/test/data_export.test.ts`.
- [X] T026 [US4] Add the US4 case to `e2e/tests/data-export.spec.ts`: two users, each file contains only their own data; signed-out access to `/account/export` goes to sign in.

**Checkpoint**: US1 and US4 both pass; no cross-user disclosure.

---

## Phase 5: User Story 2 - Export with no content of my own (Priority: P2)

**Goal**: A new user with nothing created gets a valid file with the account and four empty lists.

**Independent Test**: Export as a fresh user; no error (SC-005).

- [X] T027 [P] [US2] Add an empty-user case to `test/fretmonk/data_export_test.exs`: `account` present, `exercises`, `plans`, `tempo_log`, `sessions` all `[]`, nullable account fields (`users.name`, `users.photo_url`) may be `null` (FR-010).
- [X] T028 [P] [US2] Add the empty-account case to `e2e/tests/data-export.spec.ts` using a fresh simulated user; the downloaded file has four `[]` sections and no error is shown.
- [X] T029 [US2] Fix any builder defect surfaced by T027 in `lib/fretmonk/data_export.ex` (sections always emitted, `[]` when empty, nullable `users.name` and `users.photo_url` kept as `null`).

---

## Phase 6: User Story 3 - Recover from a failed export (Priority: P2)

**Goal**: A failed generation is reported in plain words and can be retried on the same screen.

**Independent Test**: Force a failure, see the message, retry successfully (SC-006).

- [X] T030 [P] [US3] Add to `test/fretmonk_web/controllers/data_export_controller_test.exs`: an injected failure (`FaultInjection.fail_next!(:data_export, user_id)`) and a DB error both answer `500` with `{"status":"unavailable"}` and `cache-control: no-store`; the next request succeeds; the log line has no body.
- [X] T031 [P] [US3] Add to `assets/test/data_export.test.ts`: non-200 and network errors → failed state with the alert shown and focus kept on the action; retry succeeds and clears the message; offline disables the action and shows `#data-export-offline`; online restores the previous state.
- [X] T032 [US3] In `lib/fretmonk_web/controllers/data_export_controller.ex` rescue `FaultInjection` errors, `DBConnection.ConnectionError` and `Postgrex.Error` (and `{:error, :unavailable}` from the builder) into the `500` response, logging only `user_id` and the reason (R-09, R-11).
- [X] T033 [US3] Complete the failed and offline states in `assets/js/data_export.ts` and `lib/fretmonk_web/live/data_export_live.ex` (`role="alert"` error with `#data-export-retry`, offline notice with icon + text, `online`/`offline` and `disconnected`/`reconnected` handling) per contracts/ui-export-screen.md § 3 and § 5.
- [X] T034 [US3] Add US3 and busy/double-click cases to `e2e/tests/data-export.spec.ts` using `fail-next-export` and `delay-next-export`: failure message and retry; double click yields exactly one download (FR-014); offline via `context.setOffline`.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T035 [P] Add an accessibility check for `/account/export` (axe or the existing a11y helper in `e2e/tests/a11y.spec.ts`) in both languages and both themes.
- [X] T036 Run `mix precommit` (warnings as errors, gettext check, format, full suite), `cd assets && npm test`, and `cd e2e && npx playwright test tests/data-export.spec.ts`, then fix any pending issue.

---

## Dependencies & Execution Order

- **Phase 1 → Phase 2 → stories.** T003–T005 block all stories.
- **US1 (MVP)** first. Inside US1: T011 → T012–T015 (same file, run in order) → T016; T017, T019, T021 are independent; T018 needs T001 and T004; T020 is independent of server code.
- **US4** needs US1's builder, controller and hook (T011–T020).
- **US2** needs T011–T015. **US3** needs T016, T018 and T020.
- US2, US3 and US4 are independent of each other once US1 is done.
- **Polish** last.

## Parallel Examples

- **Setup/Foundational**: T002 with T001; T005 with T003.
- **US1 tests**: T006, T007, T008, T009, T010 together (different files).
- **US1 implementation**: T017, T019, T020, T021 together, alongside T011–T015.
- **After US1**: US4 (T022–T024), US2 (T027–T028) and US3 (T030–T031) test tasks together.

## Implementation Strategy

- **MVP**: Phases 1–3 (US1). It delivers the legal copy of the user's data. Add US4 straight after, since it is P1 and the privacy guard must ship with the feature.
- **Incremental**: US1 → US4 → US2 → US3, validating each checkpoint with the commands in quickstart.md § 1.
- Tasks that edit the same file (`data_export.ex`, the controller, `data_export.ts`, `data-export.spec.ts`) are never marked [P] against each other.

### Pre-merge manual verification

- Compare `/account/export` at 1440 and 320 points in both themes with the composition recorded in `docs/system-design/06-screens.md` § 8, and record the result in that row's status, replacing the provisional status written by T021.
- Walk through quickstart.md § 2 steps 1–11 against the dev server and note any deviation.
- Open a real exported file in a browser and a text editor and confirm it reads on its own.

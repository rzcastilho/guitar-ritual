---

description: "Task list for 003-exercise-library"
---

# Tasks: Exercise Library

**Input**: Design documents from `/specs/003-exercise-library/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-18), data-model.md, contracts/ (exercises-context, http-routes, ui-screens, observability), quickstart.md

**Tests**: Included. plan.md "Requirement traceability" and quickstart.md map every FR/scenario to an automated ExUnit, Vitest or Playwright check (constitution Principle VII), so test tasks are part of each story.

**Organization**: Grouped by user story. US1 and US2 are both P1 and independent of each other after Phase 2; US3 builds on the editor from US1; US4 and US5 extend the editor.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1–US5 (maps to spec.md user stories)
- Constrained fields cite `data-model.md` and `Entity.field` (e.g. `data-model.md` `Exercise.name`); the canonical rule lives there and is not restated.
- Every user-visible string is a Gettext key (Principle V); DOM ids come from `contracts/ui-screens.md`.

## Path Conventions

Single Phoenix project at repo root (plan.md "Structure Decision"): `lib/guitar_ritual/exercises*`, `lib/guitar_ritual_web/`, `assets/js/`, `assets/test/`, `test/`, `e2e/tests/`, `priv/`.

---

## Phase 1: Setup

**Purpose**: Config and scaffolding shared by every story. No new dependencies (R-18).

- [X] T001 Extend `config :phoenix, :filter_parameters` with `"name"`, `"instructions"`, `"q"`, `"exercise"` in `config/config.exs` (R-14, contracts/observability.md)
- [X] T002 Generate the migration with `mix ecto.gen.migration create_exercises` (file lands in `priv/repo/migrations/`; body filled in T006)
- [X] T003 [P] Add category colour tokens `--color-category-warm-up|technique|theory|repertoire|improvisation|ear-training` (hex values in data-model.md § 2 / R-13) to `assets/css/app.css`, keeping the existing `@import "tailwindcss" source(none)` header intact

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Schema, pure helpers, context, shared components, navigation, test seams. No user story starts before this phase is done.

**⚠️ CRITICAL**: Complete before Phase 3+.

- [X] T004 [P] Implement `GuitarRitual.Exercises.NameKey.normalize/1` (trim → NFD → drop `\p{Mn}` → downcase, data-model.md § 3) in `lib/guitar_ritual/exercises/name_key.ex`
- [X] T005 [P] Implement `GuitarRitual.Exercises.Category` (`all/0`, `values/0`, `label/1` via Gettext at render time, `css_token/1`, `parse/1` without `String.to_atom/1`; values/order per data-model.md § 2) in `lib/guitar_ritual/exercises/category.ex`
- [X] T006 Fill the `exercises` migration in `priv/repo/migrations/<timestamp>_create_exercises.exs`: columns and types per data-model.md § 1 (`name` and `name_key` as `:text`, no `varchar(n)` bound; `Exercise.id`, `Exercise.user_id` FK with `ON DELETE CASCADE`, `Exercise.name_key`, `Exercise.lock_version`, `Exercise.inserted_at`, `Exercise.updated_at`), the six named CHECK constraints and index `exercises_user_id_name_key_inserted_at_index` from data-model.md § "Constraints and indexes" (depends on T002)
- [X] T007 Implement schema and `Exercise.changeset/2` in `lib/guitar_ritual/exercises/exercise.ex` per data-model.md § "Changeset": enforce `data-model.md` `Exercise.name`, `Exercise.category`, `Exercise.default_duration_minutes`, `Exercise.default_start_bpm`, `Exercise.default_target_bpm`, `Exercise.instructions` (stored untrimmed, empty string kept via `empty_values: [nil]`), `validate_length` with `count: :codepoints` for `name` and `instructions` to match the `char_length` CHECKs (R-03), set `Exercise.name_key` via `NameKey` (never cast), `Exercise.user_id` and `Exercise.lock_version` never cast, `check_constraint/3` for all six constraint names, `assoc_constraint(:user)`; non-integer tempo uses the whole-number message (R-03) (depends on T004, T005, T006)
- [X] T008 [P] Implement `GuitarRitual.Exercises.FaultInjection` (`fail_next_save!/0`, `maybe_fail!/0`; real seam only when `:test_routes` is true, otherwise a compiled-away no-op, R-06) in `lib/guitar_ritual/exercises/fault_injection.ex`
- [X] T009 Implement the `GuitarRitual.Exercises` context in `lib/guitar_ritual/exercises.ex` per contracts/exercises-context.md: `new_exercise_defaults/0` (R-15), `list_exercises/2`, `count_exercises/1`, `get_exercise/2` (UUID cast → `nil` for malformed), `change_exercise/2`, `create_exercise/2`, `update_exercise/4` (optimistic lock with `stale_error_field`, re-read → `{:error, :stale, latest}` / `{:error, :not_found}`, invalid attrs reported before version check), `delete_exercise/2`, `duplicate_name?/3`; every query filtered by `scope.user.id`; escape `%`, `_`, `\` in search; call `FaultInjection.maybe_fail!/0` in create/update; no logging of exercise content (depends on T007, T008)
- [X] T010 [P] Add `test/support/exercises_fixtures.ex` (`exercise_fixture(scope, attrs)`, bulk helper) reusing `test/support/accounts_fixtures.ex`
- [X] T011 [P] Implement `GuitarRitualWeb.ExerciseComponents` in `lib/guitar_ritual_web/components/exercise_components.ex`: `category_badge/1` (aria-hidden marker + visible name, ui-screens.md § 1), `summary_panel/1` (ids and `data-*` templates per ui-screens.md § 2), `confirm_dialog/1` (native `<dialog>`, `aria-labelledby`/`aria-describedby`, 44 px buttons)
- [X] T012 Extend `lib/guitar_ritual_web/navigation.ex` so a destination may list several `live_views` and `ExerciseEditorLive` highlights "Exercises" (R-17); update `test/guitar_ritual_web/navigation_test.exs`
- [X] T013 Update `lib/guitar_ritual_web/router.ex`: add `live "/exercises/new", ExerciseEditorLive, :new` before `live "/exercises/:id", ExerciseEditorLive, :edit` inside `live_session :frame`; add test-only `POST /__test__/exercises/seed` and `POST /__test__/exercises/fail-next-save` under the existing `:test_routes` compile guard (http-routes.md)
- [X] T014 Add `seed_exercises` and `fail_next_save` actions to `lib/guitar_ritual_web/controllers/test_support_controller.ex` (bulk insert `count` exercises with optional `prefix` for the signed-in user; arm `FaultInjection`) (depends on T008, T009, T013)
- [X] T015 [P] Context tests in `test/guitar_ritual/exercises/name_key_test.exs` (examples from data-model.md § 3) and `test/guitar_ritual/exercises_test.exs`: validation table (data-model.md "Validation examples", including the multi-code-point name cases: 100 code points saved, 101 code points refused with a `name` field error and no exception; plus DB CHECK constraints reached by bypassing the changeset), defaults, ordering (A, b, c; ties by `inserted_at`), search (case/accent/whitespace/escaped wildcards), category filter, count, duplicate detection (self excluded, other user's ignored), optimistic lock (`:stale`, `:not_found`, overwrite with latest version), delete, ownership matrix list/get/update/delete × own/foreign/missing/malformed (depends on T009, T010)
- [X] T016 [P] Add `test/guitar_ritual/production_build_test.exs` assertions that the two `/__test__/exercises/*` routes are absent in the production build (http-routes.md)

**Checkpoint**: Context passes its tests; user story work can begin.

---

## Phase 3: User Story 1 - Create and save an exercise (Priority: P1) 🎯 MVP

**Goal**: A signed-in user creates an exercise (name only is enough), sees live summary, gets confirmation and duplicate warning, can save again to update.

**Independent Test**: Sign in, open `/exercises/new`, type only a name and instructions, save, confirm stored with Technique / 15 min / 60 → 120 bpm and a "Back to list" action.

### Tests for User Story 1

- [X] T017 [P] [US1] LiveViewTest `test/guitar_ritual_web/live/exercise_editor_live_test.exs` (new-exercise part): defaults rendered (FR-007), name-only save, whitespace-only name refused with error by `#exercise_name` and count unchanged, each invalid value from data-model.md "Validation examples" refused next to its own field, category radios exactly one checked and not clearable, `#exercise-status` confirmation + `assert_patch` to `/exercises/:id` after first save, second save updates (count stays 1), duplicate-name warning (case/accent/whitespace), start > target accepted, XSS-shaped name rendered literally, signed-out redirect with `return_to`
- [X] T018 [P] [US1] Vitest `assets/test/exercise_editor.test.ts` (summary part): placeholder when name empty, category marker + label, "N min", "start → target bpm", re-render on `input`/`change`, re-render in `updated()`; templates read from `data-*`
- [X] T019 [P] [US1] Playwright `e2e/tests/exercises-editor.spec.ts` + helper `e2e/support/exercises.ts`: name-only create → list shows Technique/15 min/60 → 120/"Instructions only"; empty-name refusal; summary updates while `context.setOffline(true)`; second save keeps count 1; duplicate name warning; XSS name literal (quickstart § 4)

### Implementation for User Story 1

- [X] T020 [US1] Implement `GuitarRitualWeb.ExerciseEditorLive` `:new` in `lib/guitar_ritual_web/live/exercise_editor_live.ex`: `mount`/`handle_params` with `new_exercise_defaults/0`, `to_form`, `validate` (keep params, errors only after a save attempt), `save` → `create_exercise/2`, `#exercise-status` (`exercise.saved` + `exercise.duplicate_name_warning`), `push_patch(replace: true)` to `/exercises/:id?<list query>` after first save, `#back-to-list` carrying `q`/`category`, focus to first invalid field on refusal, page title `page_title.exercise_new`, render in `<Layouts.frame current_scope=… current_destination={:exercises}>`; form per ui-screens.md § 2 (`novalidate`, `phx-hook="ExerciseEditor"`, `data-baseline`, field ids, number inputs `step`/`min`/`max`) (depends on T009, T011)
- [X] T021 [US1] Implement summary rendering in the `ExerciseEditor` hook in `assets/js/exercise_editor.ts` (R-09; summary panel `phx-update="ignore"`, text from form values and `data-*` templates) and register it in `assets/js/app.ts` (depends on T018 for expectations)
- [X] T022 [P] [US1] Add editor styles to `assets/css/app.css`: two-column grid ≥ 1024 px with sticky summary, stacked below, category badge/marker, 44 px targets, focus ring, `white-space: pre-wrap` for instructions
- [X] T023 [P] [US1] Add Gettext msgids (editor labels, `exercise.saved`, `exercise.duplicate_name_warning`, `exercise.summary.*`, `exercise.material.instructions_only`, `exercise.category.*`, `exercise.unit.minutes`, `page_title.exercise_new`, `page_title.exercise_edit`, back-to-list/save/saving) to `priv/gettext/default.pot` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`; validation messages (ui-screens.md § 3) to `errors.pot` and `pt_BR/LC_MESSAGES/errors.po`; run `mix gettext.extract --merge`
- [X] T024 [US1] Add the editor screens (new, with errors, after save) to `test/guitar_ritual_web/catalog_coverage_test.exs`

**Checkpoint**: US1 is demonstrable on its own (create via URL, no list yet needed).

---

## Phase 4: User Story 2 - Browse, search and filter the library (Priority: P1)

**Goal**: Replace the 001 placeholder with the personal list: ordered, searchable, filterable, "N of M exercises", empty and no-results states.

**Independent Test**: With exercises across categories, search and filter; "N of M" updates and address keeps `q`/`category`.

### Tests for User Story 2

- [X] T025 [P] [US2] LiveViewTest `test/guitar_ritual_web/live/exercises_live_test.exs`: item fields and "Instructions only", ordering A, b, c, "3 of 11"/"11 of 11" (with pt-BR plural check), `render_change` + `assert_patch` with `q`/`category`, invalid category falls back to all, `#exercises-empty` with `#empty-new-exercise`, `#exercises-no-results` with `#clear-filters` and `#no-results-new-exercise`, two users see only their own, count hidden at total 0, badge has marker + text, item links carry list query
- [X] T026 [P] [US2] Playwright `e2e/tests/exercises-list.spec.ts`: filter 11 → 3 and clear, no-results actions, ordering, search+category kept via "Back to list" and via browser back (replace semantics), two contexts isolated (quickstart § 4)
- [X] T027 [P] [US2] Playwright `e2e/tests/exercises-performance.spec.ts`: seed 500 via `/__test__/exercises/seed`, list usable < 2 s, search update < 1 s (FR-018, SC-002)
- [X] T028 [P] [US2] ExUnit performance/index test in `test/guitar_ritual/exercises_test.exs` (or `exercises_performance_test.exs`): 500 rows, `EXPLAIN` uses the `(user_id, name_key, inserted_at)` index, list < 100 ms (R-16)

### Implementation for User Story 2

- [X] T029 [US2] Rewrite `lib/guitar_ritual_web/live/exercises_live.ex`: `handle_params` reads `q` (truncate to 200) and `category` (via `Category.parse/1`), `list_exercises/2` + `count_exercises/1`, reset stream `:exercises`, separate `shown_count`/`total_count`, `filter` event → `push_patch(replace: true)`, `#exercise-filter-form` (`role="search"`, `phx-debounce="200"` on `#exercise-search`, `#exercise-category-filter` select), `#exercise-count` with `ngettext`, list `#exercises` (`phx-update="stream"`, `<li id="exercises-<uuid>">`, plain `href` links per R-10), empty/no-results panels, `#new-exercise` as `href` to `/exercises/new?…` (depends on T009, T011)
- [X] T030 [P] [US2] Add list styles (single column at 320 px, one row at ≥ 768 px, 44 px targets) to `assets/css/app.css`
- [X] T031 [P] [US2] Add list Gettext msgids (`exercises.heading`, `exercises.new`, `exercises.search.label`, `exercises.filter.all`, `exercises.count.one/other`, `exercises.empty.*`, `exercises.no_results`, `exercises.clear_filters`, `exercise.duration_minutes`, `exercise.tempo_range`) to `.pot` and pt-BR `.po`; run `mix gettext.extract --merge`
- [X] T032 [US2] Add list states (items, empty, no results) to `test/guitar_ritual_web/catalog_coverage_test.exs`

**Checkpoint**: US1 + US2 together deliver the P1 MVP (create, browse).

---

## Phase 5: User Story 3 - Edit an exercise (Priority: P2)

**Goal**: Open a stored exercise populated, edit, save; leaving with unsaved changes asks for confirmation; unknown/foreign ids give identical 404.

**Independent Test**: Open an exercise, change tempo, save, reopen, value persisted; dirty leave shows Stay/Discard.

### Tests for User Story 3

- [X] T033 [P] [US3] Extend `exercise_editor_live_test.exs`: `:edit` populated from storage, `data-baseline` updates after save, identical 404 for missing / foreign / malformed id, no Delete on `:new`
- [X] T034 [P] [US3] Vitest in `assets/test/exercise_editor.test.ts` (dirty part): clean at baseline, dirty after change (trimmed name compared), clean after revert or baseline update, `beforeunload` prevented only when dirty, link click intercepted only when dirty, Stay keeps values, Discard follows the link, sign-out forms intercepted; `assets/test/dialog.test.ts`: focus recorded on open and restored on close, Esc closes
- [X] T035 [P] [US3] Playwright `e2e/tests/exercises-leave.spec.ts`: dirty + menu link → dialog → Stay keeps values → Discard leaves; reload fires `beforeunload`; clean and just-saved editor leave silently; keyboard-only Stay/Discard

### Implementation for User Story 3

- [X] T036 [US3] Add `:edit` to `exercise_editor_live.ex`: `get_exercise/2` → raise `Ecto.NoResultsError` for nil (R-07), `lock_version` assign, `update_exercise/4` on save with warnings, baseline JSON rebuilt on every stored change, `page_title.exercise_edit`
- [X] T037 [US3] Implement dirty tracking and leave guard in `assets/js/exercise_editor.ts` (R-09): baseline from `data-baseline`, capture-phase click interception on `a[href]` and sign-out forms, `beforeunload`, Stay/Discard handlers for `#unsaved-changes-dialog`, recompute in `updated()`
- [X] T038 [P] [US3] Implement `assets/js/dialog.ts` (`gr:open-dialog` / `gr:close-dialog` listeners, `showModal()`, focus return) and import it in `assets/js/app.ts`
- [X] T039 [US3] Render `#unsaved-changes-dialog` (`#unsaved-stay` initial focus, `#unsaved-discard`) in the editor template using `confirm_dialog/1`
- [X] T040 [P] [US3] Add `exercise.unsaved.*` msgids to `.pot`/pt-BR `.po`; run `mix gettext.extract --merge`

**Checkpoint**: US3 works with US1/US2.

---

## Phase 6: User Story 4 - Delete an exercise (Priority: P2)

**Goal**: Two-step delete from the editor of a stored exercise.

**Independent Test**: Delete → cancel (still present) → delete → confirm (gone, notice, count − 1).

### Tests for User Story 4

- [X] T041 [P] [US4] Extend `exercise_editor_live_test.exs`: `#delete-exercise` opens `#delete-exercise-dialog` naming the exercise (XSS-shaped name escaped), cancel removes nothing, confirm removes and `push_navigate`s to `/exercises?<list query>` with `exercise.deleted` flash, already-deleted → `exercise.already_deleted` flash, foreign id → 404
- [X] T042 [P] [US4] Playwright `e2e/tests/exercises-delete.spec.ts`: cancel, confirm, count − 1, new editor has no Delete, keyboard-only flow

### Implementation for User Story 4

- [X] T043 [US4] Add `request_delete` / `cancel_delete` / `confirm_delete` events, `confirm` assign, `#delete-exercise` (edit only) and `#delete-exercise-dialog` (`#cancel-delete` initial focus, `#confirm-delete`) to `exercise_editor_live.ex`; opened/closed via `JS.dispatch("gr:open-dialog" | "gr:close-dialog")`
- [X] T044 [P] [US4] Add `exercise.delete*`, `exercise.deleted`, `exercise.already_deleted`, `exercise.cancel` msgids to `.pot`/pt-BR `.po`; run `mix gettext.extract --merge`

**Checkpoint**: US4 independent of US5.

---

## Phase 7: User Story 5 - Resilient saving (Priority: P3)

**Goal**: Failed saves keep values and allow retry; stale and deleted-elsewhere saves are detected and resolved.

**Independent Test**: Force a failed save → values intact and retry works; two tabs → stale dialog with Reload/Overwrite.

### Tests for User Story 5

- [X] T045 [P] [US5] Extend `exercise_editor_live_test.exs`: `FaultInjection.fail_next_save!/0` → `#exercise-alert` message, values kept, retry succeeds, nothing partial stored; two editors → stale `#stale-exercise-dialog`, `reload` shows latest, `overwrite` stores this tab's values; deleted elsewhere → `#save-as-new` creates new exercise, `#deleted-elsewhere-back`; two untouched editors never warned
- [X] T046 [P] [US5] CaptureLog test `test/guitar_ritual_web/exercises_logging_test.exs` per contracts/observability.md: sentinel in name, instructions and query across create, update, refused save, failed save, stale save, search and delete at `:debug`; assert absent from all output
- [X] T047 [P] [US5] Playwright `e2e/tests/exercises-resilience.spec.ts`: `/__test__/exercises/fail-next-save` then Save → message, values intact, retry; `context.setOffline(true)` → same message, values survive reconnect; two tabs stale → Reload / Overwrite; delete in A, save in B → Save as new

### Implementation for User Story 5

- [X] T048 [US5] In `exercise_editor_live.ex` wrap save in `try/rescue` (`DBConnection.ConnectionError`, `Postgrex.Error`, any exception): keep params, `save_state: :failed`, `#exercise-alert` `exercise.save.failed`, log at `:error` with metadata `event: "exercise.save_failed"`, `exception`, `correlation_id`, `user_id` only (observability.md); handle `{:error, :stale, latest}` → `confirm: :stale`, `{:error, :not_found}` → `:deleted_elsewhere`; add `reload`, `overwrite`, `save_as_new` events (R-05, R-06, R-15)
- [X] T049 [US5] Render `#stale-exercise-dialog` (`#stale-reload`, `#stale-overwrite`) and the deleted-elsewhere actions (`#save-as-new`, `#deleted-elsewhere-back`) in the editor template
- [X] T050 [US5] In `assets/js/exercise_editor.ts` handle `disconnected()` / `reconnected()`: attempting submit while offline shows the server-rendered failed-save message from a template and leaves the form untouched (R-06); add Vitest cases in `assets/test/exercise_editor.test.ts`
- [X] T051 [P] [US5] Add `exercise.save.failed`, `exercise.stale.*`, `exercise.deleted_elsewhere.body`, `exercise.save_as_new` msgids to `.pot`/pt-BR `.po`; run `mix gettext.extract --merge`

**Checkpoint**: All stories complete.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T052 [P] Add dialogs (unsaved, delete, stale) and failed-save state to `test/guitar_ritual_web/catalog_coverage_test.exs`
- [X] T053 [P] Playwright `e2e/tests/exercises-a11y.spec.ts`: axe (wcag2a, wcag2aa, wcag21aa) at 320 px and 1280 px on list with items, empty, no results, new editor, editor with field errors, after save with duplicate warning, each of the three dialogs, failed-save state; keyboard-only walk create → search → filter → open → edit → save → delete (ui-screens.md § 5)
- [X] T054 [P] Update screen lists in `e2e/support/screens.ts` if it enumerates routes for existing layout/a11y suites so `/exercises` and `/exercises/new` are covered
- [X] T055 Run `mix gettext.extract --merge`, verify no missing pt-BR translations and that `scripts/check.sh` "gettext up to date" step passes
- [X] T056 Run `mix ecto.migrate` and verify `\d exercises` against data-model.md § 1 (quickstart § 6)
- [X] T057 Run `scripts/check.sh` (format, warnings-as-errors, ExUnit, tsc, Vitest, Playwright) and `mix precommit`; fix all issues (quickstart § 1)
- [X] T058 Walk through quickstart.md § 5 manual smoke on the dev server and confirm `[FILTERED]` in logs for names and queries

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2** (blocks all stories). Inside Phase 2: T004, T005, T008 parallel → T006 (after T002) → T007 → T009 → T014; T010, T011, T015, T016 can start when their inputs exist.
- **US1 (P1)** and **US2 (P1)** are independent after Phase 2 and can proceed in parallel (different files; both touch `app.css`, `.pot`/`.po`, `catalog_coverage_test.exs`, so serialise those edits or merge carefully).
- **US3** needs the editor from US1 (T020/T021). **US4** and **US5** need the editor LiveView (T020/T036); US4 and US5 are independent of each other but edit the same LiveView file, so sequence them.
- **Polish** after all desired stories.

```text
Setup → Foundational ─┬→ US1 ─→ US3 ─→ US4
                      │            └→ US5
                      └→ US2
                                   all → Polish
```

## Parallel Examples

```text
Phase 2:  T004 NameKey   ‖ T005 Category   ‖ T008 FaultInjection   ‖ T011 ExerciseComponents
US1 tests: T017 LiveViewTest ‖ T018 Vitest summary ‖ T019 Playwright
US2:      T025 ‖ T026 ‖ T027 ‖ T028   then T029 with T030 ‖ T031
US3:      T033 ‖ T034 ‖ T035          then T037 ‖ T038
```

## Implementation Strategy

1. **MVP**: Phase 1 → Phase 2 → US1 + US2 (both P1). Stop and validate: create, search, filter, count.
2. Add US3 (edit + leave guard), then US4 (delete), then US5 (resilience).
3. Finish with Polish gates (`scripts/check.sh`, `mix precommit`).
4. Write each test before its implementation task and confirm it fails first.

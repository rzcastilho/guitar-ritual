---

description: "Task list for 005-weekly-plan"
---

# Tasks: Weekly plan in blocks

**Input**: Design documents from `/specs/005-weekly-plan/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-20), data-model.md, contracts/ (plans-context, plan-sync-protocol, http-routes, ui-plan-screen), quickstart.md

**Tests**: Included. The plan's traceability table and quickstart § 2–4 require ExUnit, Vitest and Playwright checks for every FR/scenario (constitution Principle VII).

**Organization**: Tasks are grouped by user story. US1 and US2 are both P1; US1 is the MVP (plan, week, library, add), US2 adds per-block editing. The sync queue (`sync.ts`) and the `apply_change` ledger are built in Foundational because every story sends changes through them.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1…US5 (spec.md user stories)
- Field constraints are cited as `data-model.md` + `Entity.field` (entities: `Plan`, `Block`, `Change`); do not restate them in code comments beyond what the citation resolves to.
- Tasks touching the same file (`plans.ex`, `board.ts`, `model.ts`, `plan_live.ex`, `app.css`, catalogs) are sequential even across stories; the order below already respects that.

## Path Conventions

Single Phoenix project at the repository root (plan.md "Structure Decision"): `lib/guitar_ritual/`, `lib/guitar_ritual_web/`, `assets/js/`, `assets/test/`, `test/`, `e2e/tests/`, `priv/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Configuration and scaffolding shared by every story. No new dependencies (R-20).

- [X] T001 [P] In `config/config.exs` add `"notes"` to `filter_parameters` and register the Oban cron entry `{"30 3 * * *", GuitarRitual.Plans.Workers.PruneChanges}` in the existing Oban `crontab` (cron in `config.exs` only, contracts/plans-context.md "Workers", R-06, R-19)
- [X] T002 Generate the migration with `mix ecto.gen.migration create_plans` (file under `priv/repo/migrations/`); body written in T005

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Storage, schemas, the transactional change engine, the client sync queue, the leave guard, routing and catalog that every story uses.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

### Server

- [X] T003 [P] Implement `GuitarRitual.Plans.Day` in `lib/guitar_ritual/plans/day.ex`: day numbers 1..7 (Monday = 1), `name_key/1` → `plan.day.{monday..sunday}` catalog keys, validation helper (`Block.day`, data-model.md)
- [X] T004 [P] Implement `GuitarRitual.Plans.Tool` in `lib/guitar_ritual/plans/tool.ex`: the four stored values `metronome`, `tuner`, `fretboard_scales`, `recorder` and the settable-from-screen set `[metronome]` only (`Block.tools`, data-model.md; R-10)
- [X] T005 Write the `create_plans` migration in `priv/repo/migrations/<timestamp>_create_plans.exs`: tables `plans`, `plan_blocks`, `plan_changes` with every column, FK, unique/deferrable/regular index and `CHECK` exactly as in data-model.md §§ 1–3 (`Plan.user_id`, `Plan.name`, `Plan.origin`, `Block.plan_id`, `Block.exercise_id`, `Block.day`, `Block.position`, `Block.duration_minutes`, `Block.start_bpm`, `Block.target_bpm`, `Block.tools`, `Block.notes`, `Change.id`, `Change.user_id`, `Change.inserted_at`); depends on T002
- [X] T006 [P] Implement schema `GuitarRitual.Plans.Plan` in `lib/guitar_ritual/plans/plan.ex` with only `create_changeset(user_id, name)` (no user cast; `unique_constraint`/`check_constraint` mappings for `Plan.user_id`, `Plan.name`, `Plan.origin`, `Ecto.Enum` for origin); depends on T005
- [X] T007 [P] Implement schema `GuitarRitual.Plans.Change` in `lib/guitar_ritual/plans/change.ex` (ledger row: `Change.id`, `Change.user_id`, `Change.inserted_at`; no `updated_at`); depends on T005
- [X] T008 Implement schema `GuitarRitual.Plans.Block` in `lib/guitar_ritual/plans/block.ex`: fields per data-model.md § 2, `tools` as `Ecto.Enum` array via `Tool`, and `values_changeset/2` casting only `duration_minutes`, `start_bpm`, `target_bpm`, `notes` with the R-10 messages (`exercise.error.duration_invalid`, `exercise.error.tempo_range`, `exercise.error.tempo_whole_number`, `plan.error.notes_too_long`) and `check_constraint/3` mappings for `Block.duration_minutes`, `Block.start_bpm`, `Block.target_bpm`, `Block.notes`, `Block.day`, `Block.position`, `Block.tools`; `plan_id`, `exercise_id`, `day`, `position`, `tools` never cast; depends on T003, T004, T005
- [X] T009 [P] Extend `lib/guitar_ritual/exercises/fault_injection.ex` with keyed arities `fail_next!(key)` / `maybe_fail!(key)` (keys `:exercise_save`, `:plan_change`), keeping `fail_next_save!/0` and `maybe_fail!/0` behaviour unchanged (contracts/plans-context.md "Changes to existing modules")
- [X] T010 Implement the `GuitarRitual.Plans` context skeleton and engine in `lib/guitar_ritual/plans.ex` per contracts/plans-context.md: `get_plan/1`, `snapshot/1` (exercise name/category joined at read time, ordered by `day, position`), `totals/1` (oracle: `week_minutes`, `study_days`, `days`, `over_limit` for strictly > 240), `create_plan/1` (`on_conflict: :nothing, conflict_target: :user_id`, then re-read; name from `gettext("plan.default_name")`, origin `:own`; FR-001, R-09), and `apply_change/2` skeleton: `FaultInjection.maybe_fail!(:plan_change)` → transaction → `SELECT … FOR UPDATE` on the user's plan → ledger insert (`on_conflict: :nothing`; already present → `{:ok, %{duplicate: true}}`; foreign-id collision → `:gone`) → dispatch by `op`, unknown op/malformed ids → `{:invalid, …}`, no plan → `:gone`; a shared helper `renumber_day/2` keeping positions contiguous `0..n-1` (deferrable unique index) and touch `Plan.updated_at` (data-model.md §1: touched by every applied change); all Repo calls `log: false` (R-01, R-03, R-08, R-19); depends on T006, T007, T008, T009
- [X] T011 [P] Add plan fixtures in `test/support/plans_fixtures.ex`: `plan_fixture(scope)`, `block_fixture(scope, plan, exercise, attrs)` (inserted via the context so positions are contiguous), `change(op, attrs)` builder with fresh UUIDs, helper to seed N blocks on a day; depends on T010
- [X] T012 [P] Add plan Gettext keys (every `plan.*` key listed in contracts/ui-plan-screen.md § 6 including plural `plan.minutes`, `plan.hours`, `plan.study_days`, `plan.used_in_blocks`, and the reused `exercise.error.*` / `exercise.category.*`) to `priv/gettext/default.pot`, `priv/gettext/errors.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/errors.po` (confirm real paths in the repo); run `mix gettext.extract --merge`
- [X] T013 [P] Add the same client-side keys (`plan.*` used by TypeScript: day names, today, rest day, plural minutes/hours, hours_minutes, week_total, study_days, over_limit, block labels/rule/actions/unavailable reasons, unsaved, status.*, leave.*, library label) with plural forms to `assets/js/i18n/locales/pt-BR.json`

### Routing

- [X] T014 Move `/plan` out of `live_session :frame` into a new `live_session :plan` (same `on_mount: [{UserAuth, :require_authenticated}, FrameHooks]`) in `lib/guitar_ritual_web/router.ex` (contracts/http-routes.md, R-13); add the test-only routes `POST /__test__/plans/fail-next-change` and `POST /__test__/plans/seed` inside the existing `:test_routes` guard (handlers written in T015)
- [X] T015 Add to `lib/guitar_ritual_web/controllers/test_support_controller.ex` the actions `fail_next_plan_change` (→ `FaultInjection.fail_next!(:plan_change)`) and `seed_plan` (creates the signed-in user's plan with the given blocks, e.g. 30 blocks on a day or a 245-minute day, via the context/Repo); depends on T010, T014

### Client

- [X] T016 [P] Extract the leave interception (capture-phase click on links and the sign-out form → catalog `<dialog>` Stay / Leave anyway, plus `beforeunload`) from `assets/js/exercise_editor.ts` into `assets/js/leave_guard.ts` exporting `installLeaveGuard({isDirty, dialogId})` returning an uninstall function; update `exercise_editor.ts` to use it without behaviour change (R-13)
- [X] T017 [P] Add Vitest suite `assets/test/leave_guard.test.ts` (clean → no prompt; dirty → dialog on link click and sign-out form, Stay keeps, Leave anyway navigates; `beforeunload` only when dirty; uninstall removes listeners) and confirm `assets/test/exercise_editor.test.ts` still passes; depends on T016
- [X] T018 [P] Implement `assets/js/plan/model.ts` core: types `PlanState`, `BlockView`, `Change` (data-model.md § 5), `todayFor(now, tz)` with `America/Sao_Paulo` fallback on empty/`RangeError` (R-07), `applySnapshot`, `dayTotal`, `weekTotal`, `studyDays`, `isOverLimit` (> 240), `formatMinutes` ("Y min" / "X h Y min" via catalog plurals; R-15), selection transitions (load → today/no block; select block → its day; select day → clear block; FR-004)
- [X] T019 [P] Implement `assets/js/plan/sync.ts` per contracts/plan-sync-protocol.md "Client rules": in-memory FIFO queue, one change in flight, 10 s reply timeout, `retry`/timeout/`disconnected` → unsaved + head-of-queue, backoff 1,2,4,8,16,30,30… s, resend on `reconnected`/`online` after `load` re-application, terminal `invalid`/`full`/`gone` (drop dependent queued changes for the same block), notes debounce (1 s idle or blur, newer value replaces an unsent one), `isDirty()`, status callbacks, change ids via `crypto.randomUUID` (R-03, R-05)
- [X] T020 [P] Vitest `assets/test/plan_model.test.ts`: today in UTC−3 at 2026-12-08T01:00Z → Monday, invalid zone → São Paulo, totals and formatting ("45 min", "1 h", "4 h 5 min"), 240 not over / 245 over, selection transitions; depends on T018
- [X] T021 [P] Vitest `assets/test/plan_sync.test.ts`: strict order, one in flight, 10 s timeout → unsaved, backoff sequence capped at 30 s, reconnect rebase + resend without duplicates, terminal replies, `gone` drops dependent changes, notes debounce/replace, `isDirty` includes pending debounce (fake timers); depends on T019

**Checkpoint**: Schemas, migration, engine skeleton, queue, leave guard, routing, catalogs and fixtures exist; no ops implemented yet.

---

## Phase 3: User Story 1 - Create a plan and build the week from the library (Priority: P1) 🎯 MVP

**Goal**: Empty state → create plan → week with today selected, library with search/filter/shortcut, add block at end of selected day, totals updating, rest days.

**Independent Test**: Sign in with an exercise and no plan, create the plan (double click), select Wednesday, activate the exercise twice → two blocks at the end of Wednesday, totals updated, six rest days.

### Tests for User Story 1

- [X] T022 [P] [US1] ExUnit `test/guitar_ritual/plans_test.exs` (create section): `create_plan` twice → one row and same plan (FR-001), `snapshot` nil without plan, `add` appends at end with values seeded from the exercise defaults and `tools = []`, `notes = ""` (data-model.md § 2 "Seeding"), same exercise in several blocks (FR-012), contiguous positions, ledger dedupe (same change id twice → applied once, `duplicate: true`), `:gone` for foreign/missing exercise or plan, 31st add → `{:full, day}` (FR-022), `totals/1` oracle
- [X] T023 [P] [US1] ExUnit `test/guitar_ritual/plans/constraints_test.exs`: rows inserted directly are rejected by each `CHECK` and the deferrable unique index (`Plan.name`, `Plan.origin`, `Block.day`, `Block.position`, `Block.duration_minutes`, `Block.start_bpm`, `Block.target_bpm`, `Block.tools`, `Block.notes`)
- [X] T024 [P] [US1] ExUnit `test/guitar_ritual/plans/ownership_test.exs`: matrix plan/block/exercise × own/foreign/missing/malformed → identical `nil`/`:gone` outcome, `count_blocks_using_exercise` 0 for foreign ids (FR-019)
- [X] T025 [P] [US1] ExUnit `test/guitar_ritual/plans/workers/prune_changes_test.exs`: rows older than 7 days deleted, newer kept, returns `:ok` (R-06); depends on T028
- [X] T026 [P] [US1] LiveViewTest `test/guitar_ritual_web/live/plan_live_test.exs` (empty/create/library/load/change replies): `#plan-empty`, `#create-plan` clicked twice → one plan and `#plan-board` shown, `load` reply via `render_hook` + `assert_reply`, `change` replies `ok`/`invalid`/`full`/`gone`/`retry` (FaultInjection), library `#library-q`/`#library-category` filtering identical to Exercises, `#library-empty`, `#library-no-results` + `#library-clear-filters`, `#library-new-exercise` href `/exercises/new?from=plan`, `#practice-today` link, signed-out redirect; depends on T031
- [X] T027 [P] [US1] Vitest `assets/test/plan_board.test.ts` (week section): ids/ARIA from ui-plan-screen § 3 (`#day-{n}`, `#day-{n}-select` `aria-pressed`, today badge + `aria-current="date"`, `data-rest`, totals), add via library event creates block at end and selects it, XSS-shaped exercise name rendered as text (R-16), unsaved markers `#block-{id}-unsaved`/`#day-{n}-unsaved`; depends on T032

### Implementation for User Story 1

- [X] T028 [P] [US1] Implement `GuitarRitual.Plans.Workers.PruneChanges` (Oban, queue `default`) in `lib/guitar_ritual/plans/workers/prune_changes.ex` deleting `plan_changes` older than 7 days (index `plan_changes_inserted_at_index`)
- [X] T029 [US1] Implement ops `add` in `lib/guitar_ritual/plans.ex` (`block_id` → `Block.id`, client-generated, validated via `Ecto.UUID.cast/1` per data-model.md §2, exercise owner check against `scope.user.id`, day via `Day`, 30-per-day cap → `{:full, day}`, seed from exercise defaults, return canonical block payload) and `count_blocks_using_exercise/2`; depends on T010
- [X] T030 [P] [US1] Implement `lib/guitar_ritual_web/components/plan_components.ex`: `empty_state/1` (`#plan-empty`, `#create-plan` with `phx-disable-with`), `library_panel/1` (`#plan-library`, `#library-filter` form with `#library-q` debounce 200 and `#library-category` "Todas as categorias", `#library-items` `phx-update="stream"` + `phx-hook="PlanLibrary"`, items `#library-exercise-{id}` buttons with `data-*` defaults and category marker, `#library-empty`, `#library-no-results` + `#library-clear-filters`, `#library-new-exercise`), reusing `exercise_components.ex` category markers; all text via Gettext (contracts/ui-plan-screen.md §§ 1, 5)
- [X] T031 [US1] Rewrite `lib/guitar_ritual_web/live/plan_live.ex` (replace placeholder; `<Layouts.frame current_destination: :plan>`): mount assigns plan/filters, `create_plan`, `library_filter`, `clear_filters` events using `Exercises.list_exercises(scope, q:, category:)` with the same normalisation as the Exercises screen (R-12), `load` event → `{:reply, snapshot_payload, socket}` (`no_plan` when absent), `change` event → `Plans.apply_change/2` mapped to the sync-protocol reply table with translated messages and `rescue DBConnection.ConnectionError`/`Postgrex.Error` → `retry`, never logging payloads (R-02, R-19); header `#plan-header` with `#practice-today` → `/practice`, `#plan-summary`, `#plan-board` (`phx-hook="PlanBoard"` `phx-update="ignore"`), `#plan-status`, `#plan-alert`, `#plan-leave-dialog` with `#plan-leave-stay`/`#plan-leave-discard`; depends on T010, T029, T030
- [X] T032 [US1] Implement `assets/js/plan/board.ts` (week part): `PlanBoard` hook — `mounted()` pushes `load`, applies snapshot with `todayFor`, renders seven day sections per ui-plan-screen § 3 and `#plan-summary` (`#week-total`, `#study-days`) using `textContent` only, handles day/block selection, `add` from library events (client UUID, local model first, enqueue via `sync.ts`), unsaved markers and `#plan-status`/`#plan-alert` announcements, `disconnected`/`reconnected` wiring, installs the leave guard with `isDirty()`; depends on T018, T019, T016
- [X] T033 [US1] Implement `assets/js/plan/library.ts` (`PlanLibrary` hook): sets each item's accessible name "Adicionar {exercise} a {day}" from the selected day, dispatches the add request to the board on click/Enter/Space; register `PlanBoard` and `PlanLibrary` in `assets/js/app.ts`; depends on T032
- [X] T034 [US1] Add Plan screen styles to `assets/css/app.css`: week grid, day/block cards, selected/today/rest/unsaved/over-limit markers (icon + text), library panel beside the week ≥ 1024 px and below otherwise, 44 px targets, focus rings, `prefers-reduced-motion`
- [X] T035 [P] [US1] Playwright helper `e2e/support/plans.ts` (seed plan via `/__test__/plans/seed`, arm `fail-next-change`, DB count of blocks/ledger rows, open Plan screen) and `e2e/tests/plan-create.spec.ts`: empty state → double click create → seven rest days, today selected; add exercise twice to Wednesday → two blocks at the end, totals, six rest days; SC-001 under 1 minute; depends on T031, T032
- [X] T036 [P] [US1] Playwright `e2e/tests/plan-today.spec.ts` (`timezoneId: "America/Sao_Paulo"` + `page.clock` at 2026-12-08T01:00Z → Monday marked and selected; unknown zone fallback) and `e2e/tests/plan-library.spec.ts` (search/filter same as Exercises, no-match + clear, empty invitation, shortcut → New exercise → back to Plan after save and cancel); depends on T035, T039

### Exercise editor return path (library shortcut, R-14)

- [X] T037 [US1] In `lib/guitar_ritual_web/live/exercise_editor_live.ex` recognise `from=plan` on `/exercises/new` (only that value): cancel/back link and successful save navigate to `/plan` (contracts/http-routes.md); other values ignored
- [X] T038 [US1] Extend `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: `from=plan` back and save → `/plan`, unknown `from` → default targets (no open redirect); depends on T037
- [X] T039 [US1] Confirm Plan navigation in `lib/guitar_ritual_web/components/layouts.ex` / account menu still highlights `:plan`, and update `test/guitar_ritual_web/navigation_test.exs` for `/plan` in its own `live_session` (document navigation in and out); depends on T014

**Checkpoint**: User Story 1 fully functional — create plan, build the week from the library, totals, rest days; a failed or dropped change is queued and resent.

---

## Phase 4: User Story 2 - Adjust a block, notes and tools (Priority: P1)

**Goal**: Selected block panel with duration, tempos, notes, metronome toggle; server and client validation; per-block rule explained; no leakage to the exercise or other blocks.

**Independent Test**: Add a block, change duration/tempos, write notes, turn on the metronome, reload → values persist while the library exercise is unchanged.

### Tests for User Story 2

- [X] T040 [P] [US2] Extend `test/guitar_ritual/plans_test.exs` (update/set_tool): validation table (duration 0, 3, 7, 125 refused with `exercise.error.duration_invalid`; tempo 39, 241, 60.5 refused; notes 2,000 accepted / 2,001 → `plan.error.notes_too_long`, counted in code points), `set_tool` `tuner`/`recorder`/anything else → `{:invalid, plan.error.tool_unavailable}`, start > target accepted, last write wins per field, two blocks of one exercise independent and exercise row unchanged (SC-005), `:gone` for removed block
- [X] T041 [P] [US2] Extend `test/guitar_ritual_web/live/plan_live_test.exs`: `update`/`set_tool` replies `ok`/`invalid` with translated `errors` map; depends on T043
- [X] T042 [P] [US2] Vitest additions to `assets/test/plan_model.test.ts` and `assets/test/plan_board.test.ts`: block panel ids/ARIA (ui-plan-screen § 4), pre-validation mirrors the server (refused value keeps previous, message in `#block-duration-error` etc.), notes counter and 1 s debounce, metronome `aria-pressed`, `#block-panel-empty`, notes with markup rendered as text; depends on T044

### Implementation for User Story 2

- [X] T043 [US2] Implement ops `update` and `set_tool` in `lib/guitar_ritual/plans.ex` using `Block.values_changeset/2` for the four fields (`Block.duration_minutes`, `Block.start_bpm`, `Block.target_bpm`, `Block.notes`) and `Tool` settable set for `Block.tools`; map changeset errors to `{:invalid, %{field => message_key}}`; touch `updated_at`; depends on T029
- [X] T044 [US2] Extend `assets/js/plan/model.ts` and `assets/js/plan/board.ts` with the block panel: `#block-panel` / `#block-heading` / `#block-rule` / `#block-duration` / `#block-start-bpm` / `#block-target-bpm` / `#block-notes` + `#block-notes-count` / `#block-metronome` / `#block-panel-empty`, client pre-validation using the same ranges, `invalid` reply reverts the field and shows the server message, `aria-describedby` error elements, per-block unsaved marker; depends on T032, T043
- [X] T045 [US2] Add block panel styles to `assets/css/app.css` (panel layout, field errors with icon + text, counter, toggle with check icon)
- [X] T046 [P] [US2] Playwright `e2e/tests/plan-block.spec.ts`: edit duration/tempos/notes/metronome, refused values keep previous with message, reload persists, library exercise unchanged, two blocks of the same exercise independent; depends on T044

**Checkpoint**: User Stories 1 and 2 both work independently.

---

## Phase 5: User Story 3 - Reorder, move, duplicate and remove blocks (Priority: P2)

**Goal**: Up/down/previous-day/next-day, duplicate below, immediate remove with focus to the day, unavailable actions disabled and announced.

**Independent Test**: With three blocks on Monday, exercise each action and verify order, day, selection and totals.

### Tests for User Story 3

- [X] T047 [P] [US3] Extend `test/guitar_ritual/plans_test.exs` (move/duplicate/remove): up/down swap, `prev_day`/`next_day` append at end of the adjacent day with both days renumbered, `{:unavailable, direction}` for Monday prev / Sunday next / first up / last down / only block, move or duplicate into a 30-block day → `{:full, day}`, duplicate copies exercise, duration, tempos, notes, tools at source position + 1 and shifts later blocks, remove renumbers, positional ops apply to the stored order on arrival (FR-023), `:gone` for missing source/new block collisions
- [X] T048 [P] [US3] Extend `test/guitar_ritual_web/live/plan_live_test.exs`: `move`/`duplicate`/`remove` replies incl. `unavailable`, `full`, `gone`; depends on T049
- [X] T049 [US3] Implement ops `move`, `duplicate`, `remove` in `lib/guitar_ritual/plans.ex` using `renumber_day/2` inside the locked transaction (deferred unique index; `new_block_id` → `Block.id`, client-generated, validated via `Ecto.UUID.cast/1` per data-model.md §2; touch `Plan.updated_at`; `{:unavailable, direction}` / `{:full, day}` results); depends on T043
- [X] T050 [P] [US3] Vitest additions to `assets/test/plan_model.test.ts` and `assets/test/plan_board.test.ts`: availability matrix (Monday/Sunday/first/last/only/full destination day), `aria-disabled` + accessible reason, move keeps block selected and selects destination day, duplicate selects the copy, remove clears block, keeps day and moves focus to `#day-{n}-select`, `unavailable` reply reloads snapshot, `gone` removes item with notice; depends on T051
- [X] T051 [US3] Extend `assets/js/plan/model.ts` and `assets/js/plan/board.ts`: `#block-move-up`, `#block-move-down`, `#block-move-prev-day`, `#block-move-next-day`, `#block-duplicate`, `#block-remove` (ui-plan-screen § 4), optimistic local application and enqueue with direction-based changes (R-03), day-full refusal alert on duplicate, focus management, announcements via `#plan-status`/`#plan-alert`; depends on T044, T049
- [X] T052 [P] [US3] Playwright `e2e/tests/plan-reorder.spec.ts`: up/down/prev/next day, duplicate below + selected, remove → focus on day, unavailable buttons announced; depends on T051

**Checkpoint**: Stories 1–3 work independently.

---

## Phase 6: User Story 4 - Reliable saving and warnings (Priority: P2)

**Goal**: Unsaved changes stay visible and marked, are resent in order at most once, leaving warns, over-4-hour days highlighted.

**Independent Test**: Go offline, edit a block, verify unsaved markers and leave warning, go online and verify the change is saved once and markers clear.

### Tests for User Story 4

- [X] T053 [P] [US4] Vitest `assets/test/plan_board.test.ts` additions: unsaved icon + text on block and day, announced status messages (`plan.status.unsaved`, `.resending`, `.all_saved`), over-limit day shows icon + "mais de 4 h" at 245 and not at 240 (`data-over-limit`), leave guard receives `isDirty` from the queue; depends on T054
- [X] T054 [US4] Wire status and over-limit rendering in `assets/js/plan/board.ts` and `assets/js/plan/model.ts` (`#day-{n}-total` `data-over-limit="true"` with icon + visible text, polite `#plan-status` and assertive `#plan-alert`, `#plan-leave-dialog` text from the catalog) if not already complete from T032/T044; depends on T044
- [X] T055 [P] [US4] Playwright `e2e/tests/plan-resilience.spec.ts`: `context.setOffline(true)` → edit and two quick changes → unsaved markers + status; back online → saved exactly once each (DB row count), markers clear; `/__test__/plans/fail-next-change` → `retry` then backoff and success; resend after reload not offered (lost by design); depends on T035
- [X] T056 [P] [US4] Playwright `e2e/tests/plan-leave.spec.ts`: unsaved → menu link and "Practice today" show the dialog (Stay / Leave anyway), reload/close/browser back → `beforeunload`, clean state → no prompt; depends on T035
- [X] T057 [P] [US4] Playwright `e2e/tests/plan-limits.spec.ts`: seeded 245-minute day highlighted with icon + text, 240 not; seeded 30-block day refuses add and duplicate with message and move into it is unavailable; depends on T035, T051
- [X] T058 [P] [US4] ExUnit `test/guitar_ritual_web/plans_logging_test.exs` (CaptureLog): sentinel notes, exercise name and change payloads never appear in logs for ok/invalid/retry paths (R-19, Principle IV)

**Checkpoint**: Stories 1–4 work independently; saving is resilient and guarded.

---

## Phase 7: User Story 5 - Practice today and exercise deletion impact (Priority: P3)

**Goal**: "Practice today" navigates to Practice; deleting an exercise used in N blocks states N and removes exactly those blocks.

**Independent Test**: Place one exercise in 3 blocks, delete it from the library, verify the confirmation text and that the 3 blocks are gone.

### Tests for User Story 5

- [X] T059 [P] [US5] Extend `test/guitar_ritual/exercises_test.exs`: delete an exercise used in 3 blocks → exercise and exactly those 3 blocks gone, other exercises' blocks and positions of remaining blocks intact (SC-007, FR-018)
- [X] T060 [P] [US5] Extend `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: delete dialog text "usado em 3 blocos" / "usado em 1 bloco" / no mention at 0; count recomputed when the dialog opens; depends on T061
- [X] T061 [US5] Update the delete confirmation in `lib/guitar_ritual_web/live/exercise_editor_live.ex` (and `lib/guitar_ritual_web/components/exercise_components.ex` if the dialog lives there) to call `Plans.count_blocks_using_exercise/2` when the dialog opens and render `ngettext("plan.used_in_blocks")` only when N ≥ 1; deletion code unchanged (cascade by FK, R-11); depends on T029
- [X] T062 [P] [US5] Playwright `e2e/tests/plan-practice-delete.spec.ts`: "Practice today" → `/practice` on a rest day; exercise in 3 blocks → dialog "usado em 3 blocos" → confirm → blocks gone and totals updated on Plan; cancel keeps them; depends on T061, T035

**Checkpoint**: All five user stories are independently functional.

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: Accessibility, catalog coverage, production guards and final gate.

- [X] T063 [P] Playwright `e2e/tests/plan-a11y.spec.ts`: axe zero violations at 320 and 1280 px on every state in ui-plan-screen § 7 (empty, populated week, block selected, unavailable moves, unsaved, over-limit day, leave dialog, library empty/no-match), keyboard-only construction of a plan (SC-006), reduced motion disables transitions, Tab order header → week → panel → library
- [X] T064 [P] Extend `test/guitar_ritual_web/catalog_coverage_test.exs` so every `plan.*` key used in `lib/` and `assets/js/` has a pt-BR text (server and client catalogs) with required plural forms
- [X] T065 [P] Extend `test/guitar_ritual/production_build_test.exs` asserting `/__test__/plans/*` routes are absent from the prod build
- [X] T066 [P] Extend existing `e2e/tests/keyboard.spec.ts`/`e2e/tests/layout.spec.ts` only where they enumerate destinations or layouts, adding `/plan` at 320–1920 px with no horizontal scroll
- [X] T067 Run `mix gettext.extract --merge --check-up-to-date` and fix drift, then run `scripts/check.sh` (format, warnings-as-errors, ExUnit, tsc, Vitest, Playwright) and `mix precommit`; fix every pending issue
- [X] T068 Run the quickstart.md validation (§§ 1–5) end to end and confirm each traceability row of plan.md has a passing check

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none
- **Foundational (Phase 2)**: depends on Setup — BLOCKS all stories
- **US1 (Phase 3)** → **US2 (Phase 4)** → **US3 (Phase 5)**: share `plans.ex`, `board.ts`, `model.ts`, `plan_live.ex`, `app.css`, so they are sequential in practice (US2 extends the panel on the US1 board; US3 extends the panel with actions)
- **US4 (Phase 6)**: depends on US1 (board + sync); tests for limits depend on US3 actions
- **US5 (Phase 7)**: depends on Foundational and T029 (`count_blocks_using_exercise`); independent of US2–US4 UI, so it can run in parallel with them after US1
- **Polish (Phase 8)**: after all desired stories

### Within Each Story

- Tests are written first and must fail before implementation
- Schemas → context ops → LiveView/events → client modules → styles → e2e

### Key task dependencies

T002 → T005 → T006/T007/T008 → T010 → T029 → T043 → T049; T016 → T032; T018/T019 → T032 → T044 → T051; T031 → T035 → T055/T056/T057

---

## Parallel Examples

```bash
# Foundational, after T005 and T010:
Task: "T003 Day module", "T004 Tool module", "T009 FaultInjection keyed arities", "T012 server catalog", "T013 client catalog"
Task: "T016 leave_guard extraction", "T018 model.ts core", "T019 sync.ts"

# User Story 1 tests together:
Task: "T022 plans_test create/add", "T023 constraints_test", "T024 ownership_test", "T027 plan_board.test.ts"

# After US1, in parallel with US2/US3:
Task: "T059 exercises_test cascade", "T060 editor dialog test", "T061 delete dialog count"
```

---

## Implementation Strategy

### MVP First (User Story 1 only)

1. Phase 1 Setup → Phase 2 Foundational
2. Phase 3 User Story 1
3. **STOP and VALIDATE**: create plan, add blocks twice, totals, rest days, offline add resent once
4. Demo if ready

### Incremental Delivery

1. Setup + Foundational → foundation ready
2. US1 (MVP) → US2 (per-block tuning, completes the P1 pair) → US3 (reordering) → US4 (resilience hardening and limits) → US5 (practice link and delete impact)
3. Each story adds value without breaking the previous ones; Polish last

### Notes

- [P] tasks = different files, no dependencies on incomplete tasks
- [Story] label maps each task to its user story for traceability
- No new dependencies; `mix.lock` and both `package-lock.json` files stay unchanged (R-20)
- Commit after each task or logical group

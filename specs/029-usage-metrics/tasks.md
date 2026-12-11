---

description: "Task list for Usage Metrics for the Team"
---

# Tasks: Usage Metrics for the Team

**Input**: Design documents from `/specs/029-usage-metrics/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-10), data-model.md, contracts/metrics-context.md, contracts/team-metrics-api.md, quickstart.md

**Tests**: Included. The spec (SC-001..SC-006), plan and constitution require ExUnit tests for every acceptance scenario. No Playwright spec: no screen is added or changed in layout.

**Organization**: Grouped by user story. No new dependency, no TypeScript change. `data-model.md` is cited as `data-model.md` + `Entity.field`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1..US3 from spec.md
- Paths are relative to the repository root.

---

## Phase 1: Setup

**Purpose**: Confirm the environment and baseline before touching practice, plans and accounts code.

- [X] T001 Start the database (`docker compose up -d --wait db`) and run `mix test test/fretmonk/practice_test.exs test/fretmonk/plans_test.exs test/fretmonk/accounts_test.exs test/fretmonk/migrations_test.exs` to record the green baseline; read `lib/fretmonk/accounts.ex` (`sign_in_with_identity/1`), `lib/fretmonk/practice.ex` (`record_fact/2`, `record_session/5`, `apply_fact/4`), `lib/fretmonk/plans.ex` (`copy_ready_plan/4`), `lib/fretmonk/exercises/fault_injection.ex` and `lib/fretmonk_web/router.ex` (`scope "/team"`) to confirm the names this plan extends
- [X] T002 [P] Add the `:metrics` queue to the Oban config in `config/config.exs` (`queues: [default: 10, metrics: 5]`) and confirm `config/test.exs` inherits it with `testing: :manual` (R-10)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Table, trigger, backfill, schema, `Metrics.record/3` and the worker. Every story relies on these.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Generate the migration with `mix ecto.gen.migration create_usage_events` and implement it in `priv/repo/migrations/<ts>_create_usage_events.exs`: table with `id` (PK, no default), `account_id`, `type`, `date` per data-model.md `usage_events.id`, `usage_events.account_id`, `usage_events.type`, `usage_events.date` (no timestamps, no FK to `users`); check constraint `usage_events_type_valid`; unique partial index `usage_events_account_created_index`; indexes `usage_events_type_date_index` and `usage_events_account_id_index`; plpgsql function `usage_events_anonymize()` and `BEFORE DELETE ON users` trigger `usage_events_anonymize` per data-model.md § 2; then the four `INSERT … SELECT gen_random_uuid(), …` backfill statements following the "Backfill date" column of data-model.md `usage_events.date` and R-08 (tombstones `deleted_at = inserted_at` excluded from `tempo_logged`, `origin = 'gallery'` for `plan_copied`). `down` drops trigger, function and table
- [X] T004 [P] Create the `Fretmonk.Metrics.UsageEvent` schema in `lib/fretmonk/metrics/usage_event.ex`: `@primary_key {:id, :binary_id, autogenerate: false}`, `account_id` as `:binary_id`, `type` as `Ecto.Enum` sourced from `Fretmonk.Metrics.event_types/0`, `date` as `:date`, no timestamps (data-model.md `usage_events.id`, `usage_events.account_id`, `usage_events.type`, `usage_events.date`)
- [X] T005 [P] Document and implement the two seams in `lib/fretmonk/exercises/fault_injection.ex`: `:metrics_enqueue` and `:metrics_write`, both no-ops outside `:test_routes` builds (contracts/metrics-context.md "Fault-injection seams"); if the module lists its known points, add them there and extend its test if one exists
- [X] T006 Create the context `Fretmonk.Metrics` in `lib/fretmonk/metrics.ex` with `event_types/0` and `record/3` per contracts/metrics-context.md: call `FaultInjection.maybe_fail!(:metrics_enqueue)`, build a `RecordEvent` job with a fresh random event id, `Oban.insert/1`, wrap everything in `rescue`/`catch`, log a warning with no identifiers or payload, always return `:ok` (R-03, FR-004)
- [X] T007 Create the Oban worker `Fretmonk.Metrics.Workers.RecordEvent` in `lib/fretmonk/metrics/workers/record_event.ex`: `queue: :metrics`, `max_attempts: 500`, `backoff/1` = `min(2^attempt, 600)` seconds; `perform/1` calls `FaultInjection.maybe_fail!(:metrics_write)`, then in one transaction locks the `users` row `FOR KEY SHARE`, inserts the event with `on_conflict: :nothing` (covers `usage_events.id` and the `account_created` partial index), writes nothing and returns `:ok` when the account is gone; args shape per data-model.md § 3, `log: false` on its queries and no args in job logging (R-02, R-07, Principle IV)
- [X] T008 Run `mix ecto.migrate` and `mix test test/fretmonk/migrations_test.exs`; append the new migration version to the exact list in `test/fretmonk/migrations_test.exs` (R-10)
- [X] T009 [P] Write `test/fretmonk/metrics/record_event_test.exs` using `Oban.Testing`: `record/3` enqueues one job with only id/account_id/type/date args; `perform_job/2` stores the event; running the same job twice stores one row (idempotent on `usage_events.id`); removed account writes nothing and returns `:ok`; a second `account_created` for one account writes nothing (`usage_events_account_created_index`); `:metrics_write` injected failure raises then a later attempt stores the event with the original date; `:metrics_enqueue` injected failure makes `record/3` still return `:ok`; an `Ecto.Enum`-invalid type is rejected by `usage_events_type_valid`
- [X] T010 [P] Write `test/fretmonk/metrics/backfill_test.exs`: seed users, sessions, tempo entries (live, soft-deleted, tombstone) and plans (gallery and non-gallery origins), roll back and re-run the 029 migration, and assert counts and dates per type match the "Backfill date" rules of `usage_events.date`, the tombstone is excluded, soft-deleted real entries are included, and a down/up cycle produces no duplicates (FR-014, SC-002)

**Checkpoint**: Events can be scheduled and stored idempotently; backfill and trigger exist.

---

## Phase 3: User Story 1 - Usage events are recorded without affecting practice (Priority: P1) 🎯 MVP

**Goal**: Emit `account_created`, `session_completed`, `tempo_logged` and `plan_copied` only for newly created records, after commit, never affecting the user's action; privacy text updated.

**Independent Test**: Complete a session and verify one `session_completed` event with only account id, type and date; with measurement failing, the session still completes with no error and the event is stored on recovery.

### Tests for User Story 1

- [X] T011 [P] [US1] Write `test/fretmonk/metrics/emission_test.exs` (DataCase, `Oban.Testing`, drain `:metrics` queue): first sign-in emits one `account_created` dated the UTC date of `now`, a second sign-in emits nothing; a new completed session emits one `session_completed` with `fact.date`; a resent session fact emits nothing; a new tempo log emits one `tempo_logged` dated the UTC save date; resent fact, `tempo_deleted` and an invalid fact emit nothing; a ready-made plan copy emits one `plan_copied`; replayed request id, `:already_copied`, rate-limit, limit, not-found, `:gone` and `:failed` emit nothing; `Plans.duplicate_plan/3` emits nothing; each stored event holds only the columns of `usage_events` (FR-002, FR-003, SC-002)
- [X] T012 [P] [US1] Add failure-isolation tests to `test/fretmonk/metrics/emission_test.exs`: with `:metrics_enqueue` injected, `Accounts.sign_in_with_identity/1`, `Practice.record_fact/2` and `Plans.copy_ready_plan/4` return the same results as without injection and persist their records; with `:metrics_write` injected, the action succeeds and the event is stored after a retry with the action's original date (FR-004, SC-001)
- [X] T013 [P] [US1] Add a privacy-page test to `test/fretmonk_web/controllers/public_pages_test.exs`: `/privacy` renders the `privacy.usage_measurement` paragraph in English and Portuguese (FR-011); confirm `test/fretmonk_web/catalog_coverage_test.exs` stays green

### Implementation for User Story 1

- [X] T014 [US1] Emit `account_created` in `lib/fretmonk/accounts.ex` `sign_in_with_identity/1`: set `inserted_at` on the struct to `now` before the upsert; after the upsert returns, treat `user.inserted_at == now` as "newly created" and call `Metrics.record(user.id, :account_created, DateTime.to_date(now))` outside any transaction; public return value unchanged (R-04)
- [X] T015 [US1] Change `record_session/5` and `apply_fact/4` in `lib/fretmonk/practice.ex` to return the pending event with the result (e.g. `{:applied, {:session_completed, fact.date}}`, `{:applied, {:tempo_logged, DateTime.to_date(now)}}`, `:duplicate` and `tempo_deleted` returning none) from the `insert_all` count `{1, _}` vs `{0, _}` (R-04); in `record_fact/2` call `Metrics.record/3` only after `Repo.transaction/2` returns successfully; `record_fact/2`'s public return value unchanged
- [X] T016 [US1] Emit `plan_copied` in `lib/fretmonk/plans.ex` `copy_ready_plan/4`: on `{:ok, %{duplicate: false}}` call `Metrics.record(user_id, :plan_copied, utc_date_of_save)` after the transaction commits; no emission for any other result shape or for `duplicate_plan/3` (R-04)
- [X] T017 [P] [US1] Add gettext msgid `privacy.usage_measurement` to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` with EN and PT text per R-09 and the spec clarification on consent (type and date of account creation, completed sessions, logged tempos and copied plans only; never content; deleting the account removes the link to the person)
- [X] T018 [US1] Render the new paragraph after `privacy.body` in `lib/fretmonk_web/controllers/page_html/privacy.html.heex`, reusing the existing `<p>` styling with a unique DOM id (e.g. `id="privacy-usage-measurement"`) and no raw design values (Principle VIII)
- [X] T019 [US1] Run `mix test test/fretmonk/metrics test/fretmonk/practice_test.exs test/fretmonk/plans_test.exs test/fretmonk/accounts_test.exs test/fretmonk_web` and confirm existing practice, plans and accounts tests are unchanged and green

**Checkpoint**: US1 complete and independently testable — events flow without touching user actions.

---

## Phase 4: User Story 2 - The team follows four signals without querying raw data (Priority: P2)

**Goal**: `GET /team/metrics` returns consistency, tempo progress, retention and growth to a valid Team identity only.

**Independent Test**: With a known set of events and tempo entries, request the signals with a valid Team identity and compare each figure to hand-calculated values; request without one and verify 401.

### Tests for User Story 2

- [X] T020 [P] [US2] Write `test/fretmonk/metrics_test.exs` for `Metrics.signals/1` with a pinned `today`: consistency (12 Monday–Sunday weeks newest first, 3 sessions from 2 accounts → 1.5, empty week → zeros and `nil`); tempo progress (60→90 BPM at target 120 → 25.0, negative progress included, single-entry pair, no target, deleted entries and `NULL` exercise excluded, mean/median over several pairs, none → `nil`); retention (window days 30–37 inclusive, session on day 37 retains and day 38 does not, matured only when `signup + 37 < today`, no matured → `nil`, boundary of 2026-10-01 → 2026-11-08 per contracts/team-metrics-api.md); growth (12 months, zeros kept, UTC date); all hand-calculated (SC-004)
- [X] T021 [P] [US2] Write `test/fretmonk_web/controllers/team_metrics_controller_test.exs` (ConnCase): 200 with the exact JSON shape and 12 entries per list, `cache-control: no-store`; 401 `{"error":"unauthorized"}` for no header, non-Bearer scheme, unknown, revoked and expired tokens, and for a signed-in user's session cookie only; response body contains no account id, event id, email, name, exercise name, plan title or per-user rows (FR-009); no `team_changes` row created; request and queries are not logged (`log: false`); 503 `{"error":"unavailable"}` when the database raises

### Implementation for User Story 2

- [X] T022 [US2] Implement `Metrics.signals/1` in `lib/fretmonk/metrics.ex` returning `%{as_of, consistency, tempo_progress, retention, growth}` per data-model.md § 5 and R-05: `today` defaults to `Clock.utc_now/0` converted to a date; consistency, retention and growth via `generate_series` of 12 periods LEFT JOINed to `usage_events` (`usage_events.type`, `usage_events.date`), retention `EXISTS` on `usage_events.account_id`; tempo progress from `practice_tempo_entries` and `exercises.default_target_bpm` with window functions ordered by `(logged_at, id)`, `percentile_cont(0.5)` median; rounding in SQL (2 dp ratio, 1 dp percents); all queries `log: false`
- [X] T023 [P] [US2] Create `lib/fretmonk_web/controllers/team_metrics_json.ex` converting `Decimal` to JSON numbers, `nil` ratios to `null`, dates to ISO strings and months to `YYYY-MM`, exposing only the fields in contracts/team-metrics-api.md
- [X] T024 [US2] Create `lib/fretmonk_web/controllers/team_metrics_controller.ex` with `index/2` calling `Metrics.signals/0`, answering 200 via `TeamMetricsJSON`, and `503 {"error":"unavailable"}` when `DBConnection.ConnectionError` (or equivalent) is raised; no write, no `team_changes`
- [X] T025 [US2] Add `get "/metrics", TeamMetricsController, :index, log: false` to the existing `scope "/team"` using `pipe_through :team_api` in `lib/fretmonk_web/router.ex` (the pipeline's Bearer auth and `no-store` header are reused unchanged, R-06)
- [X] T026 [P] [US2] Document how to call `GET /team/metrics` (token, example `curl`, response fields, 401/503) in `docs/operations/team-content.md`

**Checkpoint**: US1 and US2 both work independently.

---

## Phase 5: User Story 3 - Deleting an account removes identification from events (Priority: P3)

**Goal**: Any removal of an account replaces its events' identifier by one shared random id, with no mapping, leaving figures unchanged.

**Independent Test**: Create events for a user, remove the account, verify no event carries the old id and signals are identical to before.

### Tests for User Story 3

- [X] T027 [P] [US3] Write `test/fretmonk/metrics/anonymization_test.exs`: `Accounts.delete_account/1` leaves 0 events with the old `usage_events.account_id`; all that user's events share one new random id that matches no user; another user's events are untouched; a raw `Repo.delete_all` on `users` also anonymizes (trigger, not caller); types and dates unchanged; `Metrics.signals/1` figures for growth, consistency and retention equal before and after removal; removing the account rolls back events together if the deletion transaction fails; a pending job for a deleted account writes nothing (SC-005, FR-012)

### Implementation for User Story 3

- [X] T028 [US3] Add `Accounts.delete_account/1` to `lib/fretmonk/accounts.ex` returning `{:ok, user} | {:error, changeset}` via `Repo.delete/1`; rely on the `usage_events_anonymize` trigger from T003 (no Elixir-side anonymization), no UI (contracts/metrics-context.md)
- [X] T029 [US3] Run `mix test test/fretmonk/metrics/anonymization_test.exs` and fix the trigger in `priv/repo/migrations/<ts>_create_usage_events.exs` if any assertion fails (roll back and re-migrate locally)

**Checkpoint**: All user stories pass.

---

## Phase 6: Polish & Cross-Cutting Concerns

- [X] T030 [P] Update `FaultInjection` documentation in `lib/fretmonk/exercises/fault_injection.ex` to list `:metrics_enqueue` and `:metrics_write` (plan.md Source Code), if not already done in T005
- [X] T031 [P] Run `mix gettext.extract --merge` and verify no missing or fuzzy entries for `privacy.usage_measurement` in either catalog
- [X] T032 Run the quickstart.md automated steps (section 1 and 3: ExUnit files, backfill re-run) and the manual walk steps that can be scripted (curl refusals, anonymization in `iex`)
- [X] T033 Run `mix precommit` and fix every pending issue, including the full existing test suite and Playwright suite staying green

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2** (blocks all stories) → **Phases 3–5** → **Phase 6**.
- **US1** depends only on Phase 2. **US2** depends on Phase 2 (signals read stored events; tests seed events directly, so US1 is not required). **US3** depends on Phase 2 (trigger is created in T003); `delete_account/1` is independent of US1/US2.
- Within a story: tests first (they should fail), then implementation. T003 → T004/T005 → T006 → T007 → T008. T014, T015, T016 touch different files and can run in parallel after Phase 2; T017 → T018. T022 → T023/T024 → T025.

## Parallel Opportunities

- Phase 2: T004 and T005 together; T009 and T010 together once T007/T008 finish.
- US1: T011, T012, T013 together (T011/T012 share a file, so write sequentially or split); T014, T015, T016, T017 in parallel (different files).
- US2: T020 and T021 together; T023 and T026 alongside T022.
- US3 (T027, T028) can run in parallel with US2 once Phase 2 is done.
- Polish: T030 and T031 together.

## Implementation Strategy

- **MVP**: Phase 1 + Phase 2 + Phase 3 (US1) — events recorded safely after commit, with the privacy text. Validate, then add US2 (the four signals through the Team API), then US3 (anonymization on removal), then Polish.
- Commit after each phase checkpoint.

### Pre-merge manual verification

These steps need a person and are not task checkboxes. The operator performs them before merging and records the results in the PR description (quickstart.md § 2 step 8).

- Read `/privacy` in English and Portuguese and confirm the measurement paragraph wording is accurate and readable (FR-011, Principle V).
- Check `/privacy` (a changed screen) at 320 points wide in English and Portuguese: the new paragraph wraps with no horizontal overflow and keeps the page container alignment (Principle VIII). There is no 1440-point comparison because `/privacy` has no picture (`docs/system-design/06-screens.md`: "Text page, no design source"); the measurable parts stay automated by the existing Playwright layout specs, which already cover `/privacy` through `e2e/support/screens.ts`.

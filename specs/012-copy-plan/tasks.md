---

description: "Task list for Copy Plan to My Account (012-copy-plan)"
---

# Tasks: Copy Plan to My Account

**Input**: Design documents from `/specs/012-copy-plan/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/contexts.md, contracts/ui-copy.md, quickstart.md

**Tests**: Included. plan.md and quickstart.md § 6 require ExUnit, LiveViewTest and Playwright coverage for every acceptance scenario (constitution: automated tests are a quality gate).

**Organization**: Tasks are grouped by user story. Every path is relative to the repository root. "data-model.md Entity.field" citations point to the canonical constraint definition; constraints are not restated here.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1–US6 (spec.md user stories)

## Path Conventions

Single Phoenix project: `lib/guitar_ritual/`, `lib/guitar_ritual_web/`, `priv/`, `assets/css/`, `test/`, `e2e/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Migration and schema fields every story needs.

- [X] T001 Generate the migration with `mix ecto.gen.migration add_plan_copy_origin` and fill `priv/repo/migrations/<ts>_add_plan_copy_origin.exs` (reversible): add `source_key`, `source_title`, `source_author` to `plans` and `exercises`; replace `plans_origin_valid`; add `plans_source_consistent`, `plans_source_title_length`, `exercises_source_consistent`, index `plans_user_id_source_key_index`; replace `plan_changes_action_valid` to include `copy`; add index `plan_changes_user_id_action_inserted_at_index`. Cite data-model.md `plans.origin`, `plans.source_key`, `plans.source_title`, `plans.source_author`, `exercises.source_key`, `exercises.source_title`, `exercises.source_author`, `plan_changes.action`. Verify with `mix ecto.migrate`, `mix ecto.rollback`, `mix ecto.migrate`.
- [X] T002 [P] Add `origin` values `[:own, :gallery]` and fields `source_key`, `source_title`, `source_author` (never cast by `name_changeset/2`), plus `copy_changeset(user_id, name, source)` (origin `:gallery`, `active: false`, name validated like `name_changeset/2`) in `lib/guitar_ritual/plans/plan.ex`. Cite data-model.md `plans.origin`, `plans.source_title`.
- [X] T003 [P] Add `source_key`, `source_title`, `source_author` fields (not cast by `changeset/2` or `template_changeset/2`) and `from_team?/1` in `lib/guitar_ritual/exercises/exercise.ex`. Cite data-model.md `exercises.source_author`.
- [X] T004 [P] Document the new seams `:plan_copy_exercises`, `:plan_copy_plan`, `:plan_copy_blocks` in `lib/guitar_ritual/exercises/fault_injection.ex`.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Pure rules and the gallery source read that all stories depend on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T005 [P] Write pure tests for `ReadyCopy` in `test/guitar_ritual/plans/ready_copy_test.exs`: `assign_names/3` (no clash keeps name; case/accent/whitespace clash; numbering " 2", " 3"; two templates with equal keys; names assigned earlier count), `fit/3` (multibyte graphemes, 100 code points, mark never cut), `positions/1` (dense 0..m−1 per day, order kept), `distinct_templates/1` (first-use order).
- [X] T006 Implement `GuitarRitual.Plans.ReadyCopy` (`assign_names/3`, `fit/3`, `positions/1`, `distinct_templates/1`, using `Exercises.NameKey.normalize/1`) in `lib/guitar_ritual/plans/ready_copy.ex` per data-model.md §§ 6–7; cite `exercises.name` and `plans.name` for the 100-code-point limit.
- [X] T007 [P] Add `Gallery.fetch_for_copy/1` (in-transaction, key validation, listed plan, blocks and templates read `FOR SHARE`, return shape per contracts/contexts.md § 3; no user write function) in `lib/guitar_ritual/gallery.ex`.
- [X] T008 [P] Add test helpers to load a gallery plan with shared and clashing templates in `test/support/gallery_fixtures.ex`.

**Checkpoint**: Foundation ready — user stories can begin.

---

## Phase 3: User Story 1 - Copy a ready-made plan and start practicing (Priority: P1) 🎯 MVP

**Goal**: Copy creates plan, exercises and blocks, shows the question, "Yes" activates and opens Practice; origin shown on Plan screen and library.

**Independent Test**: Sign in with no plans, open a ready-made plan, copy, press Yes, verify plan, exercises, origin line, and Practice today.

### Tests for User Story 1

- [X] T009 [P] [US1] Context tests in `test/guitar_ritual/plans/copy_ready_plan_test.exs`: block/exercise fidelity (SC-002, FR-002, FR-003 incl. Portuguese-only text and 10,000-char instructions, FR-004), shared template → one exercise (US1 AS5), copy inactive with origin, plan description not copied, `notes = ''`.
- [X] T010 [P] [US1] LiveViewTest in `test/guitar_ritual_web/live/gallery_plan_live_test.exs`: `#gallery-copy` visible, copy opens `#gallery-copy-question` naming the plan, `#gallery-copy-yes` redirects to `/practice` with copy active; `<script>` in names rendered escaped. Signed out (FR-001, spec edge case "Copying while signed out"): `#gallery-copy` absent, a forced `copy` event is refused with a redirect to sign-in, and no rows are created in `plans`, `exercises`, `plan_blocks` or `plan_changes`.
- [X] T011 [P] [US1] LiveViewTest origin labels: `#plan-origin` present for a copy and absent for own plans in `test/guitar_ritual_web/live/plan_live_test.exs`; `[data-role=team-origin]` in `test/guitar_ritual_web/live/exercises_live_test.exs`; `#exercise-team-origin` in `test/guitar_ritual_web/live/exercise_editor_live_test.exs`; origin kept after edit/rename.
- [X] T012 [P] [US1] Playwright `e2e/tests/gallery-copy-flow.spec.ts` (+ `seedCopies`/`failNextCopy` helpers in `e2e/support/gallery.ts`): open plan → Copy → Yes → Practice, ≤ 3 actions, < 60 s (SC-001).

### Implementation for User Story 1

- [X] T013 [US1] Implement `Plans.copy_ready_plan/4` happy path in `lib/guitar_ritual/plans.ex` inside `with_request/4` (action `copy`, ledger `result.plan_id`): read `Gallery.fetch_for_copy/1`, owned name keys, `insert_all` exercises (origin from `source_*`, `listed false`), clips copy, `Plan.copy_changeset/3`, `insert_all` blocks via `ReadyCopy.positions/1`; return `{:ok, %{plan, exercises_count, duplicate: false}}`. Cite data-model.md `plan_blocks` rows (§ 5), `exercises.source_key`, `plans.source_key`, and `plan_changes.result` (§ 3: `{"plan_id": uuid}` for `copy`). Also add `copied_from_gallery?/2` and `origin` in `snapshot/2`.
- [X] T014 [US1] Add `events` `copy`, `activate_copy` (→ `Plans.activate_plan/3` then `redirect(to: ~p"/practice")`) and `copy_id` assign handling in `lib/guitar_ritual_web/live/gallery_plan_live.ex`.
- [X] T015 [US1] Add copy button `#gallery-copy`, `#gallery-copy-status`/`#gallery-copy-error`, question dialog `#gallery-copy-question` with `#gallery-copy-yes`/`#gallery-copy-not-now`, and colocated hook `.CopyRequest` (sessionStorage request id, busy state, reply handling per ui-copy.md § 3) in `lib/guitar_ritual_web/components/gallery_components.ex`.
- [X] T016 [P] [US1] Render `#plan-origin` in `plan_header/1` in `lib/guitar_ritual_web/components/plan_components.ex`; pass snapshot origin in `lib/guitar_ritual_web/live/plan_live.ex`.
- [X] T017 [P] [US1] Show "From the team" label (`[data-role=team-origin]`, `#exercise-team-origin`) in `lib/guitar_ritual_web/components/exercise_components.ex`, `lib/guitar_ritual_web/live/exercises_live.ex`, `lib/guitar_ritual_web/live/exercise_editor_live.ex`.
- [X] T018 [US1] Add catalog keys (ui-copy.md § 7: `gallery.copy.*`, `plan.copy.team_mark`, `plan.copy.activate_*`, `plan.copy.yes`, `plan.copy.not_now`, `plan.origin.copied_from`, `exercise.origin.from_team`) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`; extend `test/guitar_ritual_web/catalog_coverage_test.exs`.
- [X] T019 [P] [US1] Add `.plan-origin` and copy button/status styles (Tailwind v4 classes, no `@apply`) in `assets/css/app.css`.

**Checkpoint**: US1 fully functional and testable independently (MVP).

---

## Phase 4: User Story 2 - Decline making the copy active (Priority: P1)

**Goal**: "Not now" or Esc leaves the copy inactive and the active plan unchanged.

**Independent Test**: With an active plan, copy, answer Not now; copy listed inactive, active plan unchanged.

- [X] T020 [P] [US2] LiveViewTest in `test/guitar_ritual_web/live/gallery_plan_live_test.exs`: `#gallery-copy-not-now` and dialog close → `/plan/:id`, copy inactive, previous active unchanged; user without plans stays with no active plan; `activate_copy`/`not_now` ignored without `copy_id`.
- [X] T021 [US2] Add `not_now` event (redirect to `~p"/plan/#{copy_id}"`, also from dialog `close`) in `lib/guitar_ritual_web/live/gallery_plan_live.ex`; wire `close` on `#gallery-copy-question` in `lib/guitar_ritual_web/components/gallery_components.ex`.
- [X] T022 [P] [US2] Playwright Esc path and Not now in `e2e/tests/gallery-copy-flow.spec.ts`.

**Checkpoint**: US1 and US2 work independently.

---

## Phase 5: User Story 3 - Keep my exercises when names clash (Priority: P2)

**Goal**: Clashing copied exercises get the mark; user's own exercises are never changed.

**Independent Test**: Own exercise with a template's name; copy; both exist, copied one marked.

- [X] T023 [P] [US3] Context tests in `test/guitar_ritual/plans/copy_ready_plan_test.exs`: marked name on clash, unmarked otherwise, case/accent/whitespace clash, numbering, 100-character original, user's original unchanged, templates in library not counted (FR-009).
- [X] T024 [US3] Wire `ReadyCopy.assign_names/3` with `gettext("plan.copy.team_mark")` and owned-name keys into `Plans.copy_ready_plan/4` in `lib/guitar_ritual/plans.ex`; cite data-model.md `exercises.name`.
- [X] T025 [P] [US3] Playwright `e2e/tests/gallery-copy-clash.spec.ts`: existing exercise with a template name → copied one shows the mark in the library.

**Checkpoint**: US3 independently testable.

---

## Phase 6: User Story 4 - Warn when I copy the same plan again (Priority: P2)

**Goal**: Server-enforced copy-again warning with Cancel / Copy again.

**Independent Test**: Copy, copy again → warning; Cancel creates nothing; Copy again creates a second copy.

- [X] T026 [P] [US4] Context tests in `test/guitar_ritual/plans/copy_ready_plan_test.exs`: `{:already_copied, _}` without `again`; `again: true` copies with marked names; still warns after rename; no warning after delete.
- [X] T027 [P] [US4] LiveViewTest `#gallery-copy-again`, `#gallery-copy-again-confirm`, `#gallery-copy-again-cancel` in `test/guitar_ritual_web/live/gallery_plan_live_test.exs`.
- [X] T028 [US4] Add step 5 (copy-again check using `plans_user_id_source_key_index`, `again` option) in `lib/guitar_ritual/plans.ex`.
- [X] T029 [US4] Add `copy_again`, `cancel_copy` events in `lib/guitar_ritual_web/live/gallery_plan_live.ex` and warning dialog (`confirm_dialog/1`) in `lib/guitar_ritual_web/components/gallery_components.ex`; add catalog keys `plan.copy.again_*` in the three gettext files from T018.
- [X] T030 [P] [US4] Playwright `e2e/tests/gallery-copy-again.spec.ts`: warning, Cancel, Copy again.

**Checkpoint**: US4 independently testable.

---

## Phase 7: User Story 5 - Copy is all-or-nothing and safe to retry (Priority: P2)

**Goal**: Atomic copy, request-id idempotency, plan limit, clear failure message.

**Independent Test**: Force failure at each step → nothing remains, retry works; same id twice → one copy; at 100 plans → refused.

- [X] T031 [P] [US5] Context tests in `test/guitar_ritual/plans/copy_ready_plan_test.exs`: each seam → 0 new rows in `plans`, `exercises`, `plan_blocks`, `plan_changes`, next call succeeds (SC-003); same request id twice → 1 plan, `duplicate: true`; another user's request id, or the same id used for a different action → `:gone` with nothing created (contracts/contexts.md step 1, FR-016); malformed id → `{:invalid, _}`; 100 plans → `{:limit, 100}`; unknown/unlisted/malformed key → `{:error, :not_found}` (FR-013, FR-016).
- [X] T032 [P] [US5] LiveViewTest failure message `plan.copy.failed`, limit message, and `#gallery-unavailable` with `#gallery-unavailable-back` in `test/guitar_ritual_web/live/gallery_plan_live_test.exs`.
- [X] T033 [US5] Add seam calls after exercises, plan and blocks steps, replay handling, plan-limit check (cite data-model.md `plans.name` count rule via existing 010 limit) and rescue-to-`:failed` mapping in `lib/guitar_ritual/plans.ex`.
- [X] T034 [US5] Map outcomes `refused`/`copied`/`warning` and unavailable/failed states in `lib/guitar_ritual_web/live/gallery_plan_live.ex`; add catalog key `plan.copy.failed` in the three gettext files.
- [X] T035 [P] [US5] Add test-only routes `POST /__test__/plans/fail-next-copy` and `POST /__test__/plans/seed-copies` in `lib/guitar_ritual_web/router.ex` and `lib/guitar_ritual_web/controllers/test_support_controller.ex`.
- [X] T036 [P] [US5] Playwright `e2e/tests/gallery-copy-resilience.spec.ts`: forced failure then retry, double click → 1 plan, offline-then-retry reuses stored id.

**Checkpoint**: US5 independently testable.

---

## Phase 8: User Story 6 - Independence and fair use (Priority: P3)

**Goal**: Copies independent in both directions; rate limit of 10 per 60 minutes.

**Independent Test**: Update original via `TeamContent.apply/2`, edit copy, verify neither changes the other; 11th copy refused.

- [X] T037 [P] [US6] Context tests in `test/guitar_ritual/plans/copy_ready_plan_test.exs`: `TeamContent.apply/2` update leaves copy unchanged; edit/rename/delete of copy leaves gallery unchanged and copyable; 10 copies then 11th `{:rate_limited, m ≥ 1}`; failures/refusals don't count; 9 + failures allow 10th; clock past 60 min frees allowance; rate limit during `again: true`; other data and tempo entries unchanged, no sessions/notes created (FR-017); two users copy concurrently.
- [X] T038 [P] [US6] Performance test (7 days × 30 blocks in < 3 s, SC-008) in `test/guitar_ritual/plans/copy_performance_test.exs`.
- [X] T039 [US6] Add rate-limit step 2 (count of committed `copy` ledger rows in last 60 min, minutes rounded up ≥ 1) in `lib/guitar_ritual/plans.ex`; render `plan.copy.rate_limited` (plural) in `#gallery-copy-error` via `lib/guitar_ritual_web/live/gallery_plan_live.ex`; add the plural key in the three gettext files.
- [X] T040 [P] [US6] Playwright rate-limit case using `seedCopies` in `e2e/tests/gallery-copy-resilience.spec.ts`.

**Checkpoint**: All user stories independently functional.

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T041 [P] Playwright `e2e/tests/gallery-copy-a11y.spec.ts`: keyboard-only flow, focus return to `#gallery-copy`, axe at 320 and 1920 px (SC-009, FR-019).
- [X] T042 Run `mix gettext.extract --merge` and confirm catalogs are up to date and `catalog_coverage_test.exs` passes for all new keys with plurals.
- [X] T043 Run `mix precommit` and `scripts/check.sh`; fix pending issues.
- [X] T044 Run quickstart.md § 2 (rollback/migrate) and § 5 (automated checks) commands; all must pass.

---

## Dependencies & Execution Order

- **Phase 1 → Phase 2 → stories**. T001 blocks DB-dependent work; T002–T004 follow the migration for tests but are file-independent.
- **US1 (P1)** after Phase 2; MVP. **US2** depends on US1 UI (T014/T015). **US3** depends on T013. **US4**, **US5**, **US6** depend on T013 and share `lib/guitar_ritual/plans.ex` and `gallery_plan_live.ex`, so run them sequentially in priority order; tests within them are parallel.
- Catalog tasks append to the same gettext files — do not run them in parallel.
- **Polish** after desired stories.

### Parallel Opportunities

- Setup: T002, T003, T004 together.
- Foundational: T005, T007, T008 together (T006 after T005).
- US1 tests T009–T012 together; T016, T017, T019 together after T013.
- Per-story test tasks marked [P] together.

## Implementation Strategy

- **MVP**: Phases 1–3 (US1), validate, then US2 (also P1), then US3 → US6 in order, then Polish.
- Each story adds value without breaking previous ones; commit after each task or logical group.

### Pre-merge manual verification

- Visual polish of the copy button, dialogs and origin line on a phone-width screen; record results in the PR description.

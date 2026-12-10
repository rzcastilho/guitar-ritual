---

description: "Task list for 010-multiple-plans — Multiple Plans and the Active Plan"
---

# Tasks: Multiple Plans and the Active Plan

**Input**: Design documents from `/specs/010-multiple-plans/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-17), data-model.md, contracts/ (`plans-context-delta.md`, `plan-sync-protocol-delta.md`, `ui-plan-list.md`, `http-routes.md`), quickstart.md

**Tests**: Included. The constitution (Quality gates: automated tests) and plan.md require ExUnit, Vitest and Playwright coverage of every acceptance scenario. Tests precede the implementation they cover.

**Organization**: Tasks are grouped by user story. Server code is in `lib/guitar_ritual/`, web code in `lib/guitar_ritual_web/`, client code in `assets/js/`, tests in `test/`, `assets/test/` and `e2e/`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1 – US4 (spec.md user stories)
- Constrained fields cite `data-model.md` and `Entity.field`; constraints are not restated unless a task narrows them.

---

## Phase 1: Setup

**Purpose**: Test scaffolding shared by every story. No new dependency (R-17).

- [X] T001 [P] Extend `plan_fixture` in `test/support/plans_fixtures.ex` to `plan_fixture(scope, name:, active:)` (several plans per user; `active` defaults to true only when the user has no active plan) and add a `blocks`-with-tools-and-notes helper for duplication tests
- [X] T002 [P] Extend `e2e/support/plans.ts` with `seedPlan({name, active})`, `seedPlans(count, prefix)`, `selectPlan(page, name)` and `activatePlan(page, name)` helpers (DOM ids from `contracts/ui-plan-list.md` § 2)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Data model, plan reads, `plan_id`-scoped block changes and the per-plan board. Every story needs these.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Generate the migration with `mix ecto.gen.migration support_multiple_plans` and implement it in `priv/repo/migrations/<ts>_support_multiple_plans.exs` per data-model.md § 8: `plans_user_id_index` non-unique (data-model.md `Plan.user_id`), `Plan.active` (data-model.md `Plan.active`) with `UPDATE plans SET active = true` and partial unique index `plans_user_id_active_index`, `Change.action` and `Change.result` (data-model.md `Change.action`, `Change.result`) with check `plan_changes_action_valid`, `down` raising when a user holds more than one plan
- [X] T004 [P] Update `lib/guitar_ritual/plans/plan.ex`: add the `active` field (data-model.md `Plan.active`, never cast), `name_changeset/2` (data-model.md `Plan.name`; keys `plan.error.name_required`, `plan.error.name_too_long` with `limit: 100`, keeps `plans_name_length` check), `create_changeset(user_id, name, active)` without `unique_constraint(:user_id)` (data-model.md `Plan.user_id`, set from scope, never cast); `Plan.origin` stays `:own` (data-model.md `Plan.origin`)
- [X] T005 [P] Update `lib/guitar_ritual/plans/change.ex` with `action` (data-model.md `Change.action`) and `result` (data-model.md `Change.result`; ids only, never names or notes)
- [X] T006 [P] Write `test/guitar_ritual/plans/migration_test.exs`: existing single plan becomes `active = true` with name and blocks unchanged (FR-013); partial index refuses a second active row for one user; two plans per user accepted; `Plan.user_id` index is no longer unique
- [X] T007 Update the 005 constraint/ownership tests that assumed one plan per user in `test/guitar_ritual/plans/constraints_test.exs` and `test/guitar_ritual/plans/ownership_test.exs` (data-model.md `Plan.user_id`)
- [X] T008 Implement the `Plans` reads in `lib/guitar_ritual/plans.ex`: `list_plans/1` (order per data-model.md § 1 "List order", `NameKey.normalize`), `get_plan/2` (replaces `get_plan/1`), `get_active_plan/1`, `default_plan/1` (most recent = `updated_at DESC, inserted_at DESC, id`, data-model.md `Plan.updated_at`), `owns_plan?/2`, `practice_status/1`, `snapshot/2` (replaces single-plan `snapshot`), `max_plans/0` (100), `max_name_length/0`; malformed/missing/foreign ids → `nil`/`false`; `log: false` on every Repo call
- [X] T009 Point `day_blocks/2` and `day_counts/1` in `lib/guitar_ritual/plans.ex` at the active plan (`nil`/zeros when none) and update `Practice.open/3`, `open_day/3` and `own_plan_id` → `Plans.owns_plan?/2` in `lib/guitar_ritual/practice.ex` (`:no_plan` without an active plan; facts keep `plan_id` for any own plan else `NULL`, never rejected — FR-012b)
- [X] T010 Make `apply_change/2` in `lib/guitar_ritual/plans.ex` require `"plan_id"`: lock `id = plan_id AND user_id = scope.user.id FOR UPDATE`, return `:plan_gone` for malformed/missing/foreign before writing the ledger row; keep all 005 ops and replies; remove `create_plan/1`, `get_plan/1` and `lock_plan/1` (contracts/plans-context-delta.md "Removed")
- [X] T011 [P] Write `test/guitar_ritual/plans_test.exs` additions: reads (`list_plans` order active-first/accent- and case-free/creation tie, `get_plan/2`, `default_plan`, `practice_status`), `apply_change` requires `plan_id`, a change to plan A never touches plan B, `:plan_gone` after delete
- [X] T012 [P] Write `test/guitar_ritual/practice_test.exs` additions: `open` builds from the active plan only; switching plans mid-day gives pending blocks and keeps earlier sessions (FR-012a); no active plan → `:no_plan`; fact for a non-active own plan keeps `plan_id`; deleted/foreign `plan_id` stored as `NULL` and still recorded (FR-012b)
- [X] T013 [P] Extend `test/guitar_ritual/exercises_test.exs`: deleting an exercise used in two plans counts blocks across both and removes them from both (R-15)
- [X] T014 Update the test-only seed routes in `lib/guitar_ritual_web/router.ex` and `lib/guitar_ritual_web/controllers/test_support_controller.ex` per contracts/http-routes.md: `/__test__/plans/seed` gains `name` and `active` and returns `{"plan_id"}`; new `/__test__/plans/seed-many` (`count` 1–100, `prefix`); both reject requests without a signed-in session
- [X] T015 [P] Client: add `plan_id` to the `Change` type in `assets/js/plan/model.ts`; make `assets/js/plan/board.ts` read `data-plan-id` once in `mounted()` and send it on `load` and every change; make `assets/js/plan/sync.ts` handle `plan_gone` (drop the whole queue and debounced notes, show the message in `#plan-alert`, stop sending, `pushEvent("refresh_plans", {})`); add `plan.status.plan_deleted` to `assets/js/i18n/locales/{en,pt-BR}.json`
- [X] T016 [P] Client: change `navigate` in `assets/js/leave_guard.ts` to `(href, kind: "patch" | "redirect")`, replay `data-phx-link="patch"` links with `"patch"`, and map the kinds to `this.js().patch` / `this.js().navigate` in the `PlanBoard` hook (contracts/plan-sync-protocol-delta.md "Leave guard")
- [X] T017 [P] Vitest in `assets/test/plan_sync.test.ts`, `assets/test/plan_board.test.ts`, `assets/test/leave_guard.test.ts`: every `load`/change carries `plan_id`; `plan_gone` drops the queue, shows the message, pushes `refresh_plans`; leave guard replays a patch link with `patch`
- [X] T018 [P] Vitest in `assets/test/practice_session.test.ts`: a saved day state whose block ids all belong to another plan yields all-pending blocks and a valid focus (R-07)
- [X] T019 Router and `PlanLive` skeleton: add `live "/plan/:id", PlanLive, :show` next to `/plan` (`:index`) in `lib/guitar_ritual_web/router.ex`; in `lib/guitar_ritual_web/live/plan_live.ex` implement `handle_params` selection (selected = `:id`, else `default_plan`; malformed/missing/foreign → flash `plan.not_found` + `push_patch` to `/plan` with `replace: true`), per-plan board `#plan-board-<id>` with `data-plan-id`, `load`/`change` handlers passing `plan_id`, `plan_gone` reply with `plan.status.plan_deleted`, and `refresh_plans` (contracts/plan-sync-protocol-delta.md "Server rules")

**Checkpoint**: Migration applied, reads and plan-scoped block changes work, the board is per plan. User stories can start.

---

## Phase 3: User Story 1 — See my plans and switch the active one (Priority: P1) 🎯 MVP

**Goal**: List plans with an active badge, select a plan without changing the active one, activate one in a click, and have Practice use the active plan (with a no-active state).

**Independent Test**: Two plans with different blocks today; activate the second, open Practice and see its blocks; select the first and see its week while Practice is unchanged.

### Tests for User Story 1

- [X] T020 [P] [US1] Write `test/guitar_ritual/plans/management_test.exs` (activate part): exactly one plan active afterwards, re-activating is `:ok`, foreign/missing/malformed id → `:gone`, request-id replay returns the first result with `duplicate: true`, request id reused for another action or by another user → `:gone`
- [X] T021 [P] [US1] Write `test/guitar_ritual/plans/concurrency_test.exs` (activate part): parallel activations (shared sandbox mode) leave exactly one active plan (SC-006)
- [X] T022 [P] [US1] Extend `test/guitar_ritual/plans/ownership_test.exs`: every read and write function with a foreign/missing/malformed plan id gives the same not-found outcome (FR-015)
- [X] T023 [P] [US1] Extend `test/guitar_ritual_web/live/plan_live_test.exs` (US1 #1–#3, #5, #7, #8): `#plan-items`/`#plans-<id>` list, `#plan-active-badge-<id>` only on the active plan, `aria-current` on `#plan-select-<id>`, `#plan-activate-<id>` on every non-active plan, `#plan-active-state`, `#plan-make-active` only when selected ≠ active, `#practice-today` labels (contracts/ui-plan-list.md § 5), `/plan/:id` selection and reload, foreign id → not-found + fallback, `#plan-no-active-notice`
- [X] T024 [P] [US1] Extend `test/guitar_ritual_web/live/practice_live_test.exs`: `:no_plans` → `#practice-no-plan` + `#practice-no-plan-link`; `:no_active` → `#practice-no-active-plan` + `#practice-choose-plan` (→ `/plan#plan-list`); `:active` → `#practice-engine`
- [X] T025 [P] [US1] Write Playwright specs `e2e/tests/plans-list.spec.ts` (US1 #1–#3, #5, #7, #8), `e2e/tests/plans-practice.spec.ts` (US1 #2, #6; US4 #3; one-click choice SC-007) and `e2e/tests/plans-two-tabs.spec.ts` (US1 #4 and the delete-in-one-tab edge cases) (delete-in-one-tab edge cases need the delete UI: to be added in Phase 6, US4)

### Implementation for User Story 1

- [X] T026 [US1] Implement `activate_plan/3` in `lib/guitar_ritual/plans.ex`: one transaction locking the `users` row `FOR UPDATE`, ledger insert (`Change.id` = request id, data-model.md `Change.id`; `Change.user_id` from scope, foreign collision → `:gone`, data-model.md `Change.user_id`; `Change.action` = `activate`, `Change.result` ids only) `ON CONFLICT DO NOTHING`, deactivate the current active plan then activate the target (`Plan.active`), `updated_at` untouched (data-model.md `Plan.updated_at`); refusals per contracts/plans-context-delta.md (R-02, R-03); extract the shared lock + ledger helper reused by the other writes
- [X] T027 [P] [US1] Add plan list and header components to `lib/guitar_ritual_web/components/plan_components.ex`: `plan_list` (stream container `ul#plan-items phx-update="stream"`, `li#plans-<id>`, patch link with `aria-current`, text badge, "Make active" with accessible name including the plan name, names escaped and marked `data-user-data`) and `plan_header` (`#plan-active-state`, `#plan-make-active`, `#practice-today` label per § 5) — ≥ 44 px targets, visible focus
- [X] T028 [US1] Wire `PlanLive` in `lib/guitar_ritual_web/live/plan_live.ex`: `list_plans` stream (re-streamed with `reset: true` after activation), `activate_plan` event with a per-control `request_id` minted at render and re-minted after completion (R-03), `plan.status.activated` status, the not-found flow (`:gone` → flash `plan.not_found`, list refresh, default selection), the failure flow (`plan.error.action_failed`), `#plan-no-active-notice`
- [X] T029 [US1] Add the no-active state to `lib/guitar_ritual_web/live/practice_live.ex`: branch on `Plans.practice_status/1` rendering `#practice-no-active-plan` and `#practice-choose-plan`; the engine hook is untouched and an open session is never rebuilt (Principle I)
- [X] T030 [P] [US1] Add US1 styles to `assets/css/app.css`: side column at ≥ 1024 px, stacked below with internal `max-height` scroll, reduced-motion respected
- [X] T031 [US1] Add the US1 Gettext keys (PT and EN) to `priv/gettext/default.pot`, `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po` and `errors` files: `plan.list.title`, `plan.list.no_active_notice`, `plan.active_badge`, `plan.state.active`, `plan.state.inactive`, `plan.make_active`, `plan.make_active_named`, `plan.practice_today_active`, `plan.practice_today_choose`, `plan.status.activated`, `plan.not_found`, `plan.error.action_failed`, `practice.no_active_plan`, `practice.choose_plan`; run `mix gettext.extract --merge`

**Checkpoint**: US1 is independently usable and testable (MVP): migrate existing users, list, select, activate, Practice follows.

---

## Phase 4: User Story 2 — Create and rename plans (Priority: P1)

**Goal**: Create named empty plans (first plan or no active plan → active), one-step empty-state create, rename, name validation and the 100-plan limit.

**Independent Test**: Create a named plan: it appears with seven rest days, is selected and the active plan is unchanged; rename it and see the new name in list and header.

### Tests for User Story 2

- [X] T032 [P] [US2] Extend `test/guitar_ritual/plans/management_test.exs` (create/rename): named and `:default` (`plan.default_name`) create, active only when the user had none, names per data-model.md `Plan.name` (blank, whitespace, 100 vs 101 code points after trim, repeated names allowed), `{:limit, 100}` with nothing created, rename keeps blocks and `Plan.active` and touches `updated_at`, request-id replay
- [X] T033 [P] [US2] Extend `test/guitar_ritual/plans/concurrency_test.exs`: parallel creates at 99 plans yield exactly 100; a doubled request id yields one plan
- [X] T034 [P] [US2] Extend `test/guitar_ritual_web/live/plan_live_test.exs`: `#plan-new`, `#plan-new-form` inline errors (`plan.error.name_required`, `name_too_long`), `save_new_plan` patches to `/plan/<new>`, `#create-plan` empty state creates "My plan" once on double submit, `#plan-rename`/`#plan-rename-form`, limit flash, failure flash
- [X] T035 [P] [US2] Write Playwright specs `e2e/tests/plans-create.spec.ts` (US2 #1–#4), `e2e/tests/plans-limits.spec.ts` (create refused at 100, FR-006a) and `e2e/tests/plans-performance.spec.ts` (50 seeded plans listed, each action feedback < 2 s, US2 #5 / SC-004)
- [X] T036 [P] [US2] Write `test/guitar_ritual/plans/performance_test.exs` (list/activate/create within budget at 100 plans, SC-004)

### Implementation for User Story 2

- [X] T037 [US2] Implement `create_plan/3` and `rename_plan/4` in `lib/guitar_ritual/plans.ex` under the shared lock + ledger helper: `Plan.name` rules via `name_changeset`, `Plan.active` set true only when no active plan exists, limit check against `max_plans/0` before insert (`{:limit, 100}`), rename touches `updated_at` (data-model.md `Plan.updated_at`), created plans get a server-generated id, never the request id (data-model.md `Plan.id`), are `origin: :own` (data-model.md `Plan.origin`) with `user_id` from scope (data-model.md `Plan.user_id`), `:default` name from `plan.default_name` (R-10, R-11), seven rest days implied by no blocks
- [X] T038 [US2] Add `name_form` component (shared by new and rename; `<.input>`, `to_form`, unique ids `#plan-new-form`, `#plan-rename-form`) to `lib/guitar_ritual_web/components/plan_components.ex` and `request_id` to the `#create-plan` empty state
- [X] T039 [US2] Add events to `lib/guitar_ritual_web/live/plan_live.ex`: `create_plan`, `new_plan` (focus on name), `save_new_plan`, `validate_plan_name`, `rename_plan`/`save_rename`; `plan.status.created` / `plan.status.renamed`, limit message via `ngettext` (`plan.error.limit`), patch to the new plan, Escape closes inline forms
- [X] T040 [US2] Add US2 Gettext keys (PT and EN): `plan.list.new`, `plan.rename`, `plan.rename.save`, `plan.rename.cancel`, `plan.name.label`, `plan.new.save`, `plan.new.cancel`, `plan.default_name`, `plan.status.created`, `plan.status.renamed`, and in `errors`: `plan.error.name_required`, `plan.error.name_too_long`, `plan.error.limit` (plural-aware); run `mix gettext.extract --merge`

**Checkpoint**: US1 and US2 both work independently.

---

## Phase 5: User Story 3 — Duplicate a plan (Priority: P2)

**Goal**: Copy a plan with all blocks, tools and notes; the copy is inactive, selected, independent and without history.

**Independent Test**: Duplicate a plan with tools and notes, edit the copy, and confirm the original is unchanged (and the reverse).

### Tests for User Story 3

- [X] T041 [P] [US3] Extend `test/guitar_ritual/plans/management_test.exs` (duplicate): all block columns copied except id/`plan_id`/timestamps (day, position, exercise, duration, tempos, tools, notes), copy `Plan.active` false and origin `:own`, original stays active, independence in both directions, no sessions or tempo entries copied, copy name `plan.copy_name` shortened by whole graphemes to the `Plan.name` limit, `{:limit, 100}`, `:gone`, replay of a request whose created plan was since deleted → `:gone`
- [X] T042 [P] [US3] Extend `test/guitar_ritual_web/live/plan_live_test.exs`: `#plan-duplicate` patches to the copy and opens `#plan-rename-form` with the name selected, limit and `:gone` flows
- [X] T043 [P] [US3] Write Playwright specs `e2e/tests/plans-duplicate.spec.ts` (US3 #1–#4, 100-character name trimmed) and `e2e/tests/plans-leave.spec.ts` (FR-014: unsaved change then another plan → 005 dialog; Stay keeps; Leave anyway switches; the change never lands in the other plan)

### Implementation for User Story 3

- [X] T044 [US3] Implement `duplicate_plan/3` in `lib/guitar_ritual/plans.ex`: under the lock + ledger helper, insert the copy (`Plan.active` false, `Plan.name` from `plan.copy_name`) and copy blocks with one `INSERT … SELECT` using `gen_random_uuid()` (R-09, R-11); `{:limit, 100}` / `:gone` refusals
- [X] T045 [US3] Add the `duplicate_plan` event and `#plan-duplicate` control to `lib/guitar_ritual_web/live/plan_live.ex` / `plan_components.ex`: patch to the copy, open the rename form, `plan.status.duplicated`
- [X] T046 [US3] Add US3 Gettext keys (PT and EN): `plan.duplicate`, `plan.copy_name` (`%{name}`), `plan.status.duplicated`; run `mix gettext.extract --merge`

**Checkpoint**: US1–US3 work independently.

---

## Phase 6: User Story 4 — Delete a plan safely (Priority: P2)

**Goal**: Delete after a confirmation naming the plan (with active note); no auto-activation; history survives; last plan → empty state.

**Independent Test**: Delete the active plan: nothing is active, the choose notice appears, Practice leads to the choice, an earlier session is still in the history.

### Tests for User Story 4

- [X] T047 [P] [US4] Extend `test/guitar_ritual/plans/management_test.exs` (delete): blocks cascade, `CompletedSession` and `DayState` rows kept with `plan_id` NULL and date/weekday/minutes/block_count intact, tempo entries untouched, no other plan activated, `was_active` reported, `:gone` on repeat/foreign, replay returns the first result
- [X] T048 [P] [US4] Extend `test/guitar_ritual_web/live/plan_live_test.exs`: `#plan-delete` opens `#plan-delete-dialog` naming the plan with `plan.delete.active_note` only when active, `#plan-delete-cancel` changes nothing, `#plan-delete-confirm` outcomes (active deleted → notice; non-active → active unchanged; last plan → `#plan-empty` + `#create-plan`; selection fallback), `:gone` flow
- [X] T049 [P] [US4] Write Playwright specs `e2e/tests/plans-delete.spec.ts` (US4 #1, #2, #4–#6) and `e2e/tests/plans-a11y.spec.ts` (FR-017: axe clean on list, header, delete dialog and Practice no-active state; keyboard-only flow incl. focus return to `#plan-delete`; 44 px targets; 320 and 1920 px; PT and EN)
- [X] T050 [P] [US4] Extend `test/guitar_ritual_web/plans_logging_test.exs` with `CaptureLog`: plan names never appear in logs for any new event or context function (FR-018, Principle IV)

### Implementation for User Story 4

- [X] T051 [US4] Implement `delete_plan/3` in `lib/guitar_ritual/plans.ex` under the lock + ledger helper: delete the owned plan (FK cascades blocks, `SET NULL` on history), return `%{plan_id, was_active}`, activate no other plan (R-08)
- [X] T052 [US4] Add the delete flow to `lib/guitar_ritual_web/live/plan_live.ex` using the existing `confirm_dialog`: events `ask_delete`, `confirm_delete` (patch to `/plan` or stay when another plan is selected; `plan.status.deleted`; notice when active was deleted), cancel, `#plan-delete-dialog` with `#plan-delete-confirm`/`#plan-delete-cancel`; focus returns to `#plan-delete` on cancel (dialog.ts)
- [X] T053 [US4] Add US4 Gettext keys (PT and EN): `plan.delete`, `plan.delete.title`, `plan.delete.body` (`%{name}`), `plan.delete.active_note`, `plan.delete.confirm`, `plan.delete.cancel`, `plan.status.deleted`, `plan.status.plan_deleted`; run `mix gettext.extract --merge`

**Checkpoint**: All four stories work independently.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T054 [P] Confirm the Gettext catalog coverage test passes for every key in `contracts/ui-plan-list.md` § 6 in PT and EN (`mix gettext.extract --check-up-to-date`), filling any gap in `priv/gettext/`
- [X] T055 [P] Verify existing 005/006 Playwright specs (`e2e/tests/plan-*.spec.ts`, `practice-*.spec.ts`) pass unchanged except for the new `e2e/support/plans.ts` options
- [X] T056 Run `scripts/check.sh` (format, warnings-as-errors, gettext, ExUnit, tsc, Vitest, Playwright) and `mix precommit`; fix all findings

### Pre-merge manual verification (operator, not an automated task)

Optional smoke walkthrough of `quickstart.md` § 6 on the dev server (`mix phx.server`). It is not a task checkbox (constitution v1.3.0).

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2** (blocks all stories) → stories → **Phase 7**.
- Inside Phase 2: T003 → T004/T005 → T008 → T009/T010 → T019; T006/T007 after T003–T005; T011–T013 after T008–T010; T014 after T008; T015–T018 independent of server tasks (T019 needs T015 and T016).
- **US1 (P1)** needs Phase 2 only. **US2 (P1)** needs Phase 2 and reuses the lock + ledger helper from T026, so run after US1's T026. **US3** needs T026 (helper) and benefits from T037 (naming). **US4** needs T026 and T051 is independent of US2/US3 server code.
- LiveView tasks in `plan_live.ex` (T028, T039, T045, T052) edit one file and are sequential; story order US1 → US2 → US3 → US4 avoids conflicts.
- Gettext tasks (T031, T040, T046, T053) touch the same catalogs: do them sequentially.

### Parallel Opportunities

- Phase 1: T001 ‖ T002.
- Phase 2: T004 ‖ T005 ‖ T015 ‖ T016; then T006 ‖ T011 ‖ T012 ‖ T013 ‖ T017 ‖ T018.
- Per story: all test tasks (marked [P]) can be written together before implementation, e.g. US1: T020 ‖ T021 ‖ T022 ‖ T023 ‖ T024 ‖ T025; implementation T027 ‖ T030 alongside T026.

## Implementation Strategy

- **MVP**: Phase 1 + Phase 2 + US1 (T001–T031): existing users keep their plan as active, can hold more plans (seeded), list, select and switch the active plan, and Practice follows it. Stop and validate here.
- **Increment 2**: US2 (create, rename, limit) makes several plans reachable from the UI.
- **Increment 3**: US3 duplicate, then US4 delete (riskiest, last).
- Finish with Phase 7 and `mix precommit`.

---

description: "Task list for Switch Between Active Plans and Choose Their Order"
---

# Tasks: Switch Between Active Plans and Choose Their Order

**Input**: Design documents from `/specs/054-plans-switch-between-active-plans/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-09), data-model.md, contracts/ (`plans-order.md`, `ui-plans-order.md`, `ui-text.md`), quickstart.md

**Tests**: Requested. FR-020 requires business-logic, screen and end-to-end browser tests for switching (unsaved changes, inactive shown plan, Back, reload), moving (first/last, idempotency, concurrency), persistence across reload, and order validity after activate, deactivate, rename and delete. Test tasks sit inside each story, after the code they cover (they may be written first).

**Organization**: Tasks are grouped by user story. US1 (switcher) needs only the foundational effective-order read path, because without a saved order the switcher lists plans by name. US2 (moves) adds the write path. US3 and US4 harden every consumer and the order invariant.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1..US4, from spec.md
- `data-model.md` is the canonical source of field constraints; tasks cite it as `data-model.md <table>.<field>` instead of repeating the rule.

## Path Conventions

Phoenix monolith: `lib/fretmonk/` (contexts), `lib/fretmonk_web/` (LiveView, components), `priv/repo/migrations/`, `priv/gettext/`, `test/`, `e2e/tests/`, `docs/system-design/`. Plan screen: `lib/fretmonk_web/live/plan_live.ex`; Plans screen: `lib/fretmonk_web/live/plans_live.ex`; Practice: `lib/fretmonk_web/live/practice_live.ex`.

Browser tests: targeted runs only, `npm --prefix e2e run test:only -- <pattern>`. The final local gate (`scripts/check.sh fast`) runs once, in the final phase; the full browser suite is left to CI. New specs `plan-switcher`, `plans-order` fall in the `plans` project and `practice-plan-order` in the `practice` project by name (R-09); `e2e/groups.json` is not edited.

---

## Phase 1: Setup

**Purpose**: confirm the working environment; no new project structure is needed.

- [X] T001 Verify the baseline: `docker compose up -d --wait db`, `mix setup`, `npm --prefix e2e ci`, then `mix test test/fretmonk/plans_test.exs test/fretmonk_web/live/plans_live_test.exs` passes on the unchanged branch (see `specs/054-plans-switch-between-active-plans/quickstart.md` Prerequisites)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: schema, the effective-order read path and the catalog texts. Every story depends on these.

**⚠️ CRITICAL**: no user story work starts before this phase is done.

- [X] T002 Generate the migration with `mix ecto.gen.migration add_plan_order` and fill `priv/repo/migrations/<ts>_add_plan_order.exs` per data-model.md "Migration": add `plans.order_position` (nullable integer) and `users.custom_plan_order` (boolean, not null, default `false`) per data-model.md `plans.order_position` and `users.custom_plan_order`; add check constraints `plans_order_position_inactive_null` and `plans_order_position_positive`; recreate `plan_changes_action_valid` with the current action list (latest in `priv/repo/migrations/`, see the 053 `allow_multiple_active_plans` migration) plus `'move'` (data-model.md `plan_changes.action`); no backfill; `down` drops the columns and constraints and restores the previous action list (pattern: `down` guard in `priv/repo/migrations/*_allow_multiple_active_plans.exs`, raise if a `move` ledger row exists)
- [X] T003 [P] Add `field :order_position, :integer` to `lib/fretmonk/plans/plan.ex`, never in `cast` (data-model.md `plans.order_position`); mirror both check constraints in the changeset if the file lists constraint names
- [X] T004 [P] Add `field :custom_plan_order, :boolean, default: false` to `lib/fretmonk/accounts/user.ex`, never in `cast` (data-model.md `users.custom_plan_order`)
- [X] T005 Add to `lib/fretmonk/plans.ex` the single effective-order function (R-02): private `plan_sort_key(plan, custom?)` returning `{order_position, plan_order_key(plan)}` when custom, else `plan_order_key(plan)`; public `custom_plan_order?/1` (reads the flag from the database, not from the possibly stale `scope.user`) and `plan_ranks/1` (`%{plan_id => 1..3}`, empty without active plans) per `contracts/plans-order.md`; make `list_active_plans/1` return the effective order and `list_plans/1` / `list_plan_rows/1` list active plans in effective order then inactive plans by `plan_order_key/1` (FR-006, FR-011; reads only add the user flag, no extra query per plan). `plan_order_key/1` stays as the name-order key
- [X] T006 [P] Add all keys of `contracts/ui-text.md` to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` (en text from the contract; pt_BR translated, catalog only); `mix gettext.extract --merge` keeps all three consistent (FR-005, FR-008, FR-018)
- [X] T007 [P] Migration tests in `test/fretmonk/plans/migration_test.exs` and `test/fretmonk/plans/migration_down_test.exs`: both columns exist with the defaults of data-model.md `plans.order_position` and `users.custom_plan_order`; an active plan with a position and an inactive plan with `NULL` are accepted; an inactive plan with a position and a position `0` are rejected; `'move'` accepted by `plan_changes_action_valid`; `down` restores the old action list and fails when a `move` row exists
- [X] T008 [P] Context tests for the default (SC-007, FR-017) in `test/fretmonk/plans_test.exs`: without a saved order `list_active_plans/1`, `list_plans/1`, `list_plan_rows/1`, `plan_ranks/1` and `custom_plan_order?/1` follow name order (case and accent free, then `inserted_at`, then id), inactive plans come last by name, and a rename changes the order as in 053

**Checkpoint**: `mix test test/fretmonk/plans_test.exs test/fretmonk/plans` passes; the effective order equals name order for every user.

---

## Phase 3: User Story 1 - Switch to another active plan from the Plan screen (Priority: P1) 🎯 MVP

**Goal**: A `<nav id="plan-switcher">` in the Plan screen header lists the active plans in plan order, marks the shown plan, and each entry navigates to `/plan/:id`.

**Independent Test**: With two active plans open `/plan`; both listed, shown one marked in text; choose the other: URL and content change, reload keeps it, Back returns. With unsaved changes the leave dialog appears first.

- [X] T009 [P] [US1] Add the switcher function component to `lib/fretmonk_web/components/plan_components.ex` per `contracts/ui-plans-order.md`: `<nav id="plan-switcher" aria-label=...>` > `<ul id="plan-switcher-list">` > one `<.link id="plan-switcher-<plan_id>" navigate={~p"/plan/#{id}"}>` per plan drawn as a toggle chip (02 §2.1); the shown plan gets `aria-current="page"`, the visible text mark `#plan-switcher-current` ("Current") and the selected state (02 §2); plan names as escaped text; 44-point targets, chips wrap at 320 points, design-system tokens only (FR-002, FR-005, FR-018)
- [X] T010 [US1] Render the switcher in the page header of `lib/fretmonk_web/live/plan_live.ex`, below the plan name, from `Plans.list_active_plans/1` (already loaded for the screen; read again on mount and on plan change); render iff some active plan differs from the shown plan (FR-001); no entry has `aria-current` when the shown plan is inactive (FR-002); `navigate` links so `assets/js/leave_guard.ts` and `#plan-leave-dialog` guard unsaved edits with no new code (FR-003, FR-004)
- [X] T011 [P] [US1] LiveView tests in `test/fretmonk_web/live/plan_live_test.exs`: switcher present with 2 and 3 active plans and lists them in order; shown plan has `aria-current="page"` and `#plan-switcher-current`; absent with no active plan and when the shown plan is the only active one; present with one active plan when an inactive plan is shown, with no `aria-current`; entries link to `/plan/<id>`; a foreign or deleted plan id never appears
- [X] T012 [P] [US1] Browser spec `e2e/tests/plan-switcher.spec.ts`: choose the other plan (URL, content), reload keeps it, Back returns through each plan visited; unsaved block change then switch shows `#plan-leave-dialog`, Stay keeps the edit on the first plan, Leave anyway opens the other plan with its own blocks; keyboard-only Tab/Enter operation; no switcher with one active plan; layout checks at 320 and 1440 points with two active plans (Principle VIII): no horizontal page scroll (`expectNoPageHScroll`), every switcher chip at least 44 x 44 (`expectTargetsLargeEnough`), and `#plan-switcher` left and right edges inside the page container (`mainContentBox`). Run `npm --prefix e2e run test:only -- plan-switcher`

**Checkpoint**: US1 works alone with name order; MVP.

---

## Phase 4: User Story 2 - Choose the order of the active plans (Priority: P1)

**Goal**: Move up / Move down on each active row of `/plans`, saved to the account, applied to Practice groups on the next open, with a link from Practice to `/plans`.

**Independent Test**: With Alpha and Zeta active, move Zeta up, reload: `/plans` lists Zeta first; open Practice: the Zeta group is first.

- [X] T013 [US2] Add `Plans.move_plan(scope, request_id, plan_id, direction)` to `lib/fretmonk/plans.ex` per `contracts/plans-order.md` and R-03: runs in `Plans.Ledger.run/5` (`lib/fretmonk/plans/ledger.ex`) with action `"move"` (add `"move"` to the action list and a `replay/3` clause there and in `lib/fretmonk/plans/change.ex` if it enumerates actions; `data-model.md plan_changes.action`); invalid direction → `{:invalid, %{direction: "plans.error.move_invalid"}}`; without a saved order write positions `1..n` of the name order with the one-step swap and set `users.custom_plan_order = true` (FR-006a; `data-model.md users.custom_plan_order`, `plans.order_position`); with a saved order swap with the neighbour in effective order; refusals `{:stale, :inactive}` / `{:stale, :edge}` write nothing and are not recorded; `:gone` for missing or foreign plan; repeated `request_id` returns the current order with `duplicate: true`; stored result `%{"plan_id" => id, "order" => [ids]}` (FR-007, FR-013)
- [X] T014 [US2] Make `Plans.active_day_blocks/2` in `lib/fretmonk/plans.ex` sort its plan groups by `plan_ranks/1`; blocks inside a group keep their `position`; no mixing across plans (FR-010, R-07). Practice reads this only on load, so an open session is never re-sorted (FR-012)
- [X] T015 [P] [US2] Context tests in new `test/fretmonk/plans/move_test.exs`: first move saves the whole name arrangement with the move applied and sets the flag (FR-006a); up/down swaps with a saved order; 3 plans reversed in at most 3 moves (SC-003); edge → `{:stale, :edge}`; deactivated plan → `{:stale, :inactive}`; foreign/malformed id → `:gone`; malformed request id and direction → `{:invalid, _}`; repeated request id does not move twice (`duplicate: true`) and a refusal is not recorded; `active_day_blocks/2` groups follow the saved order, blocks keep plan order, saved day progress is untouched
- [X] T016 [P] [US2] Concurrency test in `test/fretmonk/plans/concurrency_test.exs`: parallel `move_plan/4` calls from several tasks (`Task.async_stream`, `timeout: :infinity`) on one user leave each active plan exactly once and every call gets a defined outcome (SC-004, FR-016)
- [X] T017 [US2] Add the Move up / Move down controls to `lib/fretmonk_web/components/plan_components.ex` (after T009, same file) per `contracts/ui-plans-order.md`: secondary text buttons (02 §1.1) `#plans-move-up-<plan_id>` / `#plans-move-down-<plan_id>` with `phx-click="move_plan"`, `phx-value-plan_id`, `phx-value-direction`, `phx-value-request_id`; accessible names `plans.move_up.label` / `plans.move_down.label` with the plan name; at the first/last row `aria-disabled="true"` and `aria-describedby` on a visually hidden hint `#plans-move-up-hint-<plan_id>` / `#plans-move-down-hint-<plan_id>`; 44-point targets; rendered only when two or more plans are active (FR-007, FR-008)
- [X] T018 [US2] In `lib/fretmonk_web/live/plans_live.ex` render the controls in each active row (03 §23) and add `handle_event("move_plan", ...)`: fresh `request_id` per click; call `Plans.move_plan/4`; on `{:ok, _}` `push_event(socket, "plans:announce", %{text: ...})` with `plans.move.announced` (name, position, count) — `#plans-announcer` is `phx-update="ignore"`, so a server render cannot write it; on `{:stale, _}` / `:gone` show `plans.move.stale` in `#plans-action-status`; edge clicks are ignored; re-stream the rows with `reset: true` in every outcome; add the colocated hook `.KeepOrderFocus` on `#plans-list` (with its own DOM id and `phx-hook`) that stores the pressed button id on click and re-focuses it in `updated()`, and in `mounted()` registers `this.handleEvent("plans:announce", ({text}) => ...)` that sets the `textContent` of `#plans-announcer` (FR-008, FR-013, R-06)
- [X] T019 [P] [US2] Add the "Change plan order" link to `lib/fretmonk_web/live/practice_live.ex`: `<.link id="practice-plan-order-link" navigate={~p"/plans"}>` as a text link (02 §6.5) in the session header, rendered iff `Plans.active_count/1 >= 2` (FR-010a); plain navigation, session state and the offline queue untouched (Principle I)
- [X] T020 [P] [US2] LiveView tests in `test/fretmonk_web/live/plans_live_test.exs`: no move controls with fewer than two active plans; first row's Move up and last row's Move down are `aria-disabled`; clicking Move up on Zeta reorders the rows and pushes `plans:announce` with the `plans.move.announced` text (`assert_push_event`); reload keeps the order; a move of a plan deactivated meanwhile shows the stale notice and re-streams; a repeated click with the same request id moves once; edge click changes nothing
- [X] T021 [P] [US2] LiveView tests in `test/fretmonk_web/live/practice_live_test.exs`: `#practice-plan-order-link` present with 2+ active plans and absent with one; groups render in the saved order; an already mounted Practice view is not re-sorted after a move while a fresh mount shows the new order with completed blocks still completed (FR-012)
- [X] T022 [P] [US2] Browser spec `e2e/tests/plans-order.spec.ts`: Move up/down by mouse and keyboard, order after reload, announcement text in `#plans-announcer`, focus stays on the pressed control (including when it becomes `aria-disabled`), two-tab move shows a valid order after reload, offline click leaves the order unchanged; layout checks at 320 and 1440 points on `/plans` with two or more active plans, so the move controls render (Principle VIII): no horizontal page scroll (`expectNoPageHScroll`), every `#plans-move-up-*` / `#plans-move-down-*` at least 44 x 44 (`expectTargetsLargeEnough`), and each plan row with its controls inside the page container (`mainContentBox`). Run `npm --prefix e2e run test:only -- plans-order`
- [X] T023 [P] [US2] Browser spec `e2e/tests/practice-plan-order.spec.ts`: Practice groups follow the saved order, `#practice-plan-order-link` goes to `/plans`, an open Practice tab is not re-sorted after a move in another tab, reopening it uses the new order with the day's progress intact; layout checks at 320 and 1440 points on `/practice` with two active plans (Principle VIII): no horizontal page scroll (`expectNoPageHScroll`), `#practice-plan-order-link` at least 44 x 44 (`expectTargetsLargeEnough`) and inside the page container (`mainContentBox`). Run `npm --prefix e2e run test:only -- practice-plan-order`

**Checkpoint**: US1 + US2 deliver the whole user flow.

---

## Phase 5: User Story 3 - Every place that uses plan order agrees (Priority: P2)

**Goal**: default plan, switcher, `/plans`, Practice groups, Progress ties and the export read the one effective order.

**Independent Test**: Set an order, then check each of the five places and the export.

- [X] T024 [US3] In `lib/fretmonk/plans.ex` make `default_plan/1` the first of `list_active_plans/1` (effective order), else the most recently changed plan (FR-011, 053 FR-022); remove any remaining direct use of `plan_order_key/1` for ordering active plans (it stays only as the name key and for inactive plans)
- [X] T025 [US3] In `lib/fretmonk/progress.ex` make the `plan_targets/2` tie-break (same day and same last block position) prefer the lower `Plans.plan_ranks/1` value instead of `plan_order_key/1` (FR-011, R-08)
- [X] T026 [US3] In `lib/fretmonk/data_export.ex` add `"order_position"` to each plan entry: the rank from `Plans.plan_ranks/1` (1..3) for active plans, `null` for inactive plans, effective even without a saved order (FR-019, `contracts/plans-order.md` "Data export entry")
- [X] T027 [P] [US3] Tie-break tests in `test/fretmonk/progress_test.exs`: equal day and position in two active plans go to the plan earlier in the saved order, and to the name-order first plan when no order is saved
- [X] T028 [P] [US3] Export tests in `test/fretmonk/data_export_test.exs`: active plans carry `order_position` 1..3 in the saved order (name order by default), inactive plans carry `null`
- [X] T029 [P] [US3] Agreement test in new `test/fretmonk/plans/order_consumers_test.exs` (SC-002): for one user with a saved order, `list_active_plans/1`, `list_plans/1` (active part), `list_plan_rows/1`, `plan_ranks/1`, `default_plan/1`, `active_day_blocks/2` group order and the export all show the same sequence
- [X] T030 [US3] Add to `test/fretmonk_web/live/plan_live_test.exs` (after T011): `/plan` with no id shows the first active plan of the saved order and the switcher lists the plans in that order

**Checkpoint**: SC-002 holds in automated checks.

---

## Phase 6: User Story 4 - The order stays valid when plans change (Priority: P2)

**Goal**: activation, deactivation, rename and delete keep "each active plan once, no other plan" and the placement rules.

**Independent Test**: Order A, B, C; deactivate B → A, C; activate D → A, C, D; rename A → unchanged; delete C → A, D; reactivate B → A, D, B.

- [X] T031 [US4] In `lib/fretmonk/plans.ex`, inside the existing ledger transactions (R-04): `activate_plan/3` and `create_plan/3` (a first plan created active) set `order_position = coalesce(max(position of the owner's active plans), 0) + 1` together with `active: true` when `users.custom_plan_order` is `true` and leave it `NULL` otherwise (`data-model.md plans.order_position`, `users.custom_plan_order`; FR-014); `deactivate_plan/3` sets `order_position = NULL` with `active: false`; an already active target stays a no-op without moving; `rename_plan/4` and `delete_plan/3` are not changed (FR-015). Gallery and community "Activate" already go through `activate_plan/3`
- [X] T032 [P] [US4] Validity tests in new `test/fretmonk/plans/order_validity_test.exs`: the A, B, C scenario above; reactivation goes last; rename keeps the position with a saved order and moves the plan without one; activation of a gallery or community copy places it last (US4-5); the saved order survives deactivating every plan and a later activation still goes last (R-01)
- [X] T033 [P] [US4] Invariant test in new `test/fretmonk/plans/order_invariant_test.exs` (SC-004, FR-016): random sequences of create, activate, deactivate, rename, delete and move (seeded generator, no new dependency) after each step assert `plan_ranks/1` holds each active plan once and no other plan, no inactive plan has a position, and positions are ≥ 1; a concurrent variant runs the operations from several tasks (`Task.async_stream`, `timeout: :infinity`) and checks the final state
- [X] T034 [US4] Extend `e2e/tests/plans-order.spec.ts` (after T022) with the validity scenario through the UI (deactivate, activate, rename, delete, reactivate) and two tabs moving at the same time; run `npm --prefix e2e run test:only -- plans-order`

**Checkpoint**: all four stories complete.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T035 [P] Record the switcher composition and move controls in `docs/system-design/06-screens.md` (rows for `/plan` and `/plans`, section 8, and the Practice session row for the text link) and, if the plan list row changes, `docs/system-design/03-domain-components.md` §23 (Principle VIII)
- [X] T036 [P] Add a pointer in `specs/053-allow-more-than-one-active/spec.md` (header note only) that Decision 2 and FR-011 are replaced by `specs/054-plans-switch-between-active-plans/spec.md`
- [X] T037 Check no caller still orders active plans by name directly: `rg "plan_order_key" lib` shows only the sort key helper and the inactive-plan ordering
- [X] T038 Run and, where they assert the old name-only order after a move, update the existing specs touched by the change: `npm --prefix e2e run test:only -- plans-multi-active practice-multi-plan plan-leave plans-a11y plans-list`
- [X] T039 Run `npm --prefix e2e run check:groups -- --union` (no group over 400 tests; `e2e/groups.json` unchanged, R-09) and the audit `npm --prefix e2e run test:only -- gallery-conformance-audit`
- [X] T040 Run `mix precommit` and fix every pending issue
- [X] T041 Final gate, once: `scripts/check.sh fast` (everything except the browser suite); the full browser suite is left to CI; do not run any browser group locally

### Pre-merge manual verification

Operator steps, not tasks: they need a person judging the running app, so they gate merging the pull request and are deliberately not checkboxes (constitution, Development Workflow). Do not re-add them as tasks, do not record a "pending" result, and do not raise `## NEEDS HUMAN` for them. The Playwright tasks T012, T022, T023 and T034 already automate the quickstart scenarios.

- Optional smoke walkthrough of quickstart scenarios 1-7 (`specs/054-plans-switch-between-active-plans/quickstart.md`) on the dev server (`mix phx.server`). Record the result as a comment on the feature's pull request.
- Visual comparison at 1440 and 320 points of `/plan` (switcher), `/plans` (move controls) and `/practice` (link) against `docs/system-design/screens/{plan,my-plans,session}.png` (plan.md Principle VII). Record browser, width and any deviation as a comment on the pull request.

---

## Dependencies & Execution Order

### Phase dependencies

- Setup (T001) → Foundational (T002-T008) → user stories → Polish (T035-T041).
- Foundational is blocking: T002 before T003, T004, T007; T003 and T004 before T005; T005 before every story; T006 before any LiveView task that renders the new texts.

### Story dependencies

- **US1 (P1)**: needs Foundational only. MVP (name order; no write path).
- **US2 (P1)**: needs Foundational; independent of US1 except that T017 edits the file T009 creates parts of.
- **US3 (P2)**: T024-T026 need T005; the agreement test T029 needs T013/T014 (US2) to set an order; T030 needs T011.
- **US4 (P2)**: T031 needs T013 (flag and positions exist); T034 needs T022.

### Same-file conflicts (do not parallelize)

- `lib/fretmonk/plans.ex`: T005, T013, T014, T024, T031 (sequential).
- `lib/fretmonk_web/components/plan_components.ex`: T009, T017.
- `test/fretmonk/plans/concurrency_test.exs`: T016 only; `test/fretmonk/plans_test.exs`: T008 only.
- `test/fretmonk_web/live/plan_live_test.exs`: T011, T030. `test/fretmonk_web/live/plans_live_test.exs`: T020.
- `e2e/tests/plans-order.spec.ts`: T022, T034.
- `priv/gettext/*`: T006 only (all keys up front).

---

## Parallel Examples

### Foundational (after T002)

```text
T003 lib/fretmonk/plans/plan.ex     T004 lib/fretmonk/accounts/user.ex     T006 priv/gettext/*
T007 migration tests                T008 test/fretmonk/plans_test.exs (after T005)
```

### User Story 2 tests (after T018, T019)

```text
T015 move_test.exs    T016 concurrency_test.exs    T020 plans_live_test.exs
T021 practice_live_test.exs    T022 plans-order.spec.ts    T023 practice-plan-order.spec.ts
```

### User Story 3 tests (after T026)

```text
T027 progress_test.exs    T028 data_export_test.exs    T029 order_consumers_test.exs
```

---

## Implementation Strategy

### MVP first

Phase 1 → Phase 2 → Phase 3 (US1). The switcher alone removes the detour through `/plans` and works with name order, so it can ship before any ordering code.

### Incremental delivery

1. US1: switcher (read path only).
2. US2: move, Practice order, Practice link: completes the issue.
3. US3: Progress, export and default plan agree with the saved order.
4. US4: order invariants after activate, deactivate, rename, delete.
5. Polish, `mix precommit`, `scripts/check.sh fast`; CI runs the full browser suite once the `e2e` label is added.

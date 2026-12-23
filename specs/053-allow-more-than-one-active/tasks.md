---

description: "Task list for Allow More Than One Active Plan"
---

# Tasks: Allow More Than One Active Plan

**Input**: Design documents from `/specs/053-allow-more-than-one-active/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-14), data-model.md, contracts/ (`plans-activation.md`, `practice-protocol.md`, `ui-text.md`), quickstart.md

**Tests**: Requested. FR-027 requires ExUnit, Vitest and Playwright coverage, including the limit under concurrency, deactivate-then-reactivate restoring progress, and a 3 × 30-block session. Test tasks sit inside each story, after the code they cover (they may be written first).

**Organization**: Tasks are grouped by user story. Stories US1 and US2 are both P1; US1 needs only the foundational context API (not the Plans screen) because tests seed active plans through the context and the test-support seed.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1..US5, from spec.md
- `data-model.md` is the canonical source of field constraints; tasks cite it as `data-model.md Entity.field` instead of repeating the rule.

## Path Conventions

Phoenix monolith: `lib/fretmonk/` (contexts), `lib/fretmonk_web/` (LiveView, components, controllers), `assets/js/practice/` (TypeScript engine), `priv/repo/migrations/`, `priv/gettext/`, `test/`, `assets/test/`, `e2e/tests/`, `docs/system-design/`.

Browser tests: targeted runs only, `npm --prefix e2e run test:only -- <pattern>`. The final local gate (`scripts/check.sh fast`, everything except the browser suite) runs once, in the final phase; the full browser suite is left to CI.

---

## Phase 1: Setup

**Purpose**: confirm the working environment; no new project structure is needed.

- [X] T001 Verify the baseline: `docker compose up -d --wait db`, `mix setup`, `npm --prefix assets ci`, `npm --prefix e2e ci`, then `mix test test/fretmonk/plans_test.exs test/fretmonk/practice_test.exs` passes on the unchanged branch (see `specs/053-allow-more-than-one-active/quickstart.md` Prerequisites)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: schema, limits, the activation context API, plan order and shared test fixtures. Every story depends on these.

**⚠️ CRITICAL**: no user story work starts before this phase is done.

- [X] T002 Generate the migration with `mix ecto.gen.migration allow_multiple_active_plans` and fill `priv/repo/migrations/<ts>_allow_multiple_active_plans.exs` per data-model.md "Migration": drop the unique `plans_user_id_active_index` and recreate it as a non-unique partial index (`where: "active"`, same name); recreate `plan_changes_action_valid` with the latest action list from `priv/repo/migrations/20261212125053_add_publication_status.exs` plus `'deactivate'` (data-model.md `Change.action`); recreate `practice_sessions_block_count_range` and `practice_sessions_minutes_range` for data-model.md `CompletedSession.block_count` and `CompletedSession.minutes`; no backfill; guarded `down` that raises when a user has more than one active plan, a `deactivate` ledger row exists, or a session exceeds the old bounds (pattern: `priv/repo/migrations/20261209181257_support_multiple_plans.exs`)
- [X] T003 [P] Raise the Elixir limits in `lib/fretmonk/practice/fact.ex`: `@max_state_blocks` and `@max_session_blocks` to 90 (data-model.md `CompletedSession.block_count`, `DayState.blocks` snapshot size sent by device), and the total-minutes bound to 10,800 (data-model.md `CompletedSession.minutes`); per-block duration `5..120//5` unchanged (R-06)
- [X] T004 [P] Update the moduledoc of `lib/fretmonk/plans/plan.ex` to drop "at most one is active" and state up to 3 (data-model.md `Plan.active`)
- [X] T005 Add to `lib/fretmonk/plans.ex`: `@max_active_plans 3`, `plan_order_key/1` = `{NameKey.normalize(name), inserted_at, id}` reused by `list_plans/1` and `list_plan_rows/1` (they keep `not active` first), and `list_active_plans/1` and `active_count/1` (≤ 3, plan order) per `contracts/plans-activation.md` and R-03
- [X] T006 Rewrite `Plans.activate_plan/3` in `lib/fretmonk/plans.ex` (R-01, R-02): inside the existing `Fretmonk.Plans.Ledger` transaction (`lib/fretmonk/plans/ledger.ex`), no longer deactivate other plans; an already active target is a no-op success checked before the count; an inactive target with 3 active returns `{:limit, :active_plans}` which rolls back and is not recorded (data-model.md `Plan.active`; FR-003, FR-024a); `:gone` for missing or foreign plans
- [X] T007 Add `Plans.deactivate_plan/3` (ledger action `"deactivate"`, data-model.md `Change.action`) and its `replay/3` clause in `lib/fretmonk/plans.ex`; inactive target is a no-op success; owner-scoped `:gone` otherwise; and any `Ledger` action-list reference in `lib/fretmonk/plans/ledger.ex` / `lib/fretmonk/plans/change.ex` that needs `"deactivate"`
- [X] T008 Update `create_plan/3` (active only when no plan is active), `duplicate_plan/3`, `copy_ready_plan/4`, `copy_publication/4` (always inactive) and `delete_plan/3` (returns `was_active` and `active_left`, touches no other plan) in `lib/fretmonk/plans.ex` per `contracts/plans-activation.md`; remove `get_active_plan/1` and make `default_plan/1` return the first active plan in plan order, else the most recently updated (FR-022)
- [X] T009 Update `insert_seed_plan` in `lib/fretmonk_web/controllers/test_support_controller.ex`: seeding `active: true` no longer deactivates other plans and answers 422 when the user already has 3 active plans (R-01 "Test-support path")
- [X] T010 [P] Extend fixtures in `test/support/plans_fixtures.ex` and `test/support/practice_fixtures.ex` with helpers to create N active plans with blocks on a given weekday (up to 30 per plan) for later tests
- [X] T011 [P] Context tests for activation in `test/fretmonk/plans_test.exs` and `test/fretmonk/plans/management_test.exs`: activate leaves others unchanged; 4th activation returns `{:limit, :active_plans}` and is not recorded (same request id succeeds after deactivating one); activating an active plan at 3 is a no-op success; deactivate active/inactive; foreign/missing `:gone`; repeated request id replays with `duplicate: true`; create/duplicate/copy never change other plans; delete keeps others active; `default_plan/1` order; plan order ties
- [X] T012 [P] Concurrency test in `test/fretmonk/plans/concurrency_test.exs`: parallel activations from several tasks never leave more than 3 active plans and the loser gets the limit result (SC-004)
- [X] T013 [P] Migration test in `test/fretmonk/plans/migration_test.exs` (and `test/fretmonk/migrations_test.exs` if it enumerates migrations): index is non-unique, `deactivate` accepted by `plan_changes_action_valid`, `block_count` 90 and `minutes` 10,800 accepted and 91 / 10,801 rejected (data-model.md `CompletedSession.block_count`, `CompletedSession.minutes`), `down` guard raises with 2 active plans
- [X] T014 [P] Update `test/fretmonk/plans/constraints_test.exs` and `test/fretmonk/practice/constraints_test.exs` for the old 30-block / 3,600-minute expectations (data-model.md `CompletedSession.block_count`, `CompletedSession.minutes`)

**Checkpoint**: `mix test test/fretmonk/plans` passes; a user can hold up to 3 active plans through the context.

---

## Phase 3: User Story 1 - Keep several plans active and practice them as one session (Priority: P1) 🎯 MVP

**Goal**: Practice opens one combined session from every active plan, grouped under plan names; it saves, resumes after reload and completes as one history entry.

**Independent Test**: With two plans active and blocks today in both (seeded via the context/test-support), open Practice: both groups show in name order; complete a block, reload, it is still complete; complete the session: one history entry, no plan link.

### Server

- [X] T015 [US1] Replace `Plans.day_blocks/2` with `Plans.active_day_blocks/2` in `lib/fretmonk/plans.ex` returning `[%{plan_id, plan_name, blocks}]` for active plans with blocks that weekday, in plan order, blocks by `position` (R-04; one query joined to active plans); keep `practice_status/1` answering `:active` when at least one active plan exists
- [X] T016 [US1] Update `Practice.open/3` and `open_day/3` in `lib/fretmonk/practice.ex` (lines ~63-119) to flatten the groups: each block map gains `plan_id`, the reply gains `plans: [%{id, name}]`, `plan_id` is the single contributing plan or `nil` when several contribute, at most 90 blocks (data-model.md "Combined session" `blocks[]`, `plan_id`, `plans`); rest day only when no active plan has blocks (`contracts/practice-protocol.md`)
- [X] T017 [US1] Pass the new reply shape through `lib/fretmonk_web/live/practice_live.ex` (`load` / `load_day` replies include `plans` and per-block `plan_id`; `no_plan` and `empty` states unchanged)
- [X] T018 [US1] Update `Practice.record_fact/2` handling in `lib/fretmonk/practice.ex` so `session_completed` stores `plan_id` through the unchanged `own_plan_id/2` (owned plan stored, otherwise `NULL`), writes one `practice_sessions` row per fact within data-model.md `CompletedSession.block_count` / `CompletedSession.minutes` / `CompletedSession.plan_id`, and never rejects a fact because the active set changed (FR-021, R-07)

### Device (TypeScript)

- [X] T019 [P] [US1] Extend `assets/js/practice/session.ts`: `Session.plans: {id, name}[]`, `PracticeBlock.planId`, `createSession` consumes the reply's `plans` and per-block `plan_id`, completion facts carry `plan_id` = the plan shared by all counted blocks else `null`, day-state facts carry the single contributing plan or `null` (R-07, data-model.md "Day state" `DayState.plan_id`)
- [X] T020 [P] [US1] Update `assets/js/practice/variation_memory.ts` to key by the block's `planId` (R-11)
- [X] T021 [US1] Update `assets/js/practice/engine.ts`: reply types (`ServerBlock.plan_id`, `plans`), block facts send the block's plan, the summary-mark key uses `planId ?? plans.map(p => p.id).join("+")` (line ~173), day-state facts carry only the open session's blocks (≤ 90) (`contracts/practice-protocol.md` "Device behavior")
- [X] T022 [US1] Update `assets/js/practice/render.ts`: with 2+ contributing plans render one `<section>` per plan with an `aria-label` from `practice.group_label` and a level-3 heading using `textContent` for the plan name; with 1 plan render exactly as today; order numbers continuous across the session (R-11, SC-007); heading uses existing `--fm-*` tokens only
- [X] T023 [P] [US1] Add `practice.group_label` ("Blocks of %{name}" / "Blocos de %{name}") to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json` (`contracts/ui-text.md`)

### Tests

- [X] T024 [P] [US1] ExUnit in `test/fretmonk/practice_test.exs`: two active plans give groups in name order with per-block `plan_id` and `plans`; same exercise in two plans is two independent blocks; single plan reply unchanged apart from `plans`; `session_completed` for a combined session adds exactly one row with `plan_id` NULL, and one-plan sessions link that plan; 90-block state and 90-block completion accepted, 91 rejected (data-model.md `DayState.blocks`, `CompletedSession.block_count`)
- [X] T025 [P] [US1] ExUnit in `test/fretmonk_web/controllers/practice_fact_controller_test.exs`: facts for a plan that is no longer active are accepted; foreign `plan_id` stored as NULL; over-limit payloads answer the existing invalid errors
- [X] T026 [P] [US1] LiveView test in `test/fretmonk_web/live/practice_live_test.exs`: load reply for two active plans carries `plans`; no-plan and rest-day states
- [X] T027 [P] [US1] Vitest in `assets/test/practice_session.test.ts` and `assets/test/practice_engine.test.ts`: grouping with 2+ plans (and no heading with 1), per-block `planId`, completion `plan_id` rules, summary-mark key, variation memory key
- [X] T028 [P] [US1] Playwright `e2e/tests/practice-multi-plan.spec.ts` (new, group `practice`): two active plans show two named groups in order; complete a block, reload, progress persists; completing the session records one history entry; a 3 × 30 session (seed three active plans through the test-support seed) loads, saves, resumes and completes (SC-002)

**Checkpoint**: US1 works end to end with plans activated via context/seed. Run `mix test test/fretmonk/practice_test.exs test/fretmonk_web/live/practice_live_test.exs`, `npm --prefix assets test -- practice_engine practice_session`, `npm --prefix e2e run test:only -- practice-multi-plan`.

---

## Phase 4: User Story 2 - Activate and deactivate each plan independently (Priority: P1)

**Goal**: The Plans screen and plan header let the user activate and deactivate each plan on its own; a 4th is refused clearly.

**Independent Test**: On `/plans` activate three plans, try a 4th (limit notice), deactivate one, activate the 4th.

- [X] T029 [US2] In `lib/fretmonk_web/live/plans_live.ex`: keep `activate_plan`, add `deactivate_plan` event (new request id per click as today); on `{:limit, :active_plans}` show the `plans.error.active_limit` notice (count 3) and leave the list unchanged; success announces "Plan activated." / "Plan deactivated." through the existing status region; rows render `#plans-active-tag-<id>` on every active row, `#plans-activate-<id>` (inactive rows) or `#plans-deactivate-<id>` (active rows) with `aria-label` from `plan.activate_named` / `plan.deactivate_named` (replacing lines ~437-442), ≥ 44-point targets (R-09, `contracts/plans-activation.md`)
- [X] T030 [US2] In `lib/fretmonk_web/components/plan_components.ex` and `lib/fretmonk_web/live/plan_live.ex` (line ~247, `get_active_plan` call): header shows `#plan-active-state` ("Active"/"Inactive") and `#plan-activate` / `#plan-deactivate` with the same events and outcomes as `/plans`; use `Plans.default_plan/1` for the default plan (FR-022, FR-023)
- [X] T031 [US2] Add the activation msgids of `contracts/ui-text.md` ("New msgids": `plan.activate`, `plan.activate_named`, `plan.deactivate`, `plan.deactivate_named`, `plan.status.deactivated`, `plan.state.active`, `plan.state.inactive`, `plans.error.active_limit`) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`; retire `plan.make_active` and `plan.make_active_named` once unused
- [X] T032 [P] [US2] LiveView tests in `test/fretmonk_web/live/plans_live_test.exs`: activate two plans (both tagged "Active"), limit notice on the 4th with nothing changed, deactivate one, deactivate the only active plan leaves none active, foreign plan id gives the not-found notice, list order stays active-first then by name
- [X] T033 [P] [US2] LiveView tests in `test/fretmonk_web/live/plan_live_test.exs`: header state text, `#plan-activate`/`#plan-deactivate` outcomes, default plan is the first active in plan order
- [X] T034 [P] [US2] Playwright `e2e/tests/plans-multi-active.spec.ts` (new, group `plans`): activate three plans, 4th refused with the limit message, deactivate and activate the 4th; keyboard operation and accessible names; layout at 320 and 1440
- [X] T035 [P] [US2] Update `e2e/tests/plans-two-tabs.spec.ts` for the new rule: two tabs activating different plans at the same moment leave at most 3 active, one tab shows the limit message when the count would exceed it, no state lost (US2 scenario 5)

**Checkpoint**: US1 + US2 give the full flow from the browser. Run `mix test test/fretmonk_web/live/plans_live_test.exs test/fretmonk_web/live/plan_live_test.exs`, `npm --prefix e2e run test:only -- plans-multi-active plans-two-tabs`.

---

## Phase 5: User Story 3 - Rest days, day counts and the day picker cover every active plan (Priority: P2)

**Goal**: Rest-day detection and the picker's block counts span all active plans.

**Independent Test**: Plan A empty Wednesday, plan B 3 blocks Wednesday, both active: Wednesday is not a rest day and shows 3; deactivate B and it becomes a rest day.

- [X] T036 [US3] Rewrite `Plans.day_counts/1` in `lib/fretmonk/plans.ex` as a sum over active plans with one `GROUP BY day` query (data-model.md "Combined session"; FR-014) and confirm `Practice.open/3` / `open_day/3` (`lib/fretmonk/practice.ex`) use it for `day_counts` and for "practiced weekday" lookups
- [X] T037 [P] [US3] ExUnit in `test/fretmonk/plans_test.exs` and `test/fretmonk/practice_test.exs`: counts 3 + 4 = 7; day with blocks in one plan only is not a rest day and shows one group; neither plan has blocks gives `empty`; none active gives `no_plan`; deactivating the only plan with blocks turns the day into a rest day (SC-003, all 0..3 combinations covered by a table-driven test)
- [X] T038 [P] [US3] Playwright in `e2e/tests/practice-multi-plan.spec.ts`: day picker count is the total across active plans; rest-day state when no active plan has blocks (US3 scenarios)

**Checkpoint**: `mix test test/fretmonk/plans_test.exs test/fretmonk/practice_test.exs` passes.

---

## Phase 6: User Story 4 - Progress, history and saved state stay correct when plans change (Priority: P2)

**Goal**: Deactivating or reactivating a plan never loses saved block progress; Progress targets span all active plans.

**Independent Test**: Practice plan A's blocks, deactivate A, practice plan B and save, reactivate A, reopen Practice: A's progress is back.

- [X] T039 [US4] Change `Practice.upsert_state/3` in `lib/fretmonk/practice.ex` (lines ~342-378) so the conflict update sets `blocks = practice_day_states.blocks || EXCLUDED.blocks` (per-block merge) while keeping the `saved_at` guard; `counted_block_ids` untouched by state saves; `block_restarted` still resets its block and removes its id from `counted_block_ids`; no SQL size check on stored `DayState.blocks`; the saved `DayState.plan_id` is the single contributing plan or `NULL` as sent, still nilified on plan delete (R-05, FR-017, data-model.md "Day state")
- [X] T040 [US4] Update `Progress.plan_targets/2` in `lib/fretmonk/progress.ex` (lines ~312-326): select blocks of all active plans with plan name and `inserted_at`, per exercise keep the greatest `{day, position}`, ties broken by `Plans.plan_order_key/1` (R-08, FR-020); no active plan gives no targets
- [X] T041 [US4] Update `restore()` in `assets/js/practice/engine.ts` (lines ~574-602) to lay the newer snapshot's block entries over the older one's (`{...older.blocks, ...newer.blocks}`), focus and `saved_at` from the newer, then `mergeState` keeps only the session's current blocks; no IndexedDB version bump (R-05, R-13)
- [X] T042 [P] [US4] ExUnit in `test/fretmonk/practice_test.exs`: a save with fewer blocks keeps stored entries of absent blocks; stored map may exceed 90; older `saved_at` is ignored; restart resets only that block; deactivate A → save B → reactivate A → state still has A's entries (SC-005)
- [X] T043 [P] [US4] ExUnit in `test/fretmonk/progress_test.exs`: target from the last block in week order across plans; tie follows plan order; a combined session counts as one session (SC-006); inactive plans give no target; one-active-plan results unchanged (SC-007)
- [X] T044 [P] [US4] Vitest in `assets/test/practice_engine.test.ts`: restore overlays newer mirror over older server entries per block and drops blocks not in the session; deactivated plan's entries come back after reactivation
- [X] T045 [P] [US4] Playwright: update `e2e/tests/practice-plan-change.spec.ts` for the new behavior (open screen not rebuilt in place after a second tab changes the active set, change applies on next open, FR-016) and add the deactivate-practice-reactivate scenario to `e2e/tests/practice-multi-plan.spec.ts`
- [X] T046 [P] [US4] ExUnit in `test/fretmonk/plans/management_test.exs`: deleting or deactivating one of three active plans leaves the others active and history untouched, sessions of the deleted plan lose the plan link; an existing single-active-plan user is unchanged (FR-008, FR-009)

**Checkpoint**: `mix test test/fretmonk/practice_test.exs test/fretmonk/progress_test.exs`, `npm --prefix assets test -- practice_engine`, `npm --prefix e2e run test:only -- practice-multi-plan practice-plan-change`.

---

## Phase 7: User Story 5 - Screen text and data export are correct with zero, one and several active plans (Priority: P3)

**Goal**: Header, delete confirmation and copy dialog read correctly for 0, 1 and 2+ active plans in PT and EN; export reports every active plan.

**Independent Test**: Render each text with 0, 1, 2 active plans in both languages; export with 2 active plans lists exactly 2 as active.

- [X] T047 [US5] Header "Practice today" in `lib/fretmonk_web/components/plan_components.ex` and `lib/fretmonk_web/live/plan_live.ex` per the selection table in `contracts/ui-text.md` (0: `plan.practice_today_choose`, 1: unchanged texts, 2-3: `ngettext` `plan.practice_today_count`), always linking to `/practice` as `#practice-today`
- [X] T048 [US5] Delete confirmation in `lib/fretmonk_web/live/plans_live.ex`: `plan.delete.only_active_note` when the plan is the only active one, `plan.delete.other_active_note` when others stay active, none for inactive plans; the "no plan is active" notice only when the deleted plan was the last active one (replaces `plan.delete.active_note`)
- [X] T049 [US5] Gallery/community copy dialog: `lib/fretmonk_web/components/gallery_components.ex` (line ~748, `plan.copy.make_active` → `plan.copy.activate`, title "Activate “%{name}”?") and `activate_copy` in `lib/fretmonk_web/live/gallery_plan_live.ex`: `{:ok, _}` navigates to `/practice`; `{:limit, :active_plans}` closes the dialog, shows `plans.error.active_limit`, copy stays saved inactive (`#gallery-copy-question`, `#gallery-copy-yes` unchanged)
- [X] T050 [US5] Add the remaining msgids of `contracts/ui-text.md` (`plan.practice_today_count` plural, `plan.delete.only_active_note`, `plan.delete.other_active_note`, `plan.copy.activate`; change `plan.copy.activate_title`) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`; remove retired `plan.copy.make_active`, `plan.delete.active_note`; run `mix gettext.extract --merge` and confirm no stale or fuzzy entries
- [X] T051 [P] [US5] ExUnit in `test/fretmonk/data_export_test.exs`: user with N active plans (N 0..3) exports exactly N with `"active": true` (SC-009); `lib/fretmonk/data_export.ex` needs no code change unless the test shows otherwise
- [X] T052 [P] [US5] LiveView tests in `test/fretmonk_web/live/plan_live_test.exs` and `test/fretmonk_web/live/plans_live_test.exs`: header text for 0/1/2 active plans and delete notes (only / other / none), in `en` and `pt_BR` (all six combinations, SC-008)
- [X] T053 [P] [US5] LiveView tests in `test/fretmonk_web/live/gallery_plan_live_test.exs`: copy dialog text, activating adds to the active set without touching others, limit message and inactive copy with 3 active
- [X] T054 [P] [US5] Update Playwright expectations in `e2e/tests/plan-today.spec.ts`, `e2e/tests/plans-delete.spec.ts`, `e2e/tests/gallery-copy-flow.spec.ts`, `e2e/tests/gallery-community-copy.spec.ts` and `e2e/tests/data-export.spec.ts` for the new wording and multi-active behavior

**Checkpoint**: `mix test test/fretmonk_web/live test/fretmonk/data_export_test.exs` passes; targeted e2e: `npm --prefix e2e run test:only -- plan-today plans-delete gallery-copy-flow gallery-community-copy data-export`.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T055 [P] Update `docs/system-design/03-domain-components.md` (§23 plan list row: accent border and "Active" tag on every active row, Activate/Deactivate controls; §5 session block list: plan group headings) and the deviations of the My plans and Practice session rows in `docs/system-design/06-screens.md` (Principle VIII)
- [X] T056 [P] Confirm the superseded-010 note: add a pointer in `specs/010-multiple-plans/spec.md` (header note only) that FR-002, FR-004, FR-010, FR-012a, FR-012c, FR-012d and SC-006 are replaced by `specs/053-allow-more-than-one-active/spec.md`
- [X] T057 Check that no code still calls removed APIs: `rg "get_active_plan|Plans.day_blocks|make_active" lib test e2e assets/js` returns nothing; `lib/fretmonk/plans/ready_copy.ex` and `lib/fretmonk/publications/snapshot.ex` hits are local variable names only
- [X] T058 Run `npm --prefix e2e run check:groups -- --union` (no group over 400 tests; `e2e/groups.json` unchanged, R-14) and the targeted audits `npm --prefix e2e run test:only -- plans-a11y plan-a11y practice-a11y practice-performance practice-metronome-timing`
- [X] T059 Run `mix precommit` and fix every pending issue
- [X] T061 Final gate, once: `scripts/check.sh fast` (everything except the browser suite). Operator decision: the full browser suite is left to CI; do not run any browser group locally
  - Earlier attempts: `mix test` 2627 passed, 1 skipped; browser groups `gallery`, `community`, `plans`, `practice`, `a11y`, `shell`, `account`, `templates`, `exercises`, `diagrams` passed locally.
  - Final run: `scripts/check.sh fast` exited 0 (format, `--warnings-as-errors`, gettext check, `mix test`, `check:groups`, assets typecheck and Vitest 2081 passed). No browser group run in this session, by operator decision; CI runs the full browser suite.

### Pre-merge manual verification

Operator steps, not tasks: they need a person judging the running app, so they gate merging the pull request and are deliberately not checkboxes (constitution, Development Workflow). Do not re-add them as tasks, do not record a "pending" result, and do not raise `## NEEDS HUMAN` for them. The Playwright tasks T028, T034, T038, T045 and T054 already automate the quickstart scenarios.

- Optional smoke walkthrough of the quickstart scenarios 1-5 (`specs/053-allow-more-than-one-active/quickstart.md`) on the dev server (`mix phx.server`). Record the result, with any issue found, as a comment on the feature's pull request.
- Visual comparison at 1440 and 320 points of `/plans`, `/plan`, `/practice` (two plans, grouped) and the copy dialog against `docs/system-design/screens/{my-plans,plan,session,published-plan}.png` (plan.md Principle VII). Record the result, with browser, width and any deviation found, as a comment on the feature's pull request.

---

## Dependencies & Execution Order

### Phase dependencies

- Setup (T001) → Foundational (T002-T014) → user stories → Polish (T055-T061).
- Foundational is blocking: T002 (migration) before T006-T008, T011-T014; T003 before T018, T024; T005 before T006-T008 and T040; T006 before T007/T008 (same file, sequential).

### Story dependencies

- **US1 (P1)**: needs Foundational only. MVP.
- **US2 (P1)**: needs Foundational only; independent of US1 (screen-only). With US1 it completes the user flow.
- **US3 (P2)**: needs T015/T016 from US1 (builds on the same `active_day_blocks` and `open` code).
- **US4 (P2)**: needs T016 (US1) for the combined session; T039/T041 are independent of US2/US3.
- **US5 (P3)**: needs US2 (T029-T031 header and rows share files and msgids with T047-T050).

### Within a story

Server code before device code that consumes the reply (T015-T018 → T019-T022); catalogs before screens that render them in tests; tests after the code they cover, except where marked [P] and independent.

### Same-file conflicts (do not parallelize)

- `lib/fretmonk/plans.ex`: T005-T008, T015, T036 (sequential).
- `lib/fretmonk/practice.ex`: T016, T018, T036 check, T039 (sequential).
- `assets/js/practice/engine.ts`: T021, T041.
- `lib/fretmonk_web/live/plans_live.ex`: T029, T048. `lib/fretmonk_web/live/plan_live.ex` and `plan_components.ex`: T030, T047.
- `priv/gettext/*`: T031, T050.
- `e2e/tests/practice-multi-plan.spec.ts`: T028, T038, T045.

---

## Parallel Examples

### Foundational tests (after T008)

```text
T011 test/fretmonk/plans_test.exs + management_test.exs
T012 test/fretmonk/plans/concurrency_test.exs
T013 test/fretmonk/plans/migration_test.exs
T014 constraints tests
```

### User Story 1 device work (after T016)

```text
T019 assets/js/practice/session.ts
T020 assets/js/practice/variation_memory.ts
T023 assets/js/i18n/locales/{en-US,pt-BR}.json
```

### User Story 1 tests

```text
T024 practice_test.exs   T025 practice_fact_controller_test.exs   T026 practice_live_test.exs
T027 assets/test/*.test.ts   T028 e2e practice-multi-plan.spec.ts
```

---

## Implementation Strategy

### MVP first (US1)

1. T001, Foundational (T002-T014): data and activation API ready.
2. US1 (T015-T028): combined session works; plans can be activated through the context and seed for testing.
3. Stop and validate US1 independently, then add US2 so a user can reach the state from the UI (MVP for users is US1 + US2, both P1).

### Incremental delivery

US1 → US2 → US3 (counts and rest days) → US4 (merge and Progress) → US5 (wording, export) → Polish. Each story ends with a checkpoint that runs its targeted tests only; the final local gate (`scripts/check.sh fast`) runs once in T061; the full browser suite is left to CI.

### Notes

- Never run plain `npm --prefix e2e test -- <pattern>`; use `test:only`.
- Plan names are user text: escaped by HEEx on the server, `textContent` in the TypeScript renderer (Principle IV).
- All new strings come from catalogs in PT and EN (Principle V).
- Commit after each task or logical group.

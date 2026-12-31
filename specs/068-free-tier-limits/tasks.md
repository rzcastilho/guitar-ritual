---

description: "Task list for feature 068: Free limits that never delete anything"
---

# Tasks: Free limits that never delete anything

**Input**: Design documents from `/specs/068-free-tier-limits/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-15), data-model.md, contracts/contexts.md,
contracts/ui-limits.md, contracts/device-and-test-support.md, quickstart.md

**Tests**: Included. The constitution requires automated tests for server domain logic and the client
engine, and the quickstart lists the checks each story needs.

**Organization**: Tasks are grouped by user story so each can be implemented and tested on its own.
Every limit value is read from `Fretmonk.Entitlements`; no task adds a number, a migration or a
dependency (FR-004, data-model.md "No migration").

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: User story of spec.md (US1 … US6). Setup, Foundational and Polish tasks carry none
- Field citations name `data-model.md` and the exact `Entity.field`; the canonical constraint lives there

## Path Conventions

Phoenix monolith (plan.md "Source Code"): server in `lib/fretmonk/`, web in `lib/fretmonk_web/`, device
code in `assets/js/practice/`, device tests in `assets/test/`, ExUnit in `test/`, browser tests in
`e2e/tests/`, texts in `priv/gettext/` and `assets/js/i18n/locales/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Empty containers the later phases fill. No behavior yet.

- [X] T001 Create the Gettext domain `limits`: `priv/gettext/limits.pot` and `priv/gettext/{en,pt_BR}/LC_MESSAGES/limits.po` with the plural-forms headers of the existing `default.po` files
- [X] T002 [P] Create the empty module `FretmonkWeb.LimitComponents` (`use FretmonkWeb, :html`, moduledoc naming the Neutral "Limit" notice) in `lib/fretmonk_web/components/limit_components.ex` and import it in the `html_helpers` block of `lib/fretmonk_web.ex`
- [X] T003 [P] Add placeholder spec files with a single `describe` each, named so existing Playwright projects select them (R-14): `e2e/tests/exercises-free-limits.spec.ts`, `e2e/tests/plans-free-limits.spec.ts`, `e2e/tests/plans-free-read-only.spec.ts`, `e2e/tests/progress-free-history.spec.ts`, `e2e/tests/practice-free-takes.spec.ts`; confirm with `npm --prefix e2e run check:groups` that each lands in exactly one group and `e2e/groups.json` stays unchanged

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The one pure rule, the one notice component, the test seam and the shared test helpers.

**⚠️ CRITICAL**: No user story starts before this phase is done.

- [X] T004 Add `growth_allowed?(stored_count, new_count, limit)` to `lib/fretmonk/entitlements.ex` per contracts/contexts.md (`true` when `limit == :unlimited`, `new_count <= limit` or `new_count <= stored_count`); add no number
- [X] T005 [P] Unit-test `growth_allowed?/3` (unlimited, under, at, over-and-shrinking, over-and-growing, over-and-equal) in `test/fretmonk/entitlements_test.exs`
- [X] T006 [P] Extend the single-source scan in `test/fretmonk/entitlements_single_source_test.exs` to the new modules and `assets/js/practice/`: no literal `30`, `3`, `4` weeks or `1` take limit outside `lib/fretmonk/entitlements.ex` (FR-004, SC-010)
- [X] T007 Implement `<.limit_notice>` in `lib/fretmonk_web/components/limit_components.ex` per contracts/ui-limits.md: attrs `id`, `kind`, `limit`, `count`; Neutral notice markup with `role="alert"`, `tabindex="-1"`, notice icon via `<.icon>`, focus on appearance by the existing in-place-notice focus pattern; lead phrase, what-to-do line, "Pro raises this limit." line; no price, no purchase link; "delete N" = `count - limit + 1` (R-12)
- [X] T008 Add the read-only Tag function component `<.read_only_tag id=...>` (text from `limits.tag.read_only`) to `lib/fretmonk_web/components/limit_components.ex` per `02-components.md` §8 Tag
- [X] T009 Fill the `limits` catalog in `priv/gettext/en/LC_MESSAGES/limits.po` and `priv/gettext/pt_BR/LC_MESSAGES/limits.po` (and `limits.pot`) with every msgid of the contracts/ui-limits.md table, singular and plural, number interpolated as `%{count}`; run `mix gettext.extract --merge`
- [X] T010 [P] Component test for every `kind` in both locales in `test/fretmonk_web/components/limit_components_test.exs` (new): number present, a what-to-do line present, "Pro raises" line present, `role="alert"` present, no price or purchase element, singular and plural correct (FR-005, FR-020, SC-002)
- [X] T011 Add test-only routes `POST /__test__/tier`, `/__test__/seed/exercises`, `/__test__/seed/plans`, `/__test__/seed/clips`, `/__test__/seed/history` under the existing `/__test__` scope in `lib/fretmonk_web/router.ex`, and the actions in `lib/fretmonk_web/controllers/test_support_controller.ex` per contracts/device-and-test-support.md; `users.tier` is written only here (test-only exception, data-model.md `users.tier`); seeders that bypass limits read counts from `Entitlements`, no literal numbers
- [X] T012 [P] Controller test for the new test-support actions (tier switch, seeders produce the stated counts and increasing `updated_at`, routes absent when test support is off) in `test/fretmonk_web/controllers/test_support_controller_free_test.exs` (new)
- [X] T013 [P] Add shared ExUnit helpers `set_tier/2`, `seed_exercises/3`, `seed_plans/3` (reusing the pattern of `defp set_tier` in `test/fretmonk/plans_test.exs:83`) in `test/support/free_tier_helpers.ex` (new) for use by the new test files

**Checkpoint**: notice component, texts, growth rule and test seam exist; stories can start.

---

## Phase 3: User Story 1 - A limit explains itself and loses nothing (Priority: P1) 🎯 MVP

**Goal**: Every refusal for the exercise, plan, active-plan, clip and tablature limits states the limit,
what to do now and that Pro raises it, and keeps what the user typed.

**Independent Test**: Free account with 30 own exercises: submit the new-exercise form → notice with 30
and "delete 1", typed text kept; delete one exercise; the same submission succeeds without retyping.

### Tests for User Story 1

- [X] T014 [P] [US1] ExUnit for own-exercise limit: refused at 30 by every route (new, customize from team template), allowed at 29, not refused on Pro, concurrent creation of the 30th ends at 30 (`async: false`, two tasks), team templates and `source_key` rows not counted, in `test/fretmonk/exercises_free_limits_test.exs` (new) (FR-001, FR-021, SC-001; data-model.md `exercises.source_key`)
- [X] T015 [P] [US1] ExUnit that `{:limit, %{limit: n, count: c}}` is returned for create, duplicate, gallery copy of plans at 3 and that nothing is created, plus activate refused at 1 active with `{:limit, :active_plans}`, in `test/fretmonk/plans_test.exs` (FR-001, FR-002, SC-001; data-model.md `plans.active`)
- [X] T016 [P] [US1] LiveView tests in `test/fretmonk_web/live/exercise_editor_live_test.exs`: refused Save shows `#exercise-limit-notice` and the form keeps name and notes, resubmit after room succeeds, add-clip and add-tablature controls disabled with `#clips-limit-notice` / `#tablatures-limit-notice` at the limit, Pro shows none (FR-006, FR-019, SC-003)
- [X] T017 [P] [US1] LiveView tests in `test/fretmonk_web/live/plans_live_test.exs`: refused create/duplicate shows `#plans-limit-notice`, refused activate shows `#active-plans-limit-notice` with the deactivate hint, no flash used, Pro shows none

### Implementation for User Story 1

- [X] T018 [US1] Add `count_own_exercises/1` (`user_id = ^id and is_nil(source_key)`) to `lib/fretmonk/exercises.ex` (data-model.md `exercises.source_key`, `exercises.user_id`)
- [X] T019 [US1] Wrap `create_exercise/3` in `lib/fretmonk/exercises.ex` in `Repo.transaction` with `SELECT 1 FROM users WHERE id = $1 FOR UPDATE`, count own exercises, read `Entitlements.for_user_id/1` (data-model.md `users.tier`), refuse with `{:limit, :exercises, %{limit: n, count: c}}` when `Entitlements.at_limit?/2`; keep the customize-from-template route going through it (R-03)
- [X] T020 [US1] Change the plan refusals in `lib/fretmonk/plans.ex` (`create_plan/3`, `duplicate_plan/3`, `copy_ready_plan/4`, `copy_publication/4`, `check_plan_limit/1`) to return `{:limit, %{limit: n, count: c}}`; keep each all-or-nothing in its one transaction
- [X] T021 [US1] Handle `{:limit, :exercises, ...}` in `lib/fretmonk_web/live/exercise_editor_live.ex`: render `<.limit_notice kind={:exercises}>` next to Save, keep the submitted params in the form assign via `to_form/2` (R-12), apply the same for the customize-from-template path; update the template of the editor accordingly
- [X] T022 [US1] Disable the add-clip and add-tablature controls when `not Entitlements.growth_allowed?(...)`-style guard says the count is at the limit, and show `<.limit_notice kind={:clips | :tablatures}>` with the remove hint, in `lib/fretmonk_web/components/exercise_components.ex` and `lib/fretmonk_web/live/exercise_editor_live.ex` (data-model.md `exercises.tablatures`, `video_clips.exercise_id`)
- [X] T023 [US1] Replace the flash refusals in `lib/fretmonk_web/live/plans_live.ex` (around line 230) with `<.limit_notice kind={:plans | :active_plans}>` placed next to the refused action; update `lib/fretmonk_web/components/plan_components.ex` if the notice needs a slot
- [X] T024 [US1] Show the same `plans` notice on a refused gallery copy in `lib/fretmonk_web/live/gallery_plan_live.ex` for both `/gallery/plans/:key` and `/gallery/publications/:id`
- [X] T025 [P] [US1] Browser test in `e2e/tests/exercises-free-limits.spec.ts`: seed 30 exercises, set Free, submit the new form, assert notice, typed text kept, delete one, resubmit succeeds; assert 29 → 30th succeeds (US1 AC1, AC5)
- [X] T026 [P] [US1] Browser test in `e2e/tests/plans-free-limits.spec.ts`: 3 plans refuse a fourth by create, duplicate and gallery copy; second activation refused with the deactivate hint; Pro account shows no notice (US1 AC2, AC3)

**Checkpoint**: US1 works alone; this is the MVP slice.

---

## Phase 4: User Story 2 - A copied plan is always complete (Priority: P1)

**Goal**: A gallery copy arrives whole on Free, never counts toward the 30, and stays outside the count.

**Independent Test**: Free account with 30 own exercises and 2 plans copies a plan with an exercise of 5
clips and 2 tablatures: all arrive, own count stays 30, adding a clip there is refused.

### Tests for User Story 2

- [X] T027 [P] [US2] ExUnit in `test/fretmonk/plans/copy_ready_plan_test.exs`: on Free at 30 own exercises and 2 plans, copying a 12-exercise plan with 5 clips and 2 tablatures succeeds whole, `count_own_exercises/1` unchanged, editing the copied exercise keeps it outside the count (FR-007, FR-008, SC-007; data-model.md `exercises.source_key`)
- [X] T028 [P] [US2] ExUnit in `test/fretmonk/plans/concurrency_test.exs`: at 3 plans a copy is refused and nothing is partly created (all or nothing)
- [X] T029 [P] [US2] ExUnit in `test/fretmonk/exercises/exercise_test.exs`: `source_key`, `source_title`, `source_author` are not castable by `Exercise.changeset/3` (R-02; data-model.md `exercises.source_key`)

### Implementation for User Story 2

- [X] T030 [US2] Verify in `lib/fretmonk/plans.ex` `insert_copy/3` that copied clips, tablatures, scales, chords, regions, shapes and drawings are inserted without the per-exercise limits (it must bypass the changeset limit rule) and that `source_key` is set only there; fix and document the bypass if any limit applies (FR-007, R-02)
- [X] T031 [US2] Add a test-only duplicate check in `test/fretmonk/exercises_free_limits_test.exs`: an exercise created from a duplicate counts, carries all content including extras, and is refused at 30 (FR-008); if a duplicate-exercise function exists, route it through `Exercises.create_exercise/3` in `lib/fretmonk/exercises.ex`
- [X] T032 [P] [US2] Browser test in `e2e/tests/plans-free-limits.spec.ts`: Free account with 30 exercises copies a gallery plan; all exercises, clips and tablatures present and playable; adding a clip to a copied exercise above 3 is refused, removing one works (US2 AC1–AC3)

**Checkpoint**: US1 and US2 both work.

---

## Phase 5: User Story 3 - Moving from Pro to Free deletes nothing (Priority: P1)

**Goal**: Derived editable set, read-only items, and activation read through the tier, with nothing written
at a tier change.

**Independent Test**: Pro account with 12 plans (3 active) and 40 own exercises moved to Free: 3 plans and
30 exercises editable, rest read-only and still open/practice/delete-able, one plan effectively active, no
row deleted or changed.

### Tests for User Story 3

- [X] T033 [P] [US3] ExUnit in `test/fretmonk/free_read_only_test.exs` (new): editable set of 12 plans / 40 exercises is 3 / 30, ties follow `updated_at`, `inserted_at`, `id` descending (FR-009; data-model.md `exercises.updated_at`, `plans.updated_at`), deleting an editable item promotes the next read-only one (FR-012), at or under the limit everything is editable, copied exercises never read-only, Pro unchanged (R-15)
- [X] T034 [P] [US3] ExUnit in `test/fretmonk/free_read_only_test.exs` pinning that activate, deactivate, move, tempo log, block completion, session, recording and open do NOT change `plans.updated_at` / `exercises.updated_at` (R-06; data-model.md `plans.updated_at`, `exercises.updated_at`)
- [X] T035 [P] [US3] ExUnit in `test/fretmonk/free_read_only_test.exs`: read-only plan/exercise refuses rename, block ops, `update_exercise/4`, and the template refresh with `{:read_only, kind, %{limit: n}}`; accepts delete, activate, practice facts, publish and withdraw (FR-010)
- [X] T036 [P] [US3] ExUnit in `test/fretmonk/plans_test.exs`: effective active plans on Free with 3 stored-active are the first one in practice order, stored values untouched after the tier change, first activate/deactivate stores the seen activation (hidden plans set inactive, `order_position` nil), return to Pro restores the stored set when nothing changed on Free (FR-013, FR-016, SC-004, SC-006; data-model.md `plans.active`, `plans.order_position`, `users.custom_plan_order`)
- [X] T037 [P] [US3] ExUnit in `test/fretmonk/data_export_test.exs`: a Free account's export contains every item and the stored `active` values, as on Pro (FR-018)
- [X] T038 [P] [US3] LiveView tests in `test/fretmonk_web/live/plans_live_test.exs` and `test/fretmonk_web/live/plan_live_test.exs`: Tag on read-only plans only, effective active marks, read-only plan shows `#plan-read-only-notice` with rename and block editing absent and Practice, Activate, Publish, Delete present; Pro shows no Tag
- [X] T039 [P] [US3] LiveView tests in `test/fretmonk_web/live/exercises_live_test.exs` and `test/fretmonk_web/live/exercise_editor_live_test.exs`: Tag on read-only own exercises, read-only editor has disabled inputs, no Save, Delete present, `#exercise-read-only-notice` shown; copied exercise never marked

### Implementation for User Story 3

- [X] T040 [US3] Add `editable_plan_ids/1` and `read_only?/2` to `lib/fretmonk/plans.ex` (query `ORDER BY updated_at DESC, inserted_at DESC, id DESC LIMIT limit`; `:all` when unlimited or at/under the limit) per R-06 (data-model.md `plans.updated_at`)
- [X] T041 [US3] Add `editable_exercise_ids/1` and `read_only?/2` to `lib/fretmonk/exercises.ex` (own exercises only; copied exercises never read-only) per R-06 (data-model.md `exercises.source_key`, `exercises.updated_at`)
- [X] T042 [US3] Refuse read-only content writes inside the user-row lock in `lib/fretmonk/plans.ex`: `rename_plan/4` and block ops through `dispatch/2` / `with_request/4` return `{:read_only, :plan, %{limit: n}}`, not recorded in the ledger; leave `activate_plan/3`, `deactivate_plan/3`, `move_plan/4`, `delete_plan/3` and `Publications` unchanged (R-07)
- [X] T043 [US3] Refuse a read-only exercise in `update_exercise/4` of `lib/fretmonk/exercises.ex` before applying, returning `{:read_only, :exercise, %{limit: n}}`; leave `delete_exercise/2` unchanged (R-07)
- [X] T044 [US3] Apply the same read-only check to the "refresh own version from the team template" update in `lib/fretmonk/templates.ex` (around line 281)
- [X] T045 [US3] Make `Plans.list_active_plans/1` return the effective active plans (stored-active in `plan_sort_key/2` order cut to `Entitlements.limit(scope, :active_plans)`), add `effectively_active?/2`, and derive `active_count/1` and `plan_ranks/1` from it in `lib/fretmonk/plans.ex` (R-05; data-model.md `plans.active`)
- [X] T046 [US3] Make `activate_plan/3` and `deactivate_plan/3` in `lib/fretmonk/plans.ex` decide on the effective set and, on Free with hidden stored-active plans, first set those plans `active = false, order_position = nil` in the same ledger transaction per the data-model.md transition table (FR-013; data-model.md `plans.active`, `plans.order_position`)
- [X] T047 [US3] Move every reader of `plans.active` outside `Plans` to the effective set: `lib/fretmonk/progress.ex` (query near line 427), the practice "today" sources and the kept-week payload builder in `lib/fretmonk_web/live/practice_live.ex`, `lib/fretmonk_web/live/plans_live.ex` `active_note/2`, `lib/fretmonk_web/components/plan_components.ex`, `lib/fretmonk_web/live/plan_live.ex`; keep `lib/fretmonk/data_export.ex` on the stored value (grep `\.active` and `active:` to catch every reader)
- [X] T048 [US3] Mark read-only items in `lib/fretmonk_web/live/plans_live.ex` and `lib/fretmonk_web/components/plan_components.ex` with `<.read_only_tag>`, computing the editable ids once per `mount` / `handle_params` and re-deriving after a delete (FR-011, FR-012, R-11)
- [X] T049 [US3] Render the read-only Plan screen in `lib/fretmonk_web/live/plan_live.ex`: `<.limit_notice kind={:read_only_plan} id="plan-read-only-notice">` at the top, hide rename and block editing, keep Practice, Activate, Publish and Delete; handle `{:read_only, :plan, ...}` results from the server as the same notice
- [X] T050 [US3] Mark read-only own exercises in `lib/fretmonk_web/live/exercises_live.ex` and `lib/fretmonk_web/components/exercise_components.ex` with `<.read_only_tag>`
- [X] T051 [US3] Render the read-only exercise editor in `lib/fretmonk_web/live/exercise_editor_live.ex`: `<.limit_notice kind={:read_only_exercise} id="exercise-read-only-notice">` at the top, inputs disabled, no Save, Delete kept, every clip and tablature listed but not editable; handle `{:read_only, :exercise, ...}`
- [X] T052 [P] [US3] Browser test in `e2e/tests/plans-free-read-only.spec.ts`: seed 12 plans (3 active) and 40 exercises on Pro, set Free, assert 3 editable and 9 read-only plans with one active, read-only plan opens, practices, activates and deletes but refuses rename; then set Pro and assert the 3 plans active again and no Tag (US3 AC1–AC5, US6 AC1–AC2)
- [X] T053 [P] [US3] Browser test in `e2e/tests/exercises-free-limits.spec.ts`: 40 exercises on Free give 30 editable and 10 read-only, a read-only exercise opens disabled, deletes, and logs a tempo; deleting an editable one promotes the next (US3 AC3, AC6, AC7)

**Checkpoint**: US1–US3 work; nothing is deleted at a tier change.

---

## Phase 6: User Story 4 - Extras are kept, playable and removable but not growable (Priority: P2)

**Goal**: Clips, tablatures and kept takes above the Free limit stay; none can be added.

**Independent Test**: Free account with an exercise of 6 clips, 3 tablatures and 4 kept takes: all play;
a seventh clip is refused; removing down to 2 allows adding one; recording with a kept take is refused
before the microphone opens.

### Tests for User Story 4

- [X] T054 [P] [US4] ExUnit in `test/fretmonk/exercises/exercise_test.exs`: growth rule for clips, audio items and tablatures: an exercise with 6 clips saves a name edit, shrinks to 5, refuses 7, accepts add at 2, new exercise follows the plain limit; error keys `clip.error.limit`, `audio.error.limit`, `tablature.error.limit` with binding `count:` (FR-014; data-model.md `exercises.tablatures`, `video_clips.exercise_id`, `audio_items.exercise_id`)
- [X] T055 [P] [US4] Vitest in `assets/test/recorder_controller.test.ts` and `assets/test/recorder_store.test.ts`: with `maxKeptTakes = 1` and one kept take the recorder does not call `start()`, does not open the microphone, shows the notice and the take list; after a delete it starts; a started take is always kept; absent or invalid max means no limit (FR-015, FR-017, R-08)
- [X] T056 [P] [US4] Vitest in `assets/test/kept_week.test.ts` and `assets/test/kept_week_seal.test.ts`: the kept week stores `maxKeptTakes` (number or absent) and an offline start uses it; the next online mount replaces it (R-08)
- [X] T057 [P] [US4] LiveView test in `test/fretmonk_web/live/exercise_editor_live_test.exs`: an editable Free exercise with 6 clips and 3 tablatures lists and plays all, add controls disabled, remove works
- [X] T058 [P] [US4] LiveView test in `test/fretmonk_web/live/practice_live_test.exs`: the `PracticeEngine` element has `data-max-kept-takes` equal to `Entitlements.limit/2` on Free and no attribute on Pro

### Implementation for User Story 4

- [X] T059 [US4] Replace the `validate_max_length` calls for `:clips`, `:audio_items` and `:tablatures` in `lib/fretmonk/exercises/exercise.ex` with `Entitlements.growth_allowed?/3`, stored count from `changeset.data` (0 for a new exercise), same error keys and `count:` binding (R-04; data-model.md `exercises.tablatures`, `video_clips.exercise_id`, `audio_items.exercise_id`)
- [X] T060 [US4] Remove the `Enum.take(limit)` on load in `lib/fretmonk_web/live/exercise_editor_live.ex` so every existing clip, audio item and tablature is loaded, shown and editable on an editable exercise; make the add guards of T022 use `growth_allowed?/3` consistently
- [X] T061 [US4] Render `data-max-kept-takes` on the `PracticeEngine` hook element in `lib/fretmonk_web/live/practice_live.ex` (decimal integer ≥ 1, omitted when `:unlimited`) from `Entitlements.limit(scope, :kept_takes_per_exercise)` at mount, using the same pattern as `data-max-tablatures` in `lib/fretmonk_web/components/exercise_components.ex:867`
- [X] T062 [US4] Parse `data-max-kept-takes` once at mount into `maxKeptTakes` (`Infinity` when absent or invalid) in `assets/js/practice/recorder.ts` and `assets/js/practice/recorder_model.ts`; no numeric literal for the limit anywhere in `assets/js/practice/` (T006 scans it)
- [X] T063 [US4] Before `start()` in `assets/js/practice/recorder.ts`, read `recorder_store.list(ownerId, exerciseId)` (`assets/js/practice/recorder_store.ts`); when `kept.length >= maxKeptTakes`, do not start or open the microphone, show the notice with focus and the kept takes with their play and delete controls; never re-read the limit during a session, and never discard a started take
- [X] T064 [US4] Store `maxKeptTakes` with the kept week in `assets/js/practice/kept_week.ts` (and the server payload builder in `lib/fretmonk_web/live/practice_live.ex`) and use it for offline starts
- [X] T065 [P] [US4] Add the device texts `recorder.limit.kept_takes` (plural `{count}`), `recorder.limit.delete_to_record` and `recorder.limit.pro_raises` to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json`; run `npm --prefix assets test -- catalog` to confirm both locales stay in step
- [X] T066 [P] [US4] Browser test in `e2e/tests/practice-free-takes.spec.ts`: seed one kept take through the IndexedDB seam on Free, Record shows the notice before the microphone opens, deleting the take lets Record work, a seeded exercise with 4 takes plays all of them (US4 AC3, AC4)
- [X] T067 [P] [US4] Browser test in `e2e/tests/exercises-free-limits.spec.ts`: exercise with 6 clips and 3 tablatures on Free keeps all, refuses a seventh clip, removal down to 2 allows an add (US4 AC1, AC2)

**Checkpoint**: US1–US4 work.

---

## Phase 7: User Story 5 - Progress looks back 4 weeks, tempo stays all-time (Priority: P2)

**Goal**: Free sees the current week and the 3 before it; older weeks show the notice and are never
queried; tempo progress, streak and this week's totals stay all-time.

**Independent Test**: Free account with 10 weeks of history: current + 3 weeks open, the next one and a
`?week=` link to it show the history notice; per-exercise tempo rows still show all-time values.

### Tests for User Story 5

- [X] T068 [P] [US5] ExUnit in `test/fretmonk/progress_test.exs`: `history_floor/2` is the base Monday minus 21 days on Free and `nil` on Pro, `normalize_week/4` returns `:beyond_limit` below the floor, `streak/2`, `exercise_rows/1` and this week's totals unchanged on Free with 10 weeks of history (FR-003, SC-009)
- [X] T069 [P] [US5] LiveView tests in `test/fretmonk_web/live/progress_live_test.exs`: weeks 0–3 render data; week 4 and `?week=` older render `#progress-history-limit` and no week numbers; under 4 weeks of history no notice; Pro unchanged; back-to-Pro shows every week

### Implementation for User Story 5

- [X] T070 [US5] Add `history_floor/2` and `normalize_week/4` (returning `{monday, canonical?, :visible | :beyond_limit}`) to `lib/fretmonk/progress.ex` per R-09; `week_summary/2` must never be called for a `:beyond_limit` week
- [X] T071 [US5] Use the floor in `select_week/2` and `step_week/2` of `lib/fretmonk_web/live/progress_live.ex`: below the floor skip the week query and render `<.limit_notice kind={:history} id="progress-history-limit">` in place of the week's numbers (week title kept), keep the previous-week control enabled one step past the floor and no further; a `?week=` address older than the floor gives the same notice
- [X] T072 [US5] Render the limited-week state in `lib/fretmonk_web/components/progress_components.ex` (notice in place of stats, the `02-components.md` §10 "absent" stat state) without touching the all-time tempo section
- [X] T073 [P] [US5] Browser test in `e2e/tests/progress-free-history.spec.ts`: seed 10 weeks on Free, step back through the 4 visible weeks, assert the notice on the next, assert `/progress?week=<10 weeks ago>` shows the notice and no numbers, assert tempo rows keep all-time values, then set Pro and assert every week opens (US5 AC1–AC5)

**Checkpoint**: US1–US5 work.

---

## Phase 8: User Story 6 - Returning to Pro, or changing tier mid-session, is seamless (Priority: P2)

**Goal**: A round trip Pro → Free → Pro leaves everything identical; a tier change mid-session does not
affect the session.

**Independent Test**: Snapshot a Pro account, move to Free and back with no activation change, compare
identical; change the tier of an account during an open practice session and let the session finish.

### Tests for User Story 6

- [X] T074 [P] [US6] ExUnit in `test/fretmonk/free_read_only_test.exs`: snapshot of plans, exercises, clips, tablatures, `plans.active` and `plans.order_position` before and after Pro → Free → Pro is identical when nothing was activated on Free; when activation was changed on Free the stored activation applies (FR-016, SC-006; data-model.md `plans.active`, `plans.order_position`)
- [X] T075 [P] [US6] ExUnit in `test/fretmonk/practice_test.exs`: tempo log, block completion and session facts are accepted on read-only items and after a tier change inside a session (FR-010, FR-017, SC-008)
- [X] T076 [P] [US6] Browser test in `e2e/tests/practice-free-takes.spec.ts`: open a practice session on Pro, switch the tier to Free through `POST /__test__/tier`, finish the session; timer, blocks, recorder and recorded facts are unaffected, and the next mount shows the Free notice (US6 AC3, AC4)

### Implementation for User Story 6

- [X] T077 [US6] Confirm in `lib/fretmonk_web/live/practice_live.ex` that tier-dependent values (`data-max-kept-takes`, effective active plans) are read once at mount and no `handle_info`/`handle_event` re-reads them mid-session; fix any re-read found (FR-017)
- [X] T078 [US6] Guard the tier read failure path: when the tier cannot be read, `lib/fretmonk/entitlements.ex` callers keep the last known value or Pro default and invent no limit; add an ExUnit case in `test/fretmonk/entitlements_test.exs` for the spec's "tier cannot be read" edge case and for an offline device with no value (assets: absent attribute ⇒ no limit, covered by T055)

**Checkpoint**: all six stories work.

---

## Phase 9: Polish & Cross-Cutting Concerns

**Purpose**: Design system, audit, Pro-unchanged checks and the final gate.

- [X] T079 [P] Record the "Limit" use of the Neutral notice and the "Read-only" Tag use in `docs/system-design/02-components.md` §8, and add the deviation note for each touched row of `docs/system-design/06-screens.md` §2 (`/exercises`, `/exercises/:id`, `/plans`, `/plan`, `/gallery/plans/:key`, `/gallery/publications/:id`, `/practice`, `/progress`)
- [X] T080 [P] Extend the conformance audit with the limit and read-only states of every touched route: add `e2e/tests/design-conformance-free-limits.spec.ts` (brand, content width, no overflow, targets at 1440 and 320, light and dark) covering exercise list with Tag, editor with limit notice and read-only state, my plans with notices and Tags, read-only plan, gallery copy refusal, practice kept-takes notice and progress history notice; confirm its group with `npm --prefix e2e run check:groups`
- [X] T081 [P] Accessibility check in `test/fretmonk_web/components/limit_components_test.exs`: notice has `role="alert"`, `tabindex="-1"`, an icon and text (not color alone), and the refusing LiveViews push focus to it (Principle V)
- [X] T082 [P] Pro-unchanged regression: one ExUnit per rule running the same scenario on Pro and asserting no refusal, no Tag, no notice, in `test/fretmonk/exercises_free_limits_test.exs`, `test/fretmonk/free_read_only_test.exs` and `test/fretmonk_web/live/progress_live_test.exs` (FR-019, SC-011, R-15)
- [X] T083 Run `mix gettext.extract --merge` and confirm `priv/gettext/limits.pot` and both `limits.po` files have no missing or fuzzy entry
- [X] T084 Run the targeted ExUnit and Vitest checks of quickstart.md "Automated checks" rows 1–12 (`mix test` on the files named there, `npm --prefix assets test -- recorder`) and fix failures
- [X] T085 Run the targeted browser specs, never the full suite: `npm --prefix e2e run test:only -- exercises-free-limits`, `npm --prefix e2e run test:only -- plans-free-`, `npm --prefix e2e run test:only -- progress-free-history`, `npm --prefix e2e run test:only -- practice-free-takes`, `npm --prefix e2e run test:only -- design-conformance-free-limits`; then `npm --prefix e2e run test:only -- exercises-editor` and `npm --prefix e2e run test:only -- plans-` for the affected existing specs; then `npm --prefix e2e run check:groups -- --union`
- [X] T086 Run `mix precommit` and fix every pending issue
- [X] T087 Final gate: `scripts/check.sh fast`

---

## Dependencies & Execution Order

### Phase dependencies

- Setup (Phase 1) → Foundational (Phase 2) → user stories → Polish (Phase 9)
- Foundational blocks all stories: T004, T007–T009, T011 are used by every story
- Stories are ordered by shared files, not by logic: `lib/fretmonk/exercises.ex`,
  `lib/fretmonk/plans.ex`, `lib/fretmonk_web/live/exercise_editor_live.ex`,
  `lib/fretmonk_web/live/plans_live.ex` are touched by several stories, so run the stories in
  priority order in one branch

### User story dependencies

- **US1 (P1)**: after Foundational. Delivers `count_own_exercises/1`, the create-exercise lock and the
  notices in editors and plans
- **US2 (P1)**: after US1 (uses `count_own_exercises/1` and the plan `{:limit, ...}` shape and the
  gallery notice from T024). Mostly verification of arrival-whole
- **US3 (P1)**: after Foundational; independent of US2. Builds on the editor and plans screens touched
  by US1 (T048–T051 edit the same files as T021–T023)
- **US4 (P2)**: after US1 (T022 guards) and US3 (read-only editor, T051). Replaces the changeset rule
- **US5 (P2)**: after Foundational only; independent of US1–US4
- **US6 (P2)**: after US3 (effective activation) and US4 (`data-max-kept-takes`); mostly verification

### Within each story

- Tests are written first and must fail before the implementation tasks of the same story
- Context functions → LiveViews → components → browser spec
- Tasks touching the same file run in order (no `[P]`)

### Parallel opportunities

- Foundational: T005, T006, T010, T012, T013 run together once T004, T007–T009 and T011 exist
- US1 tests T014–T017 together; browser specs T025 and T026 together
- US2 tests T027–T029 together
- US3 tests T033–T039 together (T033–T035 share a file: write them in one pass, not in parallel)
- US4 tests T054–T058 together; T065 with T062–T064
- US5 can run in parallel with US3 and US4 by a second implementer (different files: `progress.ex`,
  `progress_live.ex`, `progress_components.ex`)
- Polish T079–T082 together

### Parallel example: User Story 1

```text
Task: "ExUnit for own-exercise limit in test/fretmonk/exercises_free_limits_test.exs"      (T014)
Task: "ExUnit for plan and active-plan refusals in test/fretmonk/plans_test.exs"           (T015)
Task: "LiveView tests in test/fretmonk_web/live/exercise_editor_live_test.exs"             (T016)
Task: "LiveView tests in test/fretmonk_web/live/plans_live_test.exs"                       (T017)
```

---

## Implementation Strategy

### MVP first (User Story 1)

1. Phases 1 and 2 (the rule, the notice, the texts and the test seam)
2. Phase 3 (US1): every refusal explains itself and keeps the typed content
3. Stop and validate with T025 and T026; US1 alone is a usable slice because Pro is unchanged and no
   account is on Free for the public yet (spec Assumptions)

### Incremental delivery

1. US1 → US2 → US3 land the three P1 promises (explain, copy whole, delete nothing)
2. US4 → US5 → US6 complete the per-exercise extras, Progress history and the round trip
3. Polish runs the conformance audit, the targeted specs and the final gate

Nothing here sells, moves an account between tiers or locks a tool Free lacks altogether; those belong to
features 002 to 005 of this wave (FR-023).

---

### Pre-merge manual verification

- Compare each touched screen state with its picture at 1440 points and check it at 320 points, in both
  themes: `exercise-list.png`, `exercise-editor.png`, `my-plans.png`, `plan.png`, `published-plan.png`,
  `session.png`, `progress.png` in `docs/system-design/screens/`. Record the result in the pull request
  description.
- Walk quickstart.md "Manual walk" steps 1–7 on a dev server with test support enabled and record the
  outcome in the pull request description.

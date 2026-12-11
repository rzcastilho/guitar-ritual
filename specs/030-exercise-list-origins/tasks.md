---

description: "Task list for Exercise List Origins"
---

# Tasks: Exercise List Origins

**Input**: `specs/030-exercise-list-origins/spec.md`, `plan.md`

**Tests**: Included (ExUnit and Playwright).

## Phase 1: Data

- [x] T001 Migration `priv/repo/migrations/20261211214052_add_template_id_to_exercises.exs` and
  the `template_id` and virtual `has_own_version` fields in `lib/fretmonk/exercises/exercise.ex`,
  with `Exercise.customized?/1`.
- [x] T002 `create_exercise/3` records a visible template; `list_library/2` gains `:origin`,
  `:ids` and `has_own_version`; `library_counts/2` follows `:q` and `:category`
  (`lib/fretmonk/exercises.ex`).
- [x] T003 Ready-made plan copies record `template_id` (`lib/fretmonk/plans.ex`).
- [x] T004 The editor passes the Customize source to `create_exercise/3`
  (`lib/fretmonk_web/live/exercise_editor_live.ex`).

## Phase 2: Screen (US1, US2, US3)

- [x] T005 [US1] `exercise_group/1`, `exercise_row/1` (leading dot, `h3` name, origin tag, origin
  words, shared duration formatter) and `origin_tag/1`; Delete is an outline button at rest
  (`lib/fretmonk_web/components/exercise_components.ex`).
- [x] T006 [US3] Origin filter, two streams, filtered counts, status line, "Clear filters", group
  empty states, own-version refresh after deleting a copy
  (`lib/fretmonk_web/live/exercises_live.ex`, `assets/js/exercise_list.ts`).
- [x] T007 Styles for groups, rows, tag, rectangular segmented control, search label, aligned
  columns and the "New exercise" gap (`assets/css/app.css`).
- [x] T008 Gettext keys in `priv/gettext` (en, pt_BR); superseded keys removed.
- [x] T009 Registry row and deviations in `docs/system-design/06-screens.md`.

## Phase 3: Tests

- [x] T010 ExUnit: context (`test/fretmonk/exercises_test.exs`, `plans/copy_ready_plan_test.exs`),
  components, list and editor LiveViews, plan library, catalogs.
- [x] T011 Playwright: `e2e/tests/templates-origin.spec.ts` (groups, tags, own-version note,
  filter in the address, Back to list, Clear filters, column alignment, outline Delete, dot
  centring, layout at 320, 375 and 1440); existing list, delete, a11y, template and gallery specs
  updated.

### Pre-merge manual verification

- Compare `/exercises` with `exercise-list.png` at 1440 points in the dark theme, and check it at
  375 and 320 points and in the light theme. Record the result in the PR.
- Tick the section F items of #59 once this ships.

---

description: "Task list for Material Support in Templates (033)"
---

# Tasks: Material Support in Templates

**Input**: Design documents from `/specs/033-add-material-support-to-templates/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/team-api-material.md, contracts/ui-material-views.md, quickstart.md

**Tests**: Requested by plan.md (R-11) and the constitution (server logic in ExUnit, hooks in Vitest, flows in Playwright). Test tasks are included and come before the implementation they cover.

**Organization**: Tasks are grouped by user story. No migration is needed (data-model.md).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US5, from spec.md
- Constrained fields are cited as `data-model.md` + `Entity.field`; the canonical rule lives there and is not restated.

## Path Conventions

Single Phoenix app: `lib/fretmonk/`, `lib/fretmonk_web/`, `lib/mix/tasks/`, `assets/js/`, `test/`, `assets/test/`, `e2e/tests/`.

---

## Phase 1: Setup

**Purpose**: Shared fixtures used by every story's tests.

- [X] T001 Add material fixture helpers (valid clip, audio item, tablature, fretboard from the fretboard editor, full template item with all five fields, 200-template SC-006 batch builder) in `test/support/template_material_fixtures.ex`
- [X] T002 [P] Add material fixtures (full item, clip/audio/tab/diagram builders) to `e2e/support/templates.ts`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Pieces both validation, storage and change detection depend on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Extend `Exercise.template_changeset/2` in `lib/fretmonk/exercises/exercise.ex` to cast `tuning`, `tab_signature`, `tab_measures`, `fretboard` and `put_embed` `tab_notes`, per `data-model.md` `Template exercise.tuning`, `Template exercise.tab_signature`, `Template exercise.tab_measures`, `Template exercise.tab_notes`, `Template exercise.fretboard`
- [X] T004 [P] Create pure module `Fretmonk.Templates.Material` (`from_exercise/1`, `from_input/1`, normalized comparable value with sorted tab notes and ordered clips/audio) in `lib/fretmonk/templates/material.ex`, shape per `data-model.md` § 5
- [X] T005 [P] Unit tests for `Material` (normalization: YouTube link forms, name trimming, note order; list order significant) in `test/fretmonk/templates/material_test.exs`

**Checkpoint**: Foundation ready.

---

## Phase 3: User Story 1 - Team publishes templates with material (Priority: P1) 🎯 MVP

**Goal**: Team pushes (templates-only and combined content) accept, validate and store clips, audio items, tablature, fretboard and tuning with full replacement.

**Independent Test**: Push a template with all material, read it back; push invalid material, see every error and no writes.

### Tests for User Story 1

- [X] T006 [P] [US1] `MaterialInput` tests: every code and field path of `data-model.md` § 8, three-error scenario (21 clips + `end_after_start` + 17 measures), `"90"`/`"1:30"` → `time_invalid`, `"blank"` tablature → `tablature_invalid`, messages never echo values, in `test/fretmonk/templates/material_input_test.exs`
- [X] T007 [P] [US1] Template store tests: insert and update write tuning/tab/diagram/clips/audio; absent, `null` and `[]` remove material; absent tuning stores `standard`; invalid batch writes nothing, in `test/fretmonk/templates_test.exs`
- [X] T008 [P] [US1] Combined push parity tests (same validation, errors carry `section: "templates"`) in `test/fretmonk/team_content_test.exs`
- [X] T009 [P] [US1] Controller tests for the 422 body shape with material errors and the 413 JSON body (`body_too_large`, `limit_bytes`) in `test/fretmonk_web/controllers/team_template_controller_test.exs` and `test/fretmonk_web/controllers/team_content_controller_test.exs`
- [X] T010 [P] [US1] SC-006 size test: 200 templates with 2 clips, 2 audio items (~100-char links), 64-note tablature and diagram encode under 1 000 000 bytes and apply, in `test/fretmonk/templates_test.exs`

### Implementation for User Story 1

- [X] T011 [US1] Create `Fretmonk.Templates.MaterialInput` (JSON-shape checks, then reuse of `YouTubeLink`, `VideoClip.changeset/3`, `AudioLink`, `AudioItem.changeset/3`, `Tablature.decode/1`, `Fretboard.decode/1` + `normalize/1`; map changeset keys to API codes; first 20 entries still checked) in `lib/fretmonk/templates/material_input.ex`. Fields and rules: `data-model.md` `Clip.video_id`, `Clip.start_seconds`, `Clip.end_seconds`, `Clip.name`, `Clip.loop`, `Audio item.url`, `Audio item.kind`, `Audio item.start_seconds`, `Audio item.end_seconds`, `Audio item.name`, `Audio item.loop`, `Template exercise.tuning`, `Template exercise.tab_measures`, `Template exercise.tab_signature`, `Template exercise.tab_notes`, `Template exercise.fretboard`; limits of 20 entries per `data-model.md` § 2–3 (`Clip.position`)
- [X] T012 [US1] Wire `Templates.Input` in `lib/fretmonk/templates/input.ex`: extend `@item_fields` with `clips audio_items tablature fretboard tuning`, call `MaterialInput`, emit errors with `key/index/field/code/message` and the fixed messages of contracts/team-api-material.md § 2 (depends on T011)
- [X] T013 [US1] In `lib/fretmonk/templates.ex` write material in `apply_item/3`: use the extended `template_changeset/2`, add `replace_material/2` (delete + `insert_all` clips and audio with `position` = list index, `Clip.position`/`Audio item.position`), insert path too, preload `[:texts, :clips, :audio_items]` in `lock_existing/1` (depends on T003, T012)
- [X] T014 [P] [US1] `ErrorJSON` clause for `"413.json"` / `Plug.Parsers.RequestTooLargeError` returning `{error, limit_bytes, message}` per contracts/team-api-material.md § 4, in `lib/fretmonk_web/controllers/error_json.ex`
- [X] T015 [P] [US1] Make `mix templates.push` and `mix content.push` send `accept: application/json`, print the `message` of a non-200 answer and `Mix.raise` (non-zero exit), in `lib/mix/tasks/templates.push.ex` and `lib/mix/tasks/content.push.ex`
- [X] T016 [P] [US1] Mix task tests with `Req.Test` stub (413 message printed, non-zero exit, body sent unchanged; 200/422 output unchanged) in `test/mix/tasks/templates_push_test.exs` and `test/mix/tasks/content_push_test.exs`

**Checkpoint**: US1 independently testable — material stored and validated through both endpoints.

---

## Phase 4: User Story 2 - Material-only changes are detected (Priority: P1)

**Goal**: Change detection includes normalized material.

**Independent Test**: Change one clip's end → `updated` + record; identical push → `unchanged`.

### Tests for User Story 2

- [X] T017 [P] [US2] Change-detection tests: material-only diff → `updated` with one `update` record; identical → `unchanged`, no record; clip reorder → `updated`; other YouTube link form, padded name, tab notes reordered → `unchanged`, in `test/fretmonk/templates_test.exs`
- [X] T018 [P] [US2] Same checks through `PUT /team/content` in `test/fretmonk/team_content_test.exs`

### Implementation for User Story 2

- [X] T019 [US2] Extend `Templates.unchanged?/2` to also require `Material.from_exercise/1 == Material.from_input/1` in `lib/fretmonk/templates.ex`; a material-only change writes one `update` change record (`template_changes` unchanged) (depends on T004, T013)

**Checkpoint**: US1 + US2 complete.

---

## Phase 5: User Story 3 - Users get the material when they copy (Priority: P2)

**Goal**: Plan copy and Customize carry material; later template updates leave copies untouched; direct template blocks show current material.

**Independent Test**: Copy a plan built from material templates; open exercises and see material, editable.

### Tests for User Story 3

- [X] T020 [P] [US3] Plan copy with material (clips, audio, tuning, tab, diagram copied), copies unchanged after a later template push, direct template block payload shows updated material and tab only when it has notes, in `test/fretmonk/plans_test.exs`
- [X] T021 [P] [US3] Customize LiveView test: `/exercises/new?template=` draft holds clips, audio, tuning, tablature, diagram; Save stores them with `template_id`; Cancel stores nothing, in `test/fretmonk_web/live/exercise_editor_live_test.exs`

### Implementation for User Story 3

- [X] T022 [P] [US3] Add `Exercises.get_visible_template_with_material/2` (preload `clips`, `audio_items`) in `lib/fretmonk/exercises.ex`
- [X] T023 [US3] Customize prefill: `template_values/1` takes `tuning`, `tab_signature`, `tab_measures`, `tab_notes`, `fretboard`; `load_new/2` uses `draft_clips/1` and `draft_audio/1` of the template, in `lib/fretmonk_web/live/exercise_editor_live.ex` (depends on T022)
- [X] T024 [P] [US3] Update stale comment "Templates have no clips today" in `copy_clips` in `lib/fretmonk/plans.ex` (no logic change)

**Checkpoint**: US3 complete.

---

## Phase 6: User Story 4 - Material is visible where templates are shown (Priority: P2)

**Goal**: Library template view and gallery exercise view show material read-only; practice of direct template blocks verified.

**Independent Test**: Open both views for a template with material and one without.

### Tests for User Story 4

- [X] T025 [P] [US4] Vitest for `MaterialView` hook (renders tab session and diagram, catches render error and shows `material.unavailable`) in `assets/test/material_view.test.ts`
- [X] T026 [P] [US4] LiveView tests for ids `#template-material`, `#template-clip-list`, `#template-audio-list`, `#template-tablature`, `#template-fretboard`, absence of the section and of edit/remove controls for a template without material, in `test/fretmonk_web/live/exercise_live_test.exs` (library template view) and `test/fretmonk_web/live/gallery_exercise_live_test.exs`
- [X] T027 [P] [US4] `Gallery.get_plan_exercise/3` test: returns tuning, tab, diagram, clips, audio with no N+1 (two grouped queries) in `test/fretmonk/gallery_test.exs`

### Implementation for User Story 4

- [X] T028 [P] [US4] Create external hook `MaterialView` (`renderReadOnly(tab, "session")`, `renderSession(config, tuning)`, error line from catalog) in `assets/js/material_view.ts` and register it in `assets/js/app.ts`
- [X] T029 [P] [US4] Add `read_only` attr to `clip_row/1` and `audio_row/1` and create `material_view/1` per contracts/ui-material-views.md § 1, then use it in `template_view/1`, in `lib/fretmonk_web/components/exercise_components.ex` (depends on T028)
- [X] T030 [P] [US4] `Exercises.get_library_item/2` preloads `clips` and `audio_items`; pass tuning/tab/diagram payloads (`Tablature.to_payload/1`, `Fretboard.to_payload/2`) in `lib/fretmonk/exercises.ex`
- [X] T031 [US4] `Gallery.get_plan_exercise/3` returns tuning, tab, diagram, clips, audio via two grouped queries in `lib/fretmonk/gallery.ex`
- [X] T032 [US4] Use `material_view/1` as a full-width card in `exercise_view/1` in `lib/fretmonk_web/components/gallery_components.ex` (depends on T029, T031)
- [X] T033 [P] [US4] Read-only row and material card styles from tokens only in `assets/css/app.css`
- [X] T034 [P] [US4] Add catalog keys `exercise.template.material_heading`, `material.loop_on`, `material.unavailable` in `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`, and `material.unavailable` in the client locales under `assets/js/i18n/locales/`
- [X] T035 [P] [US4] Document the read-only row variant in `docs/system-design/03-domain-components.md` § 15 and the two compositions in `docs/system-design/06-screens.md` § 8
- [X] T036 [US4] Playwright `e2e/tests/templates-material.spec.ts`: library view, gallery exercise, practice of a block pointing at a template (clips, audio, tab, diagram; offline continues), Customize then Save; and a11y/layout at 320–1440; in `e2e/tests/gallery-conformance-audit.spec.ts`, before the visits, load (via `loadTemplates` in `e2e/support/templates.ts`) a template with a clip, an audio item, a tablature and a diagram that the `pentatonic-starter` plan uses, open `/gallery/plans/:key/exercises/:template_key` for that template, and add the library template view of that template (`/exercises/:id` of the library item) as an audited visit next to the own exercise, so both changed routes are audited with material present (depends on T029–T034)

**Checkpoint**: US4 complete.

---

## Phase 7: User Story 5 - Team tooling and docs describe the new fields (Priority: P3)

**Goal**: Starter data and guide use and document the fields.

**Independent Test**: Push starter data: ≥ 1 template stored with tablature and diagram; guide lists fields, limits, codes, replacement rule, body limit, example.

### Tests for User Story 5

- [X] T037 [P] [US5] Test that the starter file `priv/content/templates.json` validates and stores ≥ 1 template with tablature and diagram and no clip/audio link, in `test/fretmonk/templates_test.exs`

### Implementation for User Story 5

- [X] T038 [US5] Add tuning, diagram and tablature to `major-scale-caged-shapes` and a 1-measure 1-2-3-4 tablature to `chromatic-1-2-3-4` in `priv/content/templates.json`, values obeying `data-model.md` `Template exercise.tab_measures`, `Template exercise.tab_notes`, `Template exercise.fretboard`
- [X] T039 [P] [US5] Add "Material" section to `docs/operations/team-content.md`: field table, limits, error codes, full-replacement rule, 1 MB / 413 body limit, `curl` with `-H "accept: application/json"`, full example with clip, audio item, tablature, diagram

**Checkpoint**: All stories complete.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T040 Run `mix precommit` and fix every pending issue
- [X] T041 Run the quickstart.md validation (automated checks and manual push table)
- [X] T042 Run `cd assets && npm test` and `cd e2e && npx playwright test templates-material gallery-conformance-audit`

---

## Dependencies & Execution Order

- Setup → Foundational → stories. US1 and US2 (P1) first; US2 depends on US1's T013 (and T004).
- US3 depends on US1 for pushing material fixtures; US4 depends on US1 for data; US3 and US4 are otherwise independent (T022 and T030 both edit `lib/fretmonk/exercises.ex` — do sequentially).
- US5 depends on US1 (starter data must validate); T039 can run any time after contracts exist.
- Polish last.
- Same-file serialization: `lib/fretmonk/templates.ex` (T013 → T019); `test/fretmonk/templates_test.exs` (T007, T010, T017, T037 — sequential); `test/fretmonk/team_content_test.exs` (T008, T018).

## Parallel Examples

- US1 tests: T006, T007, T008, T009 (T010 after T007 in the same file) together; T014, T015, T016 together while T011–T013 proceed.
- US4: T028, T030, T033, T034, T035 together; then T029, T031 → T032.

## Implementation Strategy

- **MVP**: Phases 1–3 (US1) — material pushed, validated, stored; then US2 to make re-pushes trustworthy.
- Incremental: US3 (copy/Customize) → US4 (views) → US5 (docs, starter data) → Polish. Validate each checkpoint before continuing.

### Pre-merge manual verification

- Compare `/exercises/:id` (template with material) and `/gallery/plans/:key/exercises/:template_key` with `exercise-editor.png` and `06-screens.md` § 8 at 1440 and 320 points wide, both themes.
- Play one real YouTube clip and one real `https` audio item from a template block in practice on a real device; confirm start/stop/loop behave as for an own exercise.

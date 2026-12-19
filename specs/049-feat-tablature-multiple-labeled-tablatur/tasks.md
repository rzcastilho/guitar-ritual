---

description: "Task list for multiple labeled tablatures per exercise"
---

# Tasks: Multiple Labeled Tablatures per Exercise

**Input**: Design documents from `specs/049-feat-tablature-multiple-labeled-tablatur/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-13), data-model.md, contracts/ (editor-form, practice-payload, sharing-formats, ui-tablature-variations), quickstart.md

**Tests**: Included. The constitution requires automated tests for server domain logic and for the practice engine, and the plan lists them (R-13). Browser runs are targeted only (`npm --prefix e2e run test:only -- <pattern>`). The full suite runs once, in the final gate (T071).

**Organization**: Tasks are grouped by user story. The column swap (`tab_*` to `tablatures`) breaks every reader of the old columns at once, so the data layer and the list-aware server ports live in Phase 2. Each story then adds its tests, its client work and its browser checks.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: US1 to US5, from spec.md
- Field citations point at `data-model.md` and its exact `Entity.field`. Constraints are not restated; a task states only what it adds to the canonical rule.

## Path Conventions

Existing Phoenix monolith, repository root: `lib/fretmonk/`, `lib/fretmonk_web/`, `assets/js/`, `assets/css/`, `priv/`, `test/`, `assets/test/`, `e2e/`, `docs/system-design/`. New files: `lib/fretmonk/exercises/tab_variation.ex`, `assets/js/tablature/variations.ts`, `assets/js/tablature/switcher.ts`, `assets/js/practice/variation_memory.ts`, the migration, `e2e/tests/tablature-variations.spec.ts`, and their tests.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: The migration file and a green baseline for the 021 tests that this feature must keep passing.

- [X] T001 Generate the migration with `mix ecto.gen.migration replace_tab_columns_with_tablatures` (creates `priv/repo/migrations/<ts>_replace_tab_columns_with_tablatures.exs`; the body is written in T004).
- [X] T002 [P] Record the baseline: run `mix test test/fretmonk/exercises/tablature_test.exs test/fretmonk/exercises_test.exs` and `npm --prefix assets test -- tablature_editor tablature_model tablature_staff practice_material` and confirm they pass before any edit. Do not change files.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Replace `tab_signature`, `tab_measures`, `tab_notes` with `exercises.tablatures`, add the list rules, and port every server reader and writer to the list. After this phase the server works with one or many tablatures, `mix test` is green, and every existing exercise has exactly one unlabeled tablature.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

### Rules first (tests)

- [X] T003 [P] Extend `test/fretmonk/exercises/tablature_test.exs` with the list rules L1–L7 of `data-model.md` § 3, each as a refusal of the whole value naming the tablature: wrong shape, 0 and 9 tablatures, one invalid 021 tablature among valid ones, `tempo_hint` 39, 241, `1.5` and `"90"` refused with 40 and 240 accepted (`data-model.md` `TabVariation.tempo_hint`), a 41-code-point label refused with 40 accepted (`TabVariation.label`), an empty label with two tablatures, a space-only label counted as empty, a duplicate label ignoring case and surrounding spaces. Also cover trimming on store, an empty label stored as `nil` with one tablature, `default_label/2` (lowest free N, pt-BR "Variação N") and `has_notes?/1` on a list (visible or hidden notes).

### Data layer

- [X] T004 Write the reversible migration body in `priv/repo/migrations/<ts>_replace_tab_columns_with_tablatures.exs` following `data-model.md` § 4 exactly: add `exercises.tablatures`, backfill one element per row from the old columns (label and tempo hint null, notes copied unchanged), set NOT NULL and the one-blank-tablature default, add `exercises_tablatures_shape` (`Exercise.tablatures` length 1–8, at most 1536 notes per element), drop the three old check constraints and columns. `down` restores the columns from `tablatures->0` with the 021 defaults and constraints. Run `mix ecto.migrate` and `mix ecto.rollback --step 1` then `mix ecto.migrate` to confirm both directions.
- [X] T005 [P] Create `lib/fretmonk/exercises/tab_variation.ex`: embedded schema (`@primary_key false`) with `TabVariation.label`, `TabVariation.signature`, `TabVariation.measures`, `TabVariation.tempo_hint` and `embeds_many :notes, TabNote` (`TabVariation.notes`) per `data-model.md` § 2. Keep `tab_note.ex` unchanged.
- [X] T006 Add the list rules to `lib/fretmonk/exercises/tablature.ex` per `data-model.md` § 3 (L1–L7, first failure wins, error keys and `name` interpolation as listed there): `decode_list/1`, `default_label/2`, `has_notes?/1` for a list, and `to_payload/1` returning `{tuning, tablatures}` per `contracts/editor-form.md` § 4. Make T003 pass. Labels are stored trimmed and an empty label becomes `nil`.
- [X] T007 Update `lib/fretmonk/exercises/exercise.ex`: remove the `tab_signature`, `tab_measures` fields and `embeds_many :tab_notes`; add `embeds_many :tablatures, TabVariation, on_replace: :delete` (`Exercise.tablatures`); redefine the virtual `Exercise.has_tablature`; keep `tuning`. Add `put_tablatures/2` that runs `Tablature.decode_list/1` and puts one error `{:tablatures, {key, name: name}}` on failure (absent param leaves the stored value untouched, `contracts/editor-form.md` § 3). Map the `exercises_tablatures_shape` constraint to `"tablature.error.limit"`. Replace `put_template_tab_notes/2` in `template_changeset/2` with `:tablatures` from validated team input.

### Server ports (each keeps current behavior for one tablature and carries the whole list)

- [X] T008 [P] Update `lib/fretmonk/exercises.ex`: one `has_tablature` SQL helper using `jsonb_path_exists(tablatures, '$[*].notes[0]')` (`data-model.md` `Exercise.has_tablature`) used by the library list and every other caller; `material_payloads/1` returns `tablatures` (`nil` when no tablature has a note, blank variations kept otherwise, `contracts/practice-payload.md` § 2).
- [X] T009 [P] Update `lib/fretmonk/plans.ex`: the practice block payload carries `tuning` and `tablatures` per `contracts/practice-payload.md` § 1; every copy path (plan copy, template copy) writes the source `Exercise.tablatures` list whole and independent (FR-016).
- [X] T010 [P] Update `lib/fretmonk/gallery.ex`: copy and detail reads use `tablatures` and the shared `has_tablature` helper; the gallery copy carries every tablature with label, order, tempo hint and content.
- [X] T011 [P] Update `lib/fretmonk/publications/snapshot.ex` per `contracts/sharing-formats.md` § 1: write the legacy keys for exactly one tablature with `TabVariation.label` nil and `TabVariation.tempo_hint` nil, otherwise `"tablatures"` without legacy keys; add the normalizing reader used by `template/1` and `detail_exercise/1`; `@version` stays 1.
- [X] T012 [P] Update the template modules `lib/fretmonk/templates/material_input.ex`, `lib/fretmonk/templates/material.ex`, `lib/fretmonk/templates/input.ex` and `lib/fretmonk/templates.ex` per `data-model.md` § 6 and `contracts/sharing-formats.md` § 2: accept `tablatures` or the legacy `tablature` (read as one unlabeled tablature), refuse both together with `tablature_conflict`, validate with the § 3 list rules and the problem codes of the contract (each names the item key and the tablature), compare tablatures as an ordered list, upsert the list.
- [X] T013 [P] Update `lib/fretmonk/data_export.ex` per `data-model.md` § 7: add the additive `"tablatures"` list (`position`, `label`, `tempo_hint`, `time_signature`, `measures`, `notes`) and keep `"tablature"` as the first tablature; `format_version` stays 1.
- [X] T014 [P] Update `lib/fretmonk_web/live/exercise_editor_live.ex` per `contracts/editor-form.md` § 3: the `tablatures` param replaces `tablature`, the `tablature:stored` push carries the full list, draft recovery (`recovered_tablatures/2`) re-encodes a valid value and keeps the stored one on an invalid value, the error banner `#tablature-error` shows the message that names the tablature.
- [X] T015 [P] Update `lib/fretmonk_web/controllers/test_support_controller.ex` per `contracts/editor-form.md` § 5: the seed accepts `"tablatures"` (JSON string or list) or the legacy `"tablature"` (one unlabeled tablature).
- [X] T016 [P] Add the server messages from `research.md` R-12 to `priv/gettext/errors.pot`, `priv/gettext/en/LC_MESSAGES/errors.po` and `priv/gettext/pt_BR/LC_MESSAGES/errors.po` (`tablature.error.limit`, `label_required`, `label_too_long`, `label_duplicate`, `tempo_hint_range`, `invalid_named`, each with `%{name}`; the limit text uses plural forms), the editor labels in the `default` domain, and the ids without a caller in `lib/fretmonk_web/tablature_catalog.ex` (`pending_ids/0`).
- [X] T017 [P] Add the client catalog keys of R-12 to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json`: `tablature.variations.*` (tab placeholder, default label "Variation {n}" / "Variação {n}", add, blank, copy of current, move earlier and later, duplicate, remove, label, tempo, limit, the announcement "{label}, {position} of {total}", remove confirmation, tuning warning across tablatures) and `practice.metronome.origin_variation` ("Variation tempo" / "Tempo da variação"). Use the texts of `contracts/ui-tablature-variations.md` § 1.
- [X] T018 [P] Add the `Variation` wire types (`label`, `signature`, `measures`, `tempo_hint`, `notes`) to `assets/js/tablature/model.ts` and a `tablatures` field next to `tuning` in the payload type; cover them in `assets/test/tablature_model.test.ts`.

### Existing tests and fixtures

- [X] T019 Update the fixtures `test/support/exercises_fixtures.ex`, `test/support/template_material_fixtures.ex` and `test/support/data_export_fixtures.ex` so exercises are built with `tablatures` (a helper that builds one or many tablatures) instead of `tab_*` attrs.
- [X] T020 Update the existing ExUnit tests that reference the old columns so they pass on the list shape, keeping what each asserts: `test/fretmonk/exercises_test.exs`, `test/fretmonk/plans_test.exs`, `test/fretmonk/plans/copy_ready_plan_test.exs`, `test/fretmonk/gallery_test.exs`, `test/fretmonk/templates_test.exs`, `test/fretmonk/templates/material_test.exs`, `test/fretmonk/team_content_test.exs`, `test/fretmonk/data_export_test.exs`, `test/fretmonk/publications/snapshot_test.exs`, `test/fretmonk_web/live/exercise_editor_live_test.exs`. In `test/fretmonk/migrations_test.exs`, replace the 021 `tab_*` constraint assertions (lines using `exercises_tab_*`) with the `exercises_tablatures_shape` boundaries (0 and 9 elements, 1537 notes).
- [X] T021 Add `test/fretmonk/exercises/tablatures_migration_test.exs`: run the backfill SQL of `data-model.md` § 4 on fixtures (written tablature, blank tablature, each tuning) and assert the invariant "`tablatures->0` equals the old signature, measures and notes, `label` and `tempo_hint` null, array length 1" (FR-015, SC-001), plus the `down` restore.

**Checkpoint**: `mix compile --warnings-as-errors` and `mix test` pass; `mix ecto.migrate` and rollback work; the app opens an exercise with the old behavior. User story work can start.

---

## Phase 3: User Story 1 - Keep an exercise's variations together and switch in practice (Priority: P1) 🎯 MVP

**Goal**: A practice block (and every read-only view) with two or more tablatures shows a switcher; selecting a variation shows its staff, applies its tempo hint to the metronome, and is remembered per block for the session. A single tablature renders as today.

**Independent Test**: Seed an exercise with tablatures "Position 5" and "Legato" (hint 96) through the test-support endpoint, add it to a plan with the metronome tool, open `/practice`, switch to "Legato": its staff appears and the metronome reads 96 BPM "Variation tempo"; move to another block and back, still "Legato"; offline, switching still works.

### Tests for User Story 1

- [X] T022 [P] [US1] Add `assets/test/variation_memory.test.ts`: key `fretmonk:variation:<planId>:<day>:<blockId>`, value `trim().toLowerCase()` of the label, `remembered` returns 0 for nothing stored, a label that no longer exists and a throwing `sessionStorage`, `forgetSession` clears the keys of the day (`contracts/practice-payload.md` § 4).
- [X] T023 [P] [US1] Extend `assets/test/practice_material.test.ts`: one tablature gives the 021 DOM (no switcher, no label, no live region, even when the single tablature has a label); two or more give `#practice-tablature-switcher` with `role="tablist"`, tabs `#practice-tablature-tab-<index>`, `aria-selected`, the polite live region `#practice-tablature-announce` ("{label}, {position} of {total}"), a blank variation still listed, selection by click, and rendering with no network call.
- [X] T024 [P] [US1] Extend `assets/test/practice_metronome.test.ts` (and `assets/test/practice_engine.test.ts` where the engine is driven): a hint sets the tempo with origin `"variation"`; no hint falls back to `openingTempo(block, log)` unchanged; a block without a metronome ignores hints; a switch while the metronome runs keeps it running and applies the tempo from the next beat on a fake audio clock with the click interval within 5 ms and no drift of one click over 10 minutes (Principle III); a switch never writes the tempo log; a manual tempo change lasts until the next switch.
- [X] T025 [P] [US1] Extend `assets/test/practice_session.test.ts` and `assets/test/material_view.test.ts`: `toPracticeBlock` reads the legacy `tablature` object as one unlabeled tablature with no hint; `MaterialView` shows `#template-tablature-switcher` and `#template-tablature-announce` only with two or more tablatures and opens on the first.
- [X] T026 [P] [US1] Extend `test/fretmonk/plans_test.exs` and `test/fretmonk/exercises_test.exs`: the practice payload carries the full ordered list with blank variations kept, is `nil` when no tablature has a note, and `has_tablature` is true only when some tablature has a note (FR-014).

### Implementation for User Story 1

- [X] T027 [P] [US1] Create `assets/js/tablature/switcher.ts`: the pure tablist builder shared by the editor strip, the practice switcher and the read-only switcher (`research.md` R-05, `contracts/ui-tablature-variations.md`): `role="tablist"` with an accessible name, `role="tab"` buttons with roving `tabindex`, Arrow Left/Right with wrap, Home and End to move focus, Enter or Space to select, `aria-selected`, `aria-controls`, labels inserted as text nodes only, and the polite announcement text "{label}, {position} of {total}".
- [X] T028 [P] [US1] Create `assets/js/practice/variation_memory.ts` with `remembered`, `remember` and `forgetSession` per `contracts/practice-payload.md` § 4, every call in try/catch (a failure means "open on the first tablature").
- [X] T029 [US1] Update `assets/js/practice/session.ts`: `PracticeBlock` carries `tablatures`, and `toPracticeBlock` also accepts the legacy `tablature` object (`contracts/practice-payload.md` § 1).
- [X] T030 [US1] Update `assets/js/practice/material.ts`: render the practice switcher above `#practice-tablature` from `switcher.ts` when there are two or more tablatures, redraw the staff in place on selection, call a selection callback, and keep the single-tablature DOM unchanged (`contracts/practice-payload.md` § 3).
- [X] T031 [P] [US1] Update `assets/js/practice/tempo_log.ts`: `Opening.origin` gains `"variation"`.
- [X] T032 [US1] Update `assets/js/practice/engine.ts`: open each block on `variation_memory.remembered(...)`, add `selectVariation(blockId, index)` and reuse its tempo logic in `syncMetronomeFocus` (hint through `metronome.setBpm` with origin `"variation"` and the text `practice.metronome.origin_variation`, otherwise `openingTempo` unchanged, ignored without a metronome), call `remember` on selection, never write the tempo log on a switch, and call `forgetSession` when the session summary is reached.
- [X] T033 [US1] Update `assets/js/material_view.ts` and the read-only hosts in `lib/fretmonk_web/components/exercise_components.ex` and `lib/fretmonk_web/components/gallery_components.ex` (host `data-tablatures` and `data-tuning`, ids `#template-tablature`, `#template-tablature-switcher`): the read-only switcher opens on the first tablature and keeps no selection between visits (FR-011).
- [X] T034 [P] [US1] Add the tab strip and switcher styles (tokens only, 44-point tabs, internal horizontal scroll, selected state with border and weight, no `@apply`) to `assets/css/app.css`.

### Browser checks for User Story 1

- [X] T035 [P] [US1] Extend `e2e/support/tablature.ts` with a helper that seeds an exercise with several labeled tablatures through the test-support endpoint (T015).
- [X] T036 [US1] Create `e2e/tests/tablature-variations.spec.ts` (default `chromium` project, group `bulk`, no `e2e/groups.json` change) with the practice scenarios of US1-AS1 to AS6: no switcher for one tablature, switcher with the first selected, hint tempo with "Variation tempo", fallback without hint, memory across blocks and a reload, first tablature in a new session, switching offline. Run `npm --prefix e2e run test:only -- tablature-variations`.
- [X] T037 [US1] Add a switch-while-running case to `e2e/tests/practice-metronome-timing.spec.ts` (Principle III: interval within 5 ms, no drift of one click). Run `npm --prefix e2e run test:only -- practice-metronome-timing`.

**Checkpoint**: Story 1 works on its own with seeded variations; `npm --prefix e2e run test:only -- tablature-practice` still passes unchanged.

---

## Phase 4: User Story 2 - Add, label, reorder and remove tablatures in the editor (Priority: P1)

**Goal**: The author manages the variations from a tab strip above the staff, and Save stores them all or nothing.

**Independent Test**: In an exercise with one tablature, add a copy, rename it, add a blank one, reorder, remove one with notes (confirm), save and reopen: order, labels, tempo hints and notes are as left; an invalid tablature refuses the whole save and names it.

### Tests for User Story 2

- [X] T038 [P] [US2] Create `assets/test/variations.test.ts` for the pure state, with the US2 scenarios: `addBlank` and `addCopy` (independent copy, hint kept, "Variation 1" assigned to an unlabeled original when going from one to two, lowest free "Variation N"), `rename`, `setTempoHint`, `move` (selection follows the moved tablature, labels unchanged), `remove` (selects `min(i, n-2)`, last one not removable), the 8-tablature cap, `validate` (the client mirror of the L4–L7 rules: label 40/41, required with two or more, duplicate ignoring case, hint 40/240/39/241/decimal), `serialize` and `sameVariations`, and that switching `select` keeps the edits of the others.
- [X] T039 [P] [US2] Extend `assets/test/tablature_editor.test.ts`: the strip `#tablature-tabs`, placeholder tab for one unlabeled tablature, `#tablature-add` opening `#tablature-add-dialog` (Blank, Copy of current, Cancel, Escape, focus in and back), `#tablature-variation-limit` and the disabled add at 8, the label and tempo fields with their inline errors, move earlier and later, duplicate, remove with `#tablature-remove-dialog` only when the tablature has notes (visible or hidden), the tuning warning when any tablature has notes, and `#exercise_tablatures` written on every change.
- [X] T040 [P] [US2] Extend `assets/test/exercise_editor.test.ts` (dirty tracking, `contracts/editor-form.md` § 6): a changed label, order, added or removed tablature or tempo hint counts as unsaved; `tablature:stored` replaces the whole state and keeps the selected index when it still exists.
- [X] T041 [P] [US2] Extend `test/fretmonk_web/live/exercise_editor_live_test.exs`: `tablatures` param stored whole with `lock_version` bumped, absent param leaves the stored value, one invalid tablature refuses the whole Save (other fields not stored) with a message naming it by label (US2-AS8), SC-006 cases (41-character label, duplicate label, missing label with two tablatures, 9th tablature, hint out of range), stale-tab "Overwrite" replacing all tablatures, draft recovery, and that a user cannot read or change another user's tablatures (FR-019).

### Implementation for User Story 2

- [X] T042 [US2] Create `assets/js/tablature/variations.ts`: the pure state `{items: [{label, tempoHint, tab}], selected}` with the operations and mirrored validation listed in T038 (`research.md` R-04, `data-model.md` § 8 and § 9). Make T038 pass.
- [X] T043 [US2] Update `assets/js/tablature/editor.ts`: build the strip with `switcher.ts` (plus the add button, `#tablature-add-dialog` and `#tablature-remove-dialog` on the existing dialog component, label field `#tablature-label`, tempo field `#tablature-tempo-hint`, `#tablature-move-earlier`, `#tablature-move-later`, `#tablature-duplicate`, `#tablature-remove`, limit text, live region `#tablature-variations-announce`), swap the `TabState` of the single staff on selection, drag to reorder on the tabs, and write the serialized list to `#exercise_tablatures` per `contracts/ui-tablature-variations.md` § 1. Hidden notes count as notes for the remove confirmation and the tuning warning.
- [X] T044 [US2] Update `assets/js/exercise_editor.ts`: baseline `{tuning, tablatures}`, `tablatureDirty` with `sameVariations`, and the `tablature:stored` handler of `contracts/editor-form.md` § 6.
- [X] T045 [US2] Update the editor host in `lib/fretmonk_web/components/exercise_components.ex`: hidden input `#exercise_tablatures` (`exercise[tablatures]`) replacing `#exercise_tablature`, and `data-initial` with the new payload.
- [X] T046 [P] [US2] Extend `assets/test/language_rerender_editors.test.ts` so a language switch re-renders the strip, its dialogs and the placeholder tab in both languages.

### Browser checks for User Story 2

- [X] T047 [US2] Add the authoring scenarios of US2-AS1 to AS10 to `e2e/tests/tablature-variations.spec.ts` (add copy, rename, add blank, duplicate-label refusal, reorder, remove with and without confirmation, cap at 8, invalid tablature refusing the whole save and naming it, switching without losing edits, leave confirmation, reload keeps order, labels, hint and notes). Run `npm --prefix e2e run test:only -- tablature-variations`.
- [X] T048 [US2] Re-run the 021 editor specs with `npm --prefix e2e run test:only -- tablature-editor tablature-techniques tablature-warnings` and fix any regression caused by the new strip and hidden input.

**Checkpoint**: Stories 1 and 2 work together: an author can create variations in the editor and a player can switch them in practice.

---

## Phase 5: User Story 3 - Existing exercises keep working untouched (Priority: P1)

**Goal**: Every exercise, template file, publication and cached practice payload that exists before the release still loads and looks the same.

**Independent Test**: Exercises with a written tablature, a blank one and each tuning show the same staff, tuning and notes after the migration, with no switcher and no label; an old single-tablature template and an old publication still load.

### Tests for User Story 3

- [X] T049 [P] [US3] Extend `test/fretmonk/exercises/tablatures_migration_test.exs` (created in T021) with the library assertion: after the backfill a written tablature counts as tablature and a blank one does not (US3-AS1, AS2).
- [X] T050 [P] [US3] Extend `test/fretmonk/templates/material_input_test.exs` with the legacy `tablature` item read as one unlabeled tablature with no hint (US3-AS3), and extend `test/fretmonk/publications/snapshot_test.exs` with a document written before this feature (no `"tablatures"`) that reads as one unlabeled tablature and a plan of unlabeled single tablatures that produces a byte-identical document and digest (`contracts/sharing-formats.md` § 1).

### Browser regression for User Story 3

- [X] T051 [US3] Run the 021 browser specs against the migrated schema with `npm --prefix e2e run test:only -- tablature-practice tablature-a11y templates-material` (they run unchanged through the legacy seed shape) and fix any regression; where a spec reads the removed `#exercise_tablature` input, update it to `#exercise_tablatures`.

**Checkpoint**: Stories 1–3 pass; no existing exercise looks different.

---

## Phase 6: User Story 4 - Variations travel with copies, gallery and export (Priority: P2)

**Goal**: Plan copies, template copies, gallery copies, publications, team template files and the data export carry every tablature.

**Independent Test**: Publish an exercise with three labeled tablatures and copy it from the gallery into another account: the copy has all three with labels, order, notes and hints, independent of the original; the data export lists the same three.

### Tests for User Story 4

- [X] T052 [P] [US4] Extend `test/fretmonk/publications/snapshot_test.exs`: the multi-tablature round trip (label, order, hint, notes) and a publication that stays as published after the exercise is edited (US4-AS2); a single tablature gives no switcher data (US4-AS3).
- [X] T053 [P] [US4] Extend `test/fretmonk/gallery_test.exs`, `test/fretmonk/plans_test.exs` and `test/fretmonk/plans/copy_ready_plan_test.exs`: plan copy, template copy and gallery copy carry every tablature and editing the copy leaves the original unchanged (US4-AS1, SC-005).
- [X] T054 [P] [US4] Extend `test/fretmonk/templates/material_input_test.exs`, `test/fretmonk/templates/material_test.exs` and `test/fretmonk/templates_test.exs`: a `tablatures` list creates exercises in that order (US4-AS5); `tablature_conflict`, `tablature_limit` (9 and 0), `tablature_label` (missing, 41 code points), `tablature_label_duplicate`, `tablature_tempo_hint` and `tablature_invalid` each refuse the whole template naming the item and tablature (US4-AS6); the comparison is an ordered list.
- [X] T055 [P] [US4] Extend `test/fretmonk/data_export_test.exs`: every exercise has `"tablatures"` with position, label, hint, time signature, measures and notes, `"tablature"` equals the first, `format_version` stays 1 (US4-AS4, FR-017).

### Implementation for User Story 4

- [X] T056 [P] [US4] Update `specs/035-export-data/contracts/export-file.md` and `specs/035-export-data/data-model.md` with the additive `"tablatures"` field and the unchanged `"tablature"` (first tablature), per `contracts/sharing-formats.md` § 3.
- [X] T057 [US4] Fix any gap found by T052–T055 in the server modules of T009 to T013.

### Browser checks for User Story 4

- [X] T058 [P] [US4] Extend `e2e/tests/templates-material.spec.ts` with a team template that lists labeled tablatures and with the legacy shape in the same run, asserting the library read-only switcher (`#template-tablature-switcher`). Run `npm --prefix e2e run test:only -- templates-material`.
- [X] T059 [US4] Add the gallery scenario to `e2e/tests/tablature-variations.spec.ts`: a published exercise with three tablatures shows the read-only switcher in the gallery detail, a single-tablature exercise shows none, and a copy into a second account keeps all three. Run `npm --prefix e2e run test:only -- tablature-variations`.

**Checkpoint**: Variations survive copy, publish, template load and export.

---

## Phase 7: User Story 5 - Keyboard and screen-reader use of the tab strip and switcher (Priority: P2)

**Goal**: The editor strip and the practice and read-only switchers work with the keyboard alone, announce the selected label and position in both languages, and fit from 320 to 1920 points.

**Independent Test**: With keyboard only, add, rename, reorder and remove a tablature, then switch variation in practice; each tab has an accessible name and the selection is announced ("Legato, 2 of 3").

### Tests for User Story 5

- [X] T060 [P] [US5] Create `assets/test/tablature_switcher.test.ts` for `switcher.ts`: roving `tabindex`, Arrow Left/Right with wrap, Home and End, Enter and Space select, selecting the current tab does nothing, `aria-selected` and `aria-controls`, the announcement text in en-US and pt-BR with plural-correct interpolation, and a label containing markup is rendered as text (Principle IV).
- [X] T061 [P] [US5] Extend `assets/test/language_rerender_practice.test.ts` so a language switch re-renders the practice switcher, its announcement and the "Variation tempo" origin text.

### Browser checks for User Story 5

- [X] T062 [US5] Add the accessibility scenarios to `e2e/tests/tablature-variations.spec.ts`: the full authoring flow and the practice switch by keyboard only, accessible names of the icon buttons ("Move {label} earlier", "Duplicate {label}", "Remove {label}") in both languages, the live region text, visible focus, 44-point target height, no horizontal page overflow at 320 and 1440 with eight long labels, and an axe check of the editor and practice with two tablatures if `e2e/tests/tablature-a11y.spec.ts` uses one (reuse its helper).
- [X] T063 [US5] Run `npm --prefix e2e run test:only -- tablature-variations tablature-a11y` and fix any failure.

**Checkpoint**: All five stories are independently testable and working.

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: Design system records, the conformance audit, the final checks and the single full run.

- [X] T064 [P] Document the tab strip as the new variant `§ 2.4 "Tab strip"` in `docs/system-design/02-components.md` and update `docs/system-design/03-domain-components.md` § 13 (Tablature) with the variations strip, the switcher and the tempo hint field (Principle VIII, rule 4).
- [X] T065 [P] Record the built states in `docs/system-design/06-screens.md` for the exercise editor, practice session, library template view and gallery exercise (its composition in § 8, since the gallery exercise has no picture), with the sections named in `plan.md` (Constitution Check, "Screens touched"). No route is added or changed, so the registry rows stay.
- [X] T066 Add a two-tablature exercise state to the runtime conformance audit in `e2e/tests/gallery-conformance-audit.spec.ts` (and `e2e/support/conformance.ts` if the state is seeded there) for the editor, practice, library template and gallery exercise routes in both themes at 1440 and 320. Run `npm --prefix e2e run test:only -- gallery-conformance-audit`.
- [X] T067 [P] Check the strings: run `mix test test/fretmonk_web/catalog_test.exs test/fretmonk_web/catalog_coverage_test.exs` (and the client catalog tests: `npm --prefix assets test -- catalog language_stub pseudo`) so every new key exists in en-US and pt-BR and `docs/system-design/strings.*.json` stays consistent if those tests cover it.
- [X] T068 Run `npm --prefix e2e run check:groups` and confirm the new spec falls in the default project and group with no `e2e/groups.json` change.
- [X] T069 Run every command of the "Automated checks" table in `quickstart.md` except `mix precommit` (T070) and the final gate (T071), and fix any failure or any row whose command or expectation is wrong (update `quickstart.md` only where a command or expectation was wrong). The walkthrough of `quickstart.md` sections 1–4 needs a person and is listed under "Pre-merge manual verification".
- [X] T070 Run `mix precommit` and fix every pending issue.
- [X] T071 Final gate, once: `scripts/check.sh` (the only full-suite run of this feature).

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependency; T001 before T004.
- **Foundational (Phase 2)**: needs Phase 1. Blocks all stories. Order inside: T003 (tests) and T005 first; T006 after T003 and T005; T007 after T005 and T006; T008–T016 after T007 (all different files, so parallel); T017 and T018 are independent of the Elixir work; T019 after T007; T020 after T008–T016 and T019; T021 after T004.
- **US1 (Phase 3)**: needs Phase 2. It is the MVP.
- **US2 (Phase 4)**: needs Phase 2 and `switcher.ts` (T027) and the styles (T034) from US1. It can be tested without US1's practice work by using the editor alone.
- **US3 (Phase 5)**: needs Phase 2; its regression run (T051) is best done after US1 and US2 so it covers the new editor.
- **US4 (Phase 6)**: needs Phase 2; T058 and T059 need the read-only switcher of US1 (T033) and the seeded helper (T035).
- **US5 (Phase 7)**: needs `switcher.ts` (T027) and the editor strip (US2) for the browser checks.
- **Polish (Phase 8)**: after the stories; T071 is last.

### Within each story

Tests are written first and fail before their implementation (T003 before T006; T022–T026 before T027–T034; T038–T041 before T042–T045). Pure modules before the DOM code that uses them. Browser specs last in the story.

### Same-file tasks (not parallel)

`e2e/tests/tablature-variations.spec.ts`: T036, T047, T059, T062 in this order. `assets/js/tablature/editor.ts`: T043. `assets/js/practice/engine.ts`: T032. `test/fretmonk/publications/snapshot_test.exs`: T020, T050, T052 in this order. `test/fretmonk/exercises/tablatures_migration_test.exs`: T021, T049.

---

## Parallel Example: User Story 1

```text
# Tests together (different files):
T022 assets/test/variation_memory.test.ts
T023 assets/test/practice_material.test.ts
T024 assets/test/practice_metronome.test.ts
T025 assets/test/practice_session.test.ts + assets/test/material_view.test.ts
T026 test/fretmonk/plans_test.exs + test/fretmonk/exercises_test.exs

# New modules together:
T027 assets/js/tablature/switcher.ts
T028 assets/js/practice/variation_memory.ts
T031 assets/js/practice/tempo_log.ts
T034 assets/css/app.css
```

## Parallel Example: Foundational server ports

```text
T008 lib/fretmonk/exercises.ex            T012 lib/fretmonk/templates/*.ex, templates.ex
T009 lib/fretmonk/plans.ex                T013 lib/fretmonk/data_export.ex
T010 lib/fretmonk/gallery.ex              T014 lib/fretmonk_web/live/exercise_editor_live.ex
T011 lib/fretmonk/publications/snapshot.ex   T015 lib/fretmonk_web/controllers/test_support_controller.ex
```

---

## Implementation Strategy

### MVP first (User Story 1)

1. Phase 1 and Phase 2 (the schema swap and the server ports; checkpoint is a green `mix test`).
2. Phase 3 (US1): seeded variations can be switched in practice with the tempo hint.
3. Stop and validate with `npm --prefix e2e run test:only -- tablature-variations`.

### Incremental delivery

1. Foundation, then US1 (play variations), then US2 (author variations): the first release that a user can use end to end.
2. US3 is mostly regression proof and can run as soon as US1 and US2 exist.
3. US4 (sharing) and US5 (accessibility proof) next.
4. Polish: docs, audit, `mix precommit`, one `scripts/check.sh`.

---

## Notes

- The full suite runs once (T071). Every other browser run uses `npm --prefix e2e run test:only -- <pattern>`.
- No route is added or changed, so no registry row changes (T065 and T066 cover the touched screens).
- Labels are untrusted text: insert as text nodes in `switcher.ts` and `editor.ts` and rely on HEEx escaping on the server (Principle IV). Labels are never sent in usage metrics.
- Commit after each task or logical group.

### Pre-merge manual verification

Done by the operator before merging the PR (constitution, Development Workflow); not checkbox tasks. Record the results in the pull request description.

- Compare the exercise editor, the practice session and the gallery exercise screens (two tablatures, both themes) with `docs/system-design/screens/exercise-editor.png` and `session.png` at 1440 points, and check them at 320 points.
- Listen to the switcher and tab strip announcements with VoiceOver or NVDA in PT and EN ("Legato, 2 of 3" / "Legato, 2 de 3").
- Measure the metronome on a real device while switching variations with and without a tempo hint (Principle III).
- Walk through `quickstart.md` sections 1–4 against the local server (sign in, compare the stored tablatures before and after the migration, go offline in DevTools, listen to the switcher announcements) and note any difference between the guide and the behavior.

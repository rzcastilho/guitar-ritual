# Tasks: Tablature

**Input**: Design documents from `/specs/021-tablature/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-16), data-model.md, contracts/ (exercises-context, editor-form, practice-payload, tablature-model, ui-tablature), quickstart.md

**Tests**: Requested by the plan (Constitution "Server domain logic has automated tests", "Music-theory module and practice engine have client tests", requirement traceability table). Test tasks sit inside the story they cover and come before the implementation they check.

**Organization**: Tasks are grouped by user story. The shared storage, validation, model skeleton, theory module, tokens and catalog scaffolding are Foundational (Phase 2) so each story can then be built and tested on its own.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1 write tablature, US2 techniques and muted, US3 signature and tuning warnings, US4 practice read-only, US5 keyboard and screen reader, US6 plan copy
- Paths are repository-relative. `data-model.md` and `contracts/*` are in `specs/021-tablature/`.
- Constrained fields are cited as `data-model.md` + `Entity.field` (`exercises.*` columns from § 1, `TabNote.*` fields from § 2); the canonical constraint lives there and is not repeated.

## Path Conventions

Single Phoenix project: `lib/fretmonk/`, `lib/fretmonk_web/`, `test/`, `assets/js/` (TypeScript client), `assets/test/` (Vitest), `e2e/` (Playwright), `priv/`, `docs/system-design/`.

---

## Phase 1: Setup

**Purpose**: Confirm the baseline and register the shared configuration.

- [X] T001 Confirm the baseline is green before changes: `docker compose up -d --wait db`, then `mix compile --warnings-as-errors`, `mix test` and `npm --prefix assets test`; note any pre-existing failures
- [X] T002 [P] Add `"tablature"` to `filter_parameters` in `config/config.exs` (contracts/exercises-context.md § 7)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Storage, server validation, the client model skeleton, music theory, tokens and the catalog. No user story starts until this is done.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Generate the migration with `mix ecto.gen.migration add_tablature_to_exercises` and fill `priv/repo/migrations/<timestamp>_add_tablature_to_exercises.exs`: add `exercises.tuning`, `exercises.tab_signature`, `exercises.tab_measures`, `exercises.tab_notes` with the types, null, defaults and the four named CHECK constraints from `data-model.md` § 1; `down` drops the four columns
- [X] T004 [P] Create the embedded schema `lib/fretmonk/exercises/tab_note.ex` (`Fretmonk.Exercises.TabNote`, no primary key) with fields `string`, `position`, `fret`, `muted`, `technique` per `data-model.md` `TabNote.string`, `TabNote.position`, `TabNote.fret`, `TabNote.muted`, `TabNote.technique`
- [X] T005 [P] Write the failing table-driven test `test/fretmonk/exercises/tablature_test.exs`: `signatures/0`, `per_measure/1`, `beats/1`, `locate/2`, `default/0`, `decode/1` round trip, and one refused case per SC-002 class (fret 25, position past `measures × per`, 0 and 17 measures, duplicate `(string, position)`, technique on `"x"`, unknown signature, unknown top-level key, malformed JSON, more than 1,536 notes) per `data-model.md` § 3 validation rules 1–5
- [X] T006 Implement `lib/fretmonk/exercises/tablature.ex` (`Fretmonk.Exercises.Tablature`, pure): `signatures/0`, `per_measure/1`, `max_measures/0`, `min_measures/0`, `default/0`, `beats/1`, `decode/1`, `put_changes/2` (sorted notes by `(position, string)`, single error `{:tablature, "tablature.error.invalid"}`), `has_notes?/1`, `to_payload/1`, `locate/2`; validates `exercises.tab_signature`, `exercises.tab_measures`, `exercises.tab_notes`, `TabNote.string`, `TabNote.position`, `TabNote.fret`, `TabNote.muted`, `TabNote.technique` as cited in `data-model.md` § 3. Makes T005 pass
- [X] T007 Update `lib/fretmonk/exercises/exercise.ex`: add `tuning` (`Ecto.Enum`, `exercises.tuning`), `tab_signature`, `tab_measures`, `embeds_many :tab_notes` (`on_replace: :delete`) and the virtual `has_tablature`; `changeset/2` casts `tuning` (unknown value → `{:tuning, "tablature.error.tuning_invalid"}`) and passes `"tablature"` to `Tablature.put_changes/2` only when present; `template_changeset/2` does not cast them (data-model § 1 Schema)
- [X] T008 [P] Extend `test/support/exercises_fixtures.ex` with a tablature attrs helper (compact JSON string and map forms, with optional notes and tuning)
- [X] T009 [P] Add `assets/js/music/theory.ts`: `TUNINGS` (ids `standard`, `drop_d`, `half_step_down` per `data-model.md` `exercises.tuning`) and `stringNames(tuning)` returning strings 1 → 6 (R-08, data-model § 4 table)
- [X] T010 [P] Write `assets/test/music_theory.test.ts`: names for each tuning top to bottom (`e B G D A E`, `e B G D A D`, `e♭ B♭ G♭ D♭ A♭ E♭`)
- [X] T011 Create the `assets/js/tablature/model.ts` skeleton: types `TabState`, `Note`, `Mark`, `Signature`, `Tuning`; constants (`perMeasure`, capacity, 16 max, 1,536); `defaultState()`, `fromPayload(p)`, `serialize(state)` (visible notes only, sorted, compact form of contracts/editor-form.md § 1), `visibleNotes`, `hiddenCount`, `sameTablature(a, b)`, `locate(position, signature)` (data-model § 5, contracts/tablature-model.md "Serialization")
- [X] T012 [P] Add tablature design tokens `size.tab-cell` (32), `size.tab-cell-session` (26), `size.tab-min-editor` (860), `size.tab-min-session` (600), `space.tab-line-editor` (28), `space.tab-line-session` (22) to `docs/system-design/tokens.json` and regenerate `docs/system-design/tokens.css` and `assets/css/tokens.css` using the repository's existing token generation step (R-13)
- [X] T013 [P] Add every `tablature.*` client key listed in contracts/ui-tablature.md § 3 (plus pad, button, meta, summary and dialog labels, ~45 keys with plurals) to `assets/js/i18n/locales/en.json` and `assets/js/i18n/locales/pt-BR.json`
- [X] T014 [P] Add the server Gettext entries (section heading, button and dialog labels, `tablature.error.invalid`, `tablature.error.tuning_invalid`, summary row, tuning names, `exercise.material.tablature`, `exercise.material.videos_and_tablature` plural) in `priv/gettext/default.pot`, `priv/gettext/errors.pot`, `priv/gettext/en/LC_MESSAGES/*.po` and `priv/gettext/pt_BR/LC_MESSAGES/*.po`, then `mix gettext.extract --merge`
- [X] T015 Migration defaults test in `test/fretmonk/migrations_test.exs`: an exercise row inserted without the new columns reads back `standard`, `"4/4"`, `2`, `[]`; the CHECK constraints reject an out-of-range `tab_measures` and an unknown `tuning` (`data-model.md` `exercises.tuning`, `exercises.tab_signature`, `exercises.tab_measures`, `exercises.tab_notes`)
- [X] T016 Run `mix ecto.migrate` (dev) and `MIX_ENV=test mix ecto.migrate`, then `mix test test/fretmonk/exercises/tablature_test.exs test/fretmonk/migrations_test.exs` and `npm --prefix assets test -- music_theory`

**Checkpoint**: Storage, validation, theory module and model skeleton exist and pass; stories can begin.

---

## Phase 3: User Story 1 - Write tablature in the exercise editor (Priority: P1) 🎯 MVP

**Goal**: The editor always shows a six-string staff; the user selects positions, types frets (with the two-digit rule and pad), moves with arrows, erases, adds/removes measures, clears, and saves with the exercise.

**Independent Test**: Open an exercise, select string 3, measure 1, position 1, type "12", save, reopen: the note shows 12 at the same place.

### Tests for User Story 1

- [X] T017 [P] [US1] Write `assets/test/tablature_model.test.ts` for digits, moves, erase, `addMeasure`, `removeMeasure` (notes in removed measure and hidden notes deleted, selection clamp), `clear`, `canAddMeasure`, `canRemoveMeasure`, `needsClearConfirm`, `describe` (EN and PT), per contracts/tablature-model.md "Digits", "Moves", "Measures, Clear and signature", "Description" tables
- [X] T018 [P] [US1] Write `assets/test/tablature_staff.test.ts` for the editor renderer: six rows with string names, beat labels per signature, two measures per line (last line one when odd), cell ids `#tab-cell-{string}-{position}`, cell `aria-label`, single-cell patch (R-07, R-13)
- [X] T019 [P] [US1] Write `assets/test/tablature_editor.test.ts` for the hook: keyboard digits/arrows/Backspace/Delete, number pad and `#tablature-erase`, `#tablature-prev`/`#tablature-next`, hidden inputs `#exercise_tuning` and `#exercise_tablature` updated without dispatching `input`/`change`, `fm:tablature-change` dispatched, `tablature:stored` replaces the state, limit message at 16 measures, Clear dialog with no dialog when no notes
- [X] T020 [P] [US1] Extend `test/fretmonk/exercises_test.exs`: create without `tablature` gives blank 2 × 4/4 Standard; update with a tablature normalizes order and increments `lock_version`; a tablature-only change makes a second-tab save stale; an invalid tablature or tuning stores nothing (including other fields); another user's exercise returns `:not_found`; `has_tablature` in `list_exercises/2` and `list_library/2` (contracts/exercises-context.md §§ 1–3)
- [X] T021 [P] [US1] Extend `test/fretmonk_web/live/exercise_editor_live_test.exs`: `#exercise-tablature`, `#tablature-editor`, `#exercise_tablature`, `#exercise_tuning`, `#summary-tablature` render; saving a valid hidden value persists it and pushes `tablature:stored`; a forged invalid value shows `#tablature-error` and stores nothing; `validate` ignores the tablature keys; `recover` keeps the draft; another user's exercise gives not found (contracts/editor-form.md §§ 4–5)
- [X] T022 [P] [US1] Extend `test/fretmonk_web/exercises_logging_test.exs` so the log sentinel includes a tablature value and asserts it never appears in logs (contracts/exercises-context.md § 7)
- [X] T023 [P] [US1] Extend `assets/test/exercise_editor.test.ts`: dirty tracking compares `tablature` and `tuning` against `data-baseline` by value, not by string; `fm:tablature-change` runs the dirty check and updates the summary row (contracts/editor-form.md § 3)
- [X] T024 [P] [US1] Playwright `e2e/tests/tablature-editor.spec.ts` with helpers in `e2e/support/tablature.ts`: blank staff, select + type "12", save, reopen; digit and arrow behaviour; add measures to 16 and the limit message; remove to 1; Clear; 320 and 1440 layout (no page overflow, well scrolls, two measures per line, 44-pt controls, last cell reachable); SC-004 keydown-to-paint under 100 ms

### Implementation for User Story 1

- [X] T025 [US1] Implement the editing transitions in `assets/js/tablature/model.ts`: `select`, `move(dir)`, `digit(d)` (R-14 sequence rules), `erase`, `addMeasure`, `removeMeasure`, `clear`, `canAddMeasure`, `canRemoveMeasure`, `needsClearConfirm`, `describe(state)`, selection clamp (data-model § 5, R-14)
- [X] T026 [US1] Implement the editor renderer in `assets/js/tablature/staff.ts`: `renderEditor(state)` and single-cell `patchCell`, lines of two measures, beat labels from `Tablature.beats` equivalent, string names from `music/theory.ts`, roving tabindex, selected ring via `aria-pressed`, `data-bar-start`/`data-bar-end` (contracts/ui-tablature.md § 1; R-07, R-13)
- [X] T027 [US1] Implement the `TablatureEditor` hook in `assets/js/tablature/editor.ts`: read `data-initial` in `mounted()`, wire cells, keyboard, pad, prev/next, measure buttons, Clear dialog, status line `#tablature-status`, hidden inputs, `fm:tablature-change`, `handleEvent("tablature:stored")`; scroll focused cell into view; `preventDefault` on arrows (contracts/ui-tablature.md § 1 keyboard; contracts/editor-form.md §§ 1–4)
- [X] T028 [P] [US1] Add the `.tab*` styles (well, staff, lines, cells, pad, chips, limit message, selected ring) to `assets/css/app.css` using only `--fm-*` tokens, no `@apply`, honouring reduced motion (R-13, contracts/ui-tablature.md "Visual states")
- [X] T029 [US1] Add `tablature_section` to `lib/fretmonk_web/components/exercise_components.ex`: `#exercise-tablature` card, `#tablature-error`, the `phx-update="ignore"` container with `phx-hook="TablatureEditor"` and `data-initial`, hidden inputs, `#summary-tablature` row; place it after `#exercise-info` and before the clip section (contracts/ui-tablature.md §§ 1–2)
- [X] T030 [US1] Update `lib/fretmonk_web/live/exercise_editor_live.ex`: `validate` drops `"tablature"` and `"tuning"`; `recover` decodes leniently into `@tablature_draft`; push `tablature:stored` after save, overwrite, save-as-new and stale Reload; show `#tablature-error` and `aria-invalid` on `#tablature-staff-anchor`; `exercise:focus_invalid` focuses it; `data-baseline` gains `tuning` and `tablature`; template view renders no editor (contracts/editor-form.md §§ 3–6)
- [X] T031 [US1] Update `assets/js/exercise_editor.ts`: baseline/dirty by value for `tuning` and `tablature`, listen for `fm:tablature-change`, `renderSummary` updates the tablature row from `#exercise_tablature`
- [X] T032 [US1] Register the `TablatureEditor` hook in `assets/js/app.ts`
- [X] T033 [US1] Update `lib/fretmonk/exercises.ex`: `has_tablature` via `jsonb_array_length(e.tab_notes) > 0` in `list_exercises/2` and `list_library/2`; ensure create/update paths pass `tuning`/`tablature` through `Exercise.changeset/2` (R-10, contracts/exercises-context.md §§ 1–3)
- [X] T034 [US1] Add `material_text/2` handling to `lib/fretmonk_web/components/exercise_components.ex` for "Instructions only", "Tablature", "N videos", "N videos · tablature" (contracts/ui-tablature.md § 5) and extend `test/fretmonk_web/live/exercises_live_test.exs` for the library material line
- [X] T035 [US1] Run `mix test test/fretmonk test/fretmonk_web`, `npm --prefix assets test`, `npm --prefix e2e test -- tablature-editor`; fix failures

**Checkpoint**: US1 works end to end and is the MVP: write, save, reopen, library line and summary.

---

## Phase 4: User Story 4 - Read the tablature during practice (Priority: P1)

**Goal**: The session Material section shows the saved tablature read-only at session density, as one described image, and keeps showing it offline.

**Independent Test**: Start a session with a block whose exercise has saved notes (seeded in the test): the staff shows; cut the connection and it remains; a block without notes shows none.

### Tests for User Story 4

- [X] T036 [P] [US4] Extend `test/fretmonk/plans_test.exs`: `day_blocks/2` gives `tablature: nil` without notes and the `%{tuning, signature, measures, notes}` map with notes; owner scope still applies; no extra query (contracts/exercises-context.md § 5, contracts/practice-payload.md)
- [X] T037 [P] [US4] Extend `assets/test/tablature_staff.test.ts` with `renderReadOnly(tablature, "session")`: `role="img"` with `aria-label` from `tablature.description`, children `aria-hidden`, no buttons/tabindex/listeners, session density class, `#practice-tablature` figure with `figcaption` (FR-018)
- [X] T038 [P] [US4] Extend `assets/test/practice_material.test.ts`: section visible when clips or tablature, tablature hidden when `null` or missing key, clip picker hidden with no clips, no rebuild when the focused block is unchanged, render error does not reach the timer (Material guard)
- [X] T039 [P] [US4] Playwright `e2e/tests/tablature-practice.spec.ts`: block with tablature shows read-only staff with signature, tuning, string names, marks; `context.setOffline(true)` keeps it visible; block without notes shows none; nothing selectable

### Implementation for User Story 4

- [X] T040 [US4] Update `lib/fretmonk/plans.ex` `day_blocks/2` to select `e.tuning`, `e.tab_signature`, `e.tab_measures`, `e.tab_notes` in the existing query and add `:tablature` (`nil` when no notes, else `Tablature.to_payload/1`) to each block (R-09, contracts/practice-payload.md)
- [X] T041 [US4] Add `renderReadOnly(tablature, density)` to `assets/js/tablature/staff.ts` per the read-only DOM in contracts/practice-payload.md (reuse the editor line layout, no interactive elements)
- [X] T042 [US4] Update `assets/js/practice/session.ts`: `ServerBlock.tablature?` → `PracticeBlock.tablature: Tablature | null`, missing key treated as `null` in `toPracticeBlock`
- [X] T043 [US4] Update `assets/js/practice/material.ts`: show the section when `clips.length > 0 || tablature !== null`, render `#practice-tablature` via `renderReadOnly`, hide the clip picker and player when there are no clips, rebuild only when the focused block changes, wrapped in the existing Material guard (Principle I)
- [X] T044 [P] [US4] Add session-density `.tab--session` styles with dark-surface scrollbar to `assets/css/app.css` (contracts/ui-tablature.md § 4)
- [X] T045 [US4] Run `mix test test/fretmonk/plans_test.exs`, `npm --prefix assets test -- tablature_staff practice_material`, `npm --prefix e2e test -- tablature-practice`

**Checkpoint**: US1 and US4 both work independently.

---

## Phase 5: User Story 2 - Techniques and muted notes (Priority: P2)

**Goal**: Mark hammer-on, pull-off, slide, bend, vibrato and muted notes with toggle semantics.

**Independent Test**: Select a note, mark "Slide" and see "/"; mark again and it disappears.

### Tests for User Story 2

- [X] T046 [P] [US2] Extend `assets/test/tablature_model.test.ts` with the "Techniques and mute" table of contracts/tablature-model.md and `techniquesEnabled`, plus digit-on-muted and digit-keeps-technique cases
- [X] T047 [P] [US2] Extend `assets/test/tablature_editor.test.ts` and `assets/test/tablature_staff.test.ts`: technique chips and `#tablature-muted` `aria-pressed`, techniques `disabled` on empty or muted cell, glyphs h p / b ~ and x rendered
- [X] T048 [P] [US2] Playwright `e2e/tests/tablature-techniques.spec.ts`: h appears, toggles off, slide replaces, muted shows x and erases on second press, chips disabled on empty cell

### Implementation for User Story 2

- [X] T049 [US2] Add `toggleTechnique(m)`, `toggleMuted()`, `techniquesEnabled(state)` to `assets/js/tablature/model.ts` (R-14: validated against `TabNote.technique`, `TabNote.muted` and `TabNote.fret` in `data-model.md` § 2)
- [X] T050 [US2] Render technique marks and muted "x" in `assets/js/tablature/staff.ts` (distinct glyphs, technique name in cell `aria-label`) and wire `#tablature-techniques` (`#tablature-technique-h`, `-p`, `-slide`, `-b`, `-vibrato`, `#tablature-muted`) in `assets/js/tablature/editor.ts`, including `aria-pressed` and `disabled` state
- [X] T051 [US2] Add the technique group markup to `tablature_section` in `lib/fretmonk_web/components/exercise_components.ex` if rendered server-side, and its chip styles in `assets/css/app.css`; run `npm --prefix assets test -- tablature` and `npm --prefix e2e test -- tablature-techniques`

**Checkpoint**: US2 works on top of US1.

---

## Phase 6: User Story 3 - Time signature and tuning with safe warnings (Priority: P2)

**Goal**: Change signature and tuning with warnings before notes are hidden or sounding notes change; hidden notes return if they fit before Save and are discarded on Save.

**Independent Test**: With notes at 4/4 measure 2 positions 9–16, switch to 3/4: a warning gives the count; Continue hides them; Save discards them.

### Tests for User Story 3

- [X] T052 [P] [US3] Extend `assets/test/tablature_model.test.ts` with the signature, hidden-note, reflow, selection clamp and tuning tables of contracts/tablature-model.md (`hiddenAfter`, `setSignature`, `setTuning`, `needsTuningConfirm`, add-measure restores hidden notes)
- [X] T053 [P] [US3] Extend `assets/test/tablature_editor.test.ts`: signature and tuning buttons with `aria-pressed`, dialogs open with plural count, Cancel leaves state unchanged, Continue applies, no dialog when nothing would be hidden or no notes exist, string names update with tuning, `#tablature-meta` updated, hidden notes excluded from `#exercise_tablature`
- [X] T054 [P] [US3] Extend `test/fretmonk_web/live/exercise_editor_live_test.exs`: a save after a signature change stores only visible notes and `tablature:stored` returns them; a payload with a note past the last measure is refused wholly (FR-011, FR-016)
- [X] T055 [P] [US3] Playwright `e2e/tests/tablature-warnings.spec.ts`: 4/4 → 3/4 warning with count, Cancel, Continue and reflow (S14 → measure 2 position 2), back to 4/4 restores, save discards, Drop D warning keeps frets and renames bottom string, no warning without notes

### Implementation for User Story 3

- [X] T056 [US3] Add `hiddenAfter(sig)`, `setSignature(sig)`, `setTuning(t)`, `needsTuningConfirm` to `assets/js/tablature/model.ts` (R-05, R-14; values per `data-model.md` `exercises.tab_signature` and `exercises.tuning`)
- [X] T057 [US3] Add `#tablature-signature` and `#tablature-tuning` segmented groups and `#tablature-meta` to `assets/js/tablature/editor.ts` and the three `.confirm_dialog`s (`#tablature-signature-dialog`, `#tablature-tuning-dialog`, `#tablature-clear-dialog` with their continue/cancel ids) to `lib/fretmonk_web/components/exercise_components.ex`, opened through `openDialog` in `assets/js/dialog.ts` with counts from the client catalog (R-12)
- [X] T058 [US3] Run `npm --prefix assets test -- tablature`, `mix test test/fretmonk_web/live/exercise_editor_live_test.exs`, `npm --prefix e2e test -- tablature-warnings`

**Checkpoint**: US1, US2, US3 and US4 work independently.

---

## Phase 7: User Story 5 - Keyboard-only and screen-reader use (Priority: P2)

**Goal**: Everything is operable and announced without a pointer, in both locales.

**Independent Test**: With only the keyboard, tab into the staff, move across positions and enter a note; each move is announced.

### Tests for User Story 5

- [X] T059 [P] [US5] Playwright `e2e/tests/tablature-a11y.spec.ts`: keyboard-only walk (Tab into staff, arrows, digits, Backspace, technique, mute, signature, tuning, measure actions), polite `#tablature-status` announcements, roving tabindex, axe at 320 and 1440 (editor and practice), SC-001 eight notes by keyboard in under 2 minutes, 44-pt targets except staff cells
- [X] T060 [P] [US5] Extend `assets/test/tablature_staff.test.ts` and `assets/test/tablature_editor.test.ts`: roving `tabindex` (0 on selected or first cell, −1 elsewhere), cell `aria-label` in EN and PT, status line text, "select a position first" hint when nothing is selected
- [X] T061 [P] [US5] Extend `test/fretmonk_web/catalog_coverage_test.exs` and `assets/test/catalog.test.ts` to cover every new `tablature.*` key in both locales, and run `mix gettext.extract --check-up-to-date`

### Implementation for User Story 5

- [X] T062 [US5] Audit and fix `assets/js/tablature/staff.ts`, `assets/js/tablature/editor.ts` and `lib/fretmonk_web/components/exercise_components.ex` against FR-015, FR-019, SC-006: every pointer function reachable as a focusable named button, focus stays on the staff after keyboard edits, `#tablature-hint`, status announcements, no colour-only information
- [X] T063 [US5] Run the a11y spec and catalog tests: `npm --prefix e2e test -- tablature-a11y`, `mix test test/fretmonk_web/catalog_coverage_test.exs`, `npm --prefix assets test -- catalog`

**Checkpoint**: Accessibility and bilingual coverage verified.

---

## Phase 8: User Story 6 - Tablature travels with plan copies (Priority: P3)

**Goal**: Copying a plan's exercises carries tuning, signature, measures and notes, independent of the source.

**Independent Test**: At domain level, copy a template given tablature and Drop D: the copy matches, and editing it leaves the original unchanged.

### Tests for User Story 6

- [X] T064 [P] [US6] Extend `test/fretmonk/plans_test.exs` and `test/fretmonk/gallery_test.exs`: a template row given notes and `drop_d` is copied with identical `exercises.tuning`, `exercises.tab_signature`, `exercises.tab_measures`, `exercises.tab_notes`; `update_exercise` on the copy leaves the template unchanged and vice versa; a default template copies to `standard`, `"4/4"`, `2`, `[]`; `FaultInjection` failure leaves no exercise row (contracts/exercises-context.md § 6)

### Implementation for User Story 6

- [X] T065 [US6] Update `lib/fretmonk/gallery.ex` `locked_templates/2` to select `tuning`, `tab_signature`, `tab_measures`, `tab_notes`, and `lib/fretmonk/plans.ex` `insert_copy/2` to write them in the existing `insert_all` (R-11); leave `Templates` and `template_changeset/2` unchanged
- [X] T066 [US6] Run `mix test test/fretmonk/plans_test.exs test/fretmonk/gallery_test.exs`

**Checkpoint**: All six stories are independently functional.

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T067 [P] Update `docs/system-design/03-domain-components.md` § 13 with the states built (ids, roving focus, three warnings, limit message, empty-selection hint) and `docs/system-design/06-screens.md` (editor tablature section, session Material row); update `strings.en-US.json` and `strings.pt-BR.json` where the design string list is kept (R-16)
- [X] T068 [P] Confirm no inline scripts, no `@apply`, only `--fm-*` tokens in `assets/css/app.css`, and that the tablature never appears in logs
- [X] T069 Run `scripts/check.sh` (format, compile with warnings as errors, gettext check, `mix test`, `tsc`, Vitest, Playwright) and fix failures
- [X] T070 Run `mix precommit` and fix every pending issue

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (1)** → **Foundational (2)** → all user stories.
- Foundational blocks everything; T006 needs T004 and T005; T007 needs T003, T004, T006; T015 needs T003; T016 needs T003–T015.
- **US1 (3)** and **US4 (4)** are both P1 and can run in parallel after Phase 2. US4 needs only Foundational (`Tablature.to_payload`, `model.ts` skeleton, `theory.ts`), not the editor; T041 extends `staff.ts` that US1 also edits, so sequence T026 → T041 or coordinate.
- **US2 (5)** and **US3 (6)** extend US1's model, editor hook and component (T025–T027, T029); start after US1.
- **US5 (7)** audits the editor and practice view; start after US1, US2, US3 and US4.
- **US6 (8)** needs only Foundational and is independent of the UI stories.
- **Polish (9)** after all wanted stories.

### Within a story

Tests first (expected to fail), then model → renderer → hook → server component/LiveView → run checks.

### Parallel opportunities

- Phase 2: T004, T005, T008, T009, T010, T012, T013, T014 touch different files.
- US1 tests T017–T024 are all different files.
- US4 tests T036–T039 and US6 (T064–T066) can run alongside US1 once Phase 2 is done.
- US2 tests T046–T048 and US3 tests T052–T055 are independent of each other.

### Parallel example: User Story 1 tests

```text
T017 assets/test/tablature_model.test.ts
T018 assets/test/tablature_staff.test.ts
T019 assets/test/tablature_editor.test.ts
T020 test/fretmonk/exercises_test.exs
T021 test/fretmonk_web/live/exercise_editor_live_test.exs
T024 e2e/tests/tablature-editor.spec.ts
```

---

## Implementation Strategy

### MVP first

1. Phase 1 and Phase 2.
2. Phase 3 (US1) and Phase 4 (US4): writing and reading tablature. Stop and validate with quickstart § 3 steps 1, 2, 3, 6.

### Incremental delivery

1. Add US2 (techniques) → validate.
2. Add US3 (warnings) → validate.
3. Add US5 (a11y audit) → validate.
4. Add US6 (copy) → validate.
5. Polish, `scripts/check.sh`, `mix precommit`.

## Notes

- No new Hex or npm dependency is added (plan summary).

### Pre-merge manual verification

These steps need a person and are not task checkboxes. Record the results in the PR description
(quickstart § 4).

- Compare the editor section with `docs/system-design/screens/exercise-editor.png` at 1440 wide and the session staff with `session.png`; check both at 320 wide (Principle VIII).
- Quickstart § 3 step 6.3: with the network set offline in browser DevTools, the practice staff is still visible.
- Quickstart § 3 step 7: with a screen reader, every keyboard move in the editor is announced and the practice staff is read as one image with a description.
- Quickstart § 3 step 8: at 320 wide, visually confirm the page does not scroll sideways, the staff scrolls inside its well and each line holds two measures.

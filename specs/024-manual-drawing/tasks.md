---

description: "Task list for Manual fretboard drawing (024)"
---

# Tasks: Manual fretboard drawing

**Input**: Design documents from `/specs/024-manual-drawing/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-14), data-model.md, contracts/ (`stored-config.md`, `theory-and-model.md`, `ui-manual.md`), quickstart.md

**Tests**: Included. The plan's traceability table and constitution gates require ExUnit, Vitest and Playwright checks for every FR and scenario. Picture comparison, grayscale judgment, SC-001 timing with a person and the screen-reader spot check are operator steps listed under Pre-merge manual verification at the end of this file (quickstart § 4), not tasks.

**Organization**: Grouped by user story. Field rules are cited as `data-model.md` `Entity.field` (the fretboard object is `Fretboard`, a mark is `Mark`, written `Mark.<field>`).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US6 from spec.md
- Paths are relative to the repository root (single Phoenix project; client TypeScript in `assets/`, browser tests in `e2e/`)

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Design token, catalog scaffolding and fixtures shared by every story. No new dependency.

- [X] T001 [P] Add `border-width.mark-ring` (4 px) to `docs/system-design/tokens.json`, then the same `--fm-border-width-mark-ring` line to both `docs/system-design/tokens.css` and `assets/css/tokens.css` (copies must stay identical; `design_tokens_test.exs` checks it), per plan Complexity Tracking row 1
- [X] T002 [P] Add every catalog key listed in `contracts/ui-manual.md` § 6 (`fretboard.mode.manual`, `fretboard.manual.*`, `fretboard.session_name`, with plurals for `announce.started`, `confirm_start`, `session_name`) to `assets/js/i18n/locales/en.json` and `assets/js/i18n/locales/pt-BR.json`; extend `assets/test/catalog.test.ts` to assert both locales have the same keys and plural forms
- [X] T003 [P] Add `marks` and `name` (defaults `[]` and `""`, plus override options) to the fretboard attrs helper in `test/support/exercises_fixtures.ex`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Server storage/validation and the shared client theory/model that every story depends on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 Generate the migration with `mix ecto.gen.migration add_marks_to_exercise_fretboards` and implement it in `priv/repo/migrations/<timestamp>_add_marks_to_exercise_fretboards.exs`: `up` merges `{"marks":[],"name":""}` into non-NULL `exercises.fretboard` lacking `marks` (and `{"name":""}` where only `name` is missing); `down` removes both keys; `lock_version` untouched (data-model.md § 1; defaults for `Fretboard.marks`, `Fretboard.name`)
- [X] T005 Extend `lib/fretmonk/exercises/fretboard.ex`: `modes/0` gains `"manual"` (`Fretboard.mode`), new `mark_types/0`; `decode/1` puts defaults for absent `region`/`marks`/`name` then requires exactly the 13 keys; private `marks?/1` validates `Fretboard.marks`, `Mark.string`, `Mark.fret`, `Mark.type` (exactly three keys, unique position, list only) and `name?/1` validates `Fretboard.name` (string, trimmed, grapheme count); the Notes-per-string cross-field rule checks the scale, not the mode, when `mode = "manual"`; `normalize/1` sorts marks and trims the name and skips extras/highlights normalization in Manual; the 022 refusal of `marks`/`name` is lifted; all refusals return `{:fretboard, "fretboard.error.invalid"}` (data-model.md § 4, R-03)
- [X] T006 [P] Replace the old "manual fields refused" case and add the marks/name refusal and acceptance table (every row of `contracts/stored-config.md` § 1, each refusal its own case, absent-key defaults, sort/trim, 60-emoji name accepted and 61 refused, as-given storage per mode) in `test/fretmonk/exercises/fretboard_test.exs`
- [X] T007 [P] Add migration backfill and rollback tests (rows with fretboard, NULL fretboard, already has `marks`, has `marks` but no `name`, `lock_version` unchanged) in `test/fretmonk/migrations_test.exs`
- [X] T008 Extend `assets/js/music/theory.ts` (R-04, R-11): `MarkType`, `MARK_TYPES`, `manualLabel`, optional `Position.mark`, `positions()` Manual branch (one Position per mark on an enabled string, string 1 first then fret ascending, `interval` from `root`, `kind = "chord"`, `highlighted = type ≠ "note"`), `regionFrets`/`inRegion` whole neck in Manual, `diagramName` trimmed name or `fretboard.manual.default_name`; `crop` unchanged (theory-and-model.md § 1; `Mark.type`)
- [X] T009 Extend `assets/js/fretboard/model.ts` (after T008): `Mode` gains `"manual"`, `AutoMode`, `Mark` (`Mark.string`, `Mark.fret`, `Mark.type`), `marks`/`name` in `FretboardConfig`/`KEYS`/`defaultConfig`/`fromPayload` (defaults `[]`/`""`) with `serializeConfig` writing marks sorted and keys in order `string, fret, type` and `name.trim()`, editor-only `mark` and `autoSource` state (`fromPayload` sets `autoSource` from an automatic stored mode else `null`, `mark := "note"`), `normalize` skipping extras/highlights in Manual, and `setMode` with the Manual rules (single-root: `both → manual` takes `root := chord_root`, `mark := "note"`, `autoSource` updated on automatic modes) per data-model.md § 5
- [X] T010 [P] Vitest cases in `assets/test/music_theory.test.ts` for every row of the example table in `contracts/theory-and-model.md` § 1, `manualLabel` (♯5, ♭♭7, plain), strings-off skipped, region ignored, `crop` examples, `diagramName`
- [X] T011 [P] Vitest cases in `assets/test/fretboard_model.test.ts` for serialization (13 keys, sorted marks, trimmed name), `fromPayload` defaults and `autoSource`, `setMode` transitions and the Manual → Scale → Manual round trip, `sameFretboard`

**Checkpoint**: Storage, validation, theory and model exist; user stories can proceed.

---

## Phase 3: User Story 1 - Draw marks by hand (Priority: P1) 🎯 MVP

**Goal**: Manual mode with six mark types; click, Enter or Space places, replaces or removes a mark; each type differs by shape and text; strings, note text and mirroring apply; legend and root.

**Independent Test**: Choose Manual, pick "root", click fret 5 on string 6, pick "third", click fret 4 on string 5, verify both marks with text and legend; click the root again and it disappears.

### Tests for User Story 1

- [X] T012 [P] [US1] Vitest table in `assets/test/fretboard_model.test.ts`: `setMarkType` (no config change), `toggleMark` outcomes (add, remove, replace, `string_off`, `ignored` in automatic modes) and place-then-remove is `sameFretboard` (FR-021)
- [X] T013 [P] [US1] Vitest cases in `assets/test/fretboard_view.test.ts` and `assets/test/fretboard_editor.test.ts`: Manual visibility table (`contracts/ui-manual.md` § 1), `data-mark` per type, legend lists only present types in order, `data-off` rows show no marks, position names, six `aria-pressed` buttons with exactly one pressed, click/Enter/Space apply the current mark, mirrored arrows, no server event pushed (FR-020)
- [X] T014 [P] [US1] Write the US1 flow (pick root, place, pick third, place, remove, replace, string off fades and returns, mirror, note text change) in new `e2e/tests/fretboard-manual.spec.ts`, with manual helpers (pick mark, activate position) in `e2e/support/fretboard.ts`

### Implementation for User Story 1

- [X] T015 [US1] Add `setMarkType` and `toggleMark` (returning `{state, outcome}`) and `markCount` to `assets/js/fretboard/model.ts`
- [X] T016 [US1] In `assets/js/fretboard/view.ts`: Manual mode button `#fretboard-mode-manual`, `renderManual` toolbar (`#fretboard-manual`, `#fretboard-marks` group with `#fretboard-mark-<type>` buttons, `#fretboard-manual-help`, `#fretboard-manual-announce`), `data-mark` cells with mark text, manual legend, position names, root field relabel, hide the automatic-only fields per `contracts/ui-manual.md` § 1
- [X] T017 [US1] Wire Manual in `assets/js/fretboard/editor.ts`: mode button, mark group, click and Enter/Space activation on the board, announcements for add/remove/replace/string off (`contracts/ui-manual.md` § 2), hidden-input update and `fm:fretboard-change`, no server event
- [X] T018 [P] [US1] CSS in `assets/css/app.css` for the manual toolbar (wrapping, 44-pt targets, scroll in own box at 320) and the six `.fb-cell[data-mark]` shapes plus legend swatches (hollow circle, filled square, filled circle, ringed circle, dashed-ring circle, double-border circle) using only `--fm-*` tokens including `--fm-border-width-mark-ring`

**Checkpoint**: A drawing can be made and edited in the editor.

---

## Phase 4: User Story 2 - Name the drawing and see it in practice (Priority: P1)

**Goal**: Name field, status line, explicit Save and reopen, session shows the cropped drawing with its name, plan copies, list text, unsaved-changes guard.

**Independent Test**: Draw two marks, name the drawing, Save, reopen, open the session with the tool on.

### Tests for User Story 2

- [X] T019 [P] [US2] ExUnit in `test/fretmonk_web/live/exercise_editor_live_test.exs`: save a manual drawing and reopen restores mode, marks, name and shared fields; forged marks are refused with `#fretboard-error` and the editor state kept
- [X] T020 [P] [US2] ExUnit: a manual drawing with no marks lists as "fretboard" in `test/fretmonk_web/live/exercises_live_test.exs`; plan copy carries marks and name and edits stay independent, and the practice payload carries them, in `test/fretmonk/plans_test.exs` (FR-015, FR-017)
- [X] T021 [P] [US2] Vitest: `statusText` manual variants with plural, name cut at 60 graphemes (emoji), markup shown literally, in `assets/test/fretboard_view.test.ts` and `assets/test/fretboard_editor.test.ts`; `renderSession` crop, `#practice-fretboard-name` caption, empty → `null` in `assets/test/fretboard_view.test.ts`; empty notice in `assets/test/practice_engine.test.ts`
- [X] T022 [P] [US2] Playwright: name, Save, reopen, leave guard on unsaved marks, paste 70 characters, session crop and caption with network offline after load, in `e2e/tests/fretboard-manual.spec.ts`, `e2e/tests/fretboard-save.spec.ts` and `e2e/tests/fretboard-practice.spec.ts`

### Implementation for User Story 2

- [X] T023 [US2] Add `setName` to `assets/js/fretboard/model.ts` (stores raw text; trimmed on serialize, `Fretboard.name`)
- [X] T024 [US2] In `assets/js/fretboard/view.ts`: `#fretboard-name` field with label and placeholder, manual `statusText` ("{name} · {count} notes" / "no notes marked"), and `renderSession` name caption `#practice-fretboard-name` in every mode with the manual `aria-label` and legend; confirm `assets/js/practice/engine.ts` needs no change beyond using `renderSession`, and show the notice when the count is 0
- [X] T025 [US2] In `assets/js/fretboard/editor.ts`: name input cut to 60 graphemes with `Intl.Segmenter` (no `maxlength`), value restored on open; confirm `assets/js/exercise_editor.ts` summary uses `diagramName` unchanged

**Checkpoint**: US1 + US2 deliver a saved, named, practicable drawing.

---

## Phase 5: User Story 3 - Start from the automatic configuration (Priority: P2)

**Goal**: "Start from current scale/chord" converts the most recently shown automatic diagram into marks, with confirmation when marks exist and a disabled state when none was shown.

**Independent Test**: Set A minor pentatonic, switch to Manual, press Start, add a highlight on fret 7 of string 3, verify every scale note plus the new mark.

### Tests for User Story 3

- [X] T026 [P] [US3] Vitest in `assets/test/fretboard_model.test.ts`: `canStart`/`autoSource` table, `startFromAuto` mapping cases (A minor pentatonic, dim ♭5 → fifth, blues ♭5 → fifth, augmented ♯5 text, dim7 ♭♭7 text, major 6 → highlight, strings off, Fret range region) and the SC-004 sweep over every scale and chord × 12 roots × 3 tunings
- [X] T027 [P] [US3] Vitest in `assets/test/fretboard_editor.test.ts`: Start disabled with `aria-disabled`, name and `#fretboard-start-hint`, confirmation with count and cancel, "Started from…" announcement, focus returns to `#fretboard-start`
- [X] T028 [P] [US3] Playwright in `e2e/tests/fretboard-manual.spec.ts`: A minor pentatonic + Start + highlight, Chord after Scale uses the chord, disabled hint on a new exercise, confirmation and cancel

### Implementation for User Story 3

- [X] T029 [US3] Add `canStart` and `startFromAuto` (and the private `toMark` mapping of data-model.md § 5) to `assets/js/fretboard/model.ts`: `marks` from `positions(setMode(s, autoSource).config)`, `root := referenceRoot(source)`, `name := name.trim() || diagramName(source, t)` (`Fretboard.marks`, `Fretboard.name`, `Mark.type`)
- [X] T030 [US3] In `assets/js/fretboard/view.ts` and `assets/js/fretboard/editor.ts`: `#fretboard-start` with disabled state and `#fretboard-start-hint`, confirmation dialog `#fretboard-start-dialog` (`#fretboard-start-confirm`, `#fretboard-start-cancel`) via `assets/js/dialog.ts`, announcement, only shown when marks exist (count includes marks on strings turned off)

---

## Phase 6: User Story 4 - Clear the fretboard (Priority: P2)

**Goal**: Clear removes every mark, keeps name, root, strings, note text and mirroring, is disabled when empty and announced.

**Independent Test**: Draw marks, press Clear, verify the empty fretboard and "no notes marked".

### Tests for User Story 4

- [X] T031 [P] [US4] Vitest: `clearMarks` (keeps other fields, no-op when empty) in `assets/test/fretboard_model.test.ts`; `#fretboard-clear` disabled when no marks (including hidden ones) and "Cleared every mark" announcement in `assets/test/fretboard_editor.test.ts`
- [X] T032 [P] [US4] Playwright US4 flow (Clear, empty status, legend empty, unsaved change) in `e2e/tests/fretboard-manual.spec.ts`

### Implementation for User Story 4

- [X] T033 [US4] Add `clearMarks` to `assets/js/fretboard/model.ts`; render and wire `#fretboard-clear` in `assets/js/fretboard/view.ts` and `assets/js/fretboard/editor.ts`

---

## Phase 7: User Story 5 - Tuning change keeps marks on their frets (Priority: P2)

**Goal**: Marks stay on the same frets after a tuning change; note names and Interval text recomputed; the tuning warning also covers a manual drawing with visible marks and not an empty one.

**Independent Test**: Draw marks in Standard, switch to Half-step down, verify marks stay, note names changed, warning shown.

### Tests for User Story 5

- [X] T034 [P] [US5] Vitest `affectsTuning` table (blank, scale, manual with 0 marks, marks only on strings off, one visible mark) in `assets/test/fretboard_model.test.ts`; warning shown/not shown and cancel unchanged in `assets/test/tablature_editor.test.ts`
- [X] T035 [P] [US5] Playwright tuning change with confirm and cancel and the no-marks case in `e2e/tests/fretboard-manual.spec.ts`

### Implementation for User Story 5

- [X] T036 [US5] Add `affectsTuning(value)` to `assets/js/fretboard/model.ts` and replace `fretboardIsActive` with it in `assets/js/tablature/editor.ts` (texts unchanged)

---

## Phase 8: User Story 6 - Every fret is accessible (Priority: P2)

**Goal**: Keyboard-only operation, accessible names, announcements, no overflow at 320, 44-pt targets, axe clean.

**Independent Test**: Choose a mark type, move to a fret and place and remove marks using only the keyboard.

### Tests for User Story 6

- [X] T037 [P] [US6] Playwright keyboard-only walk (mode, mark types, root, name, strings, note text, mirror, Start, Clear, board one tab stop, Enter/Space) in `e2e/tests/fretboard-manual.spec.ts`
- [X] T038 [P] [US6] Extend `e2e/tests/fretboard-a11y.spec.ts` (axe in Manual with marks, status role, legend shapes) and `e2e/tests/fretboard-layout.spec.ts` (320–1920 no horizontal page overflow, toolbar 44-pt targets, container alignment; and the practice session panel with a manual drawing named with 60 characters and its `#practice-fretboard-name` caption at 320 and 1440: no horizontal page overflow, caption wraps inside the panel, panel aligned to the page container)

### Implementation for User Story 6

- [X] T039 [US6] Audit and fix gaps found by T037/T038 in `assets/js/fretboard/view.ts`, `assets/js/fretboard/editor.ts` and `assets/css/app.css` (focus visibility, accessible names, `role="status"` announcer, wrap and scroll)

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T040 [P] Update `docs/system-design/03-domain-components.md` (§ 11 clickable frets, § 11.2 six manual mark shapes, § 11.4 Manual activation rule) and `docs/system-design/06-screens.md` (exercise editor Manual states, session name caption, spec overrides of the picture) per `contracts/ui-manual.md` § 7
- [X] T041 Run `scripts/check.sh` and `mix precommit`; fix pending issues
- [X] T042 Run the quickstart.md automated scenarios and confirm every row of the plan's traceability table has a passing check

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2** (T008 → T009; T006, T007, T010, T011 parallel after their implementations) → stories.
- **US1** blocks nothing in storage but provides the toolbar, `view.ts` and `editor.ts` scaffolding that US2–US6 extend; do US1 first, then US2–US5 in any order (they touch different model functions but share `view.ts`/`editor.ts`, so serialize those edits), then US6 audit.
- **US6** audit (T039) after all other stories; Polish last.

## Parallel Examples

- Phase 1: T001, T002, T003 together.
- Phase 2: T006 and T007 while T008 runs; T010 and T011 after T008/T009.
- Any story: its test tasks (marked [P]) together before implementation.

## Implementation Strategy

- **MVP**: Phases 1–4 (US1 + US2): draw, name, save, practice.
- Then US3 → US4 → US5 → US6, validating each independently; finish with Polish.

### Pre-merge manual verification

These steps need a person and are not task checkboxes. The operator performs them before merging and records the results in the PR description (quickstart.md § 4).

- Compare the Manual block of the exercise editor with `docs/system-design/screens/exercise-editor.png` at 1440 wide, and check it at 320 wide (Principle VIII); record deviations in `docs/system-design/06-screens.md`.
- Compare the practice session panel showing a manual drawing and its `#practice-fretboard-name` caption with `docs/system-design/screens/session.png` at 1440 wide, and check it at 320 wide with a 60-character name (Principle VIII); record deviations in `docs/system-design/06-screens.md`.
- Judge by eye in grayscale and in the light theme that the six mark shapes are told apart without color.
- SC-001 with one person: draw a five-mark lick, name it and save it in under 2 minutes on first use.
- Screen reader spot check (VoiceOver or NVDA) of position names and action announcements.

# Tasks: Chord Editor and Box Root

**Input**: Design documents from `/specs/042-chord-editor-and-box-root/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-19), data-model.md, contracts/ (`contexts.md`, `chord-theory.md`, `ui.md`), quickstart.md

**Tests**: Included. The plan (R-18) and the constitution (Principle VII, workflow gates) require ExUnit for server logic, Vitest for theory/model (including the FR-025 table) and Playwright for the acceptance list.

**Organization**: Grouped by user story. Constrained fields cite `data-model.md` and their `Entity.field`; the canonical rules are not repeated here.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1 … US5 from spec.md
- Paths are relative to the repository root (single Phoenix project: `lib/`, `assets/`, `priv/`, `test/`, `e2e/`)

---

## Phase 1: Setup

- [X] T001 Start the database (`docker compose up --wait db`) and confirm `mix deps.get`, `npm ci --prefix assets` and `npm ci --prefix e2e` succeed; no new dependency is added (plan.md Technical Context)
- [X] T002 [P] Add the mini-box geometry (92 wide, 16 per row, 10 note, 1-point lines, 3-point nut, 8-point markers) and the fingers-row heights (18 and 24) to `docs/system-design/tokens.json`, regenerate `docs/system-design/tokens.css`, and mirror them into `assets/css/app.css` token usage (research.md R-08; skip the token if it already exists)

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: stored data, validation and the shared theory module. All user stories depend on these.

- [X] T003 Generate the migration with `mix ecto.gen.migration add_chord_label_mode_to_exercises` in `priv/repo/migrations/`: add `chord_label_mode` per `data-model.md` `exercises.chord_label_mode` (column, default and check `exercises_chord_label_mode_valid`), reversible `up`/`down`; run `mix ecto.migrate` and verify rollback and re-migrate (quickstart.md "Set up")
- [X] T004 [P] Create the Ecto type `Fretmonk.Exercises.ChordLabelMode` in `lib/fretmonk/exercises/chord_label_mode.ex` (`cast/1` strict, `load/1` lenient, `dump/1`, `read/1`) per `data-model.md` `ChordLabelMode` function table and contracts/contexts.md § 2
- [X] T005 [P] Extend `Fretmonk.Exercises.Chords` in `lib/fretmonk/exercises/chords.ex`: `roots/0`, `variations/0`, `valid_chord?/1` accepting the optional pair and the `"T"` finger, and `normalize/1`, per `data-model.md` `exercises.chords.root`, `exercises.chords.variation` and `exercises.chords.strings[].finger` (FR-001, FR-002, FR-028; research.md R-16)
- [X] T006 Add `field :chord_label_mode` (type `ChordLabelMode`, default `:notes`), its cast with message `chords.error.label_mode` in both changesets, and `check_constraint` for `exercises_chord_label_mode_valid` in `lib/fretmonk/exercises/exercise.ex` (depends on T003, T004; contracts/contexts.md § 3)
- [X] T007 [P] Add `chords.error.label_mode` (en "Choose notes or intervals.", pt-BR "Escolha notas ou intervalos.") to `priv/gettext/errors.pot`, `priv/gettext/en/LC_MESSAGES/errors.po` and `priv/gettext/pt_BR/LC_MESSAGES/errors.po`
- [X] T008 [P] Create `assets/js/music/chords.ts` per contracts/chord-theory.md and data-model.md § 2: `ROOT_IDS`, `VARIATIONS` (§28.7 order), `STANDARD_OPEN`, `rootPc`, `rootIdOf`, `noteName`, `variation`, `autoName`, `pitchClasses`, `intervalLabel`, `effectiveMode`, `stringLabel`, `sameShape`, `heardNotes`, and re-export it from `assets/js/music/theory.ts`
- [X] T009 Port `suggestShapes` (research.md R-06, memoized, reference `chordVoicings` as-is) and `recognize` (research.md R-07, reference `chordGuess`) into `assets/js/music/chords.ts` (depends on T008)
- [X] T010 [P] Write `assets/test/music_chords.test.ts` covering the whole acceptance table in contracts/chord-theory.md (FR-025: C, G, D, Am, Em, F with barre, Am7, E7, Cmaj7; recognition `x02210`, `332010`, `xx0212`, `xxxxx0`; `intervalLabel` incl. "9", "2", "♯5"; invariants for every root × variation pair) (depends on T009)
- [X] T011 [P] Extend `test/fretmonk/exercises/chords_test.exs`: all 12 × 16 pairs accepted; half pairs, `"Db"`, `"C♯"`, `"min"`, finger `"t"`, `5`, `"1"` rejected; legacy chord valid; `"T"` accepted; `normalize/1` idempotent (depends on T005)
- [X] T012 [P] Extend `test/fretmonk/exercises_test.exs` and `test/support/exercises_fixtures.ex`: default `:notes`, `"intervals"` saved, `"fingers"` submitted → `chords.error.label_mode`, raw unknown stored value loads as `:notes` (depends on T006)

**Checkpoint**: data layer and theory ready.

---

## Phase 3: User Story 1 - Build a chord from a root and a variation (Priority: P1) 🎯 MVP

**Goal**: Root/Variation selects, computed suggested shapes, automatic name, no common-chord chips.

**Independent Test**: Choose A and Minor 7th → name Am7, shapes listed, choosing one fills the box and shows pressed; custom name survives select changes; Clear keeps root and variation.

- [X] T013 [US1] Extend `assets/js/chords/model.ts` with draft `root`, `variation`, `nameAuto`, `finger` type `1-4|"T"`, and transitions `setRoot`, `setVariation`, `setName`, `restoreAutoName`, `applyShape`, `reset`/`submit` keeping root and variation, `edit(i)` rule, `toStored` always writing the pair (data-model.md § 3.1; research.md R-10; FR-014 – FR-016, FR-019, FR-020)
- [X] T014 [P] [US1] Update `assets/test/chords_model.test.ts`: auto name follows selects until typed, restore link state, selects never move notes/fingers/barre/fret, `applyShape` keeps name, Clear keeps root and variation, legacy chord opens on C/maj with custom name (depends on T013)
- [X] T015 [US1] Rework `assets/js/chords/editor.ts`: remove the common-chord chips, add `#chord-root` and `#chord-variation` selects (option text per research.md R-11), `#chord-shapes` group with `#chord-shape-{0..5}` buttons (mini box, caption, `aria-pressed`, accessible name "{chord}, {caption}"), `#chord-shapes-empty`, `#chord-name-auto`, per contracts/ui.md § 1.3 (depends on T009, T013, T018)
- [X] T016 [US1] Delete `assets/js/chords/presets.ts` and remove every import of it (FR-012)
- [X] T017 [P] [US1] Update `assets/test/chords_editor.test.ts` for selects, shapes (pressed, empty state), auto name and restore link, Clear (depends on T015)
- [X] T018 [US1] Add the mini size to `assets/js/chords/view.ts` (plain circles, `○`/`×`, no text, no root color, no name, fingers row or fret number; FR-010) and to `assets/css/app.css` (shape buttons: pressed = `color.bg.selected` fill + `color.accent.default` border (Principle VIII selected state), 120 wide, `--fm-*` tokens only) (depends on T002)
- [X] T019 [P] [US1] Update `lib/fretmonk_web/components/exercise_components.ex` `chord_section/1` (shell without the preset area) and reword `editor.chords.intro` in `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`
- [X] T020 [P] [US1] Declare `fretboard.chord.power` in `lib/fretmonk_web/fretboard_catalog.ex` as an app key that is not a fretboard `CHORDS` id, and update `test/fretmonk_web/catalog_test.exs` and `test/fretmonk_web/catalog_coverage_test.exs` (research.md R-11)
- [X] T021 [US1] Add the US1 strings to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json` (`editor.chords.root`, `.quality`, `.quality.option`, `.shapes`, `.shapes.empty`, `.shape.open|fret|barre`, `.name.auto`, `fretboard.chord.power`); remove `editor.chords.presets`; texts verbatim from `docs/system-design/strings.{en-US,pt-BR}.json` (research.md R-17)
- [X] T022 [US1] Replace `addPreset` with `addShape(page, root, variation, index)` in `e2e/support/chords.ts`, update the 22 references in `e2e/tests/*chords*.spec.ts` and `e2e/tests/templates-chords-copy.spec.ts`, and rewrite the build-a-chord scenarios in `e2e/tests/chords-editor.spec.ts` (A + Minor 7th → Am7, fret 5 shape, custom name + back link, SC-001)

**Checkpoint**: US1 independently usable (MVP).

---

## Phase 4: User Story 2 - Read the chord box with notes or intervals, fingers below (Priority: P1)

**Goal**: New box layout everywhere: labelled circles, root accent, fingers row, left fret number, no caption, new text alternative.

**Independent Test**: Render chords at the first position and at fret 5 in both modes; verify circles, markers, fingers row, fret number and `aria-label`.

- [X] T023 [US2] Rework `assets/js/chords/view.ts`: `renderChordBox(chord, size, mode)` and `renderChordRow(chords, size, mode)`, circle `<text>` label via `stringLabel`, `.chord-box__note--root`, `.chord-box__marker--root`, open marker note/interval, `.chord-box__fingers` HTML row (fixed height 18/24, `aria-hidden`, T shown), `.chord-box__fret-number` with left gutter, remove `captionText`/`.chord-box__caption`, `effectiveMode` fallback (FR-005 – FR-010, FR-029; research.md R-08; contracts/ui.md § 2) (depends on T008)
- [X] T024 [P] [US2] Update `assets/js/chords/alt.ts` for `{label}`, thumb and per-string note/interval then finger (FR-011; research.md R-09) and add `chord.alt.string.thumb` plus reworded `chord.alt.string.open|fretted|finger` to both locale files in `assets/js/i18n/locales/`
- [X] T025 [P] [US2] Update `assets/css/app.css` for labelled circles, root accent (`--fm-color-accent-default`), fingers row, fret number, no caption, per research.md R-08 token mapping
- [X] T026 [P] [US2] Update `assets/test/chords_view.test.ts` and `assets/test/chords_alt.test.ts`: both modes, "9" in add9/9, no-root chord shows notes, mini has no text, fingers row blank under open/muted and keeps height, fret number only above 1, thumb in alt text (depends on T023, T024)
- [X] T027 [US2] Pass the label mode to every `renderChordBox`/`renderChordRow` caller (`assets/js/chords/editor.ts` cards, `assets/js/material_view.ts`, `assets/js/practice/material.ts`) using `"notes"` until US3 supplies the real mode (depends on T023)
- [X] T028 [P] [US2] Remove `editor.chords.caption.first` and `.caption.from`, reword `editor.chords.caption.orientation` and `editor.chords.error.empty` in both locale files in `assets/js/i18n/locales/`
- [X] T029 [US2] Add layout assertions to `e2e/tests/chords-layout.spec.ts` (320-point reflow with the fret number gutter, no horizontal scroll) and update the caption-reading specs to read the fret number

**Checkpoint**: US2 independently verifiable in editor, session and read-only views.

---

## Phase 5: User Story 3 - Choose the label mode in editor and session (Priority: P2)

**Goal**: Stored per-exercise mode with an editor control; view-only control in the session; read-only views use the stored mode.

**Independent Test**: Switch mode in the editor → unsaved → Save stores it; in a session switch → all boxes change, exercise unchanged, reset on reload.

- [X] T030 [US3] Persist the mode through the editor LiveView: pass `exercise[chord_label_mode]` through `lib/fretmonk_web/live/exercise_editor_live.ex` (params, baseline, recover, `template_values`, `chords:stored` payload gains `label_mode`) and add `attr :label_mode`, `data-label-mode` and hidden `#exercise_chord_label_mode` to `chord_section/1` in `lib/fretmonk_web/components/exercise_components.ex` per `data-model.md` `exercises.chord_label_mode` (FR-003, FR-013; contracts/contexts.md § 10–11) (depends on T006)
- [X] T031 [US3] Add the label control (`#chord-labels`, `#chord-labels-notes|intervals`, pressed-button segmented form), model `setLabelMode`, hidden-input write, `fm:chords-change` dispatch, and `chords:stored` adoption to `assets/js/chords/editor.ts` and `assets/js/chords/model.ts`; compare `chord_label_mode` in the dirty check in `assets/js/exercise_editor.ts` (research.md R-10; contracts/ui.md § 1.2, § 1.5) (depends on T015, T030)
- [X] T032 [P] [US3] Add `editor.chords.labels.title|note|interval` and `practice.material.chords.labels` to both locale files in `assets/js/i18n/locales/`
- [X] T033 [P] [US3] Select `chord_label_mode` in `Plans.day_blocks` in `lib/fretmonk/plans.ex` and `material_payloads/1` in `lib/fretmonk/exercises.ex`; emit it in the practice payload as `"notes"`/`"intervals"` (contracts/contexts.md § 4–5)
- [X] T034 [US3] Add `chordLabelMode` to the block type in `assets/js/practice/session.ts` (absent/unknown → `"notes"`) and render the head row with `#practice-chords-labels` (36-point visual options, 44-point hit area) in `assets/js/practice/material.ts`; mode lives in the `Material` instance, reset on every block show, never persisted (FR-021; research.md R-13) (depends on T027, T033)
- [X] T035 [P] [US3] Read `data-chord-label-mode` in `assets/js/material_view.ts`; add `attr :chord_label_mode` and the data attribute to `material_view/1` in `lib/fretmonk_web/components/exercise_components.ex`; pass it from `lib/fretmonk_web/components/gallery_components.ex`; add `chord_label_mode` to the locked-templates/detail selects in `lib/fretmonk/gallery.ex` (FR-030; research.md R-14)
- [X] T036 [P] [US3] Style the segmented control and session head in `assets/css/app.css` (36-point options with 44-point hit area, `bg.page` track)
- [X] T037 [P] [US3] Tests: `test/fretmonk_web/live/exercise_editor_live_test.exs` (hidden input saved, unsaved on change), `test/fretmonk_web/live/practice_live_test.exs` (payload carries the mode), `test/fretmonk_web/exercise_components_test.exs` (`data-chord-label-mode`, hidden input), `assets/test/practice_material.test.ts` (starts on block mode, switches all boxes, resets on re-show, writes no storage), `assets/test/material_view.test.ts` (stored mode used)
- [X] T038 [US3] Add Playwright scenarios: mode switch in the editor marks unsaved and Save stores it (`e2e/tests/chords-editor.spec.ts`); session switch changes all boxes, exercise unchanged, reload resets, legacy `fingers` reads as notes (`e2e/tests/chords-practice.spec.ts`); 44-point target measurement (`e2e/tests/chords-layout.spec.ts`); extend `lib/fretmonk_web/controllers/test_support_controller.ex` to seed `chord_label_mode` and legacy chords

**Checkpoint**: US3 complete.

---

## Phase 6: User Story 4 - Recognize what was drawn (Priority: P2)

**Goal**: Status line with heard notes, recognized chord and "Use [name]"; T finger.

**Independent Test**: Draw `332010` on C major → "recognized as C/G" and "Use C/G"; choosing it adopts root, variation and name.

- [X] T039 [US4] Add `adoptRecognized` and `canAdopt` derivation to `assets/js/chords/model.ts` and render `#chord-heard` (`role="status"`, `aria-live="polite"`), `#chord-heard-use` (outside the live region) and `#chord-orientation` in `assets/js/chords/editor.ts` (FR-017, FR-018, FR-024; research.md R-12) (depends on T009, T015)
- [X] T040 [US4] Add the `T` finger chip `#chord-finger-T` (`aria-label` thumb) and `aria-label` `editor.chords.finger.number {finger}` on 1–4 in `assets/js/chords/editor.ts`; make `pressCell`/`pressMarker` clear that string's finger and `setFinger` accept `"T"` in `assets/js/chords/model.ts` (FR-002, FR-018; data-model.md § 3.1 for `exercises.chords.strings[].finger`)
- [X] T041 [P] [US4] Add `editor.chords.heard`, `.heard.none`, `.heard.unknown`, `.heard.use`, `.finger.number`, `.finger.thumb` to both locale files in `assets/js/i18n/locales/`
- [X] T042 [P] [US4] Extend `assets/test/chords_model.test.ts` and `assets/test/chords_editor.test.ts`: recognition status texts (`x02210`→Am, `332010`→C/G, `xx0212`→D7, none, single string), "Use" visibility rule, adopt sets a custom name for slash chords, T chip, finger cleared on cell/marker press
- [X] T043 [US4] Add Playwright scenarios in `e2e/tests/chords-editor.spec.ts` (draw `332010` → Use C/G → back-to-auto link) and `e2e/tests/chords-a11y.spec.ts` (selects, shape buttons, label control, status line named and keyboard-reachable; polite live region; T named "Thumb")

**Checkpoint**: US4 complete.

---

## Phase 7: User Story 5 - Existing data keeps working (Priority: P2)

**Goal**: Legacy chords load and re-save; root, variation, T and mode survive every copy/publish/export path.

**Independent Test**: Open a legacy chord, save, copy a plan, publish and export; nothing is lost; existing publications stay "unchanged".

- [X] T044 [P] [US5] Carry `chord_label_mode` in `Plans.insert_copy` in `lib/fretmonk/plans.ex` (own, gallery and team copies) (contracts/contexts.md § 5)
- [X] T045 [P] [US5] Update `lib/fretmonk/publications/snapshot.ex`: write `"chord_label_mode"` only when `intervals`, read with `ChordLabelMode.read/1` in template/detail/copy paths (contracts/contexts.md § 7)
- [X] T046 [P] [US5] Add `"chord_label_mode"` per exercise to `lib/fretmonk/data_export.ex` (format version unchanged)
- [X] T047 [P] [US5] Update `lib/fretmonk/templates.ex` (`display_attrs`, customization prefill) and `lib/fretmonk/templates/{input.ex,material_input.ex,material.ex}` (optional field, problem `chord_label_mode_invalid`, comparison) (contracts/contexts.md § 9)
- [X] T048 [P] [US5] Tests: extend `test/fretmonk/templates_test.exs`, `test/fretmonk/plans_test.exs`, `test/fretmonk/plans/copy_ready_plan_test.exs`, `test/fretmonk/publications_test.exs`, `test/fretmonk/publications/snapshot_test.exs` (a `notes` exercise published before this feature reports no unpublished changes), `test/fretmonk/data_export_test.exs`: root `A`, variation `m7`, finger `"T"` and mode `intervals` arrive unchanged (FR-004, SC-003)
- [X] T049 [US5] Playwright: legacy chord (no root, numeric fingers) opens in notes mode with fingers below, Edit opens on C major with the recognized chord offered, re-save succeeds (`e2e/tests/chords-editor.spec.ts`); publish and gallery copy keep root/variation/T/mode (`e2e/tests/templates-chords-copy.spec.ts`)

**Checkpoint**: all user stories complete.

---

## Phase 8: Polish & Cross-Cutting

- [X] T050 [P] Update `docs/system-design/06-screens.md` §2 registry rows for `/exercises/new`, `/exercises/:id`, `/practice`, `/gallery/plans/:key`, `/gallery/publications/:id`, and the Gallery exercise row (`/gallery/plans/:key/exercises/:template_key`, `/gallery/publications/:id/exercises/:ref`) to cite 03 §28.7, and update `docs/system-design/03-domain-components.md` §28.5 so the pressed suggested-shape button is `color.bg.selected` fill + `color.accent.default` border instead of `bg.sunken` (matches T018; Principle VIII) (plan.md "Notes for tasks")
- [X] T051 Extend `e2e/support/conformance.ts` and run the conformance audit (`design-conformance`, `gallery-conformance-audit`) over the new chord states on `/exercises/new`, `/exercises/:id`, `/practice`, `/gallery/plans/:key`, `/gallery/publications/:id`, `/gallery/plans/:key/exercises/:template_key` and `/gallery/publications/:id/exercises/:ref`, in both themes at 1440 and 320 widths
- [X] T052 [P] Verify no locale gap: removed keys absent, new keys in both `assets/js/i18n/locales/*.json` and `priv/gettext/**` (SC-006); run `mix gettext.extract --merge` if needed
- [X] T053 Run quickstart.md "Automated validation" (`mix test` subsets, `npm run typecheck && npm test` in `assets/`, Playwright chords suites)
- [X] T054 Run `mix precommit` and fix every pending issue

### Pre-merge manual verification (operator, not tasks)

- Compare `/exercises/new` chord section with `docs/system-design/screens/exercise-editor.png` and `/practice` with `screens/session.png` at 1440 points; check both at 320 points in both themes; record the result in the PR description.
- Compare the read-only template view `/exercises/:id` and the published plan `/gallery/plans/:key` and `/gallery/publications/:id` with `docs/system-design/screens/published-plan.png` at 1440 points; check them at 320 points in both themes; record the result in the PR description.
- Compare the gallery exercise pages `/gallery/plans/:key/exercises/:template_key` and `/gallery/publications/:id/exercises/:ref` (no picture) with their composition in `docs/system-design/06-screens.md` §8 at 1440 points; check them at 320 points in both themes; record the result in the PR description.
- Walk through quickstart.md "Manual walkthrough (dev)" steps 1–7 (sign in, build, recognize, label mode, session, legacy data, publish and copy as another user); record the result in the PR description.
- Screen-reader pass (VoiceOver or NVDA) over the selects, shape buttons, label control, status-line announcement and box text alternative in pt-BR and en-US.

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 → user stories → Phase 8.
- Phase 2: T003 → T006; T004 → T006; T008 → T009 → T010; T005 → T011; T006 → T012.
- US1 (MVP) needs Phase 2 and T018; US2 needs T008 only (and T002 for CSS), so **US1 and US2 can proceed in parallel** after Phase 2 (they share `view.ts`/`editor.ts`: sequence T018 → T023 and T015 → T027 to avoid conflicts).
- US3 needs T006, T015 and T027; US4 needs T009 and T015; US5 needs T006 and T008 only and can start right after Phase 2.
- US3 session part (T033–T035) is independent of the editor part (T030–T031).

## Parallel Examples

- **Phase 2**: T004, T005, T007, T008 together; then T010, T011, T012.
- **US1**: T014, T019, T020, T021 together once T013 exists.
- **US3/US5**: T033, T035, T036 together with T044 – T047 (different files).

## Implementation Strategy

1. **MVP**: Phases 1–2 plus US1 (and the box from US2 where US1's shape buttons need the mini size) — authors can build a named chord from a computed shape.
2. **Increment 2**: US2 (new box everywhere), then US3 (mode control), US4 (recognition), US5 (data paths); US5 can run alongside US2.
3. **Finish**: Phase 8 (registry, conformance audit, `mix precommit`), then the manual checks listed above.

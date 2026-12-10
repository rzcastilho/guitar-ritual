---

description: "Task list for Fretboard regions (023)"
---

# Tasks: Fretboard regions

**Input**: Design documents from `/specs/023-fretboard-regions/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (`stored-config.md`, `theory-and-model.md`, `ui-region.md`), quickstart.md

**Tests**: Included. The plan's traceability table and constitution gates require ExUnit, Vitest and Playwright checks for every FR and scenario.

**Organization**: Grouped by user story. Field rules are cited as `data-model.md` `Entity.field` (the region object is `fretboard.region`, written `Region.<sub-key>`).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US5 from spec.md
- Paths are relative to the repository root (single Phoenix project; client TypeScript in `assets/`, browser tests in `e2e/`)

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Design token, catalog scaffolding and fixtures shared by every story. No new dependency.

- [X] T001 [P] Add `opacity.fret-outside` to `docs/system-design/tokens.json`, then the same `--fm-opacity-fret-outside` line to both `docs/system-design/tokens.css` and `assets/css/tokens.css` (copies must stay identical; `design_tokens_test.exs` checks it), per plan Complexity Tracking row 1
- [X] T002 [P] Add all region catalog keys listed in `specs/023-fretboard-regions/contracts/ui-region.md` § 4 (`fretboard.region.*`, `fretboard.position_outside`, `fretboard.preview_frets`, `fretboard.preview_empty_frets`, with plurals) to `assets/js/i18n/locales/en.json` and `assets/js/i18n/locales/pt-BR.json`; extend `assets/test/catalog.test.ts` to assert both locales have the same keys
- [X] T003 [P] Add region to the fretboard attrs helper (default region plus override option) in `test/support/exercises_fixtures.ex`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Server storage/validation and the shared client theory/model that every story depends on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 Generate the migration with `mix ecto.gen.migration add_region_to_exercise_fretboards` and implement it in `priv/repo/migrations/<timestamp>_add_region_to_exercise_fretboards.exs`: `up` merges the default region `{"kind":"whole","from":0,"to":17,"shape":"E","position":1}` into every non-NULL `exercises.fretboard` lacking `region`; `down` removes the key; `lock_version` untouched (data-model.md § 1; defaults for `Region.kind`, `Region.from`, `Region.to`, `Region.shape`, `Region.position` per data-model.md)
- [X] T005 Extend `lib/fretmonk/exercises/fretboard.ex`: add `regions/0`, `shapes/0`, `default_region/0`; `decode/1` defaults an absent `region` then requires exactly the ten 022 keys plus `region`; private `region?/2` validates `Region.kind`, `Region.from`, `Region.to`, `Region.shape`, `Region.position` (data-model.md § 2) whether or not they apply, requires exactly the five sub-keys, and for `kind = "nps"` applies the cross-field rule (scale mode, not blues, pentatonic `Region.position` ≤ 5) — any failure → `{:fretboard, "fretboard.error.invalid"}` (data-model.md § 3)
- [X] T006 [P] Extend `assets/js/music/theory.ts` with `RegionKind`, `Shape`, `SHAPES`, `OPEN_MIDI`/`openMidi`, `tuningOffset`, `cagedShift`, `npsAvailable`, `npsPositionCount`, `npsPerString`, `npsPattern` (start at lowest fret `f` on string 6, else `f + 12`), `regionFrets`, `inRegion`, and make `positions()` filter by `inRegion` (data-model.md § 5; contracts/theory-and-model.md § 1; research R-04–R-07)
- [X] T007 Extend `assets/js/fretboard/model.ts` (after T006): `Region` type with `Region.kind`, `Region.from`, `Region.to`, `Region.shape`, `Region.position` per data-model.md, `DEFAULT_REGION`, `region` in `FretboardConfig`/`KEYS`/`defaultConfig`/`fromPayload` (default when absent)/`serializeConfig` (sub-key order `kind, from, to, shape, position`), `notice` in state (not serialized), and `sameFretboard` by serialized value (data-model.md § 4)
- [X] T008 [P] Replace the old "region key refused" case and add the region refusal/acceptance table (each refusal from contracts/stored-config.md § 2 as its own case, absent-region default, partial/extra sub-key, non-map, stored-as-given for non-applicable values) in `test/fretmonk/exercises/fretboard_test.exs`
- [X] T009 [P] Add migration backfill and rollback tests (rows with fretboard, NULL fretboard, already-has-region, `lock_version` unchanged) in `test/fretmonk/migrations_test.exs`

**Checkpoint**: Storage, validation, theory and model exist; user stories can proceed.

---

## Phase 3: User Story 1 - Crop the diagram to a fret range (Priority: P1) 🎯 MVP

**Goal**: Whole neck / Fret range choice with first/last fret steppers; only in-range notes marked, counted and legended; editor dims out-of-region frets and states the frets.

**Independent Test**: Pick a scale, choose Fret range 5–8; only notes on frets 5–8 are marked and counted; "no notes marked · Frets 5–8" when empty.

### Tests for User Story 1

- [X] T010 [P] [US1] Vitest cases in `assets/test/music_theory.test.ts`: `regionFrets`/`positions` for whole and frets (5–8 C major, single fret 5–5, string off keeps frets, legend only in-region marks)
- [X] T011 [P] [US1] Vitest table in `assets/test/fretboard_model.test.ts`: `setRegionKind` (whole→frets starts 0–17, notice cleared), `setFretFrom`/`setFretTo` (clamp 0–17, push other bound, from 10 / to 7 → 7–7), `sameFretboard` false after region change
- [X] T012 [P] [US1] Vitest cases in `assets/test/fretboard_view.test.ts` and `assets/test/fretboard_editor.test.ts`: `statusText` whole/frets/empty variants, `data-outside` cells and `position_outside` names, hint text, typed 25 → 17, −1 → 0, 3.5 reverted, Enter/blur apply, ArrowUp/Down step

### Implementation for User Story 1

- [X] T013 [US1] Add `setRegionKind`, `setFretFrom`, `setFretTo` (clear `notice`) to `assets/js/fretboard/model.ts`
- [X] T014 [US1] In `assets/js/fretboard/view.ts`: `renderRegion` for the segmented group (`#fretboard-region`, `#fretboard-region-<kind>`) and fret steppers (`#fretboard-fret-from|to`, `-dec`, `-input`, `-inc`, labels, disabled-at-bound names), `#fretboard-region-hint`, `data-outside` + `fretboard.position_outside` on out-of-region cells in `renderBoard`, `statusText` suffix via `fretboard.preview_frets`/`preview_empty_frets`, legend from in-region positions (contracts/ui-region.md § 1–2)
- [X] T015 [US1] Wire region controls in `assets/js/fretboard/editor.ts`: clicks, steppers, typed-input handling on `change` (revert empty/decimal/non-numeric, clamp, push other bound), hidden-input update and `fm:fretboard-change`, no server event; hide controls in Blank mode
- [X] T016 [P] [US1] CSS for the region block, steppers and `.fb-cell[data-outside]` using only `--fm-*` tokens (including `--fm-opacity-fret-outside`), controls wrapping/scrolling in their own box at 320 in `assets/css/app.css`
- [X] T017 [P] [US1] Add region helpers (pick kind, set frets, read hint/status) to `e2e/support/fretboard.ts` and write the US1 flow (frets 5–8, push-bound, typed clamp, empty status) in new `e2e/tests/fretboard-region.spec.ts`

**Checkpoint**: Fret range works end-to-end in the editor; MVP.

---

## Phase 4: User Story 2 - Show a CAGED region (Priority: P1)

**Goal**: CAGED chips C/A/G/E/D; region = `shift … shift+4`, tuning-aware, following (chord) root; frets stated.

**Independent Test**: G major, shape E → frets 3–7 and "Frets 3–7"; Half-step down → 4–8; Drop D → 3–7.

### Tests for User Story 2

- [X] T018 [P] [US2] Vitest fixed cases and SC-001 sweep in `assets/test/music_theory.test.ts` (12 roots × 5 shapes × 3 tunings: width 4, `to ≤ 15`, `from = cagedShift`, every in-window scale note present; layers uses chord root; G/E/A/D/B fixed rows from contracts/theory-and-model.md)
- [X] T019 [P] [US2] Vitest in `assets/test/fretboard_model.test.ts` and `assets/test/fretboard_view.test.ts`: `setShape`, region recompute on `setRoot`/`setChordRoot`/`setTuning`, chip group render with `aria-pressed`, CAGED allowed in every mode

### Implementation for User Story 2

- [X] T020 [US2] Add `setShape` (clears `notice`) to `assets/js/fretboard/model.ts`
- [X] T021 [US2] Render `#fretboard-shape` chips (`#fretboard-shape-<X>`, 48×44, name "Shape {X}", `aria-pressed`) and the CAGED hint in `assets/js/fretboard/view.ts`; wire clicks in `assets/js/fretboard/editor.ts`
- [X] T022 [P] [US2] CSS for the shape chip group (selected = `bg.selected` + `accent.default` border) in `assets/css/app.css`
- [X] T023 [P] [US2] Add US2 Playwright steps (G/E → 3–7, root change updates, tuning change, chord mode CAGED) in `e2e/tests/fretboard-region.spec.ts`

**Checkpoint**: CAGED works independently of US1's other controls.

---

## Phase 5: User Story 3 - Notes per string (Priority: P2)

**Goal**: Positions 1–7 (three per string) or 1–5 (two per string, pentatonic); unavailable for chord, layers and blues with the reason in the accessible name; fallback to Whole neck with announced notice.

**Independent Test**: A minor, Notes per string, position 1 → three notes per enabled string; switch to blues → Whole neck + notice.

### Tests for User Story 3

- [X] T024 [P] [US3] Vitest fixed cases and SC-001 sweep in `assets/test/music_theory.test.ts`: F melodic minor pos 7 starts string 6 fret 12, frets 11–17; A minor pos 1 (5, 7, 8); pentatonic 2 per string; `npsAvailable` false for chord/both/blues; sweep 11 scales × 12 roots × positions × 3 tunings (exactly k notes per string, frets 0–17, pitches rising, first note = position degree)
- [X] T025 [P] [US3] Vitest fallback table (every row of contracts/theory-and-model.md § 2: blues, chord, both, pentatonic reset to 1, position kept, frets unchanged, notice cleared, `setRegionKind("nps")` refused in chord mode, stored position 7 → 1) and `sameFretboard` false after fallback in `assets/test/fretboard_model.test.ts`
- [X] T026 [P] [US3] Vitest view/editor cases in `assets/test/fretboard_view.test.ts` and `assets/test/fretboard_editor.test.ts`: `aria-disabled` NPS with reason name, "3/2 notes per string" label, position stepper `#fretboard-position-*` and disabled-at-bounds names, `#fretboard-region-notice` with `role="status"`

### Implementation for User Story 3

- [X] T027 [US3] Add `setPosition`, `stepPosition` (clamp 1…`npsPositionCount`), NPS guard in `setRegionKind`, `reconcileRegion` called from `setMode`/`setScale`, and `RegionNotice` handling in `assets/js/fretboard/model.ts` (data-model.md § 4; `Region.position` rules)
- [X] T028 [US3] Render NPS option (`aria-disabled`, focusable, click no-op), position stepper (`#fretboard-position`, `-dec`, `-value`, `-inc`), `#fretboard-region-notice` and NPS hint "Position {n} of {count}" with pattern-span dimming in `assets/js/fretboard/view.ts`; wire in `assets/js/fretboard/editor.ts` including notice lifecycle (cleared on region change/unmount)
- [X] T029 [P] [US3] CSS for position stepper and notice in `assets/css/app.css`
- [X] T030 [P] [US3] Add US3 Playwright steps (A minor position 1, pentatonic 5 positions, blues/chord fallback notice, F melodic minor pos 7 → 11–17) in `e2e/tests/fretboard-region.spec.ts`

**Checkpoint**: All four region kinds work in the editor.

---

## Phase 6: User Story 4 - Saved and seen in practice (Priority: P1)

**Goal**: Region persisted by explicit Save, restored on reopen, carried by copies, legacy diagrams open as Whole neck, session crops to the region offline.

**Independent Test**: Save CAGED shape A on A minor, reopen, open the session: same region both places.

### Tests for User Story 4

- [X] T031 [P] [US4] LiveViewTest in `test/fretmonk_web/live/exercise_editor_live_test.exs`: save → reopen restores `Region.kind`, `Region.from`, `Region.to`, `Region.shape`, `Region.position`; forged region value (e.g. `shape "B"`, nps on blues) shows `#fretboard-error` and stores nothing; legacy payload without region saves with default
- [X] T032 [P] [US4] ExUnit in `test/fretmonk/plans_test.exs`: copy carries the region, later edits independent, practice payload includes `region`
- [X] T033 [P] [US4] Vitest in `assets/test/practice_engine.test.ts` (and `assets/test/music_theory.test.ts` for `crop`): region positions 5–8 → window 5–9, 15–16 → 13–17, 0–0 → 0–4; empty region shows `#practice-fretboard-empty`; `fromPayload` without region defaults
- [X] T034 [P] [US4] Extend `e2e/tests/fretboard-save.spec.ts` (save/reopen each kind, leave guard on region change and on automatic fallback) and `e2e/tests/fretboard-practice.spec.ts` (cropped window ≥ 5 frets with "Frets {from}–{to}", works offline after load)

### Implementation for User Story 4

- [X] T035 [US4] Verify `assets/js/fretboard/editor.ts` adopts the stored map on `fretboard:stored` (baseline reset with region) and that `#fretboard-editor[data-initial]` includes `region`; fix in `assets/js/fretboard/editor.ts` and `lib/fretmonk_web/live/` exercise editor only if tests T031/T034 fail
- [X] T036 [US4] Make the session use region-filtered `positions` + 022 `crop` and handle the empty-region case in `assets/js/practice/engine.ts` / `assets/js/fretboard/view.ts` (`renderSession`) — touch `engine.ts` only if T033 shows a guard is needed
- [X] T037 [US4] Confirm `Plans.insert_copy/2` and gallery copy the `fretboard` jsonb verbatim (contracts/stored-config.md § 5); change `lib/fretmonk/plans.ex` only if T032 fails

**Checkpoint**: Region survives save, reopen, copy and practice.

---

## Phase 7: User Story 5 - Accessible region choice (Priority: P2)

**Goal**: Keyboard operability, accessible names, live announcements, 320-pt fit with 44-pt targets.

**Independent Test**: Choose each region type and set its values with the keyboard only; axe clean.

- [X] T038 [P] [US5] Extend `e2e/tests/fretboard-a11y.spec.ts`: keyboard walk in order region → (steppers | chips | position) → strings with visible focus, axe on each kind and on the notice, `#fretboard-region-hint` `aria-live="polite"` text changes, NPS unavailable name read via focus
- [X] T039 [P] [US5] Extend `e2e/tests/fretboard-layout.spec.ts`: at 320 pt no page overflow, controls scroll inside their box, targets ≥ 44 pt, region block aligned with container (SC-006)
- [X] T040 [US5] Fix any a11y/layout defects found by T038/T039 in `assets/js/fretboard/view.ts`, `assets/js/fretboard/editor.ts` and `assets/css/app.css` (no defects found: all T038/T039 checks pass without changes)

**Checkpoint**: All stories complete and accessible.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T041 [P] Update `docs/system-design/03-domain-components.md` § 11 (region variations, spec CAGED/NPS rules over the picture's script, typeable stepper) and the exercise editor and session rows in `docs/system-design/06-screens.md`
- [X] T042 [P] Add the SC-003 timing check (click → repaint < 200 ms) and SC-002 scripted flow to `e2e/tests/fretboard-region.spec.ts`
- [X] T043 Run `scripts/check.sh` (quickstart.md § 2: ExUnit, Vitest, typecheck, Playwright against the `e2e` build), which covers the quickstart.md § 3 scenarios through `e2e/tests/fretboard-region.spec.ts`, `fretboard-save.spec.ts`, `fretboard-practice.spec.ts`, `fretboard-a11y.spec.ts` and `fretboard-layout.spec.ts`; fix failures. Do not walk § 3 by hand; the screen-reader check stays under Pre-merge manual verification
- [X] T044 Run `mix precommit` and fix all pending issues

---

## Dependencies & Execution Order

- **Phase 1** → no dependencies (T001–T003 parallel).
- **Phase 2** blocks all stories: T004 → T005 (server); T006 → T007 (client). T008 after T005; T009 after T004; the server and client chains are independent of each other.
- **US1 (P1)** starts after Phase 2 and is the MVP. **US2 (P1)** and **US3 (P2)** depend only on Phase 2 but share `model.ts`, `view.ts`, `editor.ts` and `app.css` with US1, so run them sequentially in the order US1 → US2 → US3 (or merge carefully). **US4 (P1)** verification tasks (T031–T034) can be written after Phase 2 but pass fully once US1–US3 are in; **US5** follows all UI work.
- **Polish** last.

Story order: Setup → Foundational → US1 → US2 → US3 → US4 → US5 → Polish.

## Parallel Examples

- Phase 1: T001, T002, T003 together.
- Phase 2: T008 and T009 together with T006 once T005/T004 are done.
- US1: T010, T011, T012 (tests) together; then T016 and T017 alongside T014/T015.
- US3: T024, T025, T026 together.
- US4: T031, T032, T033, T034 together.
- US5: T038 and T039 together.

## Implementation Strategy

- **MVP**: Phases 1–2 + US1 (Fret range in editor), validated by T010–T012 and T017. Because the persisted `region` key and server validation are in Phase 2, saving already works at MVP.
- **Incremental**: add US2 (CAGED), US3 (Notes per string), then US4 verification of save/practice/copy, US5 accessibility, then polish.
- Manual checks (picture comparison, grayscale, SC-002 with a person, screen-reader spot check) are operator steps in quickstart.md § 4, not tasks.

### Pre-merge manual verification

These steps need a person and are not task checkboxes. The operator performs them before merging and records the results in the PR description (quickstart.md § 4).

- Compare the region block of the exercise editor with `docs/system-design/screens/exercise-editor.png` at 1440 wide, and check it at 320 wide (Principle VIII).
- Judge by eye that dimmed out-of-region frets stay distinguishable in grayscale and in the light theme.
- SC-002 with one person: first-time crop of a scale to a CAGED shape in under 30 seconds.
- Screen reader spot check (VoiceOver or NVDA) of the fallback notice and the unavailable option.

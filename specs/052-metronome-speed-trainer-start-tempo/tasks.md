---

description: "Task list for feature 052: Metronome Speed Trainer"
---

# Tasks: Metronome Speed Trainer

**Input**: Design documents from `/specs/052-metronome-speed-trainer-start-tempo/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-14), data-model.md,
contracts/speed-trainer-module.md, contracts/ui-speed-trainer.md, quickstart.md

**Tests**: Included. The constitution requires automated client tests that include the spec's
acceptance scenarios (FR-020, SC-001 … SC-008) and a Principle III demonstration for timing
features. Vitest covers the pure module, the scheduler on a simulated clock, the engine and the
renderer; Playwright covers the browser. Within each story, write the test tasks first and see them
fail before the implementation tasks.

**Organization**: Tasks are grouped by user story. The feature is client-only (TypeScript practice
engine); no task touches `lib/`, `priv/repo/` or the Elixir `test/` tree.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: US1 … US5, from spec.md
- `data-model.md` is cited as `data-model.md` `Entity.field`; the canonical constraint lives there
  and is not repeated in the tasks.

## Path Conventions

- Client engine: `assets/js/practice/` (`speed_trainer.ts` new; `metronome.ts`, `engine.ts`,
  `render.ts` changed; `tempo.ts` unchanged)
- Catalog: `assets/js/i18n/` (`format.ts`, `locales/en-US.json`, `locales/pt-BR.json`)
- Styles: `assets/css/app.css`
- Vitest: `assets/test/`; Playwright: `e2e/tests/`
- Design docs: `docs/system-design/`
- Targeted browser runs: `npm --prefix e2e run test:only -- <pattern>` only (never the plain
  `npm --prefix e2e test -- <pattern>`)

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Baseline and the empty module the later phases fill in

- [X] T001 Run the baseline `npm --prefix assets test -- practice_metronome practice_tempo practice_mute practice_engine practice_render catalog` and `npm --prefix assets run typecheck`; record that they pass before any change, so SC-007 regressions can be told apart.
- [X] T002 Create `assets/js/practice/speed_trainer.ts` with the constants (`MAX_INCREMENT`, `MAX_BARS_PER_STEP`, `DEFAULT_START`, `DEFAULT_TARGET`, `DEFAULT_INCREMENT`, `DEFAULT_BARS`) and the exported types (`TrainerMode`, `AtTarget`, `TrainerField`, `TrainerError`, `TrainerDraft`, `TrainerSettings`, `BarStep`) exactly as in contracts/speed-trainer-module.md §1; import `MIN_BPM`/`MAX_BPM` from `assets/js/practice/tempo.ts`. Types and defaults follow data-model.md `TrainerMode`, `TrainerDraft.start`, `TrainerDraft.target`, `TrainerDraft.increment`, `TrainerDraft.bars`, `TrainerDraft.atTarget`, `TrainerDraft.errors`, `TrainerSettings.startBpm`, `TrainerSettings.targetBpm`, `TrainerSettings.increment`, `TrainerSettings.barsPerStep`, `TrainerSettings.atTarget`.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The pure step arithmetic, the scheduler's bar program and the catalog. Every user story
needs all three.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

### Pure module (R-01, R-07, R-08)

- [X] T003 [P] Write `assets/test/practice_speed_trainer.test.ts` with the seven guarantee groups of contracts/speed-trainer-module.md §1: 60→80 +5 / 2 bars step table and `hold` after bar 10 (SC-001, US1-1); 60→83 +5 clamp to 83 (US1-4, FR-007); counts 40→41, 40→240, 60→62, 92→120 +2 = 15 (FR-008); `stop` returns `end` only after the last step (US3-2); strict validation matrix incl. `""`, `" "`, `"-5"`, `"5.5"`, `"1e2"`, `"abc"`, 39/241, 200/64 accepted, 201/65 rejected, several errors at once, draft strings untouched (SC-004); prefill matrix (80,120), (20,300), (120,120), (200,100), (null,null) (FR-004); `programFor` per bar. Tests fail until T004.
- [X] T004 Implement in `assets/js/practice/speed_trainer.ts`: `stepCount`, `stepBpm`, `stepAtBar`, `programFor` (data-model.md §4–§5; limits per `TrainerSettings.increment`, `TrainerSettings.barsPerStep`), `validateTrainer` (strict `/^\d+$/` after trim, error codes per data-model.md "TrainerError codes", ranges per `TrainerSettings.startBpm`, `TrainerSettings.targetBpm`, `TrainerSettings.increment`, `TrainerSettings.barsPerStep`; never corrects a value, FR-005) and `prefillTrainer` (clamp with `clampBpm`, 60/100 fallback, defaults per `TrainerDraft.start`, `TrainerDraft.target`, `TrainerDraft.increment`, `TrainerDraft.bars`, `TrainerDraft.atTarget`; FR-004). Makes T003 pass.

### Metronome bar program (R-02, R-04, R-05; Principle III)

- [X] T005 Write the new `describe("bar program")` cases in `assets/test/practice_metronome.test.ts` on the existing simulated-clock harness, one per guarantee of contracts/speed-trainer-module.md §2: (1) change only on `beat === 0`, at exactly `anchor + n·60/bpm_old`; (2) clicks per step = 2 × `BEATS[sig]` for 4/4, 3/4, 6/8, 2/4 (US1-3); (3) 600 s runs 40→240 +1/1 bar and 60→240 +20/2 bars with jittered ticks and a 60 s hidden gap — every interval within 5 ms, drift < 1 click (FR-009, SC-002); (4) 75 s hidden horizon lands on the right downbeats; (5) `null` at bar k schedules nothing at or after k and fires `onEnd` once; (6) `setProgram(null)` + `setBpm(x)` cancels clicks after the next, emits `onCancelled`, rewinds `bar`; (7) signature change mid-run applies at the next measure and the bar counter keeps counting; (8) blocked visual clock follows the program and keeps bar and BPM when audio becomes `running` (FR-018, US5-2); (9) muted run schedules identical click times (US5-1); (10) no program leaves every existing case unchanged (SC-007). Tests fail until T006–T008.
- [X] T006 In `assets/js/practice/metronome.ts` extend `Beat` with `bar` and `bpm`; add private `program`, `bar`, `endTime`; store `bar`, `bpm`, `anchor`, `idx` in each scheduled slot and rewind them in `truncateAfter` (data-model.md §8, R-04).
- [X] T007 In `assets/js/practice/metronome.ts` add `setProgram(program | null)`: the audio scheduler consults it at beat 0 of a measure (after a pending signature is applied); a different BPM re-bases the grid (`anchor ← anchor + n·60/bpm_old`, `n ← 0`, `bpm ← new`); `null` return records `endTime` and schedules nothing at or after that bar; `stop()` clears program, bar counter and end time (R-02, R-04). Depends on T006.
- [X] T008 In `assets/js/practice/metronome.ts` add `onEnd(cb)` fired once by the frame loop when the presentation clock passes `endTime`; make `paintVisual` consult the same program at `visualPos === 0` with the same bar counter; make `begin()` keep the bar counter and current BPM when audio starts later (R-03, R-05). Depends on T007. Makes T005 pass.

### Catalog (R-09, FR-017)

- [X] T009 [P] Add every key of contracts/ui-speed-trainer.md §4 to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json` (`practice.metronome.trainer.*` and `format.tempo_range`; `trainer.summary` as a `{one, other}` plural; pt-BR translated in the file).
- [X] T010 [P] Add `formatTempoRange(start, target)` to `assets/js/i18n/format.ts` backed by `format.tempo_range`, and cover it plus the new keys in `assets/test/catalog.test.ts` (both locales complete, plurals present; SC-008, Principle VIII rule 3). Depends on T009.

**Checkpoint**: `npm --prefix assets test -- practice_speed_trainer practice_metronome practice_tempo practice_mute catalog` passes; every pre-existing metronome case is unchanged.

---

## Phase 3: User Story 1 - Climb from a start tempo to a target tempo automatically (Priority: P1) 🎯 MVP

**Goal**: In "Speed trainer" mode, `#metronome-toggle` starts a run that climbs from the start BPM to the target on bar downbeats and holds at the target.

**Independent Test**: Start 60 → 80, +5 every 2 bars, 4/4: the scheduled bars are 2 at 60, 2 at 65, 2 at 70, 2 at 75, then 80 until stopped; a new start begins again at 60.

### Tests for User Story 1

- [X] T011 [P] [US1] Add render cases to `assets/test/practice_render.test.ts`: `renderMetronomePanel` draws `fieldset#metronome-mode` with radios `#metronome-mode-fixed` (checked by default) and `#metronome-mode-trainer`, and `#metronome-trainer` (hidden unless trainer mode) with `input#metronome-trainer-start`, `-target`, `-increment`, `-bars`, each with a visible label, `type="text"`, `inputmode="numeric"`, `autocomplete="off"` (contracts/ui-speed-trainer.md §1). Fails until T015.
- [X] T012 [P] [US1] Add engine cases to `assets/test/practice_engine.test.ts`: fresh load is `fixed` and behaves as today (FR-001, SC-007); choosing trainer shows the form prefilled from the focused block (FR-004); `#metronome-toggle` with a valid draft calls `setProgram` with the settings' program, plays from the start BPM and sets `data-metronome-mode="trainer"`; the toggle again stops it and a later start begins at the start BPM (FR-011, FR-022; US1-5); editing a field during a run does not change the run (FR-021). Fails until T014–T016.
- [X] T013 [P] [US1] Create `e2e/tests/practice-metronome-trainer.spec.ts` (matches `practiceToolsSpecs`, group `practice-tools`) with the first cases: choose Speed trainer, set bars to 2 on a 60→80 block, start with `#metronome-toggle`, assert via `window.__metronomeProbe` or the engine's `data-*` hooks the 2/2/2/2 bar climb then hold at 80 (SC-001); start again after a stop begins at 60.

### Implementation for User Story 1

- [X] T014 [US1] In `assets/js/practice/engine.ts` add `trainerMode` (`data-model.md` `TrainerMode`, default `fixed` on every load; FR-021), `trainerDraft` (`data-model.md` `TrainerDraft.start`, `TrainerDraft.target`, `TrainerDraft.increment`, `TrainerDraft.bars`, `TrainerDraft.atTarget`, replaced through `prefillTrainer` when `syncMetronomeFocus` sees a new focused block with a metronome; R-08) and `trainerRun` (`data-model.md` `TrainerRun.settings`, `TrainerRun.shownIndex`, `TrainerRun.phase`). Add the `data-metronome-mode` root attribute.
- [X] T015 [US1] In `assets/js/practice/render.ts` extend `renderMetronomePanel` with the `trainer` view part (data-model.md §7): mode control (native radios in a pill segmented fieldset, 02 §2.3) and the trainer form with four labelled text fields wired to the draft strings (R-06); labels from the catalog keys of T009. Depends on T009. Makes T011 pass.
- [X] T016 [US1] In `assets/js/practice/engine.ts` wire the panel: mode radio `change`, field `input` events updating `trainerDraft`; `toggleMetronome` in trainer mode runs `validateTrainer`, and on `ok` snapshots `TrainerSettings` into `trainerRun`, `metronome.setProgram(programFor(settings))`, sets `metroBpm` to `TrainerSettings.startBpm` and starts on a downbeat (FR-006, FR-022); on `ok: false` it does not start (error display is US4). Keep `metroBpm` equal to the heard beat's `bpm` from `onBeat` so `refreshMetronome()` updates `#metronome-bpm` and "Log N bpm" during a run (FR-023, FR-024, R-13); stopping or pausing calls `setProgram(null)` through `metronome.stop()` and clears `trainerRun`. Depends on T014, T015. Makes T012 pass.
- [X] T017 [P] [US1] Add the `.metronome-trainer` layout to `assets/css/app.css` with `--fm-*` tokens only: pill segmented mode control, four fields two per row at 320 points then one per row under the panel's container breakpoint, 44-point targets, visible focus, no horizontal overflow 320–1920 (FR-016, Principle VIII).

**Checkpoint**: US1 works alone: valid settings climb and hold; Fixed mode unchanged.

---

## Phase 4: User Story 2 - See where I am in the climb (Priority: P1)

**Goal**: A progress line shows "60→80 bpm · Step 3 of 5" (and "Target reached · holding"), updated once per heard tempo change, with one polite announcement per change.

**Independent Test**: Start a run and read the display and `#practice-status` at each step: text and announcement change exactly once per step, never between.

### Tests for User Story 2

- [X] T018 [P] [US2] Add engine cases to `assets/test/practice_engine.test.ts`: driven by heard beats (`Beat.bar`, `Beat.bpm`), the display and `#practice-status` change only when `stepAtBar` yields a new step; exactly one announcement per tempo change across a 20-step run and none on beats between (SC-006, FR-015); announcements are still made when muted; `trainer.started` once at start; `trainer.reached_announce` once at the last step; third step of 60→80 shows 70, 80 and "Step 3 of 5" (US2-1); holding shows the reached text (US2-4); `data-trainer` is `idle|climbing|holding` and `data-trainer-step` is 1-based during a run. Fails until T020.
- [X] T019 [P] [US2] Add render and language cases to `assets/test/practice_render.test.ts` and `assets/test/language_rerender_practice.test.ts`: `p#metronome-trainer-progress` (not a live region) is hidden outside a run and shows `formatTempoRange` plus `trainer.step_of` or `trainer.reached`; switching language re-renders progress and labels in pt-BR with correct plurals (US2-3, FR-017). Fails until T020.

### Implementation for User Story 2

- [X] T020 [US2] In `assets/js/practice/engine.ts` derive the trainer view from each heard beat (`stepAtBar(settings, beat.bar)`, R-03): when the step differs from `TrainerRun.shownIndex` update, by in-place text-node writes (as `#metronome-beat-text` does today, R-06), `#metronome-bpm`, `#tempo-log-add`, `#metronome-trainer-progress`, set `TrainerRun.phase`, the `data-trainer*` attributes, and call `status()` once with `trainer.started` / `trainer.step` / `trainer.reached_announce` (R-10). Clear the pending 500 ms manual tempo announcement timer when the trainer announces so two messages never collide.
- [X] T021 [US2] In `assets/js/practice/render.ts` add `p#metronome-trainer-progress` (visible only during a run) and the `trainer.summary` plural hint in the form, using `formatTempoRange` and the catalog keys of T009. Depends on T020 for the in-place update hooks.
- [X] T022 [P] [US2] Add e2e cases to `e2e/tests/practice-metronome-trainer.spec.ts`: progress text at each step and the polite `#practice-status` message changes once per step (SC-006); holding shows "Target reached"; pt-BR shows Portuguese text.

**Checkpoint**: US1 + US2: the climb is visible and announced exactly once per change.

---

## Phase 5: User Story 3 - Choose what happens at the target (Priority: P2)

**Goal**: "Hold at target" (default) keeps playing; "Stop at target" plays the target step in full, then stops on the next bar boundary.

**Independent Test**: Run 60 → 80 once with each choice: the first keeps playing at 80, the second ends after the 80 step and is ready to start again from 60.

### Tests for User Story 3

- [X] T023 [P] [US3] Add cases to `assets/test/practice_render.test.ts` and `assets/test/practice_engine.test.ts`: `fieldset#metronome-trainer-at-target` with radios `#metronome-trainer-hold` (default) and `#metronome-trainer-stop`, `name="metronome-trainer-at-target"`; with `stop`, `onEnd` stops the metronome, `#metronome-bpm` shows the target (FR-024), `trainer.finished` is announced once, mode stays `trainer`, a new start begins at the start BPM (US3-1, US3-2, FR-010). Fails until T025.
- [X] T024 [P] [US3] Add an e2e case to `e2e/tests/practice-metronome-trainer.spec.ts`: Hold keeps playing at 80; Stop ends playback after the 80 step with the tempo showing 80.

### Implementation for User Story 3

- [X] T025 [US3] In `assets/js/practice/render.ts` add the end-of-run chip group (02 §2.1 "As a radio") bound to `TrainerDraft.atTarget`; in `assets/js/practice/engine.ts` subscribe to `metronome.onEnd` to call `stop()`, set `metroBpm` to `TrainerSettings.targetBpm`, clear `trainerRun`, `refreshMetronome()` and announce `trainer.finished` (FR-010, FR-024, R-03). Depends on T016, T020. Makes T023 pass.

**Checkpoint**: US1–US3 independently testable.

---

## Phase 6: User Story 4 - Safe settings and safe interruption (Priority: P2)

**Goal**: Invalid settings are refused with per-field errors; any manual intervention ends the run cleanly at the right tempo.

**Independent Test**: Target ≤ start and BPM 300 are refused with messages and no sound; tapping a tempo mid-run ends the climb and keeps the tapped tempo.

### Tests for User Story 4

- [X] T026 [P] [US4] Add render cases to `assets/test/practice_render.test.ts`: each field gets `p#metronome-trainer-<field>-error` with icon + text, `aria-invalid="true"` and `aria-describedby` pointing at it; the attributes are absent when valid (contracts/ui-speed-trainer.md §1, §3; Principle V). Fails until T028.
- [X] T027 [P] [US4] Add engine cases to `assets/test/practice_engine.test.ts`: invalid draft on start → no run, all errors shown, focus on the first invalid field, `trainer.invalid` in the alert region, nothing silently corrected (FR-005, SC-004, US4-1, US4-2); a field's error clears on its next valid input; each end path (tempo step, tap, switch to "Fixed", pause/stop, focus move to another block, tablature variation change) ends the run, leaves the expected `metroBpm`, announces `trainer.ended` before the manual "Tempo N bpm", and re-prefills the draft where FR-025 says so (FR-011, FR-012, FR-013, FR-025, SC-005, US4-3 … US4-5); a time signature change does not end the run (Edge cases). Fails until T029–T030.

### Implementation for User Story 4

- [X] T028 [US4] In `assets/js/practice/render.ts` render the per-field error paragraphs with `aria-invalid` / `aria-describedby` from `TrainerDraft.errors` (codes per data-model.md "TrainerError codes"), using the `trainer.error.*` catalog keys.
- [X] T029 [US4] In `assets/js/practice/engine.ts` handle the invalid-start path: store `validateTrainer` errors in `TrainerDraft.errors`, redraw, focus the first invalid field, write `trainer.invalid` to the immediate alert region (R-07); clear a field's error on its next valid input. Depends on T028.
- [X] T030 [US4] In `assets/js/practice/engine.ts` implement the end-of-run paths of R-04 through one helper that calls `metronome.setProgram(null)` then the existing `setBpm` re-anchor: `setTempo` (tempo step, tap) uses the chosen tempo; `selectVariation` and `syncMetronomeFocus` use the new opening tempo and re-prefill `trainerDraft` via `prefillTrainer`; switching to `fixed` uses the last heard BPM (FR-013) and hides the form; every path announces `trainer.ended` and clears `trainerRun`. Time signature changes leave the run alone. Depends on T016.
- [X] T031 [P] [US4] Add e2e cases to `e2e/tests/practice-metronome-trainer.spec.ts`: target 50 on start 60 and BPM 300 are refused with errors, no sound, focus on the field; tap or `+1` mid-run ends the trainer and the metronome keeps the chosen tempo (SC-005); switching to Fixed keeps playing at the current tempo.

**Checkpoint**: US1–US4: the trainer is safe to use and to interrupt.

---

## Phase 7: User Story 5 - Same sound rules as the plain metronome (Priority: P3)

**Goal**: Mute, video mute and the blocked-sound state behave as for the fixed metronome while the climb, display and announcements continue.

**Independent Test**: Run with mute on: no clicks, same bar boundaries, display and announcements still update; run with sound blocked: blocked indicator shows and the visual clock follows the steps.

### Tests for User Story 5

- [X] T032 [P] [US5] Add engine cases to `assets/test/practice_engine.test.ts` (using the existing mute and blocked-sound fakes from `assets/test/practice_mute.test.ts`): muted run keeps stepping and announcing (US5-1, FR-015, FR-018); blocked sound shows the same blocked state as Fixed and the visual clock follows the steps; when audio later becomes `running` the run continues at the same bar and BPM (US5-2).
- [X] T033 [P] [US5] Add e2e cases to `e2e/tests/practice-metronome-trainer.spec.ts` (mute preference on; blocked-sound state as in `practice-metronome-mute.spec.ts`): display climbs on schedule with no sound; blocked indicator appears.

### Implementation for User Story 5

- [X] T034 [US5] In `assets/js/practice/engine.ts` make `audioStateChanged` and the unlock retry path keep `trainerRun`, the program and the heard-beat derivation intact (no reset to step 1), and confirm mute and the video-playback mute stay on the unchanged gain bus (R-05). Fix whatever T032 and T033 expose. Depends on T016, T020.

**Checkpoint**: All five stories work.

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: Accessibility, timing proof in a real browser, design documentation and gates

- [X] T035 [P] Add trainer a11y cases to `e2e/tests/practice-metronome-a11y.spec.ts`: keyboard-only configure and start in under 30 seconds (SC-003), arrow keys on the mode and end-of-run radios, visible focus, accessible names on every control, 44-point targets, no horizontal overflow at 320 and 1440 widths (FR-016).
- [X] T036 [P] Add the real-browser timing case to `e2e/tests/practice-metronome-timing.spec.ts` (project `timing`): trainer 200→240 +20 every 1 bar in 2/4 with the tab hidden for part of the run; read `window.__metronomeProbe` and assert intervals within 5 ms of each step's tempo around every change, no extra or missing click (R-11, FR-009, SC-002).
- [X] T037 [P] Document the trainer in `docs/system-design/03-domain-components.md` §8 as item 6 "Speed trainer" (mode control, form, progress line, states) and add the states Fixed, trainer idle, trainer invalid, climbing, holding, finished to the "Practice session" row of `docs/system-design/06-screens.md` (contracts/ui-speed-trainer.md §5); add any missing token to `tokens.json` first.
- [X] T038 Run the typecheck and the full set of targeted client checks of quickstart.md: `npm --prefix assets run typecheck` and `npm --prefix assets test -- practice_speed_trainer practice_metronome practice_tempo practice_mute practice_engine practice_render language_rerender_practice catalog`; every pre-existing case passes unchanged (SC-007).
- [X] T039 Run the targeted browser specs with `test:only`: `npm --prefix e2e run test:only -- practice-metronome-trainer`, then `npm --prefix e2e run test:only -- practice-metronome practice-metronome-a11y practice-metronome-mute practice-tempo-log practice-metronome-timing`.
- [X] T040 Re-run the `/practice` conformance audit (route already in the registry, no registry change needed): `npm --prefix e2e run test:only -- gallery-conformance-audit`, and `npm --prefix e2e run check:groups -- --union` (the new spec is in exactly one project and group; `practice-tools` stays under 400 tests; `e2e/groups.json` unchanged).
- [X] T041 Run `mix precommit` and fix every pending issue.
- [X] T042 Run `scripts/check.sh` once as the final gate (the only full-suite run); fix any failure and rerun only the failing group with `scripts/check.sh browser <group>`.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none; start immediately.
- **Foundational (Phase 2)**: depends on Setup; blocks every story.
  - T003 → T004 (pure module); T005 → T006 → T007 → T008 (metronome); T009 → T010 (catalog). The three chains are independent of each other.
- **US1 (Phase 3)**: depends on Phase 2. MVP.
- **US2 (Phase 4)**: depends on US1 engine state (T014, T016); T021 depends on T020.
- **US3 (Phase 5)**: depends on T016 and T020.
- **US4 (Phase 6)**: depends on T016; T029 and T030 touch `engine.ts` and run one after the other.
- **US5 (Phase 7)**: depends on T016 and T020.
- **Polish (Phase 8)**: depends on all stories; T038 → T039 → T040 → T041 → T042 in order.

### Same-file ordering

`assets/js/practice/engine.ts`: T014 → T016 → T020 → T025 → T029 → T030 → T034.
`assets/js/practice/render.ts`: T015 → T021 → T025 → T028.
`assets/js/practice/metronome.ts`: T006 → T007 → T008.
`e2e/tests/practice-metronome-trainer.spec.ts`: T013 → T022 → T024 → T031 → T033.
These are not marked [P] against each other.

### Parallel Opportunities

- Phase 2: the pure-module chain, the metronome chain and the catalog chain run in parallel (T003 ∥ T005 ∥ T009).
- Within a story, test tasks on different files ([P]) run together (e.g. T011 ∥ T012 ∥ T013 ∥ T017).
- Phase 8: T035, T036, T037 run in parallel.

### Parallel Example: User Story 1

```text
Task: "Add render cases to assets/test/practice_render.test.ts"            (T011)
Task: "Add engine cases to assets/test/practice_engine.test.ts"            (T012)
Task: "Create e2e/tests/practice-metronome-trainer.spec.ts first cases"   (T013)
Task: "Add .metronome-trainer layout to assets/css/app.css"               (T017)
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 Setup, then Phase 2 Foundational (pure module, bar program, catalog).
2. Phase 3 US1.
3. **Stop and validate**: `npm --prefix assets test -- practice_speed_trainer practice_metronome practice_engine practice_render` and `npm --prefix e2e run test:only -- practice-metronome-trainer`.

### Incremental Delivery

1. Foundation → US1 (climb and hold) → US2 (display and announcements, the other P1) → US3 (stop at target) → US4 (validation, interruption) → US5 (mute and blocked sound) → Polish.
2. Each story adds value without breaking Fixed mode (SC-007); re-run the existing metronome tests after each.

---

## Notes

- Principle III is non-negotiable: T005 (simulated-clock 600 s runs) and T036 (real browser) are the automated demonstration; the real-device measurement is listed below, not as a checkbox task.
- `setTimeout` / `setInterval` never time clicks; all step changes come from the scheduler's program on the audio clock.
- The trainer never writes the tempo log (FR-023) and creates no durable fact (FR-019); no server, migration or outbox task exists by design.
- Commit after each task or logical group.

### Pre-merge manual verification

- Real-device Principle III measurement (quickstart.md "Principle III measurement procedure"): Chrome on desktop and Safari on iPhone, 120→160 block, +10 every 2 bars, "Hold at target", 10 minutes recorded with a YouTube clip playing and the tab hidden for 5 minutes; check each interval against `60/bpm` of its step (≤ 5 ms), each change on an accented click, and the click count against `Σ bars × beats`. Record device, browser, date and results in `docs/operations/`.
- Picture comparison of the metronome well with the trainer open at 1440 and 320 points in both themes against `docs/system-design/screens/session.png` and the states described in `03-domain-components.md` §8 and `06-screens.md`; record the result in the pull request.

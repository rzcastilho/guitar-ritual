# Tasks: Fretboard: scales, chords and degrees

**Input**: Design documents from `/specs/022-fretboard-scales-and-chords/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-17), data-model.md, contracts/ (exercises-context, editor-form, practice-payload, theory-and-model, ui-fretboard), quickstart.md

**Tests**: Requested by the plan (Constitution "Server domain logic has automated tests", "Music-theory module and practice engine have client tests", requirement traceability table). Test tasks sit inside the story they cover and come before the implementation they check.

**Organization**: Tasks are grouped by user story. Storage, server validation, the formula file, the theory module, the model skeleton, tokens and catalog scaffolding are Foundational (Phase 2) so each story can then be built and tested on its own.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1 scale/chord/layers in the editor, US2 show and highlight degrees, US3 strings, note text, mirror, legend, status and tuning, US4 reopen restores the configuration, US5 practice session and Plan toggle, US6 keyboard, screen reader and plan copies
- Paths are repository-relative. `data-model.md` and `contracts/*` are in `specs/022-fretboard-scales-and-chords/`.
- Constrained fields are cited as `data-model.md` + `Entity.field`: `exercises.fretboard` (§ 1 column) and `FretboardConfig.<key>` for the ten keys of the stored object (§ 2: `mode`, `root`, `scale`, `chord`, `chord_root`, `extras`, `highlights`, `strings`, `label`, `mirrored`). The canonical constraint lives there and is not repeated.

## Path Conventions

Single Phoenix project: `lib/fretmonk/`, `lib/fretmonk_web/`, `test/`, `assets/js/` (TypeScript client), `assets/test/` (Vitest), `e2e/` (Playwright), `priv/`, `docs/system-design/`.

---

## Phase 1: Setup

**Purpose**: Confirm the baseline and register shared configuration.

- [X] T001 Confirm the baseline is green before changes: `docker compose up -d --wait db`, then `mix compile --warnings-as-errors`, `mix test` and `npm --prefix assets test`; note any pre-existing failures
- [X] T002 [P] Add `"fretboard"` to `filter_parameters` in `config/config.exs` (R-16)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Storage, formula data, server validation, the shared theory module, the client model skeleton, tokens and the catalog. No user story starts until this is done.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Generate the migration with `mix ecto.gen.migration add_fretboard_to_exercises` and fill `priv/repo/migrations/<timestamp>_add_fretboard_to_exercises.exs`: add `exercises.fretboard` with the type, null, default and the named CHECK constraint `exercises_fretboard_shape` from `data-model.md` § 1; `down` drops the column
- [X] T004 [P] Create `assets/js/music/formulas.json` with `labels`, the 12 `scales`, the 16 `chords` (intervals and spelling overrides) and `families` exactly as in `data-model.md` § 3 tables; ids per research R-02
- [X] T005 [P] Write the failing table-driven test `test/fretmonk/exercises/fretboard_test.exs`: `modes/0`, `scales/0`, `chords/0` equal the ids in `formulas.json`; `base/1` for scale, chord and `both`; `decode/1` for `"blank"`, JSON string and map; one refused case per validation rule 1–5 of `data-model.md` § 3 (unknown key including `region`, `frets`, `caged`, `manual`, `notes_per_string`; unknown `FretboardConfig.mode`, `FretboardConfig.scale`, `FretboardConfig.chord`; `FretboardConfig.label` `"none"`; `FretboardConfig.root` or `FretboardConfig.chord_root` out of range; `FretboardConfig.extras` or `FretboardConfig.highlights` out of range or longer than 12; `FretboardConfig.strings` with 5 or 7 entries or a non-boolean; non-boolean `FretboardConfig.mirrored`); `normalize/1` examples of contracts/exercises-context.md § 1 and idempotence
- [X] T006 Implement `lib/fretmonk/exercises/fretboard.ex` (`Fretmonk.Exercises.Fretboard`, pure, `@external_resource` on `assets/js/music/formulas.json`): `modes/0`, `scales/0`, `chords/0`, `labels/0`, `base/1`, `decode/1`, `normalize/1`, `put_change/2` (single error `{:fretboard, "fretboard.error.invalid"}`), `has_diagram?/1`, `to_payload/2`; validates `FretboardConfig.mode`, `FretboardConfig.root`, `FretboardConfig.scale`, `FretboardConfig.chord`, `FretboardConfig.chord_root`, `FretboardConfig.extras`, `FretboardConfig.highlights`, `FretboardConfig.strings`, `FretboardConfig.label`, `FretboardConfig.mirrored` as cited in `data-model.md` § 2–3. Makes T005 pass
- [X] T007 Update `lib/fretmonk/exercises/exercise.ex`: add `field :fretboard, :map` (`exercises.fretboard`) and the virtual `has_fretboard`; `changeset/2` hands `"fretboard"` to `Fretboard.put_change/2` only when present (absent leaves the stored value untouched); `template_changeset/2` does not cast it (`data-model.md` § 1 Schema)
- [X] T008 [P] Extend `test/support/exercises_fixtures.ex` with a fretboard attrs helper (default config, JSON string and map forms, overrides per key)
- [X] T009 Extend `assets/js/music/theory.ts` per contracts/theory-and-model.md § 1: import `formulas.json`; types `ScaleId`, `ChordId`, `Family`, `Kind`, `Position`; `SCALES`, `CHORDS`, `openPitches`, `noteKey`, `base`, `intervalLabel` (chord overrides apply in `both`, scale-only columns use default labels), `family`, `positions` (frets 0–17, chord wins over scale), `crop`, `diagramName`, `hasSeventh`, `seventhToAdd` (R-07, `data-model.md` § 4)
- [X] T010 [P] Extend `assets/test/music_theory.test.ts` with the acceptance table of contracts/theory-and-model.md § 1, including the exhaustive SC-001 sweep (12 roots × 12 scales and 12 roots × 16 chords × 3 tunings against independently written pitch sets), spelling/family cases, crop cases and `diagramName` cases
- [X] T011 Create the `assets/js/fretboard/model.ts` skeleton: types `FretboardConfig` (`FretboardConfig.<key>` per `data-model.md` § 2) and `FretboardState`; `defaultConfig(mode)`, `normalize(config)` (same rules as the server: extras minus base, highlights ∩ (base ∪ extras), root added), `serialize(state)` (`"blank"` or compact JSON in key order), `fromPayload(p)`, `sameFretboard(a, b)` (by value) (data-model § 5, contracts/editor-form.md § 1)
- [X] T012 [P] Add the ten size tokens `size.fretboard-fret-height`, `size.fretboard-fret-height-session`, `size.fretboard-note`, `size.fretboard-note-session`, `size.fretboard-layer-note`, `size.fretboard-min-width`, `size.fretboard-string-label`, `size.degree-grid-label`, `size.degree-grid-min-width`, `size.degree-swatch` (values in research R-15) to `docs/system-design/tokens.json`, and the matching `--fm-size-*` lines by hand to `docs/system-design/tokens.css` and `assets/css/tokens.css` (no generator exists; departure recorded in plan.md Complexity Tracking; `design_tokens_test.exs` keeps them identical)
- [X] T013 [P] Add every client catalog key listed in contracts/ui-fretboard.md § 5 (with `one`/`other` plurals for `fretboard.preview`) and change `practice.tool.fretboard_scales` to "Fretboard & scales" in `assets/js/i18n/locales/en.json` and `assets/js/i18n/locales/pt-BR.json`
- [X] T014 [P] Add the server Gettext entries listed in contracts/ui-fretboard.md § 5 (section heading, hint, `fretboard.error.invalid`, summary rows, material text variants with fretboard including plurals, `plan.block.fretboard`) in `priv/gettext/default.pot`, `priv/gettext/errors.pot` and the `pt_BR` `.po` files, then `mix gettext.extract --merge`
- [X] T015 Migration defaults test in `test/fretmonk/migrations_test.exs`: an exercise row inserted without the new column reads back `NULL`; the CHECK constraint rejects a non-object `exercises.fretboard` (`data-model.md` `exercises.fretboard`)
- [X] T016 Run `mix ecto.migrate` (dev) and `MIX_ENV=test mix ecto.migrate`, then `mix test test/fretmonk/exercises/fretboard_test.exs test/fretmonk/migrations_test.exs` and `npm --prefix assets test -- music_theory`

**Checkpoint**: Storage, validation, formula data, theory module and model skeleton exist and pass; stories can begin.

---

## Phase 3: User Story 1 - Build a scale or chord diagram in the editor (Priority: P1) 🎯 MVP

**Goal**: The exercise editor has a Fretboard section; the user picks Blank, Scale, Chord or Scale + chord, root(s), scale and chord, and the board over frets 0–17 and the status line update immediately on the device.

**Independent Test**: Open an exercise, pick Scale, choose A Minor pentatonic, and verify the marked notes and the status line (quickstart § 3 step 1, first half).

### Tests for User Story 1

- [X] T017 [P] [US1] Write `assets/test/fretboard_model.test.ts` for `setMode`, `setRoot`, `setChordRoot`, `setScale`, `setChord` per the model table of contracts/theory-and-model.md § 2 (first non-Blank pick uses the default, Blank round trip restores, scale → layers uses root for both roots with chord `major`, layers → chord uses the chord root, a new base absorbs extras and drops hidden highlights, `serialize()` equals server `normalize` output)
- [X] T018 [P] [US1] Write `assets/test/fretboard_view.test.ts` for the board renderer: 6 × 18 cells, string 1 on top, each position's `data-kind`, `data-family`, `data-highlighted` and text, highlighted filled and plain hollow, scale-only layer notes smaller, status text for name and plural count
- [X] T019 [P] [US1] Write `assets/test/fretboard_editor.test.ts` for the hook: mode buttons, root chips, scale/chord selects with mode-dependent visibility (contracts/ui-fretboard.md § 1), hidden input `#exercise_fretboard` value and the `fm:fretboard-change` event on every change, Blank shows only `#fretboard-mode`
- [X] T020 [P] [US1] Add to `test/fretmonk_web/live/exercise_editor_live_test.exs` a render test: `#exercise-fretboard`, `#fretboard-heading`, `#fretboard-editor` with `data-initial` and `data-tuning`, hidden `#exercise_fretboard` present
- [X] T021 [P] [US1] Write `e2e/support/fretboard.ts` (board and grid helpers) and `e2e/tests/fretboard-editor.spec.ts` for quickstart § 3 step 1: Scale default C major with status, A Minor pentatonic positions, Chord, Scale + chord with `data-kind="scale"` positions, and a repaint under 200 ms after a click (SC-003)

### Implementation for User Story 1

- [X] T022 [US1] Implement the mode and carry-over transitions in `assets/js/fretboard/model.ts` (`setMode`, `setRoot`, `setChordRoot`, `setScale`, `setChord`, `setTuning`) each ending in `normalize`, plus `lastConfig` handling (data-model § 5); makes T017 pass
- [X] T023 [US1] Implement `assets/js/fretboard/view.ts` editor-density renderer with `el()`: neck grid, string names column from the tuning, fret numbers, nut, note circles with kind/family/highlight data attributes, mark styling per research R-08, and the status line text; makes T018 pass
- [X] T024 [US1] Implement `assets/js/fretboard/editor.ts` (`FretboardEditor` hook): mode segmented control, root and chord-root chips, scale and chord selects, board and status rendering, hidden input write and `fm:fretboard-change` dispatch (contracts/editor-form.md § 1); register the hook in `assets/js/app.ts`; makes T019 pass
- [X] T025 [US1] Add `.fretboard*` styles to `assets/css/app.css` using only `--fm-*` tokens (own scroll box at narrow widths, min width from `--fm-size-fretboard-min-width`, no `@apply`)
- [X] T026 [US1] Add `fretboard_section` to `lib/fretmonk_web/components/exercise_components.ex` (card after the Tablature section: `#exercise-fretboard`, `#fretboard-heading`, hint, `#fretboard-error`, `#fretboard-editor` with `phx-hook`, `phx-update="ignore"`, `data-initial`, `data-tuning`) and render it from `lib/fretmonk_web/live/exercise_editor_live.ex`; makes T020 pass
- [X] T027 [US1] Run `npm --prefix assets test -- fretboard`, `mix test test/fretmonk_web/live/exercise_editor_live_test.exs` and `npm --prefix e2e test -- fretboard-editor fretboard-save fretboard-practice`

**Checkpoint**: US1 works on its own: a diagram can be built and seen in the editor (saving follows in US4).

---

## Phase 4: User Story 2 - Show and highlight degrees (Priority: P1)

**Goal**: The twelve-interval grid, extras, highlights by family colors and the shortcuts work with the rules of the spec.

**Independent Test**: With A minor pentatonic press `#quick-thirds` and check every C has the third color and text "♭3" (quickstart § 3 step 1).

### Tests for User Story 2

- [X] T028 [P] [US2] Extend `assets/test/fretboard_model.test.ts` for `toggleExtra`, `toggleHighlight`, `highlightFamily`, `highlightAll`, `clearExtras`, `addSeventh` per the model table of contracts/theory-and-model.md § 2 (root stays highlighted, shortcut disabled on sus2, dim7 offers no add-seventh, diminished/augmented/maj6/min6/sus4 targets, shortcuts only add highlights)
- [X] T029 [P] [US2] Extend `assets/test/fretboard_view.test.ts` for the degree grid: twelve columns, Show states "scale"/"chord"/"extra"/"+" with `disabled` and reason names for base intervals, root highlight and hidden intervals, `aria-pressed`, 16 pt swatch, family colors by `data-family`
- [X] T030 [P] [US2] Extend `assets/test/fretboard_editor.test.ts` for grid and shortcut clicks: `#degree-show-<n>`, `#degree-highlight-<n>`, `#quick-thirds`, `#quick-fifths`, `#quick-sevenths` swapped for `#quick-add-seventh`, `#quick-all`, `#quick-reset` update board, hidden input and disabled states
- [X] T031 [P] [US2] Extend `e2e/tests/fretboard-editor.spec.ts` for quickstart § 3 step 1: `#quick-thirds` on A minor pentatonic gives "♭3" with `data-family="third"` on every C, diminished add-seventh adds ♭7, dim7 has no add-seventh chip

### Implementation for User Story 2

- [X] T032 [US2] Implement the degree and shortcut transitions in `assets/js/fretboard/model.ts` (`toggleExtra`, `toggleHighlight`, `highlightFamily`, `highlightAll`, `clearExtras`, `addSeventh`, availability predicates for each shortcut); makes T028 pass
- [X] T033 [US2] Add the degree grid renderer (rows Degree / Show / Highlight, `#fretboard-degrees`, cells `#degree-show-<0..11>` and `#degree-highlight-<0..11>`) to `assets/js/fretboard/view.ts`; makes T029 pass
- [X] T034 [US2] Wire grid and shortcut chips (`#fretboard-quick`) in `assets/js/fretboard/editor.ts`; makes T030 pass
- [X] T035 [US2] Add `.degree-grid*` and shortcut-chip styles to `assets/css/app.css` (44 pt buttons per Principle V, grid scrolls in its own box, `bg.selected` + `accent.default` for selection, tokens only)
- [X] T036 [US2] Run `npm --prefix assets test -- fretboard` and `npm --prefix e2e test -- fretboard-editor fretboard-save fretboard-practice`

**Checkpoint**: US1 and US2 together give a full, correct editor diagram.

---

## Phase 5: User Story 4 - Reopen restores the configuration (Priority: P1)

**Goal**: The diagram is saved with the exercise by the existing explicit Save, restored on reopen with every choice, counted as an unsaved change, removable with Blank, and shown in the library and the editor summary.

**Independent Test**: Configure layers (mode, scale root and scale, chord root and chord); Save; reopen; verify each choice (quickstart § 3 step 3). Extras, highlights, strings, note text and mirror round trips are added to the same spec by T063 once US2 and US3 exist.

### Tests for User Story 4

- [X] T037 [P] [US4] Extend `test/fretmonk/exercises_test.exs`: create and update store the normalized map (`exercises.fretboard`), `"blank"` stores `NULL`, absent leaves it untouched, an invalid value returns `fretboard: "fretboard.error.invalid"` and saves nothing else, a diagram-only change bumps `lock_version` and the old copy goes stale, a foreign exercise is not found, list rows carry `has_fretboard`
- [X] T038 [P] [US4] Extend `test/fretmonk_web/live/exercise_editor_live_test.exs`: save persists and pushes `fretboard:stored`, a forged value shows `#fretboard-error`, `validate` drops `"fretboard"`, recovery turns a valid recovered value into `data-initial` (invalid falls back to the stored value), Overwrite pushes `fretboard:stored`, Blank save removes the diagram
- [X] T039 [P] [US4] Extend `test/fretmonk_web/live/exercises_live_test.exs` for the material text variants of contracts/exercises-context.md § 2 ("1 video · tablature · fretboard", "fretboard", "2 videos · fretboard")
- [X] T040 [P] [US4] Extend `test/fretmonk_web/exercises_logging_test.exs` (log sentinel) and `test/fretmonk_web/catalog_coverage_test.exs` for `fretboard` and the new Gettext keys
- [X] T041 [P] [US4] Extend `assets/test/exercise_editor.test.ts` (dirty by value against `data-baseline`, `fm:fretboard-change` re-runs the check, `#summary-fretboard`) and `assets/test/fretboard_editor.test.ts` (adopts `fretboard:stored`, initial from `data-initial`) and `assets/test/catalog.test.ts` (both locales have every new key)
- [X] T042 [P] [US4] Write `e2e/tests/fretboard-save.spec.ts` for quickstart § 3 step 3: configure layers (mode, scale root and scale, chord root and chord; only US1 controls, so the spec passes in this phase), Save, reload, every control restored; change and navigate away shows the leave guard; Blank + Save removes "fretboard" from the library row

### Implementation for User Story 4

- [X] T043 [US4] Update `lib/fretmonk/exercises.ex`: list and search queries `select_merge` `has_fretboard: not is_nil(e.fretboard)`; `create_exercise/2` and `update_exercise/4` follow contracts/exercises-context.md § 1 (`exercises.fretboard`); makes T037 pass
- [X] T044 [US4] Update `lib/fretmonk_web/live/exercise_editor_live.ex`: drop `"fretboard"` from `validate`, render `#fretboard-error` from `form[:fretboard].errors`, recover a valid value into `data-initial` via `Fretboard.decode/1`, add `"fretboard"` to `data-baseline`, `push_event("fretboard:stored", %{value: …})` after save and Overwrite (contracts/editor-form.md §§ 2–3); makes T038 pass
- [X] T045 [US4] Update `lib/fretmonk_web/components/exercise_components.ex`: `material_text/3` with the fretboard variants, summary row `#summary-fretboard` (name or "Blank"); makes T039 pass
- [X] T046 [US4] Update `assets/js/exercise_editor.ts` (fretboard dirty by value against the baseline, listen to `fm:fretboard-change`, update `#summary-fretboard`) and `assets/js/fretboard/editor.ts` (adopt `fretboard:stored`, rebuild state with `fromPayload`); makes T041 pass
- [X] T047 [US4] Run `mix test test/fretmonk/exercises_test.exs test/fretmonk_web`, `npm --prefix assets test -- exercise_editor fretboard catalog` and `npm --prefix e2e test -- fretboard-save`

**Checkpoint**: A diagram survives save and reopen; US1, US2 and US4 form the editor MVP.

---

## Phase 6: User Story 5 - See the diagram during practice (Priority: P1)

**Goal**: The Plan screen turns "Fretboard & scales" on and off per block, and the session shows the cropped diagram (or the no-diagram notice) in a tool tab, computed on the device and visible offline.

**Independent Test**: Turn the tool on for a block whose exercise has a diagram, open the session, verify the cropped diagram and "Frets …" (quickstart § 3 step 5).

### Tests for User Story 5

- [X] T048 [P] [US5] Extend `test/fretmonk/plans_test.exs`: `day_blocks` gives `fretboard: nil` or the stored map plus `tuning` (`Fretboard.to_payload/2`), and `set_tool` accepts `fretboard_scales` and still refuses `tuner` and `recorder` with `plan.error.tool_unavailable`
- [X] T049 [P] [US5] Extend `test/fretmonk_web/live/plan_live_test.exs`: `#block-fretboard` chip next to `#block-metronome` inside `#block-tools`, `aria-pressed` from `block.tools`
- [X] T050 [P] [US5] Extend `assets/test/practice_session.test.ts` (`BUILT_TOOLS`, `toolTabs` offers `fretboard_scales` whenever the block has the tool on, order metronome, tuner, recorder, fretboard_scales, `fretboard` mapped from the load reply, absent treated as null) and `assets/test/practice_engine.test.ts` (panel `#practice-fretboard` with `role="img"`, `#practice-fretboard-legend`, `#practice-fretboard-frets` "Frets 0–17" for a whole-neck diagram and "Frets 0–15" for chord C major with only string 1 on, notice `#practice-fretboard-empty` with `#practice-fretboard-edit` for null or zero notes, no request on block focus, a render error never reaches the timer)
- [X] T051 [P] [US5] Extend `assets/test/plan_board.test.ts` for `toggleTool(tool)` enqueuing `set_tool` for `fretboard_scales` and the chip state in `assets/js/plan/render.ts`
- [X] T052 [P] [US5] Extend `assets/test/fretboard_view.test.ts` for the session mode: crop applied, session density, `role="img"` and `aria-label` from `fretboard.diagram`, not focusable, no per-position names
- [X] T053 [P] [US5] Write `e2e/tests/fretboard-practice.spec.ts` for quickstart § 3 step 5: `#block-fretboard` persists across reload, session tab shows `#practice-fretboard` "Frets 0–17" (the "Frets 0–15" case for chord C major with only string 1 on needs the US3 string toggle, so it is covered here by the T050 Vitest and added to this spec by T063; widening cases stay in the T010 `crop` Vitest table), offline block switching leaves the diagram unchanged with no request, a Blank exercise shows `#practice-fretboard-empty` with the edit link, tool off shows no tab

### Implementation for User Story 5

- [X] T054 [US5] Update `lib/fretmonk/plans/tool.ex` (`@settable [:metronome, :fretboard_scales]`) and `lib/fretmonk/plans.ex` (`day_blocks` selects `fretboard` and returns `fretboard: Fretboard.to_payload(...)` per block, per contracts/practice-payload.md § 1); makes T048 pass
- [X] T055 [US5] Add the `#block-fretboard` chip (`plan.block.fretboard`) to the Plan screen block editor in `lib/fretmonk_web/live/plan_live.ex` (or its component) and update `assets/js/plan/render.ts` and `assets/js/plan/board.ts` (`toggleMetronome` → `toggleTool(tool)`); makes T049 and T051 pass
- [X] T056 [US5] Add the session read-only mode to `assets/js/fretboard/view.ts` (crop from `theory.crop`, session density, `role="img"` with `fretboard.diagram`, legend, `Frets {from}–{to}` caption); makes T052 pass
- [X] T057 [US5] Update `assets/js/practice/session.ts` (`PracticeBlock.fretboard`, `BUILT_TOOLS`, `toolTabs`) and `assets/js/practice/engine.ts` (fretboard tool panel rendered from memory under the existing render guard, notice with edit link to `/exercises/:exercise_id`); makes T050 pass
- [X] T058 [US5] Add session-density fretboard styles to `assets/css/app.css` (tokens only)
- [X] T059 [US5] Run `mix test test/fretmonk/plans_test.exs test/fretmonk_web/live/plan_live_test.exs`, `npm --prefix assets test -- practice plan_board fretboard` and `npm --prefix e2e test -- fretboard-practice`

**Checkpoint**: A configured diagram is visible in practice, offline-safe; the P1 stories are complete.

---

## Phase 7: User Story 3 - Strings, note text, mirror, legend, status and tuning (Priority: P2)

**Goal**: Strings can be turned off, note text switches between interval and note name, the neck mirrors for left-handed players, the legend lists the mark types present, "no notes marked" shows when empty, and tuning changes recompute the diagram with a warning that names it.

**Independent Test**: Turn every string off and read the status line; switch note text and mirror and verify the board changes (quickstart § 3 steps 2 and 4).

### Tests for User Story 3

- [X] T060 [P] [US3] Extend `assets/test/fretboard_model.test.ts` for `toggleString`, `setLabel`, `toggleMirror`, count 0 with all strings off, and `setTuning` recompute; extend `assets/test/tablature_model.test.ts` / `tablature_editor.test.ts` for `needsTuningConfirm(state, fretboardActive)` (fretboard only, tablature only, both, neither) with the three warning keys and the `fm:tuning-change` event (Continue dispatches, Cancel does not)
- [X] T061 [P] [US3] Extend `assets/test/fretboard_view.test.ts` for off strings faded, note text interval vs note name (sharps only, C♯ never D♭), mirrored fret order with upright text, legend listing only present types (Root, Third, Fifth, Seventh, Other, Note, Scale layer), "no notes marked" with the empty board still rendered, every position with text (SC-004)
- [X] T062 [P] [US3] Extend `assets/test/fretboard_editor.test.ts` for `#fretboard-string-<1..6>`, `#fretboard-label`, `#fretboard-mirror` (`aria-pressed`), `#fretboard-legend`, `#fretboard-status` (`aria-live="polite"`) and a recompute on `fm:tuning-change`
- [X] T063 [P] [US3] Extend `e2e/tests/fretboard-editor.spec.ts` for quickstart § 3 steps 2 and 4: strings off one by one, "no notes marked", Note name uses sharps, mirror puts fret 0 rightmost, Drop D warning names the fretboard, Cancel keeps Standard, Continue recomputes (string 6 open = D); extend `e2e/tests/fretboard-save.spec.ts` so layers + extras + highlights + two strings off + note names + mirror survive Save and reload (quickstart § 3 step 3); extend `e2e/tests/fretboard-practice.spec.ts` so chord C major with only string 1 on states "Frets 0–15" in the session (quickstart § 3 step 5)

### Implementation for User Story 3

- [X] T064 [US3] Implement `toggleString`, `setLabel`, `toggleMirror` and the empty-count state in `assets/js/fretboard/model.ts`; makes the model part of T060 pass
- [X] T065 [US3] Add off-string fading, note-name text, mirroring via CSS `order`, the legend (`#fretboard-legend`) and the "no notes marked" status to `assets/js/fretboard/view.ts`; makes T061 pass
- [X] T066 [US3] Wire string chips, note-text segmented control, mirror toggle, legend and status (`aria-live`) in `assets/js/fretboard/editor.ts`, and the `fm:tuning-change` listener calling `setTuning`; makes T062 pass
- [X] T067 [US3] Update `assets/js/tablature/model.ts` (`needsTuningConfirm(state, fretboardActive)`) and `assets/js/tablature/editor.ts` (read `#exercise_fretboard`, warning variant, dispatch `fm:tuning-change` on the form after a confirmed or unneeded change per contracts/editor-form.md § 4); makes the tablature part of T060 pass
- [X] T068 [US3] Add legend, off-string and mirror styles to `assets/css/app.css` (tokens only, string-off opacity token)
- [X] T069 [US3] Run `npm --prefix assets test -- fretboard tablature` and `npm --prefix e2e test -- fretboard-editor fretboard-save fretboard-practice`

**Checkpoint**: The diagram is complete and understandable without color.

---

## Phase 8: User Story 6 - Keyboard, screen reader and plan copies (Priority: P2)

**Goal**: Every control is keyboard operable with accessible names, the board is one tab stop with arrow-key focus and named positions, narrow screens scroll inside their own boxes, and plan copies carry the diagram independently.

**Independent Test**: Operate every control by keyboard only; copy a plan whose exercise has a diagram (quickstart § 3 steps 6 and 7).

### Tests for User Story 6

- [X] T070 [P] [US6] Extend `assets/test/fretboard_model.test.ts` for `moveFocus` (arrows with edge stops, Left/Right swapped when mirrored) and `assets/test/fretboard_view.test.ts` for position names ("String B, fret 13, C, third", "… empty") and `aria-activedescendant` → `#fb-pos-<s>-<f>`
- [X] T071 [P] [US6] Extend `test/fretmonk/plans_test.exs` and `test/fretmonk/gallery_test.exs`: `insert_copy/2` carries the full `exercises.fretboard` configuration, editing either side afterwards never changes the other, templates stay Blank
- [X] T072 [P] [US6] Write `e2e/tests/fretboard-a11y.spec.ts` (Tab reaches every control with visible focus, arrows on `#fretboard-board` move focus and name "String G, fret 2, A, root", axe clean in editor and session) and `e2e/tests/fretboard-layout.spec.ts` (at 320 and 1440 no page overflow, board and grid scroll in their own boxes, targets ≥ 44 including grid buttons, except board positions)

### Implementation for User Story 6

- [X] T073 [US6] Implement `moveFocus` in `assets/js/fretboard/model.ts` and, in `assets/js/fretboard/view.ts` and `assets/js/fretboard/editor.ts`, `#fretboard-board` as `tabindex="0"` `role="group"` with `aria-activedescendant`, `id` and `aria-label` per position, visible inset focus, arrow keys handled; makes T070 pass
- [X] T074 [US6] Audit every editor control for an accessible name and `aria-pressed` on toggles (mode, roots, strings, label, mirror, grid, shortcuts) in `assets/js/fretboard/view.ts` and `assets/js/fretboard/editor.ts`; fix gaps found by T072
- [X] T075 [US6] Update `lib/fretmonk/plans.ex` `insert_copy/2` and `lib/fretmonk/gallery.ex` `locked_templates` to select and write `fretboard` (value copy); makes T071 pass
- [X] T076 [US6] Run `mix test test/fretmonk/plans_test.exs test/fretmonk/gallery_test.exs`, `npm --prefix assets test -- fretboard` and `npm --prefix e2e test -- fretboard-a11y fretboard-layout`

**Checkpoint**: All six stories work and are independently verifiable.

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T077 [P] Update `docs/system-design/03-domain-components.md` § 11–12 (one tab stop and arrow keys, no no-text mode, legend Third/Fifth/Seventh, built states) and `docs/system-design/06-screens.md` (editor and session fretboard rows built in this slice; manual and regions marked as later slices) and `docs/system-design/04-patterns.md` § 4.2 (drop degree grid buttons (40) from the exceptions: they are 44 per Principle V) (R-15)
- [X] T078 [P] Run `mix gettext.extract --merge --check-up-to-date` and `mix test test/fretmonk_web/catalog_coverage_test.exs` so both locales are complete
- [X] T079 Walk quickstart § 3 steps 1–7 against the running app and fix any deviation
- [X] T080 Run `scripts/check.sh` (format, compile with warnings as errors, gettext, `mix test`, `tsc`, vitest, Playwright) and fix findings
- [X] T081 Run `mix precommit` and fix any pending issues

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → **Foundational (2)** → all user stories.
- Foundational blocks everything; T006 needs T004 and T005; T007 needs T003 and T006; T009 needs T004; T011 needs T009; T015 needs T003; T016 needs T003–T015.
- **US1 (3)** first; **US2 (4)** extends US1's model, view and hook (T022–T024) and starts after US1.
- **US4 (5)** needs US1 (hidden input, section) and Foundational server pieces; independent of US2 and US3 (T042 uses only US1 controls; the extras, highlights, strings, note text and mirror round trips are added by T063 in US3).
- **US5 (6)** needs only Foundational plus the view from US1 (T023, extended by T056); it can run in parallel with US2 and US4 if T056 is sequenced after T023.
- **US3 (7)** extends the same model, view and hook files; start after US1 and US2. T063 also extends the US4 and US5 e2e specs, so it runs after T042 and T053. T067 touches the tablature editor only.
- **US6 (8)**: T075 (copy) needs only Foundational; T073–T074 start after US1, US2 and US3.
- **Polish (9)** after all wanted stories.

### Within a story

Tests first (expected to fail), then model → view → hook → server component/LiveView → run checks.

### Parallel opportunities

- Phase 2: T004, T005, T008, T010, T012, T013, T014 touch different files.
- US1 tests T017–T021 are all different files.
- US4 tests T037–T042 and US5 tests T048–T053 are different files and can be written in parallel once Phase 2 is done.
- US6 copy work (T071, T075) can run alongside any UI story.

### Parallel example: User Story 1 tests

```text
T017 assets/test/fretboard_model.test.ts
T018 assets/test/fretboard_view.test.ts
T019 assets/test/fretboard_editor.test.ts
T020 test/fretmonk_web/live/exercise_editor_live_test.exs
T021 e2e/tests/fretboard-editor.spec.ts
```

---

## Implementation Strategy

### MVP first

1. Phase 1 and Phase 2.
2. Phase 3 (US1), Phase 4 (US2) and Phase 5 (US4): build, degree-highlight, save and reopen a diagram. Stop and validate with quickstart § 3 steps 1 and 3.
3. Phase 6 (US5) delivers the study payoff in practice; validate with step 5.

### Incremental delivery

1. Add US3 (strings, text, mirror, legend, tuning) → validate steps 2 and 4.
2. Add US6 (keyboard, a11y, copy) → validate steps 6 and 7.
3. Polish, `scripts/check.sh`, `mix precommit`.

## Notes

- No new Hex or npm dependency is added (plan summary).
- Interval symbols live in `formulas.json`, not the catalog (plan Complexity Tracking).

### Pre-merge manual verification

These steps need a person and are not task checkboxes. Record the results in the PR description (quickstart § 4).

- Compare the editor fretboard section and the session tool panel with `docs/system-design/screens/exercise-editor.png` and `session.png` at 1440 wide, and check both at 320 wide (Principle VIII).
- Grayscale legibility check of a layers diagram (SC-004) by eye.
- SC-002 (pentatonic with thirds highlighted in under a minute on first use) with one person.

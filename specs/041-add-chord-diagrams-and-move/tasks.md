# Tasks: Chord Diagrams and Material/Tools Split

**Input**: Design documents from `/specs/041-add-chord-diagrams-and-move/`

**Prerequisites**: plan.md, spec.md, research.md (R-01…R-19), data-model.md, contracts/contexts.md, contracts/ui.md, quickstart.md

**Tests**: Included. The plan (R-16) and SC-007 require ExUnit, Vitest and Playwright coverage.

**Organization**: Grouped by user story. Constrained fields cite `data-model.md` and `Entity.field`; the canonical rules are not restated.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1–US5, from spec.md
- Paths are relative to the repository root (single Phoenix project; client in `assets/`, browser tests in `e2e/`)

---

## Phase 1: Setup

- [X] T001 Start the database with `docker compose up --wait db` and confirm the baseline is green with `mix test` and `npm --prefix assets test` (quickstart.md "Set up")
- [X] T002 Generate the migration with `mix ecto.gen.migration add_chords_to_exercises` and implement it in `priv/repo/migrations/<ts>_add_chords_to_exercises.exs`: add the column and check named in data-model.md `exercises.chords` (§ 1.1), with a reversible `down`
- [X] T003 [P] Create the empty client folder `assets/js/chords/` and register a placeholder `ChordEditor` hook entry point in `assets/js/app.ts` (full hook comes in US1)

---

## Phase 2: Foundational (blocking)

**Purpose**: the server chord validator, schema field, tool-set model and shared fixtures. Every story depends on these.

- [X] T004 [P] Write ExUnit tests for `Fretmonk.Exercises.Chords` in `test/fretmonk/exercises/chords_test.exs`: valid/invalid shapes per data-model.md `Chord.name`, `Chord.starting_fret`, `Chord.strings`, `Chord.barre`, `String.row`, `String.finger`, `Barre.row`, `Barre.from`; the "something fretted or barre" rule; the 12-chord limit before element validation (`decode/1` → `:limit`); idempotent `normalize/1`; `decode(nil)`/`decode("")`
- [X] T005 Implement `Fretmonk.Exercises.Chords` in `lib/fretmonk/exercises/chords.ex` per contracts/contexts.md § 1 and the field rules of data-model.md § 1.2–1.5 (`Chord.name`, `Chord.starting_fret`, `Chord.strings`, `Chord.barre`, `String.state`, `String.row`, `String.finger`, `Barre.row`, `Barre.from`, the "fretted or barre" rule, the 12-chord limit) (`decode/1`, `normalize/1`, `valid_chord?/1`, `put_change/2`, `real_fret/2`, `max_chords/0`, `max_name/0`); exact key set, name counted in codepoints
- [X] T006 Add `field :chords` (`exercises.chords` per data-model.md § 1.1), virtual `chord_count`, `put_chords/1` and `check_constraint` (`exercises_chords_valid`, `chords.error.limit`) to `lib/fretmonk/exercises/exercise.ex`; call `put_chords/1` from `changeset/2` and `template_changeset/2`; a missing `chords` param leaves the stored list unchanged (data-model.md § 1.5)
- [X] T007 Run `mix ecto.migrate` and the test DB migration; confirm T004 passes
- [X] T008 [P] Add `Tool.settable/0` (metronome, tuner, recorder), `Tool.readable/0` and `Tool.readable/1` (ordered, deduped, unknown dropped) while keeping `Tool.values/0` unchanged (data-model.md § 3 `plan_blocks.tools`) in `lib/fretmonk/plans/tool.ex`, with tests in `test/fretmonk/plans/tool_test.exs`
- [X] T009 [P] Extend fixtures with chord builders (valid chord, barre chord, above-first-fret chord) and a legacy `fretboard_scales` block fixture in `test/support/exercises_fixtures.ex`, `test/support/plans_fixtures.ex` and `test/support/publications_fixtures.ex`
- [X] T010 [P] Add the two server error keys (`chords.error.invalid`, `chords.error.limit`) to the gettext `errors` domain in `priv/gettext/errors.pot`, `priv/gettext/en/LC_MESSAGES/errors.po`, `priv/gettext/pt_BR/LC_MESSAGES/errors.po`

**Checkpoint**: validator, schema and tool model ready.

---

## Phase 3: User Story 1 — Author draws chords (P1) 🎯 MVP

**Goal**: author builds, edits, reorders and removes chords in the exercise editor and saves them with the exercise.

**Independent Test**: create an exercise with a barre chord and a chord starting above fret 1, save, reload, confirm both persist in order (SC-002).

### Tests

- [X] T011 [P] [US1] Vitest for the client model in `assets/test/chords_model.test.ts`: every transition in data-model.md § 2 (markers, cells, finger, stepper clamp 1–15, barre toggle defaults, preset, add/save/clear/edit/move/remove, limit of 12, `touched`, error order name → empty)
- [X] T012 [P] [US1] Vitest for `assets/js/chords/alt.ts` in `assets/test/chords_alt.test.ts`: label lists all six strings, finger and barre; real fret = `starting_fret + row − 1`
- [X] T013 [P] [US1] Vitest for the SVG renderer in `assets/test/chords_view.test.ts`: three sizes, single `role="img"`, drawing `aria-hidden`, no nut above fret 1, caption, no data colours
- [X] T014 [P] [US1] Vitest for the hook in `assets/test/chords_editor.test.ts`: ids from contracts/ui.md § 1, hidden `#exercise_chords` holds the list only (never the draft), `fm:chords-change` `draftTouched`, `chords:stored` reset, `role="alert"` error
- [X] T015 [P] [US1] LiveView tests in `test/fretmonk_web/live/exercise_editor_live_test.exs`: `#exercise-chords` order between tablature and fretboard, `#summary-chords`, save/recover/overwrite/save-as-new carry chords, `"validate"` drops `chords`, stale-tab check unchanged, 13th chord rejected with `chords.error.limit`, invalid shape rejected with `chords.error.invalid`
- [X] T016 [P] [US1] Context tests in `test/fretmonk/exercises_test.exs`: create/update persist order, missing param keeps list, `chord_count` in the list query, DB check rejects > 12, existing rows default to `[]` (FR-004)

### Implementation

- [X] T017 [P] [US1] Implement the pure chord model in `assets/js/chords/model.ts` (draft state and transitions from data-model.md § 2; client validation of `Chord.name` and the "fretted or barre" rule per data-model.md § 7)
- [X] T018 [P] [US1] Implement presets C, G, D, Am, Em, F, Bm from the design source in `assets/js/chords/presets.ts` (fixed fingerings, no pitch computation, R-04)
- [X] T019 [P] [US1] Implement the text alternative builder in `assets/js/chords/alt.ts` using the `chord.alt.*` strings and `format.ordinal`
- [X] T020 [US1] Implement the SVG chord box renderer (small 150, session 190, editor ≤ 300, interactive variant with 44-point buttons) in `assets/js/chords/view.ts`; depends on T017, T019
- [X] T021 [US1] Implement the `ChordEditor` hook in `assets/js/chords/editor.ts` (DOM ids per contracts/ui.md § 1, list in hidden input, `fm:chords-change`, `chords:stored`, cards with move/edit/remove, limit hint, keyboard operable); depends on T017–T020
- [X] T022 [US1] Register `ChordEditor` in `assets/js/app.ts` and extend `assets/js/exercise_editor.ts` with `chordsDirty` + `draftTouched`, summary row update and `materialParts` chords
- [X] T023 [US1] Add CSS for the chord box, editor, list cards and stepper to `assets/css/app.css` using `--fm-*` tokens only; the card being edited uses the selected state (`color.bg.selected` background, `color.accent.default` border) per contracts/ui.md § 1 and 03 § 28.5, and 03 § 28.5's "accent border" sentence is updated to name the selected state; add any missing geometry token first to `docs/system-design/tokens.json` and regenerate `docs/system-design/tokens.css` (R-06)
- [X] T024 [US1] Add `chord_section/1` and the `#summary-chords` row to `lib/fretmonk_web/components/exercise_components.ex`; reword the fretboard intro to `fretboard.hint` (FR-018)
- [X] T025 [US1] Update `lib/fretmonk_web/live/exercise_editor_live.ex` per contracts/contexts.md § 9 (`exercise[chords]` param, `without_hook_fields/1`, `chords:stored`, `recovered_chords/1`, `baseline_json/1`, `template_values/1`, `chords_draft` assign)
- [X] T026 [US1] Update `lib/fretmonk/exercises.ex`: accept `"chords"` (JSON string or list) in `create_exercise/3`/`update_exercise/4`, select `chord_count` in the list queries (`exercises.ex:60,98`)
- [X] T027 [P] [US1] Add editor strings (`editor.chords.*` incl. `editor.chords.limit`, `chord.alt.*`) to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json`; add `editor.chords.title`, `editor.chords.intro`, `editor.summary.chords(.count/.none)`, reworded `editor.summary.note` and `fretboard.hint` to the gettext catalogs in `priv/gettext/`; mirror in `docs/system-design/strings.en-US.json` and `strings.pt-BR.json`
- [X] T028 [P] [US1] Playwright specs `e2e/tests/chords-editor.spec.ts` and `e2e/tests/chords-a11y.spec.ts` (+ helper `e2e/support/chords.ts`): preset → edit → add → save → reload persists in order; barre and above-fret chords; errors; keyboard-only path; 44-point targets
- [X] T029 [P] [US1] Playwright layout spec `e2e/tests/chords-layout.spec.ts`: 12 chords and a 30-character name at 320 with no horizontal overflow

**Checkpoint**: US1 independently shippable (authoring + persistence).

---

## Phase 4: User Story 2 — Chords and fretboard as session material (P1)

**Goal**: session material card shows tablature, chords, fretboard, clips, audio in that order; no tool required.

**Independent Test**: open sessions for an exercise with chords + diagram and one with neither; blocks appear/absent in order (SC-005).

### Tests

- [X] T030 [P] [US2] Vitest updates in `assets/test/practice_material.test.ts`, `practice_render.test.ts`, `practice_session.test.ts`: order, chords block only when present, fretboard only with a diagram, per-block `try/catch` isolation, `role="img"` per box
- [X] T031 [P] [US2] ExUnit in `test/fretmonk/plans_test.exs` and `test/fretmonk_web/live/practice_live_test.exs`: `day_blocks` payload carries `chords`; `material_payloads/1` returns chords
- [X] T032 [P] [US2] Playwright `e2e/tests/chords-practice.spec.ts`; rewrite `e2e/tests/fretboard-practice.spec.ts`, `fretboard-layout.spec.ts`, `fretboard-a11y.spec.ts` so the fretboard shows as material with no tool

### Implementation

- [X] T033 [US2] Return `chords` from `material_payloads/1` in `lib/fretmonk/exercises.ex`; add `chords` beside `fretboard` and `tab_*` in `day_blocks/2` in `lib/fretmonk/plans.ex` (contracts/contexts.md § 2, § 4)
- [X] T034 [US2] Update `assets/js/practice/material.ts`, `render.ts`, `session.ts`, `engine.ts`: material order, `#practice-material-chords-heading`/`#practice-chords`, `#practice-material-fretboard-heading`/`#practice-fretboard-host`, remove `#practice-fretboard-empty` and `#practice-fretboard-edit` (contracts/ui.md § 3)
- [X] T035 [P] [US2] Add `practice.material.chords` and `practice.material.fretboard` to both client locale files; remove `fretboard.empty` / `fretboard.edit_link` from client and gettext catalogs when no caller remains
- [X] T036 [P] [US2] Add session-size chord CSS to `assets/css/app.css` (tokens only)

**Checkpoint**: US1 + US2 deliver the visible value.

---

## Phase 5: User Story 3 — Three tools only (P2)

**Goal**: tools card shows switched-on built tools as wells; plan editor offers only the metronome chip; legacy `fretboard_scales` ignored everywhere.

**Independent Test**: block editor has one chip; a block stored with `fretboard_scales` opens and runs with no error (SC-004).

### Tests

- [X] T037 [P] [US3] ExUnit for every read path in `test/fretmonk/plans_test.exs`, `gallery_test.exs`, `publications_test.exs`, `data_export_test.exs`: legacy value filtered from practice/plan payloads, block duplicate, plan duplicate SQL copy, `insert_copy/3`, gallery `locked_blocks`, new snapshots, "unpublished changes" comparison, export; `set_tool "fretboard_scales"` → `plan.error.tool_unavailable`
- [X] T038 [P] [US3] Vitest updates in `assets/test/plan_render.test.ts`, `plan_board.test.ts`, `practice_engine.test.ts`, `practice_render.test.ts`: `PLAN_TOOL_CHIPS = ["metronome"]`, wells without tabs, unknown tool values ignored
- [X] T039 [P] [US3] Playwright: update `e2e/tests/practice-tools.spec.ts` and `plan-block.spec.ts`; keep one spec seeding legacy `tools: ["fretboard_scales"]` that must run with no error (plan "Notes for tasks"); replace `toolTab` with a well helper in `e2e/support/practice.ts`

### Implementation

- [X] T040 [US3] Apply `Tool.readable/1` in `lib/fretmonk/plans.ex` (`day_blocks/2`, `block_view`, `copy_blocks` SQL `array_remove(tools, 'fretboard_scales')`, block duplicate, `insert_copy/3`) and make `run_op("set_tool")` return `plan.error.tool_unavailable` for non-settable values
- [X] T041 [P] [US3] Apply `Tool.readable/1` in `lib/fretmonk/gallery.ex` (`locked_blocks`) and `lib/fretmonk/data_export.ex` (`block/2`)
- [X] T042 [US3] Add `Snapshot.readable/1`, `tools/1` filtering and `block/2` via `Tool.readable/1` in `lib/fretmonk/publications/snapshot.ex`; compare against `Snapshot.readable(publication.content)` at `lib/fretmonk/publications.ex:291` and `:487` (R-12)
- [X] T043 [US3] Replace tabs with wells in the tools card (`#practice-tools`, `#practice-tool-wells`, `#practice-tool-metronome`, `#practice-tools-none`; remove tab ids and fretboard panel) in `assets/js/practice/render.ts`, `engine.ts`, `session.ts`; base 300 / max 520 CSS in `assets/css/app.css` (R-09)
- [X] T044 [P] [US3] Limit plan chips to the metronome (remove fretboard chip, `#block-fretboard`) in `assets/js/plan/render.ts`, `board.ts`, `model.ts`
- [X] T045 [P] [US3] Remove `practice.tool.fretboard_scales` and `plan.block.fretboard` from client locales, `lib/fretmonk_web/fretboard_catalog.ex` and gettext/`docs/system-design/strings.*.json`; add `plan.error.tool_unavailable` if missing

**Checkpoint**: model corrected; legacy data safe.

---

## Phase 6: User Story 4 — Chords travel with the exercise (P2)

**Goal**: chords survive template customization, gallery/team copies, publication, export, team content and account deletion.

**Independent Test**: customize a template, copy a gallery plan, export data; chords present and independent in each (SC-002).

### Tests

- [X] T046 [P] [US4] ExUnit: `test/fretmonk/templates_test.exs`, `team_content_test.exs` (unchanged push is a no-op, changed list rewritten, `chords_invalid`/`chords_limit` problems), `gallery_test.exs`, `plans_test.exs` (copies independent of source), `publications_test.exs` (snapshot key only when non-empty so existing publications stay "unchanged"), `data_export_test.exs` (`chords` always present, `format_version` 1), `accounts_test.exs` (deletion cascade)
- [X] T047 [P] [US4] Playwright `e2e/tests/templates-chords-copy.spec.ts`: customize template, copy gallery plan, export

### Implementation

- [X] T048 [P] [US4] Carry chords in `Templates.display_attrs/2` (`lib/fretmonk/templates.ex`); add `chords` to `@item_fields` and embedded field (`data-model.md` § 6) in `lib/fretmonk/templates/input.ex`; validate via `Chords.decode/1` + `normalize/1` in `lib/fretmonk/templates/material_input.ex`; include in `from_exercise/1`, `from_input/1`, `build/7` in `lib/fretmonk/templates/material.ex`
- [X] T049 [P] [US4] Add `"chords"` (emitted only when non-empty) to `exercise/2`, `template/1` and `detail_exercise/1` (`material.chords`) in `lib/fretmonk/publications/snapshot.ex` (data-model.md § 4)
- [X] T050 [P] [US4] Add `{"chords", e.chords}` to `exercise/2` in `lib/fretmonk/data_export.ex` (format version unchanged; data-model.md § 5)
- [X] T051 [US4] Copy chords in `Plans.insert_copy/3` and gallery `locked_templates/2`/`plan_exercises`/`fetch_plan_template` in `lib/fretmonk/plans.ex` and `lib/fretmonk/gallery.ex`; add the read-only `#template-material-chords` part (`MaterialView` hook, `data-chords`) in `lib/fretmonk_web/components/exercise_components.ex` and `assets/js/material_view.ts`
- [X] T052 [P] [US4] Let `lib/fretmonk_web/controllers/test_support_controller.ex` seed chords on exercises and templates while still accepting `"fretboard_scales"` in block tools (contracts/contexts.md § 8)

---

## Phase 7: User Story 5 — Lists and strings (P3)

**Goal**: list and published plan count chords; strings complete in both languages.

**Independent Test**: list, published plan, landing and editor in PT and EN (SC-007).

- [X] T053 [P] [US5] Tests: `test/fretmonk_web/exercise_components_test.exs`, `exercises_live_test.exs`, `catalog_coverage_test.exs`, `assets/test/material_view.test.ts`, `catalog.test.ts` (plural `exercises.material.chords` in both locales, no leftover fretboard-tool label, landing `landing.facts.tools.*` unchanged)
- [X] T054 [US5] Extend `material_text/1` (order videos, audio, tablature, chords, fretboard; `ngettext` keys `exercise.material.part.chords.one/other`) in `lib/fretmonk_web/components/exercise_components.ex`; use it for the published plan rows in `lib/fretmonk_web/components/gallery_components.ex` (≈ lines 426, 835)
- [X] T055 [P] [US5] Add the plural keys to gettext catalogs and `assets/js/i18n/locales/*.json`; run `mix gettext.extract --merge` so `--check-up-to-date` passes

---

## Phase 8: Polish & Cross-Cutting

- [X] T056 Update `docs/system-design/06-screens.md` §2 registry rows, §3 chord and session states, §8 "Practice" tabs sentence → wells (R-18, FR-020); add the 12-chord limit note to `docs/system-design/03-domain-components.md` §28
- [X] T057 Add chord and tool-well states to `e2e/support/conformance.ts` audit visits for `/exercises/new`, `/exercises/:id`, `/practice`, `/plan/:id`, `/exercises` (both themes, 1440 and 320)
- [X] T058 [P] Run `npm --prefix assets run typecheck` and `npm --prefix assets test`; fix findings
- [X] T059 Run `mix precommit` and fix every pending issue (includes `gettext.extract --check-up-to-date`)
- [X] T060 Run the full Playwright suite per quickstart.md "Automated validation" (chords, a11y, conformance green; remaining failures are unrelated to 041: `/account/export` 320 +40% nav overflow, publish-plan audit entries `/plan/:id/publish/update` and `/plan/:id` withdraw panel colours)
- [X] T061 Draft the PR description stating the C-17 choice (legacy `fretboard_scales` kept in storage and ignored on read) and list the items of the `### Pre-merge manual verification` section at the end of this file (1440 picture comparison, 320 visual check) as plain text, not checkboxes

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 → stories. Phase 2 blocks everything.
- **US1** needs Phase 2 only. **US2** needs T033 (server payload), the T020 renderer from US1 and CSS T023; can start once those exist. **US3** needs T008; independent of US1/US2 on the server side, but T043 shares `practice/*.ts` files with T034 (do US2 first). **US4** needs T005–T006 and T020 (for `MaterialView`). **US5** needs T024 and T051.
- Polish last.
- Within a story: tests → model/server → client → components → e2e.

## Parallel Examples

- **Foundational**: T004, T008, T009, T010 together.
- **US1**: T011–T016 (tests) together; T017, T018, T019 together; T027, T028, T029 together.
- **US3**: T041, T044, T045 together after T040.
- **US4**: T048, T049, T050, T052 together (different files).

## Implementation Strategy

- **MVP**: Phases 1–2 + US1 (authoring and persistence), then US2 so chords reach practice (both P1).
- **Increment 2**: US3 (model correction, legacy safety), then US4 (copy paths). Both P2.
- **Increment 3**: US5, docs and audit, `mix precommit`, Playwright.
- Stop and validate after each checkpoint using the story's Independent Test.

### Pre-merge manual verification

Performed by the operator before merging; not autonomous tasks. Results are recorded in the PR description.

- Compare `/exercises/new` (chord section with a list and a card being edited), `/practice` (tools wells and the material card with chords and the fretboard), `/plan/:id` (block editor chips), `/exercises` (material column), and the template view and published plan (`/exercises/:id` for a template, `/gallery/plans/:key`, `/gallery/publications/:id` and their exercise detail routes; read-only chords in the material and the summary line) with `docs/system-design/screens/exercise-editor.png`, `session.png`, `plan.png`, `exercise-list.png` and `published-plan.png` at 1440 points wide, in both themes; record the result in the PR description.
- Check the same screens visually at 320 points wide (no horizontal scroll, legible chord boxes and cards); record the result in the PR description.
- Confirm that the PR description states that legacy `fretboard_scales` values are kept in stored data and ignored on read (C-17).

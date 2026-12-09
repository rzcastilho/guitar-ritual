---

description: "Task list for Exercise List and Editor Screens (014-exercise-screens)"
---

# Tasks: Exercise List and Editor Screens

**Input**: Design documents from `/specs/014-exercise-screens/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-17), data-model.md, contracts/ (`ui-exercise-list.md`, `ui-exercise-editor.md`, `live-events.md`, `catalog-keys.md`), quickstart.md

**Tests**: Included. The plan and Constitution (quality gate: automated tests) require ExUnit for touched server logic, Vitest for client modules and Playwright per user story. Tests of a story are written first and must fail before its implementation.

**Organization**: Grouped by user story. Presentation only: no table, column or migration; validation ranges and ownership checks of 003/004/005/009 are unchanged.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1–US4 (spec.md); omitted for Setup, Foundational, Polish
- Field constraints are cited as `data-model.md` `Entity.field`; the canonical rule lives there and is not restated here.

## Path Conventions

Single Phoenix project at the repository root: `lib/guitar_ritual/`, `lib/guitar_ritual_web/{live,components,controllers}/`, `assets/js/`, `assets/css/app.css`, `assets/test/`, `priv/gettext/`, `test/`, `e2e/tests/`, `e2e/support/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Confirm the baseline and prepare shared test scaffolding.

- [X] T001 Run `docker compose up -d --wait db`, `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`, then `scripts/check.sh` once to record the green baseline of the 001–013 suites before changes (quickstart § 1, § 3)
- [X] T002 [P] Add e2e helpers `armDelete`, `failNextDelete`, `stepper` (press −/+, read value) in `e2e/support/exercises.ts` and `e2e/support/clips.ts` (plan: Source Code → e2e/support)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Catalog copy, the design-system CSS block and shared server-side helpers every story renders with.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Add the new server ids and revalue the existing ones in `priv/gettext/default.pot`, `priv/gettext/errors.pot`, `priv/gettext/pt_BR/LC_MESSAGES/{default,errors}.po` per `contracts/catalog-keys.md` §§ 1–3 (new ids, revalued ids, clip error messages, removal of obsolete ids once no caller remains)
- [X] T004 Add an `en` msgstr for every id the list and editor render (new, revalued and the previously untranslated ones: search label, count, filter "All", dialogs, invitation, template view, units, hints) in `priv/gettext/en/LC_MESSAGES/{default,errors}.po` per `contracts/catalog-keys.md` §§ 1–2 (depends on T003)
- [X] T005 [P] Add client ids `editor.saved`, `editor.view_exercises`, `editor.preview.clips`, `editor.preview.elapsed_label`, `editor.preview.length_label` and make `clip_player.speed.option` render `0,5×`/`0,75×`/`1×` (en `0.5×`…) in `assets/js/i18n/locales/pt-BR.json` and `assets/js/i18n/locales/en.json`
- [X] T006 [P] Add `exercises.origin.template` and `exercises.deleteFailed` to `docs/system-design/strings.pt-BR.json` and `docs/system-design/strings.en-US.json` (catalog-keys § 5)
- [X] T007 [P] Extend `test/guitar_ritual_web/catalog_test.exs` to assert an `en` msgstr for every id listed in `contracts/catalog-keys.md`, and keep `test/guitar_ritual_web/catalog_coverage_test.exs` green with the `xx` locale
- [X] T008 Add the `@tokens-only exercise-screens` block to `assets/css/app.css` (page list row, toggle chip, stepper/well, summary card + inline `dl`, clip row, inline add-clip form, danger confirm variant, preview layout, 44-pt hit areas, `prefers-reduced-motion`) and remove the legacy exercise/clip rules (≈ lines 490–1030); keep the `@import "tailwindcss" source(none)` header (R-01, R-14)
- [X] T009 [P] Update `test/guitar_ritual_web/stylesheet_tokens_test.exs` to cover the new `exercise-screens` block (tokens only, no raw colors)
- [X] T010 [P] Add `display_url/1` ("youtube.com/watch?v={id}", using `data-model.md` `VideoClip.video_id`) in `lib/guitar_ritual/exercises/youtube_link.ex` and test it in `test/guitar_ritual/exercises/youtube_link_test.exs`
- [X] T011 [P] Add the `:exercise_delete` fault seam (documented, same mechanism) in `lib/guitar_ritual/exercises/fault_injection.ex`, the `fail_next_delete` action in `lib/guitar_ritual_web/controllers/test_support_controller.ex` and `POST /__test__/exercises/fail-next-delete` in `lib/guitar_ritual_web/router.ex` (test routes only); test in `test/guitar_ritual/exercises/fault_injection_test.exs` (R-16)
- [X] T012 [P] Rewrite clip error messages to the design fix-it copy (ids kept, `editor.video.error.link|time|order`) in `lib/guitar_ritual/exercises/clip_input.ex`, preserving the limits of `data-model.md` `VideoClip.start_seconds`, `VideoClip.end_seconds` and `VideoClip.name`; update its existing tests
- [X] T013 Create `test/guitar_ritual_web/exercise_components_test.exs` skeleton (render helper) and add the shared `ExerciseComponents` pieces used by several stories in `lib/guitar_ritual_web/components/exercise_components.ex`: `category_chip/1` (dot + name, `aria-pressed` or radio variant, `data-user-data` escaping), keeping `outline-button` class for invitation/template-view links (R-06, R-07)

**Checkpoint**: Catalog, CSS, seams and shared chip component ready — user stories can begin.

---

## Phase 3: User Story 1 - Browse and find exercises on a tidy shelf (Priority: P1) 🎯 MVP

**Goal**: List rows with four wrapping columns, search, single-select category chips, correct no-result/invitation/empty states, one primary button.

**Independent Test**: Seed own exercises, templates, with/without clips; verify row content, chips, search, no-result with Clear, template rows offering only Customize, no sideways scroll at 320/390/1440/1920.

### Tests for User Story 1 ⚠️ (write first, must fail)

- [X] T014 [P] [US1] Update `test/guitar_ritual_web/live/exercises_live_test.exs`: row columns (`#exercises-{id}`, `#edit-{id}`, `#delete-{id}`, `#customize-{id}`), exactly one `.primary-button` (`#new-exercise`) in rows/invitation/empty/no-result states, `filter_category` toggle (`#category-chip-*` `aria-pressed`), `clear_filters`, `#exercises-no-results`, template row has no delete control
- [X] T015 [P] [US1] Add row and chip cases to `test/guitar_ritual_web/exercise_components_test.exs` (`exercise_row/1` own vs template, "N vídeos"/"Só instruções", defaults text as stored)
- [X] T016 [P] [US1] Update `assets/test/exercise_list.test.ts`: chip click triggers the 012 `LoadState` skeleton rule, announcer region
- [X] T017 [P] [US1] Update `e2e/tests/exercises-list.spec.ts` and `e2e/tests/templates-library.spec.ts` (selectors, chips, no-result Clear, widths via `e2e/support/layout.ts`, 44-pt targets via `e2e/support/targets.ts`) and `e2e/tests/exercises-a11y.spec.ts` (axe dark/light: rows, no-result, invitation, empty library)

### Implementation for User Story 1

- [X] T018 [US1] Add `exercise_row/1` to `lib/guitar_ritual_web/components/exercise_components.ex` (four flex columns, dot + `exercises.row.meta`, `exercises.row.defaults`, material words, Edit/Customize links keeping `q` and `category`; delete slot left to US2) per `contracts/ui-exercise-list.md` § 2, using `data-model.md` `Exercise.name`, `Exercise.category`, `Exercise.default_duration_minutes`, `Exercise.default_start_bpm`, `Exercise.default_target_bpm`, `Exercise.clip_count`
- [X] T019 [US1] Rework `lib/guitar_ritual_web/live/exercises_live.ex`: render rows from the stream with `exercise_row/1`, replace the `<select>` with the chip group (`filter_category`, `clear_filters`, changed `filter`), `h1#exercises-heading` `tabindex="-1"`, `#exercises-announcer`, state sections with outline buttons (`#empty-new-exercise`, `#invitation-new-exercise`, `#clear-filters`), remove `#no-results-new-exercise` (R-01, R-02, R-06, R-07)
- [X] T020 [US1] Update `assets/js/exercise_list.ts` for the chip-click `LoadState` trigger and the polite announcer (delete binding comes in US2)

**Checkpoint**: US1 independently functional and testable (MVP).

---

## Phase 4: User Story 2 - Delete an exercise with a two-press confirmation (Priority: P1)

**Goal**: One two-press delete button (list rows now, editor in US3) with impact count, reverts, announcements, failure handling and focus rules.

**Independent Test**: Press Delete once → nothing removed; press again → removed, count updated, focus moved; Escape/focus-out/other press reverts; failure/offline keeps the row.

### Tests for User Story 2 ⚠️

- [X] T021 [P] [US2] Create `assets/test/two_press_delete.test.ts`: state machine of `data-model.md` § 3 (arm, second press ignored until impact reply, Escape, focusout, outside `pointerdown`, arming another button, 10 s reply timeout, failed reply, deleted reply, never queued)
- [X] T022 [P] [US2] Add to `test/guitar_ritual_web/live/exercises_live_test.exs`: `delete_impact` reply (nil when 0 or not owned, plural text), `delete_exercise` replies `deleted` (stream removal, counts, blocks removed), already-deleted → deleted, template → `refused` with nothing deleted, armed seam → `failed`
- [X] T023 [P] [US2] Create `e2e/tests/exercises-delete.spec.ts` (and update `e2e/tests/templates-readonly.spec.ts`): single press deletes nothing, second press deletes, impact "usado em N blocos", reverts, `fail-next-delete` and `context.setOffline`, focus to next/previous row/heading, announcements

### Implementation for User Story 2

- [X] T024 [US2] Create `assets/js/two_press_delete.ts` exporting `bindTwoPressDelete(root, deps)` per `data-model.md` § 3 and R-03/R-04/R-05 (`data-state`, labels from `data-idle-label`/`data-confirm-label`, impact via `pushEvent("delete_impact")`, deletion via `pushEvent("delete_exercise")`, `focusout` + outside `pointerdown`, single armed button per screen)
- [X] T025 [US2] Add `two_press_delete_button/1` (markup of `contracts/ui-exercise-list.md` § 4, with `JS.ignore_attributes`, impact span and `role=alert` error) to `lib/guitar_ritual_web/components/exercise_components.ex` and use it in `exercise_row/1` for own rows only
- [X] T026 [US2] Implement `delete_impact` and `delete_exercise` handlers in `lib/guitar_ritual_web/live/exercises_live.ex` per `contracts/live-events.md` § 1 (ownership via `current_scope`, `stream_delete_by_dom_id/3`, `library_counts/1`, `Plans.count_blocks_using_exercise/2`, seam check, log module only)
- [X] T027 [US2] Wire the binder in `assets/js/exercise_list.ts`: announcer text, in-row failure alert (`data-failed-message`), focus after delete (next row action → previous → `#exercises-heading`); add its cases to `assets/test/exercise_list.test.ts`

**Checkpoint**: US1 + US2 work independently.

---

## Phase 5: User Story 3 - Create and edit an exercise (Priority: P1)

**Goal**: Two-column editor (form + summary card) with prominent name, category radio chips, steppers, summary definition list, sticky "Saved. View exercises", and the shared two-press delete.

**Independent Test**: Create an exercise via steppers, save, see the inline success link; invalid name error; template Customize copy; editor delete; layout stacks at 390/320.

### Tests for User Story 3 ⚠️

- [X] T028 [P] [US3] Update `assets/test/exercise_editor.test.ts`: `stepValue` (on-step, off-step, out-of-range, empty), disabled −/+ at limits, typed value and arrow keys, summary `dl`/"Só instruções", `SaveIndicator.clear()` on input
- [X] T029 [P] [US3] Update `assets/test/save_indicator.test.ts` for `saved({sticky, link})` (no timer, ends on `clear()`/`saving()`/`notSaved()`)
- [X] T030 [P] [US3] Update `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: layout ids, stepper markup and `aria-invalid` errors below each field, category radios, empty-name error, `delete_impact`/`delete_exercise` replies + flash + navigate, `request_delete`/`cancel_delete`/`confirm_delete` gone, template delete refused; add `stepper/1` cases to `test/guitar_ritual_web/exercise_components_test.exs`
- [X] T031 [P] [US3] Update `e2e/tests/exercises-editor.spec.ts`, `e2e/tests/exercises-leave.spec.ts`, `e2e/tests/exercises-resilience.spec.ts`, `e2e/tests/templates-customize.spec.ts`, `e2e/tests/exercises-delete.spec.ts` (editor delete) and `e2e/tests/exercises-a11y.spec.ts` (editor states, 44-pt, stacking at 390/320)

### Implementation for User Story 3

- [X] T032 [P] [US3] Add `stepper/1` to `lib/guitar_ritual_web/components/exercise_components.ex` per `contracts/ui-exercise-editor.md` § 2 for `data-model.md` `Exercise.default_duration_minutes`, `Exercise.default_start_bpm` and `Exercise.default_target_bpm` (min/max/step come from those definitions)
- [X] T033 [US3] Rework `summary_panel/1` in `lib/guitar_ritual_web/components/exercise_components.ex`: plan preview kept, `dl#summary-material` with `#summary-videos`, `p#summary-instructions-only` when no clips (R-09)
- [X] T034 [US3] Rework `lib/guitar_ritual_web/live/exercise_editor_live.ex` layout and form: `div.exercise-editor` flex columns, prominent `#exercise_name` for `data-model.md` `Exercise.name`, category radio chips for `data-model.md` `Exercise.category` inside `fieldset#exercise-category`, instructions textarea for `data-model.md` `Exercise.instructions`, steppers, `div.form-actions` with `#save-exercise` as the only primary, `#exercise-save-indicator` with `data-view-href`, `#back-to-list`; template read-only view keeps `#template-view` with outline Customize (R-14)
- [X] T035 [US3] Replace the delete dialog in `lib/guitar_ritual_web/live/exercise_editor_live.ex`: remove `request_delete`/`cancel_delete`/`confirm_delete`, `confirm: :delete`, `block_count` and `#delete-exercise-dialog` pieces; add `delete_impact` and `delete_exercise` per `contracts/live-events.md` § 2 using `two_press_delete_button/1` as `#delete-exercise` (depends on T024, T025)
- [X] T036 [US3] Update `assets/js/states/save_indicator.ts` with the sticky "saved" mode and link rendering (R-10)
- [X] T037 [US3] Update `assets/js/exercise_editor.ts`: `stepValue` and stepper click handling (dispatch `input`, disable at limits, arrow keys), live summary `dl` count, `SaveIndicator.saved({sticky, link})` + `clear()` on next input, bind `bindTwoPressDelete` for `#delete-exercise`

**Checkpoint**: US1–US3 work independently.

---

## Phase 6: User Story 4 - Manage video clips and preview them (Priority: P2)

**Goal**: Design clip rows (thumbnail, range, link, loop chip, named remove), inline add-clip form with announced fix-it errors, and the clip preview with selector, lazy loading and design layout.

**Independent Test**: Add valid/invalid clips, toggle loop, remove, and use every preview control, including the unavailable-video state and no platform request before play/pick.

### Tests for User Story 4 ⚠️

- [X] T038 [P] [US4] Update `assets/test/clip_preview.test.ts` (selector from draft rows, first clip default, lazy `cue`, removal rules, never writes the form), `assets/test/clip_view.test.ts` (`layout: "design"`: media button, elapsed/progress/length, loop chip, pill speeds) and `assets/test/clip_controller.test.ts` (`cue`, `togglePlay` from cued idle loads and plays)
- [X] T039 [P] [US4] Add to `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: `toggle_clip_loop` (flip, unknown key ignored), `add_clip` errors per field with `#clip_{field}_error`, `aria-invalid`, `#clip-alert`, cleared on next validate/add, 20-clip limit; add `clip_row/1` cases (thumbnail `alt=""`, link attrs, range format, named remove) to `test/guitar_ritual_web/exercise_components_test.exs`
- [X] T040 [P] [US4] Update `e2e/tests/clips-add.spec.ts`, `clips-errors.spec.ts`, `clips-loop-remove.spec.ts`, `clips-summary.spec.ts`, `clips-preview.spec.ts` (with `fake_youtube_iframe_api.js`), `clips-availability.spec.ts` and `clips-a11y.spec.ts` (selectors, placeholder thumbnail when blocked, request log proving no platform request before play/pick, loop leaves form clean, speeds, Open on YouTube `t={start}s`, axe with preview loaded/unavailable)

### Implementation for User Story 4

- [X] T041 [P] [US4] Add `cue(clip)` and make `togglePlay` from a cued idle state load and play in `assets/js/clip_player/controller.ts` (R-13); keep the 007 timing limits untouched
- [X] T042 [P] [US4] Add the `{layout: "design"}` option to `createClipPlayerView` in `assets/js/clip_player/view.ts` (media button 72, elapsed/progress/length, loop chip, 0,5×/0,75×/1× pills with 44-pt hit area, Open on YouTube); the practice screen keeps its layout
- [X] T043 [US4] Rework `assets/js/clip_preview.ts`: build the selector from `.clip-row` hidden inputs on DOM mutation (including unsaved clips), cue the first clip, load the player only on first play/pick, player loop starts from the draft value and never touches the form, removal selects first remaining or hides the preview (depends on T041, T042)
- [X] T044 [US4] Rework `clip_row/1` in `lib/guitar_ritual_web/components/exercise_components.ex`: always-rendered `img[alt=""][loading=lazy][referrerpolicy=no-referrer]` over a CSS placeholder, name, range + `editor.video.length`, `a#clip-link-{key}` using `display_url/1`, `button#clip-loop-{key}.chip[aria-pressed]` with hidden `exercise[clips][i][loop]` and `phx-click="toggle_clip_loop"`, 44-pt `#clip-remove-{key}` — covering `data-model.md` `VideoClip.video_id`, `VideoClip.start_seconds`, `VideoClip.end_seconds`, `VideoClip.name`, `VideoClip.loop`; remove per-row Preview
- [X] T045 [US4] Rework `clip_section/1` in `lib/guitar_ritual_web/components/exercise_components.ex` as the inline add-clip form (`#clip_url` 3, `#clip_start` 1, `#clip_end` 1, `#clip_name` 2, `#add-clip` secondary last) with errors below each field, `aria-describedby`, and `div#clip-alert[role=alert]`; keep `div#clip-preview[phx-hook=ClipPreview][phx-update=ignore]` after `#clip-list` (R-12)
- [X] T046 [US4] Add `toggle_clip_loop` and the `clip_alert` assign (set on failed `add_clip`, cleared on next `validate_clip`/`add_clip`, focus first invalid field) in `lib/guitar_ritual_web/live/exercise_editor_live.ex`; keep `validate` syncing loop flags from hidden inputs
- [X] T047 [US4] Update the summary card's clip count to include unsaved draft clips (`#summary-videos`) in `assets/js/exercise_editor.ts` for the add/remove path

**Checkpoint**: All four stories independently functional.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T048 [P] Verify no sideways scroll and 44-pt targets at 320, 390, 1440, 1920 for list and editor in `e2e/tests/exercises-list.spec.ts` and `e2e/tests/exercises-editor.spec.ts` (SC-004, FR-020)
- [X] T049 [P] Confirm every category occurrence shows its name beside its dot in both themes (SC-006) in `e2e/tests/exercises-a11y.spec.ts`
- [X] T050 Run `mix gettext.extract --merge` then `mix gettext.extract --check-up-to-date`; remove ids with no remaining caller (`contracts/catalog-keys.md` § 3) and confirm `catalog_test.exs` and `catalog_coverage_test.exs` pass (SC-007)
- [X] T051 Remove dead code left by the rework (legacy confirm-dialog use for delete in `lib/guitar_ritual_web/components/exercise_components.ex`, unused i18n keys, unused CSS) and re-run the 003/004/007/009/012 suites updated for replaced ids and copy
- [X] T052 Run the full gate: `scripts/check.sh`, then `mix precommit`, and fix every pending issue; walk the scenario → check map in `quickstart.md` § 4

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → **Foundational (2)** blocks all stories → **US1–US4** → **Polish (7)**.
- Within Phase 2: T004 after T003; T013 after T003; others parallel.

### User Story Dependencies

- **US1 (P1)**: after Foundational; no story dependencies (MVP).
- **US2 (P1)**: after Foundational; its list wiring (T025–T027) builds on US1's `exercise_row/1` and `ExercisesLive` (T018, T019).
- **US3 (P1)**: after Foundational; the editor delete (T035) needs T024 and T025 from US2; the rest is independent of US1.
- **US4 (P2)**: after Foundational; T044–T047 touch the editor files reworked in US3 (T034), so run after US3 or coordinate on `exercise_components.ex`, `exercise_editor_live.ex` and `exercise_editor.ts`; T041–T043 are independent.

### Within Each Story

- Tests first (fail), then components, then LiveView, then client hooks; same-file tasks are sequential (`exercise_components.ex`: T013 → T018 → T025 → T032 → T033 → T044 → T045; `exercise_editor_live.ex`: T034 → T035 → T046; `exercise_editor.ts`: T037 → T047; `exercises_live.ex`: T019 → T026).

## Parallel Opportunities

- Phase 2: T005, T006, T007, T009, T010, T011, T012 together.
- US1 tests T014–T017 together; US2 tests T021–T023 together; US3 tests T028–T031 together and T032 alongside T036; US4 tests T038–T040 together and T041 with T042.
- After Foundational, US1 and US3 (up to T034) can proceed in parallel by different developers.

### Parallel Example: User Story 4

```bash
Task: "Add cue(clip) in assets/js/clip_player/controller.ts"
Task: "Add {layout: \"design\"} option in assets/js/clip_player/view.ts"
Task: "Update assets/test/clip_preview.test.ts, clip_view.test.ts, clip_controller.test.ts"
```

## Implementation Strategy

### MVP First (User Story 1)

1. Phase 1 + Phase 2.
2. Phase 3 (US1): rows, chips, states, one primary button.
3. Stop and validate with `mix test test/guitar_ritual_web/live/exercises_live_test.exs` and `npm --prefix e2e test -- exercises-list`.

### Incremental Delivery

1. Foundation → US1 (browse) → US2 (safe delete) → US3 (editor) → US4 (clips/preview).
2. Each story ends at its checkpoint with its tests green and `mix precommit` clean before moving on.

## Notes

- [P] = different files, no incomplete dependencies.
- No migration, dependency, route (beyond the test-only one) or context is added.
- Commit after each task or logical group; stop at any checkpoint to validate.

### Pre-merge manual verification

(Operator-only; not tasks — constitution v1.3.0, quickstart § 5)

- Visual review of list and editor against `docs/system-design/screens/` in both themes at 1440 and 390; notes in the PR description.
- Screen-reader pass (VoiceOver or NVDA) of two-press delete, chip filter, steppers and clip errors; notes in the PR description.
- Real YouTube preview of one public clip in the new layout (nothing loads before play; start/loop/end within 1 s); attach the `clip-player-real.spec.ts` result to the PR description.

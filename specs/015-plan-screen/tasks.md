---

description: "Task list for the Plan Screen rebuild (015)"
---

# Tasks: Plan Screen

**Input**: Design documents from `/specs/015-plan-screen/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-18), data-model.md, contracts/ (`ui-plan-screen.md`, `live-events.md`, `catalog-keys.md`), quickstart.md

**Tests**: Requested by the plan (Testing section, research R-18, quickstart § 4): ExUnit, Vitest and Playwright tasks are included in each story. Human-only checks (comparison with `plan.png`, screen-reader pass, real-window resize) are in quickstart § 5 and belong under `### Pre-merge manual verification`, not here.

**Organization**: Tasks are grouped by user story. No migration, no new dependency, no change to `GuitarRitual.Plans` or the `load`/`change` sync protocol.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1 (week at a glance, P1), US2 (library, P1), US3 (block editor, P2)

## Path Conventions

Single Phoenix project at the repo root: `lib/guitar_ritual_web/`, `assets/js/`, `assets/css/app.css`, `assets/test/`, `priv/gettext/`, `test/guitar_ritual_web/`, `e2e/tests/`, `e2e/support/`.

Constrained fields below cite [data-model.md](./data-model.md) by `Entity.field`; the limits are not restated unless a task narrows them.

---

## Phase 1: Setup

**Purpose**: Confirm the baseline before touching shared code.

- [X] T001 Run `docker compose up -d --wait db`, `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`, then `mix test` and `npm --prefix assets test` to record a green baseline (no file changes)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Catalog copy, duration format, shared stepper, renderer split and the `plan-screen` CSS block that every story builds on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T002 [P] Add the 7 new and revalue the existing server ids per `contracts/catalog-keys.md` §§ 1–2 (including short pt_BR day names) in `priv/gettext/default.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` and `priv/gettext/en/LC_MESSAGES/default.po`; fill empty `en` msgstrs for every plan id; remove unused `plan.today`/`plan.rest_day` if `mix gettext.extract --merge` finds no use
- [X] T003 [P] Apply `contracts/catalog-keys.md` § 3 to `assets/js/i18n/locales/pt-BR.json` and `assets/js/i18n/locales/en.json`: add new keys (incl. `category.*` if missing, `common.decrease`/`common.increase`), revalue existing ones, remove the obsolete ones (§ 3.3), keeping both files key-identical
- [X] T004 [P] Add `plan.library.itemMeta`, `plan.block.meta`, `plan.block.unitMinutes`, `plan.block.unitBpm` to `docs/system-design/strings.pt-BR.json` and `docs/system-design/strings.en-US.json` (`contracts/catalog-keys.md` § 4)
- [X] T005 [P] Extend `test/guitar_ritual_web/catalog_test.exs` to assert an `en` msgstr for every server id listed in `contracts/catalog-keys.md` §§ 1–2, and update `test/guitar_ritual_web/catalog_coverage_test.exs` for the new/removed ids
- [X] T006 [P] Replace `formatMinutes` with `formatDuration` ("{m} min" below 60, "{h}h {mm}" from 60; data-model § 3) and add the `studyDays` count helper in `assets/js/plan/model.ts`; update every caller; extend `assets/test/plan_model.test.ts` for 0/45/59/60/65/245 and practice-day counts
- [X] T007 [P] Create `assets/js/stepper.ts` by moving `stepValue` and `syncSteppers` out of `assets/js/exercise_editor.ts` and adding `renderStepper({id, inputId, field, label, unit, min, max, step})` that emits the 014 `stepper/1` markup (R-09); re-export from `assets/js/exercise_editor.ts`; add `assets/test/stepper.test.ts` (moved `stepValue` cases + markup/disabled-at-limit cases) and keep `assets/test/exercise_editor.test.ts` green
- [X] T008 Create `assets/js/plan/render.ts` as an empty module skeleton with the exported pure-render signatures `renderWeek(state)`, `renderEditor(state)` (bodies filled in US1/US3) and move the DOM-building helpers out of `assets/js/plan/board.ts` so the board keeps only events, sync, focus and summary values (R-01)
- [X] T009 Add the new `/* @tokens-only begin plan-screen */ … /* @tokens-only end plan-screen */` block to `assets/css/app.css` (tokens only; 920/260/560 layout lengths go in the existing non-token layout section) and delete the legacy `.plan-*` rules, the plan selectors in the `interaction-states` block and the old pending rules, moving pending styles into the new block (R-17); keep `@import "tailwindcss" source(none)` intact. Rules for each story are added in that story's CSS task

**Checkpoint**: Catalogs valid, formats and stepper shared, renderer module in place. `mix test` and `npm --prefix assets test` still pass.

---

## Phase 3: User Story 1 - See the week at a glance (Priority: P1) 🎯 MVP

**Goal**: Header with subtitle, inline stats, save indicator and "Praticar hoje"; library-first flex-wrap layout; seven-column week card with day-header buttons, "· hoje", rest days, three-line blocks, two-line clamp, zero-shift selection and over-240 highlight.

**Independent Test**: Open a plan with 245 min over 5 days and blocks on several days: verify header, stats, seven day columns, today marker, selection frame, "Descanso" on empty days and block content; widths 320–1920 never scroll the page.

### Tests for User Story 1

- [X] T010 [P] [US1] Update `test/guitar_ritual_web/live/plan_live_test.exs`: `#plan-heading`, `#plan-intro`, `#plan-summary` `dl` with `#week-total`/`#study-days` labels, `#practice-today` inside `.page-header-aside`, library before `#plan-main` in source order, no "Meus planos" text or link
- [X] T011 [P] [US1] Create `assets/test/plan_render.test.ts` for the week: day header is one button with two lines, "· hoje" only on `state.today`, `aria-current="date"` on today, `aria-pressed` on the selected day with and without a selected block, rest day shows "Descanso"/"0 min", block three lines, 60-character name fully present in the block's text content, over-240 icon + text (240 not flagged), pending " · ainda não salvo" and `data-pending`
- [X] T012 [P] [US1] Update `assets/test/plan_board.test.ts`: initial selection is today with no block, day press clears block selection, block press selects its day, summary values ("4h 05", "5 de 7") update after edits, focus moves to `#day-N-select` / `#block-{id}-select` per data-model § 2 table
- [X] T013 [P] [US1] Create `e2e/tests/plan-screen.spec.ts` (US1 part) and helpers in `e2e/support/plans.ts` (`weekCard`) and `e2e/support/layout.ts`: header values after seeding 245 min / 5 days, today word, rest day, initial selection, zero layout shift (bounding boxes of next block and next day before/after selecting a block and a day), no page-level horizontal scroll at 320/375/768/1024/1440/1920 with `#plan-week-card.scrollWidth > clientWidth` below 920 and library-first stacking, 60-character name clamped to ≤ 2 line boxes at 1440 with a role=button lookup by the full name, 240 vs 245 min highlight
- [X] T014 [P] [US1] Update `e2e/tests/plan-today.spec.ts`, `e2e/tests/plan-limits.spec.ts` (over-limit part), `e2e/tests/plan-create.spec.ts` and `e2e/tests/system-states-load.spec.ts` (plan cases) to the new selectors and pt-BR copy (short day names, "Descanso", "Dias de estudo", durations in "4h 05" form)

### Implementation for User Story 1

- [X] T015 [US1] Rework the header and layout in `lib/guitar_ritual_web/live/plan_live.ex`: `#plan-header.page-header` with `h1#plan-heading`, `p#plan-intro` (`plan.intro`), `.page-header-aside` holding `#plan-save-indicator`, `dl#plan-summary` ("Total na semana"/"Dias de estudo" with `dd#week-total`/`dd#study-days` `phx-update="ignore"`) and `a#practice-today` as primary button; `.plan-layout` with library first then `#plan-main` wrapping `#plan-board`; keep `#plan-alert` and `#plan-leave-dialog`; stay within the ids in `contracts/ui-plan-screen.md` § 1
- [X] T016 [US1] Restyle `empty_state/1` in `lib/guitar_ritual_web/components/plan_components.ex` (`section#plan-empty.card`, `h2#plan-empty-heading`, `button#create-plan.primary-button`) with no "My plans" link
- [X] T017 [US1] Implement `renderWeek` in `assets/js/plan/render.ts`: `section#plan-week-card` (role=region, tabindex=0, `aria-labelledby=plan-week-heading`) with sr-only `h2`, `#plan-week` grid and the day/block markup of `contracts/ui-plan-screen.md` § 2 and § 2.1 (user text via `textContent` only, no `aria-label` on blocks, `plan.week.today_note`, `plan.block.meta`, rest label, over-limit icon + text, pending marker)
- [X] T018 [US1] Wire `assets/js/plan/board.ts` to `renderWeek`: select-day/select-block clicks, focus handling, summary updates of `#week-total` and `#study-days` via `formatDuration`/`plan.study_days_value`, `plan:day-selected` dispatch after every render, skeleton/load-failed/pending states unchanged (012)
- [X] T019 [US1] Add the US1 rules to the `plan-screen` block in `assets/css/app.css`: `.plan-layout` flex-wrap (library `1 1 260`, `#plan-main` `999 1 560`, gap 24, `min-width: 0`), page-header aside, `.inline-stats`, week card (`overflow-x: auto`, padding 20, visible focus ring), `.plan-week` (7 × `minmax(0,1fr)`, gap 10, `min-width: 920px`), day column and selected state (`bg.day-selected`, `accent.default`), day header button (min-height 52), block button (min-height 64, reserved 2-pt border, dashed when pending), `.plan-block-name` two-line clamp, over-limit total, reduced-motion safe transitions
- [X] T020 [US1] Run `mix test test/guitar_ritual_web/live/plan_live_test.exs`, `npm --prefix assets test -- plan_ stepper`, and `npm --prefix e2e test -- plan-screen plan-today`; fix failures

**Checkpoint**: US1 is independently demonstrable; the library and editor may still show old markup until US2/US3.

---

## Phase 4: User Story 2 - Add exercises from the library (Priority: P1)

**Goal**: Library card with "Toque para adicionar em **Sexta**", "Criar novo exercício", search, single-choice compact category chips and items with dot/name/meta/plus icon; adding appends to the selected day and selects the new block.

**Independent Test**: Select Friday, tap a library item, verify the block appears at the end of Friday, is selected, totals update and the indicator reads "Salvando…" then "Salvo"; no-results shows "Clear filters".

### Tests for User Story 2

- [X] T021 [P] [US2] Extend `test/guitar_ritual_web/live/plan_live_test.exs`: `#library-new-exercise` text, search `placeholder`, `#library-categories` chips with `aria-pressed` ("Todas" first and pressed), `library_category` event filtering and unknown value → all, `library_filter` keeping the current category, item meta "{categoria} · {n} min", no-results copy with `#library-clear-filters`, empty-library and invitation states unchanged
- [X] T022 [P] [US2] Create `assets/test/plan_library.test.ts`: `#library-add-to` renders the day name inside a `<strong>` without string concatenation, re-renders on `plan:day-selected`, item `aria-label` "Adicionar {exercício} a {dia}", click dispatches `plan:add`
- [X] T023 [P] [US2] Update `assets/test/plan_board.test.ts` for library add: new block appended to the selected day and selected, totals updated, day-full refusal leaves state unchanged and sets `#plan-alert`
- [X] T024 [P] [US2] Extend `e2e/tests/plan-screen.spec.ts` (US2 part, SC-002 two interactions) and update `e2e/tests/plan-library.spec.ts`, `e2e/tests/plan-limits.spec.ts` (day full), `e2e/tests/templates-plan.spec.ts` and `e2e/tests/plan-practice-delete.spec.ts` to the new library markup and copy

### Implementation for User Story 2

- [X] T025 [US2] Rebuild `library_panel/1` in `lib/guitar_ritual_web/components/plan_components.ex` per `contracts/ui-plan-screen.md` § 4: card with `h2#plan-library-heading`, `p#library-add-to` (`phx-update="ignore"`), `a#library-new-exercise.outline-button`, `form#library-filter` with search label and placeholder, `div#library-categories` with `category_chip/1` compact chips (`phx-click="library_category"`, `aria-pressed`), `ul#library-items` stream items with dot, name, `plan.library.item_meta`, `hero-plus` icon and no origin badge (keep `data-*` attributes), plus empty/no-results/invitation branches
- [X] T026 [US2] In `lib/guitar_ritual_web/live/plan_live.ex` add the `library_category` handler (`Category.parse/1`, unknown or `""` → nil, keep `q`, reset the stream, never `String.to_atom/1`), make `library_filter` read only `q` (first 200 chars), keep `clear_filters`, and pass chip state to `library_panel/1` (`contracts/live-events.md` § 1)
- [X] T027 [US2] Update `assets/js/plan/library.ts`: fill `#library-add-to` from the `plan.library.add_to` catalog message with the day name as a `<strong>` text node, relabel items "Adicionar {exercício} a {dia}" via `aria-label` only (no visible-text suffix), re-render on `plan:day-selected`
- [X] T028 [US2] Make the board's add path (`Board.add` in `assets/js/plan/board.ts`) append to the end of the selected day, select the new block, focus `#block-{new}-select` and refuse with the day-full alert at 30 blocks (≤ 30 blocks per day, Block rule in data-model.md § 1; the new block's `Block.day` is the selected day, 1–7; behavior unchanged from 005)
- [X] T029 [US2] Add the library rules to the `plan-screen` block in `assets/css/app.css`: `.plan-library` card stack, `.library-add` item (`bg.page`, `border.subtle`, `radius.md`, padding 8 × 12, min-height 56), `.library-item-name`/`.library-item-meta`, `.chip-compact` (36-pt look, 44-pt hit area via `::before` inset −4), no-results block
- [X] T030 [US2] Run `mix test test/guitar_ritual_web/live/plan_live_test.exs`, `npm --prefix assets test -- plan_library plan_board`, `npm --prefix e2e test -- plan-screen plan-library templates-plan`; fix failures

**Checkpoint**: US1 and US2 work together; building a plan from the library is complete.

---

## Phase 5: User Story 3 - Edit the selected block (Priority: P2)

**Goal**: Editor card with context, name, ordered actions (Remove last, outline), tempo rule, three steppers that disable at limits, Metronome chip and notes; empty prompt with no block selected.

**Independent Test**: Select a block, change each stepper, use each action and confirm in the week; remove the block and verify the empty prompt and focus on the day header.

### Tests for User Story 3

- [X] T031 [P] [US3] Extend `assets/test/plan_render.test.ts` for the editor: only `#block-panel-empty` with no selection; with a selection the DOM order is context, heading, actions (Move up, Move down, Previous day, Next day, Duplicate, Remove block last with outline class), rule, three steppers, metronome chip, notes; unavailable moves carry `aria-disabled` and reason text
- [X] T032 [P] [US3] Extend `assets/test/plan_board.test.ts` and `assets/test/stepper.test.ts`: stepper press commits an `update` change coalesced per field, disabled at 5/120 (`Block.duration_minutes`) and 40/240 (`Block.start_bpm`, `Block.target_bpm`), focus moves to the opposite button when the pressed one disables, start 130 / target 120 accepted independently, typed off-range or off-step value shows `#…-error` and is not stored, move/duplicate/remove selection and focus per data-model § 2, notes length counter (`Block.notes`)
- [X] T033 [P] [US3] Create the US3 part of `e2e/tests/plan-screen.spec.ts` and update `e2e/tests/plan-block.spec.ts`, `e2e/tests/plan-reorder.spec.ts`, `e2e/tests/plan-resilience.spec.ts` and `e2e/tests/plan-leave.spec.ts`: add a `stepper(page, field, dir)` helper in `e2e/support/plans.ts`; cover limits for all three steppers (SC-006), independent tempos persisting after reload, duration step 15 → 20 updating meta and totals, each move and duplicate, remove with focus on the day header, unavailable moves (Monday, Sunday, full destination day), offline dashed border and "ainda não salvo"
- [X] T034 [P] [US3] Update `e2e/tests/plan-a11y.spec.ts`: axe WCAG 2.x AA with zero violations at 320 and 1440 in dark and light themes, plus the keyboard-only flow add → step → move → remove

### Implementation for User Story 3

- [X] T035 [US3] Implement `renderEditor` in `assets/js/plan/render.ts` per `contracts/ui-plan-screen.md` § 3: empty prompt, header (`#block-context`, `h2#block-heading`, `#block-actions` group in the specified order with `aria-disabled` + `#…-reason` spans), `p#block-rule`, three `renderStepper` calls with ids `#block-duration`, `#block-start-bpm`, `#block-target-bpm` and units from `plan.block.unit_*` (limits per data-model § 4; fields `Block.duration_minutes`, `Block.start_bpm`, `Block.target_bpm`), `#block-tools` with `#block-metronome` chip (`Block.tools` ⊆ {`metronome`} this wave, data-model § 1), notes textarea (`Block.notes`, rows 3, `#block-notes-count`, `#block-notes-error`)
- [X] T036 [US3] Wire the editor in `assets/js/plan/board.ts`: delegated `[data-stepper-step]` handler (`onStep`) using `stepValue` then the existing `commitField` path, `syncSteppers` on every panel sync, `change` validation for typed values, notes debounce, metronome `set_tool` (only `metronome` is valid for `Block.tools`, data-model § 1), `runAction` for move/duplicate/remove with the selection and focus rules of data-model § 2 (previous/next day moves keep `Block.day` within 1–7, data-model § 1: no wrap, disabled on day 1 / day 7), and `aria-disabled` re-announcement through `#plan-alert`
- [X] T037 [US3] Add the editor rules to the `plan-screen` block in `assets/css/app.css`: `.block-editor` card, header and actions flex-wrap, `.button-compact`, `.block-steppers` (`flex: 1 1 200`, `max-width: 240`, gap 16), two-column `.block-editor-columns`, textarea `resize: vertical`, disabled/`aria-disabled` look, stepper limits styling reusing `.stepper`, `.well` and `.icon-button-circular` from 014
- [X] T038 [US3] Run `npm --prefix assets test`, `npm --prefix e2e test -- plan-`, and `mix test`; fix failures

**Checkpoint**: All three stories work independently and together.

---

## Phase 6: Polish & Cross-Cutting Concerns

- [X] T039 [P] Update `e2e/tests/practice-*.spec.ts` (and `e2e/support/practice.ts`) that read "Segunda-feira"-style day names to the short design names (`research.md` R-15)
- [X] T040 [P] Extend `test/guitar_ritual_web/stylesheet_tokens_test.exs`/`design_tokens_test.exs` only if needed so the new `plan-screen` block is scanned; confirm no literal outside tokens and no `@apply`
- [X] T041 Verify no remaining reference to removed ids or helpers: `grep -rn "formatMinutes\|plan.hours_minutes\|plan.block.select\|plan.today" assets lib test e2e`; run `mix gettext.extract --merge` and confirm a clean diff
- [X] T042 [P] Extend `e2e/tests/plan-a11y.spec.ts` with automated checks for `contracts/ui-plan-screen.md` § 6: every button/textarea/scroll region has a non-empty accessible name (−/+ "Decrease/Increase {label}", library "Add {exercise} to {day}"); every interactive bounding box (or its hit area) ≥ 44 × 44 at 320 and 1440; each control, including `#plan-week-card`, gets a non-`none` computed `outline`/`box-shadow` after keyboard focus; no page-level horizontal scroll at 320/375/768/1024/1440/1920; with `page.emulateMedia({ reducedMotion: 'reduce' })` computed `transition-duration` is `0s` on day headers, blocks and steppers; fix any failure
- [X] T043 Run `scripts/check.sh` and `mix precommit`; fix every pending issue

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none.
- **Foundational (Phase 2)**: after Setup; blocks all stories. Within it, T002–T007 are parallel; T008 follows T006/T007; T009 can run in parallel with T008 (different files).
- **US1 (Phase 3)**: after Phase 2. MVP.
- **US2 (Phase 4)**: after Phase 2; touches `board.ts` (T028) and `plan_live.ex` (T026) shared with US1, so run after US1 implementation tasks T015–T018 to avoid conflicts.
- **US3 (Phase 5)**: after Phase 2; touches `render.ts`/`board.ts`/`app.css`, so run after US1 (and ideally US2) implementation.
- **Polish (Phase 6)**: after the desired stories.

### User Story Dependencies

- **US1 (P1)**: no story dependency; delivers the layout, header and week.
- **US2 (P1)**: needs US1's layout and day selection; independently testable once the week exists.
- **US3 (P2)**: needs US1's block selection; independent of US2 (blocks can be seeded).

### Within Each Story

Tests first (expect failures), then server/components, renderer, controller, CSS, then the run-and-fix task.

### Parallel Opportunities

- Phase 2: T002, T003, T004, T005, T006, T007 together.
- US1 tests T010–T014 together; US2 tests T021–T024 together; US3 tests T031–T034 together.
- After Phase 2, one developer per story is possible if `board.ts`, `render.ts` and `app.css` edits are merged in the order US1 → US2 → US3.

### Parallel Example: User Story 1

```text
Task: "T010 plan_live_test.exs header and layout assertions"
Task: "T011 plan_render.test.ts week rendering"
Task: "T012 plan_board.test.ts selection and summary"
Task: "T013 e2e/tests/plan-screen.spec.ts US1 scenarios"
```

---

## Implementation Strategy

### MVP First (User Story 1)

1. Phase 1 and Phase 2.
2. Phase 3 (US1): header, layout, week.
3. Validate with T020 and stop to demo; the screen already communicates the whole week.

### Incremental Delivery

1. Foundation → US1 (see the week) → US2 (build it from the library) → US3 (fine-tune blocks) → Polish.
2. Each phase ends in a green `mix test`, `npm --prefix assets test` and the focused Playwright specs.

### Pre-merge manual verification

- Visual comparison with `docs/system-design/screens/plan.png` in dark and light themes at 1440 (quickstart § 5) — result recorded in the PR description.
- Visual judgment that focus indicators are clearly visible on every control, including the week scroll region (`contracts/ui-plan-screen.md` § 6) — result recorded in the PR description.
- Screen-reader pass with VoiceOver and NVDA over the add → step → move → remove flow (quickstart § 5) — result recorded in the PR description.
- Real-window resize from 1920 to 320, checking no page-level horizontal scroll and the week card scrolling below 920 (quickstart § 5) — result recorded in the PR description.

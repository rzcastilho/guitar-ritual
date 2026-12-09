---

description: "Task list for UI/UX Audit Fixes Across Landing, Sign-in, Plan, Practice and Exercises"
---

# Tasks: UI/UX Audit Fixes Across Landing, Sign-in, Plan, Practice and Exercises

**Input**: Design documents from `/specs/018-ui-ux-audit-fixes-across/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-21), data-model.md, contracts/ui-contract.md, contracts/catalog-keys.md, quickstart.md

**Tests**: Requested (FR-027, R-20). Test tasks are included: ExUnit, Vitest and Playwright, written to fail before the implementation they cover.

**Organization**: Grouped by user story. US1 = P0 shared-component defects, US2 = P1 layout, US3 = P2 copy/state/consistency.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1, US2, US3
- Paths are from the repository root. `assets/css/app.css` is one shared file, so tasks that edit it are not marked [P] against each other.
- data-model.md holds view-state models, not persisted entities, so there are no schema-constrained fields. Tasks cite its sections (`data-model.md § N`) as the canonical behaviour definition. Constraints are not restated.

## Path Conventions

Single Phoenix project: server in `lib/guitar_ritual_web/`, client in `assets/js/`, styles in `assets/css/app.css`, catalogs in `priv/gettext/` and `assets/js/i18n/locales/`, ExUnit in `test/guitar_ritual_web/`, Vitest in `assets/test/`, Playwright in `e2e/`.

---

## Phase 1: Setup

**Purpose**: Confirm the baseline and add shared test helpers.

- [X] T001 Run the baseline gate (`scripts/check.sh`, per quickstart.md § 1) on the unchanged tree and record any pre-existing failures in the PR notes.
- [X] T002 [P] Create the label-inset and header-height measurement helper in `e2e/support/inset.ts` per contracts/ui-contract.md § 1 (scope selector, sr-only exclusion, icon-only exemption, left/right inset ≥ 12 px, single-line check).

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Shared catalog keys and stylesheet primitives used by several stories.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Add the new client catalog keys `plan.block.more_actions`, `practice.state.up_next`, `practice.tools.none_with_video` and change `plan.duration.hours` in `assets/js/i18n/locales/pt-BR.json` and `assets/js/i18n/locales/en.json` (values in contracts/catalog-keys.md, client table). Keep both key sets identical.
- [X] T004 Add and change the Gettext msgids in `priv/gettext/default.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` and `priv/gettext/en/LC_MESSAGES/default.po` per contracts/catalog-keys.md (server table, `terms.body`, `privacy.body`); run `mix gettext.extract --merge` and drop the obsolete facts and `exercise.field.instructions_hint` msgids.
- [X] T005 Add the shared `.segmented` / `.segmented-option` rules (filled vs outlined selected state, semibold weight, accent fill for `[aria-pressed="true"]`) in `assets/css/app.css` (data-model.md § 7, R-04 step 3). Keep literals outside `@tokens-only` blocks (`test/guitar_ritual_web/stylesheet_tokens_test.exs`).
- [X] T006 Add the `.inline-link` class (`display: inline; min-height: 0; min-width: 0; padding-block` from R-16) in `assets/css/app.css`.
- [X] T007 Add the `.gr-numeral` body-font switch with `tabular-nums`, and the display-font overrides that must keep it (`#practice-timer`, `.metronome-bpm`, `.landing-fact-value`, `.landing-demo-timer`), in `assets/css/app.css` (R-13 steps 2–3).

**Checkpoint**: Catalogs and shared CSS primitives ready.

---

## Phase 3: User Story 1 - Controls and text that look finished on every screen (Priority: P1) 🎯 MVP

**Goal**: Pill buttons with ≥ 12 px label inset, destructive styling, design-system video controls, stable time labels, initials avatar, no empty bordered bars.

**Independent Test**: Visit landing, practice, exercises list and exercise editor in both themes at 1440 px and 390 px. Check every button label inset, the player area, the account button and the editor's empty message areas.

### Tests for User Story 1 ⚠️ (write first, confirm they fail)

- [X] T008 [P] [US1] Add the avatar tests (`initials/1` cases, avatar frame, initials span, hook attrs, blank-name icon) in `test/guitar_ritual_web/components/shell_components_test.exs` and the account menu markup in `test/guitar_ritual_web/live/account_menu_test.exs` (data-model.md §§ 1–2).
- [X] T009 [P] [US1] Create `assets/test/avatar.test.ts` covering the `AvatarFallback` hook: swap on `error`, swap on mount when `complete && naturalWidth === 0`, no swap on success (data-model.md § 2).
- [X] T010 [P] [US1] Update `assets/test/clip_view.test.ts` for the new classes: `outline-button button-compact` restart and loop, `segmented` speeds group with `aria-pressed`, `external-link` with icon, `clip-player-loading` (contracts/ui-contract.md § 5).
- [X] T011 [P] [US1] Add ExUnit assertions in `test/guitar_ritual_web/components/exercise_components_test.exs` and `test/guitar_ritual_web/live/exercises_live_test.exs` that list and editor delete buttons carry `block-action-danger`, and in `test/guitar_ritual_web/live/exercise_editor_live_test.exs` that `#delete-exercise` is in the actions row and `#exercise-alert` and `#exercise-status` stay in the DOM with their roles.
- [X] T012 [P] [US1] Create `e2e/tests/audit-label-inset.spec.ts`: label inset ≥ 12 px and one line for every in-scope button at 1440×900 and 390×844, dark and light, on `/`, `/sign-in`, `/plan` (block selected), `/practice`, `/exercises`, the editor, and with the account menu open. Use `e2e/support/inset.ts`.

### Implementation for User Story 1

- [X] T013 [US1] In `assets/css/app.css` shared-components block: give `.secondary-button, .practice-button, .outline-button, .block-action, .block-action-danger` the `.primary-button` padding, add `white-space: nowrap` to the whole group, and remove the legacy `.block-action` and `.practice-button` padding rules (R-01).
- [X] T014 [US1] In `assets/css/app.css`: rework `.chip-compact` to a 44 px box with the 36 px pill on an inner `::before`, removing the negative-inset `::before`. Make the exercise row "Editar"/"Excluir" buttons pill-sized with `space-6` inline padding and 44 px min block size (R-02, R-01).
- [X] T015 [P] [US1] In `lib/guitar_ritual_web/components/exercise_components.ex`, change `two_press_delete_button/1` to use `block-action-danger` instead of `outline-button`. Make the row buttons `button-compact` (R-03).
- [X] T016 [US1] In `lib/guitar_ritual_web/live/exercise_editor_live.ex` and `assets/css/app.css`, place `#delete-exercise` last in `.form-actions` with `margin-inline-start: auto` (≥ 24 px from `#save-exercise`), keeping the confirmation (R-03, FR-003).
- [X] T017 [US1] In `assets/css/app.css`, rewrite the editor-only `#clip-preview-player-*` design rules as `.clip-player-design` class rules, delete the legacy generic `.clip-player-controls button/a` and `.clip-player-video button` rules, and add the `.external-link` rule, the explicit "Tocar" colours, the time-label rules (`nowrap`, body font, `tabular-nums`, `min-inline-size: 5ch`) and the `.clip-player-loading` overlay rule narrowed away from the title (R-04 steps 1, 5–7).
- [X] T018 [US1] In `assets/js/clip_player/view.ts`, apply the new markup: restart and loop as `outline-button button-compact`, speeds as `div.segmented[role=group]` with `button.segmented-option[aria-pressed]` (ids and `aria-disabled` unchanged), `external-link` with `hero-arrow-top-right-on-square` icon, and `clip-player-loading` on `{p}-loading`. Do not touch `controller.ts` or `youtube_adapter.ts` (R-04, constitution III).
- [X] T019 [P] [US1] Add `ShellComponents.initials/1` and rework `avatar/1` in `lib/guitar_ritual_web/components/shell_components.ex`: `span.avatar-frame` with `phx-hook="AvatarFallback"` and `phx-update="ignore"`, `<img>` when a photo exists, a sibling `aria-hidden` initials span, the person icon only for a blank name (data-model.md §§ 1–2, R-05).
- [X] T020 [P] [US1] Create `assets/js/avatar.ts` (`AvatarFallback` hook) and register it in `assets/js/app.ts` (data-model.md § 2, R-05).
- [X] T021 [US1] Add `.avatar-frame` and `.avatar-initials` styles (same size and shape as the photo, plain text) in `assets/css/app.css`; hide a failed image so no broken frame remains (R-05 step 5).
- [X] T022 [US1] In `assets/css/app.css`, replace `:empty` with `:not(:has(*))` collapse rules for `#exercise-alert`, `#exercise-status`, `#plan-alert` and `#clip-status` (0 block-size, padding, border and background, not `display: none`) (R-06).
- [X] T023 [US1] Run the US1 tests (T008–T012) plus `mix test test/guitar_ritual_web/stylesheet_tokens_test.exs` and fix failures. Confirm the Vitest clip suites (`clip_view`, `clip_preview`) and `e2e/tests/clips-*.spec.ts` still pass.

**Checkpoint**: US1 is complete and independently verifiable (MVP).

---

## Phase 4: User Story 2 - Usable on a phone and well laid out on desktop (Priority: P2)

**Goal**: Two-row mobile header, week-first plan with today in view, clamped plan cards, compact chips, filter alignment, no layout shift on menu open, landing bento, readable static pages.

**Independent Test**: Open plan, practice and exercises at 390 px and 1440 px. Open and close the account menu. Open the editor, exercises list, landing features and the terms and privacy pages.

### Tests for User Story 2 ⚠️

- [X] T024 [P] [US2] Update `test/guitar_ritual_web/live/plan_live_test.exs` (≈ 94–104): the `#plan-main` week comes before the library in DOM order.
- [X] T025 [P] [US2] Add Vitest cases in `assets/test/plan_board.test.ts` for the today horizontal scroll on mount (uses `scrollTo`, instant under reduced motion, once per mount, no `scrollIntoView`) (data-model.md § 9).
- [X] T026 [P] [US2] Add ExUnit assertions in `test/guitar_ritual_web/live/exercises_live_test.exs` and `test/guitar_ritual_web/live/exercise_editor_live_test.exs` for `#exercise-toolbar`, `.search-field`, the `#exercise-search` placeholder, the stepper unit "min", the single instructions label with no `#exercise_instructions_hint`, and the clip hint after the input. Update `assets/test/clip_preview.test.ts` so `#clip-preview-selector` renders only with ≥ 2 clips.
- [X] T027 [P] [US2] Add ExUnit checks in `test/guitar_ritual_web/controllers/page_controller_test.exs` and `test/guitar_ritual_web/public_pages_test.exs` for `.prose-page` structure and `inline-link` on legal links.
- [X] T028 [P] [US2] Create `e2e/tests/audit-fixes.spec.ts` (part 1): header height ≤ 120 px at 390 px on `/plan`, `/practice`, `/exercises`; account menu open or close moves content 0 px; week above library at 390 px with today's column inside the `#plan-week-card` scrollport and `window.scrollY` unchanged; filter chips `scrollWidth ≤ clientWidth`; category chips each < 50 % of the fieldset; editor preview ≤ 480 px wide; clip fields' tops equal within 1 px.
- [X] T029 [P] [US2] Update `e2e/tests/plan-screen.spec.ts` (≈ 51–60) and `e2e/tests/plan-a11y.spec.ts` (≈ 127–146) for the week-first DOM and Tab order.

### Implementation for User Story 2

- [X] T030 [US2] In `assets/css/app.css`, add the `@media (max-width: 639.98px)` header block outside the tokens blocks: 2-row grid areas, scrollable single-row nav, avatar-only 44×44 trigger with name and chevron visually hidden (R-07). Keep the trigger's `aria-label`.
- [X] T031 [US2] Add `html { scrollbar-gutter: stable; }` in the base tokens block of `assets/css/app.css` (R-14, FR-014).
- [X] T032 [US2] In `lib/guitar_ritual_web/live/plan_live.ex`, move `#plan-main` before `<.library_panel>`. In `assets/css/app.css`, make `.plan-layout` a single column below 900 px and a two-area grid (`"library main"`) at `min-width: 900px` outside the tokens block (R-08 steps 1–2).
- [X] T033 [US2] In `assets/js/plan/board.ts`, scroll `#plan-week-card` to today's `section.plan-day` once on the first render with `scrollTo({left, behavior})`, instant under `prefers-reduced-motion` (data-model.md § 9, R-08 step 3).
- [X] T034 [US2] In `assets/css/app.css`, update the plan card rules: `.plan-block-name` with `overflow-wrap: normal; word-break: normal; hyphens: manual`, a 2-line clamp and ellipsis. The `.plan-block-category` label span gets `min-inline-size: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis` (R-09, FR-011).
- [X] T035 [P] [US2] Update `assets/js/clip_preview.ts` so the selector chip renders only with ≥ 2 clips (R-19).
- [X] T036 [US2] In `assets/css/app.css`, add the editor rules: `#exercise-category` row with `align-items: flex-start`, `.category-option` intrinsic width, `.stepper-unit { white-space: nowrap }`, `.clip-fields { align-items: flex-start }`, and `#clip-preview .clip-player { max-inline-size: var(--exercise-preview-max-inline) }`. Declare the 480 px variable in the `:root { --exercise-* }` block (R-19).
- [X] T037 [US2] In `lib/guitar_ritual_web/live/exercise_editor_live.ex`, remove `#exercise_instructions_hint` and its `aria-describedby`. In `lib/guitar_ritual_web/components/exercise_components.ex` `clip_field/1`, move the hint after the input (R-19).
- [X] T038 [US2] In `lib/guitar_ritual_web/live/exercises_live.ex`, wrap the filter form and `#exercises-count` in `div#exercise-toolbar`, add `div.search-field` with a decorative `hero-magnifying-glass` icon and the `exercises.search.placeholder` placeholder. In `assets/css/app.css`, add `.exercise-filter { align-items: flex-start }`, `.search-field`, `.search-field-icon` and `.exercise-toolbar` rules (R-19, FR-013).
- [X] T039 [US2] In `assets/css/app.css`, add the landing bento rules at `min-width: 900px` (`#landing-feature-cards` as 3 columns, `#landing-card-plan` spanning 2 columns and 2 rows) and convert `.prose-page` to a flex column with `gap: var(--gr-space-6)` and `p { max-inline-size: 65ch }` (R-15, R-18).
- [X] T040 [US2] Run the US2 tests (T024–T029), `mix test` for the touched live and controller tests, and the Vitest plan suites. Fix failures.

**Checkpoint**: US1 and US2 work independently.

---

## Phase 5: User Story 3 - Clear copy, state and consistency polish (Priority: P3)

**Goal**: Accurate copy, visible tool state, grouped block-panel actions, "Próximo" status, readable durations, segmented theme switch, 3 landing facts, aligned sign-in header, truthful legal text.

**Independent Test**: Walk landing, sign-in, plan block panel, practice, account menu, terms and the exercise editor and check each item in spec.md User Story 3.

### Tests for User Story 3 ⚠️

- [X] T041 [P] [US3] Update `assets/test/plan_render.test.ts` (≈ 150–164): panel children are `block-move-up`, `block-move-down`, `block-move-prev-day`, `block-move-next-day`, `block-more`, `block-remove`; `#block-duplicate` sits inside `#block-more-menu`; `#block-remove` has `block-action-danger`; `#block-metronome` has the check icon and `aria-pressed` on/off (data-model.md §§ 5–6).
- [X] T042 [P] [US3] Add disclosure behaviour cases to `assets/test/plan_board.test.ts`: toggle, `aria-expanded`, Escape closes and focuses the trigger, outside `pointerdown` closes, Duplicate closes, re-render resets (data-model.md § 5).
- [X] T043 [P] [US3] Update `assets/test/plan_model.test.ts` and `assets/test/plan_board.test.ts` duration strings ("4h 05min", 70 → "1h 10min", 65 → "1h 05min", 120 → "2h 00min", 45 → "45 min") (data-model.md § 4).
- [X] T044 [P] [US3] Add `displayStatus` cases to `assets/test/practice_session.test.ts`, update `assets/test/practice_engine.test.ts` (≈ 99: fresh focused block → "Próximo"; start → "Em andamento"; restart → "Próximo"), and add the tools-copy-with-video case to `assets/test/practice_render.test.ts` and `assets/test/practice_material.test.ts` (data-model.md § 3).
- [X] T045 [P] [US3] Update `test/guitar_ritual_web/landing_test.exs` (facts count 3, values `["R$ 0", "3", "7"]`, FAQ eyebrow, hero h1 text with no space before the comma) and `test/guitar_ritual_web/catalog_test.exs` and `catalog_coverage_test.exs` (new and removed ids, required-key lists) (data-model.md § 8).
- [X] T046 [P] [US3] Update `test/guitar_ritual_web/controllers/page_controller_test.exs` (≈ 69–71: sign-in lockup is a link to `/` with `aria-label`; agreement text has no space before "."), `test/guitar_ritual_web/public_pages_test.exs` and `theme_pages_test.exs` (terms, privacy and offline keep `span#brand-lockup`; legal copy has no "nenhum dado pessoal" and mentions name, e-mail and foto; theme options have the `segmented` classes).
- [X] T047 [P] [US3] Update `e2e/tests/sign-in-screen.spec.ts` (≈ 10–12), `e2e/tests/shell.spec.ts` (≈ 88–92), `e2e/tests/landing.spec.ts` (3 facts), `e2e/tests/plan-reorder.spec.ts` and `e2e/tests/plan-limits.spec.ts` (open `#block-more` before `#block-duplicate`), `e2e/tests/practice-screen.spec.ts` (≈ 88: "10 min · Próximo"), `e2e/tests/plan-block.spec.ts` and `plan-screen.spec.ts` (duration strings).
- [X] T048 [P] [US3] Extend `e2e/tests/audit-fixes.spec.ts` (part 2): a failing profile photo shows initials and no visible broken `img` and no separator in `#account-menu`; clip time labels on one line; loading and title boxes do not intersect; the logo edge of the sign-in header is within 1 px of the landing one at 1440 px.

### Implementation for User Story 3

- [X] T049 [US3] In `assets/js/plan/render.ts`, rebuild `actions()`: four `icon-button block-icon-action` move buttons (44×44, `aria-label` and `title` from the existing catalog keys, Heroicons, `aria-describedby` and `aria-disabled` kept), `#block-more` with `aria-expanded` and `aria-controls`, `#block-more-menu[hidden]` containing `#block-duplicate`, and `#block-remove` as `block-action-danger button-compact` (R-11, R-03).
- [X] T050 [US3] In `assets/js/plan/board.ts`, implement the "Mais ações" disclosure (click toggle, Escape → focus trigger, outside `pointerdown`, close on Duplicate, reset on render) (data-model.md § 5, R-11 step 4).
- [X] T051 [US3] In `assets/js/plan/render.ts`, render `metronomeButton()` as `button#block-metronome.chip.tool-toggle` with a leading `span.hero-check.tool-toggle-check[aria-hidden]` (data-model.md § 6, R-10).
- [X] T052 [US3] In `assets/css/app.css`, add `.block-icon-action`, `.block-more-menu`, `.tool-toggle` and `.tool-toggle-check` rules (check and accent fill only under `[aria-pressed="true"]`, outlined when off), plus the `.stepper-input` and `#clip-preview-player-length` body-font switch (R-10, R-11, R-13 step 4).
- [X] T053 [P] [US3] Add `displayStatus(status, {running, remainingMs, durationMs})` to `assets/js/practice/session.ts` (data-model.md § 3, R-12 step 1).
- [X] T054 [US3] In `assets/js/practice/engine.ts` pass the timer facts and the block's clip presence to rendering. In `assets/js/practice/render.ts` use `practice.state.${display}` for the meta text (leave `data-status` as the fact status), choose `practice.tools.none_with_video` when the block has clips and no tools, and add `inline-link` to `#practice-tools-plan-link` (R-12, R-16).
- [X] T055 [P] [US3] In `lib/guitar_ritual_web/components/account_menu.ex`, add the `segmented` and `segmented-option` classes to the theme options while keeping `theme-option` and `aria-pressed`. Remove the old rectangular `.theme-option` radius and border rules from `assets/css/app.css` (R-14, FR-022).
- [X] T056 [P] [US3] In `lib/guitar_ritual_web/components/landing_components.ex`, render `hero_title/1` with a one-line `:for` over a private `title_part/1`. In `lib/guitar_ritual_web/controllers/page_html.ex`, apply the same whitespace fix to `agreement/1` and add `inline-link` to the terms and privacy links. Remove the `#sign-in-agreement a` inline-block rule from `assets/css/app.css` (R-15, R-16).
- [X] T057 [US3] Update `lib/guitar_ritual_web/landing_catalog.ex` (`pending_ids/0`: add `landing.facts.days.*` and `landing.faq.eyebrow`, drop `install` and `languages`) and `lib/guitar_ritual_web/controllers/page_html/landing.html.heex` (3 facts, FAQ `p.landing-eyebrow` before `#landing-faq-title`) (data-model.md § 8, R-15).
- [X] T058 [US3] In `assets/css/app.css`, remove the 880 px `.landing-faq-inner` cap and enlarge `summary::after` to ~16 px (`--gr-space-8` box) (R-15).
- [X] T059 [US3] In `lib/guitar_ritual_web/components/layouts.ex` add the `home_link` attr to `public/1` (linked `brand_lockup` with `aria_label` and the `top-bar-inner-public-wide` modifier). In `shell_components.ex` add the optional `aria_label` attr to `brand_lockup/1`. In `lib/guitar_ritual_web/controllers/page_html/sign_in.html.heex` pass `home_link`. In `assets/css/app.css` add the `--public-bar-max: 1240px` header modifier outside the tokens blocks (R-17, FR-023).
- [X] T060 [US3] Run the US3 tests (T041–T048), `mix test`, `npm`/Vitest and the Playwright audit specs. Fix failures.

**Checkpoint**: All user stories complete.

---

## Phase 6: Polish & Cross-Cutting Concerns

- [X] T061 Run `mix gettext.extract --merge` then `mix gettext.extract --check-up-to-date`. Confirm `catalog_coverage_test.exs` and `assets/test/catalog.test.ts` pass in both locales (FR-028).
- [X] T062 Re-run the behaviour-unchanged suites from quickstart.md § 5 (timer, metronome, offline, clip playback, `practice-performance`) and the axe specs (`a11y`, `plan-a11y`, `practice-a11y`, `exercises-a11y`, `landing-a11y`, `clips-a11y`, `practice-clips-a11y`) in both themes (constitution I, III, V).
- [X] T063 Run the full gate with `scripts/check.sh` and `mix precommit`. Fix any pending issues (FR-027, SC-007).

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none. T002 is [P].
- **Foundational (Phase 2)**: after Setup. Blocks all stories. T003 and T004 are different files from T005–T007, but T005–T007 all edit `app.css` and run in order.
- **US1 (Phase 3)**: after Phase 2. MVP.
- **US2 (Phase 4)**: after Phase 2. Independent of US1 except that both edit `assets/css/app.css` (sequence the CSS tasks) and `exercise_components.ex` / `exercise_editor_live.ex` (T015–T016 before T037).
- **US3 (Phase 5)**: after Phase 2. Shares `app.css`, `render.ts` and `board.ts` with US2 (T033 before T050; T034 and T049 touch different files from T033 but the same `plan/` module group), so implement US2's plan tasks first.
- **Polish (Phase 6)**: after the desired stories.

### Within Each Story

- Tests are written first and must fail, then the implementation.
- CSS tasks in one story run sequentially because they share `assets/css/app.css`.
- Server components before the templates that call them (T059 `layouts.ex`/`shell_components.ex` before `sign_in.html.heex`).

### Parallel Opportunities

- Phase 1: T002 alongside T001.
- US1 tests T008–T012 together; T015, T019, T020 together (different files).
- US2 tests T024–T029 together; T035 alongside the CSS work.
- US3 tests T041–T048 together; T053, T055 and T056 together (different files).

---

## Parallel Example: User Story 1

```text
Task: "Avatar tests in test/guitar_ritual_web/components/shell_components_test.exs"      (T008)
Task: "assets/test/avatar.test.ts"                                                        (T009)
Task: "assets/test/clip_view.test.ts updates"                                            (T010)
Task: "e2e/tests/audit-label-inset.spec.ts"                                               (T012)

Task: "two_press_delete_button/1 danger class in exercise_components.ex"                  (T015)
Task: "initials/1 + avatar/1 in shell_components.ex"                                      (T019)
Task: "assets/js/avatar.ts + app.ts registration"                                         (T020)
```

---

## Implementation Strategy

### MVP First (User Story 1 only)

1. Phase 1 → Phase 2 → Phase 3.
2. **Stop and validate**: run T023 and the label-inset spec at 1440/390 px in both themes.
3. Merge or demo if ready.

### Incremental Delivery

1. Setup + Foundational.
2. US1 (P0 shared defects) → validate.
3. US2 (layout) → validate.
4. US3 (polish and copy) → validate.
5. Polish phase and the full gate.

### Notes

- No new dependency, route, migration or timing code (R-21). Do not edit `controller.ts`, `youtube_adapter.ts` or the metronome and timer modules.
- The SC-004 visual walkthrough, the screen-reader listen and the copy review are pre-merge manual verification items (see below and quickstart.md § 6). They are not tasks.
- Commit after each task or logical group.

---

### Pre-merge manual verification

Operator checks (not tasks; record results in the PR description):

- SC-004 visual walkthrough: landing, sign-in, plan (with and without a selected block), practice, exercises, editor, account menu, terms and privacy, each in light and dark at 1440 and 390 px; confirm none of the 30 audit findings of issue #29 can be reproduced
- Screen-reader listen (VoiceOver or NVDA): account trigger name with avatar only, "Mais ações" expanded state, metronome pressed state, speed segmented state, and "Abrir no YouTube (abre em uma nova aba)"
- Copy review: legal copy, facts and tools-panel copy in both languages

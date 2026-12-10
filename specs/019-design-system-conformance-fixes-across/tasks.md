---

description: "Task list for 019 Design System Conformance Fixes Across All Screens"
---

# Tasks: Design System Conformance Fixes Across All Screens

**Input**: Design documents from `/specs/019-design-system-conformance-fixes-across/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-24), data-model.md, contracts/ui-contract.md, contracts/catalog-keys.md, quickstart.md

**Tests**: Required. Constitution quality gates and spec FR-024 / R-22 / R-23 ask for ExUnit, Vitest and Playwright coverage. Test tasks are listed inside each story.

**Organization**: Grouped by user story. `app.css` is one large shared file, so tasks that edit it are never marked [P] against each other. Where two tasks touch the same file they are sequential.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1–US5 (maps to spec.md user stories)
- Decisions are cited as R-nn (research.md). Catalog msgids and DOM ids are in contracts/catalog-keys.md and contracts/ui-contract.md.

## Path Conventions

Single Phoenix project: `lib/`, `assets/js/`, `assets/css/`, `assets/test/`, `test/`, `e2e/`, `docs/system-design/`, `priv/gettext/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Token, test harness and catalog scaffolding that every story consumes.

- [X] T001 Add token `size.button-provider` (52px) to `docs/system-design/tokens.json`, regenerate `docs/system-design/tokens.css`, and copy it byte-for-byte to `assets/css/tokens.css` (data-model.md §1; R-12). Do not touch `tokens.light.json`.
- [X] T002 [P] Update `test/guitar_ritual_web/design_tokens_test.exs` to assert `--gr-size-button-provider: 52px` exists and the two `tokens.css` files are identical (data-model.md §1).
- [X] T003 [P] Add the new msgids and changed values from `contracts/catalog-keys.md` to `priv/gettext/default.pot` and `priv/gettext/{pt_BR,en}/LC_MESSAGES/default.po` (includes `exercise.category.*` → "Improviso"/"Ouvido", `gallery.topic.*`, `practice.heading`, `gallery.heading`, `gallery.intro`, `gallery.empty.action`, `exercises.intro`, `editor.info.title`, `editor.summary.material`, `plans.*`, `plan.*`, `landing.*`, `login.feature.practice.text`).
- [X] T004 [P] Add the client keys (`plan.week.free`, `practice.header.edit_plan`, `practice.header.blocks`, `practice.header.total`) and rename `category.*` / `practice.category.*` pt-BR values in `assets/js/i18n/locales/pt-BR.json` and `assets/js/i18n/locales/en.json` per `contracts/catalog-keys.md`; update `assets/test/catalog.test.ts`.
- [X] T005 [P] Update catalog tests `test/guitar_ritual_web/catalog_test.exs` and `test/guitar_ritual_web/catalog_coverage_test.exs` for the new/changed/removed keys; run `mix gettext.extract --merge` check.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The shared CSS rules and the CI check that US1–US4 rely on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T006 Rework `.gr-container` in `assets/css/app.css` so padding sits outside the 1360 content box (`max-inline-size: calc(var(--gr-size-container) + 2 * var(--gr-space-12))`, keep the ≤480 px override); move `.landing-container` and the sign-in `top-bar-inner-public-wide` onto it (R-01).
- [X] T007 In `assets/css/app.css`, add the single shared selected-state rule (selector list from R-02) with `bg-selected` / `accent-default` border / `text-on-selected`, hover `bg.selected-on-raised`; strip conflicting accent-fill and partial rules; delete dead rules (old lines 2231–2233, 2542, 2553) and the unreferenced `.block-toggle` family; update the selector list in `e2e/tests/theme.spec.ts`.
- [X] T008 In `assets/css/app.css`, add the `.field-label` class (caption, regular, `text.tertiary`) to the `shared-components` block and remove the old `.exercise-form legend, .exercise-form label` semibold rules (R-07).
- [X] T009 Update `test/guitar_ritual_web/stylesheet_tokens_test.exs`: strip every `@media … {` prelude, require the six new `@tokens-only` block names (`plan-block-editor`, `practice-legacy`, `clip-player`, `landing-layout`, `gallery`, `sign-in-provider`), assert that the `#sign-in-layout` / `#sign-in-intro` / `#sign-in-card` / `#sign-in-headline` rules and the `.landing` measure rules sit inside a `@tokens-only` block, assert that layout-measure custom properties (`--*-measure`, `--landing-*`) declare widths/heights only and are never used for font size, radius, spacing, colour or duration, extend the colour allow-list to `#f2f2f2` / `#1f1f1f` only inside `.google-button`, assert no `practice-button` in `app.css` / `assets/js`, and assert no selected/pressed rule uses `accent-default` as `background` (R-02, R-03, R-04, R-12).
- [X] T010 In `assets/css/app.css`, wrap the four issue-named blocks (the `landing-layout` block covers every old `.landing` measure rule: radii 20/28 → `--gr-radius-xl`, clamp type → token-bounded `clamp()`, 1240 → removed by R-01, 1120 → `--gr-size-container-narrow`) plus clip-player, and the Google-button rules together with the sign-in layout rules (`sign-in-provider` block: `#sign-in-layout` 1120 → `--gr-size-container-narrow`, `#sign-in-headline` phone 28px → `--gr-font-size-title`, the 380/360/440 widths → named measures) in the new `@tokens-only` markers and convert every raw value to tokens using the R-03 mapping order (equal token → nearest token → token-bounded `clamp()` → named layout-measure custom properties in a commented "measures" block → only `--gr-size-button-provider` as a new token). Depends on T001, T006–T009.

**Checkpoint**: Container, selected rule, field-label and the token CI check are in place — user stories can begin.

---

## Phase 3: User Story 1 - Visible layout bugs are gone (Priority: P1) 🎯 MVP

**Goal**: Landing feature card is content-height, all 7 plan days fit at 1440, no overflow at 320/1440, container aligned on every screen.

**Independent Test**: `/` and `/plan` at 1440 and 320: no card stretch, 7 days visible, brand at x=40±2, content 1360±2, no overflow, targets ≥ 44.

### Tests for User Story 1

- [X] T011 [P] [US1] Create `e2e/support/container.ts` with `brandX` and `mainContentBox` helpers (R-22).
- [X] T012 [US1] Create `e2e/tests/design-conformance-layout.spec.ts` covering, on `/`, `/sign-in`, `/plan`, `/plans`, `/practice`, `/exercises`, `/exercises/new`, `/gallery`: 1440 brand-x/content-box, 1440 and 320 no overflow, targets ≥ 44, `#plan-week-card` `scrollWidth <= clientWidth` with all seven `#day-N` inside, `#landing-card-plan` not stretched, one filter row on `/exercises`, sign-in column x = brand x, and the selected-state computed styles in dark and light (R-22). Depends on T011.
- [X] T013 [P] [US1] Update `e2e/support/screens.ts` (`SCREENS` and `isGated` gain `/plans`) and `e2e/support/inset.ts`.

### Implementation for User Story 1

- [X] T014 [US1] In `assets/css/app.css` (landing-layout block), drop `grid-row: span 2` from `#landing-card-plan` and add `align-self: start` to bento cards (R-09, FR-010).
- [X] T015 [US1] In `assets/css/app.css`, make `.plan-layout` at ≥900 px `grid-template-columns: var(--gr-size-menu-width) minmax(0, 1fr)`, keep the narrow scroll-in-card behaviour, and use `overflow-wrap: anywhere` on day names/totals with no clipping (R-11, FR-013).
- [X] T016 [US1] Update `lib/guitar_ritual_web/components/layouts.ex`: `public/1` drops the 1240 cap and centring for sign-in so the standard `.gr-container` applies (R-01, R-10).

**Checkpoint**: US1 verifiable with `npm --prefix e2e test -- design-conformance-layout.spec.ts` (plan/landing/container assertions).

---

## Phase 4: User Story 2 - Selection and state look the same everywhere (Priority: P1)

**Goal**: One selected appearance across every selectable control; accent fill only on `.primary-button`.

**Independent Test**: Stylesheet test passes; computed styles of each pressed control match bg.selected / accent border / on-selected in both themes.

### Tests for User Story 2

- [X] T017 [P] [US2] Add Vitest/ExUnit assertions that pressed controls carry ARIA state: update `assets/test/practice_render.test.ts` for speed segmented options (`aria-pressed`) and loop button; update `assets/test/plan_render.test.ts` for `.plan-block-select[aria-pressed]`.

### Implementation for User Story 2

- [X] T018 [US2] In `assets/css/app.css`, restyle the practice speed control as the 02-components segmented control (pill container with `border.control`, pill options) and make the loop button / practice tool tabs / clip chip use the shared selected rule (R-02, R-17). Keep the `.tool-toggle` check icon and `.plan-block-select` 2 px border width.
- [X] T019 [US2] Verify every selected selector from R-02 is covered by T007's rule by running `mix test test/guitar_ritual_web/stylesheet_tokens_test.exs`; fix any remaining accent-fill selector in `assets/css/app.css`.

**Checkpoint**: US2 complete; selected-state assertions in `design-conformance-layout.spec.ts` pass.

---

## Phase 5: User Story 3 - Screens match the design reference (Priority: P2)

**Goal**: Sign-in, `/plan`, `/plans`, Practice, Exercises, Editor and Gallery match their reference pictures.

**Independent Test**: Per-screen ExUnit/Vitest/Playwright checks in quickstart §3–5; pictures compared in Pre-merge manual verification.

### 3a — `/plans` (Meus planos) — operator Q1

- [X] T020 [P] [US3] Add `Plans.list_plan_rows/1` in `lib/guitar_ritual/plans.ex`: one owner-scoped aggregate query over `plans`/`plan_blocks`, 010 ordering reused from `list_plans/1`; row fields per data-model.md §2 — `Plan list row.id`, `Plan list row.name`, `Plan list row.active`, `Plan list row.origin`, `Plan list row.source_author`, `Plan list row.week_minutes`, `Plan list row.study_days`, `Plan list row.inserted_at`, `Plan list row.updated_at`.
- [X] T021 [P] [US3] Add `list_plan_rows/1` cases to `test/guitar_ritual/plans/management_test.exs`: 010 order, `Plan list row.week_minutes` / `Plan list row.study_days` correctness (0 for no blocks), `Plan list row.origin` / `Plan list row.source_author` provenance, and owner scoping (other user's plans never appear).
- [X] T022 [US3] Generalise `assets/js/two_press_delete.ts` to read `data-delete-event` (default `delete_exercise`) and a `data-*` payload; first press arms (label "Confirmar exclusão", `aria-label` + hint), Escape/focusout cancels, second press pushes the event (R-14). Keep the exercise `delete_impact` pre-fetch behind its own attribute.
- [X] T023 [P] [US3] Extend `assets/test/two_press_delete.test.ts` for `delete_plan` with `plan_id` and `request_id`, Escape/focusout reset, and unchanged exercise behaviour. Depends on T022.
- [X] T024 [US3] Create `lib/guitar_ritual_web/live/plans_live.ex` (assigns per data-model.md §3; stream `:plans` with `plans_count`, `has_active?`, `renaming_id`, `rename_form`, `request_id`, `status`): rows per §23 (display-600 name, summary line, accent border + non-underlined "Ativo" tag, "Copiado de" tag only with stored provenance), actions Abrir / Tornar ativo / Duplicar (opens in-row rename for the copy) / Renomear / Excluir, "Novo plano" (`#plans-new`, `hero-plus`) with request-id create then `push_navigate` to `/plan/:id`, `#plans-no-active-notice`, empty state `#plans-empty` with `#plans-empty-gallery` and `#plans-empty-scratch`, not-found (`plan.not_found` + reload) and 100-plan limit handling; reuse `name_form/1` from `plan_components.ex`. Plan names rendered with `data-user-data`. Depends on T020, T022.
- [X] T025 [US3] Add `live "/plans", PlansLive, :index` to `lib/guitar_ritual_web/router.ex` inside `live_session :plan`; update `lib/guitar_ritual_web/navigation.ex` (`:plan` destination `live_views: [PlanLive, PlansLive]`) and `test/guitar_ritual_web/navigation_test.exs`.
- [X] T026 [US3] Add `/plans` CSS (row card, active border, tag, actions, empty-state wells) to `assets/css/app.css` inside a `@tokens-only` block; remove `.plan-list-*` rules.
- [X] T027 [US3] Create `test/guitar_ritual_web/live/plans_live_test.exs`: list order and active tag, each action's status text, two-press delete including the active plan (notice shown, nothing auto-activated), last-plan empty state, not-found, 100-plan limit, ownership. Depends on T024.
- [X] T028 [US3] Update `lib/guitar_ritual_web/live/plan_live.ex` and `lib/guitar_ritual_web/components/plan_components.ex`: remove `plan_list/1`, `.plan-header-bar`, `#plan-delete-dialog` and the moved events (`confirm_delete`, `new_plan`, `rename_plan`, `duplicate_plan`, `activate_plan`, `open_rename`); keep `refresh_plans`; add `a#plan-my-plans` (`href="/plans"`); change `lib/guitar_ritual_web/live/practice_live.ex` `/plan#plan-list` link to `/plans` (R-13).
- [X] T029 [US3] Update `test/guitar_ritual_web/live/plan_live_test.exs` and `test/guitar_ritual_web/plans_logging_test.exs` for the moved actions and events (assert `#plan-list` and `.plan-header-bar` absent, `#plan-my-plans` present).
- [X] T030 [US3] Retarget the ten `e2e/tests/plans-{a11y,create,delete,duplicate,leave,limits,list,performance,practice,two-tabs}.spec.ts` and `e2e/support/plans.ts` to `/plans`; update `plan-screen.spec.ts` and `plan-a11y.spec.ts`. Keep the leave-guard test from `/plan` to `/plans`.

### 3b — `/plan` header, week and library

- [X] T031 [P] [US3] Update `plan_header` in `lib/guitar_ritual_web/components/plan_components.ex`: `dl#plan-summary.plan-stats` (label above display-font value) beside `#practice-today` with leading `<.icon name="hero-play" />`; apply `.field-label` to `#library-filter`; `#library-categories` chips with `marker={false}` (R-06, R-07, R-08, R-15). Sequential after T028 (same file).
- [X] T032 [US3] In `assets/js/plan/render.ts` show the new key `plan.week.free` ("Livre") as the empty-day total while the body keeps `p.plan-rest-label` "Descanso"; update `assets/test/plan_render.test.ts` (R-15).
- [X] T033 [US3] Add `.plan-stats`, flex-wrap `#library-categories` / compact chips CSS in `assets/css/app.css` (R-15, FR-017).

### 3c — Sign-in

- [X] T034 [US3] Update `lib/guitar_ritual_web/controllers/page_html/sign_in.html.heex` and `page_html.ex`: drop `centered`, left-align `#sign-in-layout` with `padding-block-start: var(--gr-space-13)`, `max-inline-size` → `--gr-size-container-narrow`, Prática icon `hero-clock`, legal links `text.secondary` underlined (hover `text.primary`) (R-10).
- [X] T035 [US3] In `assets/css/app.css` (`sign-in-provider` block), restyle `.google-button` to the neutral theme (`#f2f2f2` / `#1f1f1f`, transparent border, `min-block-size: var(--gr-size-button-provider)`, hover `color-mix`, motion tokens) per R-12; keep `priv/static/images/google-g.svg`.
- [X] T036 [US3] Update `test/guitar_ritual_web/controllers/page_controller_test.exs` (no `page-main-centered`, `#feature-practice .hero-clock`) and `e2e/tests/sign-in-screen.spec.ts` (centred-at-≤1120 expectation removed, content x = brand x ±2, Google button ≥ 52 tall).

### 3d — Practice

- [X] T037 [US3] Change `practice.heading` to "Sessão de hoje" / "Today's session" (already in T003) and update `lib/guitar_ritual_web/live/practice_live.ex` heading usage if needed (R-16).
- [X] T038 [US3] Rework `renderHeader` in `assets/js/practice/render.ts`: `p#practice-meta` with `#practice-day` (weekday only via `Intl.DateTimeFormat`), `#practice-block-count`, `#practice-total`, `a#practice-edit-plan[href="/plan"]`; compact right-aligned `div.practice-progress`; Heroicon transport buttons (`hero-backward`, `hero-forward`, `hero-play`, `hero-pause`, `aria-hidden`, labels unchanged); `.practice-primary-large` (56 px) on `#practice-start` / `#practice-pause`; migrate `metronome-step`, `metronome-mute`, `tempo-entry-delete` off `practice-button` (R-04, R-06, R-16, R-17).
- [X] T039 [P] [US3] Migrate rest-day and `#practice-choose-day` buttons in `assets/js/practice/engine.ts` to `secondary-button` (R-04).
- [X] T040 [P] [US3] In `assets/js/practice/material.ts` render clip chips with `.clip-pick-name` and `.clip-pick-interval` only; current chip `aria-current="true"` (no `.clip-pick-duration`, no `.clip-pick-selected`) (R-17).
- [X] T041 [US3] In `assets/js/clip_player/view.ts` add the `div.clip-player-poster[aria-hidden]` layer before first play (removed on `playing`) and the accent circular play button (`hero-play`, `.sr-only` `clip_player.play` label); do not change `youtube_adapter.ts` `playerVars` or controller timing (R-17, Principle III).
- [X] T042 [US3] Update `assets/test/practice_render.test.ts`, `assets/test/practice_material.test.ts` and `assets/test/clip_view.test.ts` (weekday meta, icons/aria-labels, chip shape, poster lifecycle).
- [X] T043 [US3] Update `e2e/tests/practice-screen.spec.ts`, `practice-midnight.spec.ts` (weekday text), `practice-leave.spec.ts` and `e2e/tests/audit-label-inset.spec.ts` (replace `a.practice-button`).
- [X] T044 [US3] Add practice CSS (header row, progress measure `--practice-progress-measure`, speed segmented, poster, accent play button) in `assets/css/app.css` and delete all `.practice-button` rules (R-04). Sequential after T018.

### 3e — Exercises list, editor, gallery

- [X] T045 [P] [US3] Update `lib/guitar_ritual_web/live/exercises_live.ex`: `p#exercises-intro`, one-row filter (`sr-only` search label, no "Categoria" span, chip group `aria-label`), `#new-exercise` with `hero-plus`; `category_chip/1` in `lib/guitar_ritual_web/components/exercise_components.ex` gets `marker` attr (default true) and `#exercise-category-chips` passes `marker={false}` (R-06, R-08, R-18).
- [X] T046 [US3] In `lib/guitar_ritual_web/components/exercise_components.ex` replace Tailwind utilities in `template_view/1` with `template-actions`, `secondary-link` and `template-instructions`; add the clip grid, 3-column stepper markup, `.field-label` on editor labels, and the preview with `div#summary-block.plan-block-preview` and `table#summary-material` (R-05, R-07, R-19). Sequential after T045 (same file).
- [X] T047 [US3] Update `lib/guitar_ritual_web/live/exercise_editor_live.ex`: top `a#back-to-list`, header aside `a#cancel-exercise` and `button#save-exercise[form=exercise-form]`, `section#exercise-info.card` ("Informações") and `section#clips-section.card`; bottom row keeps only `#exercise-save-indicator` and `#delete-exercise` (R-19).
- [X] T048 [US3] Add exercises/editor CSS in `assets/css/app.css`: `--exercise-search-measure` 420, `li.exercise-row` border/surface/radius, danger-button alignment, `#clip-fields` grid with full-row `#clip_url_hint`, `.stepper-group` 3-col grid stacking under 640, `.template-*` classes, `.plan-block-preview` reuse (R-18, R-19).
- [X] T049 [US3] Update `test/guitar_ritual_web/live/exercises_live_test.exs`, `exercise_editor_live_test.exs` and `test/guitar_ritual_web/exercise_components_test.exs` (no `.category-marker` on filter chips, `#summary-material` table, no `flex` / `gap-3` / `min-h-11` / `whitespace-pre-line` in template view, `#new-exercise .hero-plus`).
- [X] T050 [US3] Update `e2e/tests/exercises-list.spec.ts`, `exercises-editor.spec.ts` and `templates-readonly.spec.ts` for the new structure.
- [X] T051 [P] [US3] Update `lib/guitar_ritual_web/live/gallery_live.ex` and `lib/guitar_ritual_web/components/gallery_components.ex`: `#gallery-heading` "Galeria", `p#gallery-intro`, `#gallery-empty.empty-state` on `bg.surface` with `hero-squares-2x2` and an outline action to `/plan` (`gallery.empty.action`) (R-20).
- [X] T052 [US3] Update `test/guitar_ritual_web/live/gallery_live_test.exs` and `e2e/tests/gallery-copy-{again,resilience,flow}.spec.ts` for the new heading/empty state; add the `gallery` block CSS tokenisation and `.empty-state` rules to `assets/css/app.css`.

**Checkpoint**: Every screen matches its structure; quickstart §3–5 pass for these screens.

---

## Phase 6: User Story 4 - Consistent labels, buttons and tokens (Priority: P2)

**Goal**: Same words, field-label style, icons and token-only styles everywhere.

**Independent Test**: `mix test` stylesheet/catalog tests, and visual inspection of labels, category names, chips and CTA icons.

- [X] T053 [US4] Confirm pt-BR category display values and chip markers across surfaces: gallery topics, practice client catalog, exercise list rows keep `.category-marker` dots; add assertions in `test/guitar_ritual_web/live/exercises_live_test.exs` and `assets/test/catalog.test.ts` for "Improviso" / "Ouvido" (R-08).
- [X] T054 [US4] Add the ExUnit test asserting no Tailwind utility class remains in exercise component markup (R-05) in `test/guitar_ritual_web/exercise_components_test.exs`.
- [X] T055 [US4] Final token sweep: run `mix test test/guitar_ritual_web/stylesheet_tokens_test.exs` and fix any raw `px|rem|em|ms|s`, hex or `rgb` left in a `@tokens-only` block of `assets/css/app.css` (`plan-block-editor`, `practice-legacy`, `clip-player`, `landing-layout`, `gallery`, `sign-in-provider`); confirm no raw literal remains outside a `@tokens-only` block in any sign-in or landing rule except the named layout measures recorded in plan Complexity Tracking.
- [X] T056 [US4] Check reduced-motion coverage after the transition tokenisation in `assets/css/app.css` (chevron and selected transitions) and add new token-pair contrast tests in `test/guitar_ritual_web/design_tokens_test.exs` (reusing its `contrast/2`, `first_values/0` and `light_values/0` helpers; the existing landing tests cover only `bg-band`/`bg-surface-tint`) asserting ≥ 4.5:1 in both dark and light themes for `--gr-color-text-on-selected` on `--gr-color-bg-selected` and on `--gr-color-bg-selected-on-raised`, and for `--gr-color-text-tertiary` on `--gr-color-bg-page`, `--gr-color-bg-surface` and `--gr-color-bg-raised` (the backgrounds field labels sit on).

**Checkpoint**: US4 complete.

---

## Phase 7: User Story 5 - Landing page and docs reflect what is built (Priority: P3)

**Goal**: Landing fixes for built features; docs match router and decisions; no unbuilt feature advertised.

**Independent Test**: `landing_test.exs` and a read of `06-screens.md` against the router.

- [X] T057 [US5] Update `lib/guitar_ritual_web/controllers/page_html/landing.html.heex` and `lib/guitar_ritual_web/landing_catalog.ex`: 4th fact (install), `section#plans` with `a#landing-plans-cta.outline-button` → `/sign-in` (no plan cards), nav `#plans` link keeping the 017 `#landing-start-free` reveal, 5th FAQ `#landing-q-beginners`, `#landing-closing-cta` with `landing-cta-large` and `hero-arrow-right` (R-09).
- [X] T058 [US5] Add `hero-chevron-down` to `question/1` in `lib/guitar_ritual_web/components/landing_components.ex`; replace the `+`/`−` `::after` in CSS with a chevron that rotates on `[open]` (fast duration, none under reduced motion); step cards with `counter(landing-step, decimal-leading-zero)` in `assets/css/app.css` (R-09).
- [X] T059 [US5] Update `test/guitar_ritual_web/landing_test.exs` (4 facts, 5 FAQ items, `section#plans`, nav `#plans`, forbidden-terms list drops "galeria", "gallery", "plano pronto", "ready-made plan" but keeps "afinador", "tablatura", "braço", "gráfico" and English forms) and `e2e/tests/landing.spec.ts`.
- [X] T060 [P] [US5] Update `docs/system-design/06-screens.md`: routes re-read from the router (2026-12-10), `/gallery`, `/gallery/plans/:key`, `/plans` built with the three deviations (Delete on active, publication omitted, Rename added) and its states (populated list, empty state, no-active notice after deleting the active plan, armed delete "Confirmar exclusão", in-row rename including after Duplicate, not-found message with list refresh, 100-plan limit message), `/progress` not built, rows for `/terms`, `/privacy`, `/offline` and error pages; landing scope cuts (R-09 list); sign-in, Google, practice-poster, accent overlay play button (deviation from the primary-only accent fill, plan Complexity Tracking) and copy-adaptation decisions (R-21).
- [X] T061 [P] [US5] Update `docs/system-design/03-domain-components.md`: §19 (Google neutral theme, `size.button-provider`, content top-aligned at `space.13`, icons) and §23 deviation note; update `docs/system-design/01-foundations.md` breakpoints note (R-21).

**Checkpoint**: US5 complete; every issue #39 item is fixed or recorded.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T062 Run `mix precommit` and fix any warnings or failures (format, `--warnings-as-errors`, tests).
- [X] T063 Run `scripts/check.sh` (gettext check, Vitest, typecheck, Playwright) and fix remaining failures.
- [X] T064 Rerun the behaviour-unchanged specs from quickstart §6 (`practice-timer`, `practice-metronome`, `practice-metronome-timing`, `practice-offline`, `practice-tempo-offline`, `clip-player-real`, `practice-clips`) and confirm they pass unchanged (Principles I, III).
- [X] T065 Walk the contracts/ui-contract.md §12 accessibility / data-exposure / design-conformance checklist and fix any gap found.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → **Foundational (2)** → stories. T010 depends on T001 and T006–T009.
- **US1, US2 (P1)** start after Phase 2. **US3, US4 (P2)** and **US5 (P3)** also start after Phase 2; most `app.css` edits across stories are sequential because they share one file.
- **Polish (8)** after the desired stories.

### User Story Dependencies

- US1: independent after Phase 2 (T016 touches `layouts.ex`, used by US3 sign-in T034).
- US2: independent after T007; T018 precedes T044 (same CSS area).
- US3: `/plans` chain T020 → T024 → T025/T027; T022 → T024; T028 before T031 (same file). Sub-groups 3b–3e are independent of each other except for shared files noted.
- US4: audits work from Phase 2 and US3; run after US3.
- US5: independent of US3.

### Within Each Story

- Tests alongside or before implementation; move/adjust existing specs together with the code they pin.
- Server context → LiveView → router → CSS → tests.

### Parallel Opportunities

- T002–T005 (Setup, different files).
- T011 and T013; T020 and T021; T023 after T022; T039 and T040; T045 and T051; T060 and T061.
- US5 (T057–T061) can proceed in parallel with US3 sub-groups by a different developer.

---

## Parallel Example: User Story 3

```bash
# After Phase 2, in parallel:
Task: "Add Plans.list_plan_rows/1 in lib/guitar_ritual/plans.ex"                       # T020
Task: "Generalise assets/js/two_press_delete.ts"                                       # T022
Task: "Update assets/js/practice/material.ts clip chips"                               # T040
Task: "Update gallery_live.ex / gallery_components.ex header and empty state"          # T051
```

---

## Implementation Strategy

### MVP First (User Stories 1 and 2)

1. Phase 1 Setup, then Phase 2 Foundational (container, selected rule, field-label, token check).
2. Phase 3 (US1 layout bugs) and Phase 4 (US2 selected state).
3. **STOP and VALIDATE**: `design-conformance-layout.spec.ts` and the stylesheet tests.

### Incremental Delivery

1. Add US3 starting with `/plans` (3a), since it unblocks `/plan` changes and the 010 spec moves.
2. Add US3 3b–3e screen by screen, each independently testable.
3. Add US4 sweeps, then US5 landing and docs.
4. Finish with Polish.

---

## Notes

- [P] tasks = different files, no dependencies.
- `assets/css/app.css` is shared: tasks touching it are sequential in ID order within a phase.
- No migration, no new dependency, no timing code change (R-24, Principle III).
- Commit after each task or logical group.

---

### Pre-merge manual verification

Human-only checks. Record the results in the PR description. These are not tasks.

- Compare each changed screen side by side with its `docs/system-design/screens/*.png` at 1440 px, dark theme: landing, sign-in, plan, my-plans, session, exercise-list, exercise-editor and gallery.
- Check each of those screens at 320 px.
- Spot-check the light theme for the selected state and field-label legibility.
- Listen with a screen reader to the two-press delete on `/plans` (armed name and hint) and to the practice transport buttons.

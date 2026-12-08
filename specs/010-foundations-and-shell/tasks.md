---

description: "Task list for Visual foundations and app shell"
---

# Tasks: Visual foundations and app shell

**Input**: Design documents from `/specs/010-foundations-and-shell/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-15), data-model.md, contracts/ (`ui-shell.md`, `styles.md`, `static-assets.md`), quickstart.md

**Tests**: Included. The plan and Constitution (quality gates) require ExUnit and Playwright coverage of every acceptance scenario; test tasks come before the implementation they cover in each story.

**Organization**: Grouped by user story. Priorities: US1 (P1), US2 (P1), US4 (P1), US3 (P2); phases follow that order. Stories share one stylesheet (`assets/css/app.css`), so CSS tasks touching it are sequential (no `[P]`) even across stories.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1 – US4 from spec.md
- Constrained fields cite `data-model.md` and `Entity.field` / section; canonical values live there and in `contracts/`.

## Path Conventions

Single Phoenix/LiveView project at the repository root: `lib/guitar_ritual_web/`, `assets/css/`, `assets/js/`, `priv/static/`, `priv/gettext/`, `test/guitar_ritual_web/`, `e2e/tests/`, `scripts/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Bring in the vendored design and font sources; no behavior yet.

- [X] T001 Copy `docs/system-design/tokens.css` byte-for-byte to `assets/css/tokens.css` (R-01) and import it from `assets/css/app.css` after `tailwindcss`/colocated CSS, in the order given in contracts/styles.md § 1
- [X] T002 [P] Vendor the Fontsource variable WOFF2 subsets and Noto Music `music` subset into `priv/static/fonts/{inter,space-grotesk,jetbrains-mono,noto-music}/` with each family's `OFL.txt`, per contracts/static-assets.md § 1 (R-03, R-04; data-model.md `Font family` table)
- [X] T003 [P] Write `priv/static/fonts/SOURCES.md` listing package@version, file, SHA-256 and license for every `.woff2` (contracts/static-assets.md § 1)
- [X] T004 [P] Create `e2e/support/screens.ts` exporting the five-screen list (sign-in, plan, practice, exercises, exercise editor) and the width list 320/375/768/1024/1440/1920 shared by the new Playwright specs

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Tokens, fonts, document root and the shell component module that every story builds on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T005 Create `assets/css/fonts.css` with the `@font-face` table of contracts/static-assets.md § 2 (3 families × latin/latin-ext + Noto Music `U+266D, U+266F` supplement under each family name, `font-display: swap`) and import it from `assets/css/app.css` right after `./tokens.css` (data-model.md `Font family` token/fallback columns)
- [X] T006 [P] Create `lib/guitar_ritual_web/components/shell_components.ex` with `pick_symbol/1`, `brand_lockup/1` (`mode` `:link`/`:text`), `main_nav/1` (`current`), `avatar/1` (`size`, photo or `hero-user` placeholder) and `page_header/1` (`title`, `subtitle`, `aside` slots) exactly per contracts/ui-shell.md §§ 2.1, 2.2, 4 and data-model.md `Brand lockup` (symbol, a11y, wordmark, gap, `mode`) and `Navigation destination` (order, `aria-current`)
- [X] T007 Import `GuitarRitualWeb.ShellComponents` in the `html_helpers` block of `lib/guitar_ritual_web.ex` (depends on T006)
- [X] T008 [P] Update the three Gettext values `menu.label`, `menu.practice`, `account.provider.google` in `priv/gettext/pt_BR/LC_MESSAGES/default.po` and `priv/gettext/en/LC_MESSAGES/default.po` per contracts/ui-shell.md § 6 (R-08), keeping `app.name` identical in both locales
- [X] T009 Add `data-theme="dark"`, icon links and Inter + Space Grotesk `latin` font preloads to `lib/guitar_ritual_web/components/layouts/root.html.heex` (contracts/ui-shell.md § 1); add `data-theme="dark"` to `lib/guitar_ritual_web/controllers/error_html/404.html.heex`, `500.html.heex` and `lib/guitar_ritual_web/controllers/page_html/offline.html.heex`
- [X] T010 Add the base section in `assets/css/app.css` wrapped in `/* @tokens-only begin base */ … end` markers: remove the legacy `:root` palette and add `body`, `h1`–`h3`, `a`, mono-family classes, `.gr-numeral` and prose measure rules per contracts/styles.md § 3 (R-05, R-09, R-11); do not yet re-point screen-specific colors (US1)
- [X] T011 [P] Create `test/guitar_ritual_web/design_tokens_test.exs`: `assets/css/tokens.css` equals `docs/system-design/tokens.css`; `data-theme="dark"` on root layout, 404, 500 and offline pages (data-model.md `Design token.value` validation)
- [X] T012 [P] Create `test/guitar_ritual_web/stylesheet_tokens_test.exs` enforcing contracts/styles.md § 2 rules 1, 2 and 4 (no color literal except the `white` in the primary-hover `color-mix`; no raw length/time inside `@tokens-only` sections except the listed exceptions; no legacy `--color-*`, `--focus-*`, `--target-size`, `--container-width`, `--gutter`). Mark legacy-variable assertion as pending until T020 finishes re-pointing

**Checkpoint**: Tokens, fonts, root document and shell component module exist; stories can start.

---

## Phase 3: User Story 1 - A dark, consistent look on every screen (Priority: P1) 🎯 MVP

**Goal**: Every page is dark per the dark token set; families and tabular numerals applied; fonts self-hosted with ♭/♯ coverage.

**Independent Test**: Open each of the five screens signed in; surfaces are `#14151c`/`#1c1d27`/`#232532`, no light surface remains, fonts load with other origins blocked, accent only on allowed roles.

### Tests for User Story 1

- [X] T013 [P] [US1] Create `test/guitar_ritual_web/static_fonts_test.exs`: every `url(...)` in `assets/css/fonts.css` resolves under `priv/static`; each family directory has `OFL.txt`; `SOURCES.md` SHA-256 values equal the files'; `GET /fonts/...woff2` is `font/woff2` (contracts/static-assets.md § 3 ExUnit paragraph)
- [X] T014 [P] [US1] Create `e2e/tests/theme.spec.ts`: computed `page #14151c`, `surface #1c1d27`, `raised #232532` on the five screens (US1-1); still dark under light-OS emulation; accent used as `background-color`/`border-color` only on primary action, selected, progress, focus ring, pick dot (US1-2; contracts/styles.md § 6)
- [X] T015 [P] [US1] Create `e2e/tests/fonts.spec.ts` per contracts/static-assets.md § 3: same-origin only with other origins aborted (US1-5, SC-006), diacritics and ♭/♯ in-family (US1-4), fallback stacks when `/fonts/**` is aborted (US1-6), families in use incl. tabular numerals on `.gr-numeral` (US1-3)

### Implementation for User Story 1

- [X] T016 [US1] Re-point every legacy color in `assets/css/app.css` (≈150 references: surfaces, text, borders, error, offline banner, category colors → `--gr-color-category-*`, focus/size/gutter variables) to dark tokens per the R-11 role table; wrap edited sections in `@tokens-only` markers and keep layout/size/shape of screen-specific components unchanged (FR-005, FR-018)
- [X] T017 [US1] Apply the shared-component color/typography restyle in `assets/css/app.css` per contracts/styles.md § 5 (primary, secondary, outline `.outline-button`, danger, light `.google-button`, text field, toggle chip, key/square chip) using token values only
- [X] T018 [P] [US1] Add the `gr-numeral` class (no size change) to number displays in `lib/guitar_ritual_web/components/plan_components.ex` and `lib/guitar_ritual_web/components/exercise_components.ex` (durations, totals, times) and to `lib/guitar_ritual_web/live/practice_live.ex` timer/tempo markup
- [X] T019 [P] [US1] Add the `gr-numeral` class (class only) to client-rendered timer, tempo and media-time text in `assets/js/practice/*.ts` and `assets/js/clip_player/view.ts`; keep the Vitest suites passing
- [X] T020 [US1] Remove any remaining legacy variable or color literal in `assets/css/app.css`/`fonts.css` and enable the legacy-variable assertion in `test/guitar_ritual_web/stylesheet_tokens_test.exs` (T012); run `mix test test/guitar_ritual_web/stylesheet_tokens_test.exs`
- [X] T021 [US1] Update the inline `<style>` of `lib/guitar_ritual_web/controllers/page_html/offline.html.heex` to redeclare only the `--gr-*` values it uses (equal to `tokens.css`) with fallback font stacks, and add the equality check to `test/guitar_ritual_web/design_tokens_test.exs` (data-model.md `Design token.value`; plan "Offline page")

**Checkpoint**: US1 complete — all pages dark, fonts self-hosted, stylesheet guard green.

---

## Phase 4: User Story 2 - Rebuilt app shell and navigation (Priority: P1)

**Goal**: Top bar with lockup, main nav with current page marked, account menu pill with floating panel, tab icon.

**Independent Test**: Sign in; lockup links to `/plan`, exactly one nav item current (editor → Exercises), account menu opens/closes with focus rules, tab icon present, sign-in lockup is non-focusable text.

### Tests for User Story 2

- [X] T022 [P] [US2] Create `test/guitar_ritual_web/shell_components_test.exs` with `rendered_to_string`: lockup link vs plain text (`mode`), `aria-hidden` symbol, nav order and a single `aria-current="page"` (`Navigation destination`), `page_header` slots incl. empty aside, avatar photo vs placeholder
- [X] T023 [P] [US2] Update `test/guitar_ritual_web/live/frame_test.exs` and `test/guitar_ritual_web/navigation_test.exs` for ids `#top-bar`, `#brand-lockup`, `#main-nav`, `#nav-plan|practice|exercises`, and editor → `#nav-exercises` current (contracts/ui-shell.md §§ 2–3)
- [X] T024 [P] [US2] Update `test/guitar_ritual_web/live/account_menu_test.exs` for `#account-menu-trigger` (`aria-expanded`, `aria-controls`, `Account menu state.expanded`), `#account-menu-avatar`/`#account-menu-placeholder`, panel contents, and `#sign-out` as a button in a `DELETE` form; update `test/guitar_ritual_web/catalog_test.exs` and `catalog_coverage_test.exs` for the three changed values and identical `app.name`
- [X] T025 [P] [US2] Extend `test/guitar_ritual_web/static_fonts_test.exs` (or add to it) with icon checks: `/images/icon.svg` contains the 05 § 2 outline path and a circle at (32, 28) r 6 and a light-scheme `@media` switch; `/favicon.ico` returns 200 (contracts/static-assets.md § 4)
- [X] T026 [P] [US2] Create `e2e/tests/shell.spec.ts`: lockup → `/plan` on every signed-in page, current item per page, account menu open/Escape/outside click/re-activation with focus outcomes (contracts/ui-shell.md § 2.3 behaviors 1–5), no-photo avatar, panel ≤ min(280, vw−32) at 320, tab icon links, sign-in lockup not focusable and no nav/menu
- [X] T027 [P] [US2] Update `e2e/tests/frame.spec.ts` and `e2e/tests/account-menu.spec.ts` to the new ids, labels ("Principal"/"Main", "Praticar"/"Practice") and sign-out button

### Implementation for User Story 2

- [X] T028 [P] [US2] Create `priv/static/images/icon.svg` per contracts/static-assets.md § 4 (reduced pick, dark token colors, light-scheme `@media` colors, no text or external references; data-model.md `Brand lockup` geometry)
- [X] T029 [US2] Create `scripts/favicon.mjs` rendering `icon.svg` (light scheme) at 16 and 32 with the Playwright Chromium and writing PNG-in-ICO to `priv/static/favicon.ico`; run it to replace the default favicon (quickstart § 5; depends on T028)
- [X] T030 [US2] Rebuild `Layouts.frame/1` and `Layouts.public/1` in `lib/guitar_ritual_web/components/layouts.ex` on `ShellComponents` (top bar, `brand_lockup` `:link`/`:text`, `main_nav current={@current_destination}`, `<main id="main" class="gr-container page-main">`, existing `#flash-info`); `Layouts.popup/1` unchanged (contracts/ui-shell.md § 3)
- [X] T031 [US2] Rewrite `lib/guitar_ritual_web/components/account_menu.ex`: pill trigger with `avatar/1` and `hero-chevron-down`, `JS.focus_first(to: "#account-menu-panel")` on toggle, Escape → close + focus trigger, click-away close, 48-point avatar in panel, `account.provider.google` line, sign-out as full-width outline `<button>` in a `DELETE` form keeping id `sign-out` (R-07; data-model.md `Account menu state`; contracts/ui-shell.md § 2.3). If Playwright shows focus misbehaves, apply the R-07 fallback hook `assets/js/account_menu.ts` with a Vitest test
- [X] T032 [P] [US2] Update static top bars (text lockup, icon links, `app.css` link) in `lib/guitar_ritual_web/controllers/error_html/404.html.heex` and `500.html.heex`
- [X] T033 [US2] Add shell section CSS to `assets/css/app.css` in `@tokens-only` markers: `.top-bar`, `.top-bar-inner`, `.brand-lockup`, `.brand-wordmark`, `.pick-symbol`, `.main-nav-list`, `.nav-item`/`.nav-item-current`, account pill, chevron, avatar, panel (contracts/ui-shell.md §§ 2.1–2.3; R-12)
- [X] T034 [US2] Run `mix gettext.extract --merge` then `MIX_ENV=test mix gettext.extract --check-up-to-date` and fix any drift (T008 values, new template strings)

**Checkpoint**: US2 complete — shell, nav, account menu, tab icon work and are tested.

---

## Phase 5: User Story 4 - Accessible and predictable interaction states (Priority: P1)

**Goal**: One shared layer of hover, focus-visible ring, selection, disabled, 120 ms color transitions with reduced-motion off.

**Independent Test**: Tab through the top bar and screens, hover/select controls, toggle reduced motion, run axe at 1440 and 320 on the five screens.

### Tests for User Story 4

- [X] T035 [P] [US4] Create `e2e/tests/states.spec.ts`: ring only under keyboard modality (US4-2), hover one step incl. primary +8 % (US4-4), single selection rule incl. computed `font-weight: 600` on selected vs 500 on unselected chip, key and segment (non-color cue, US4-3/FR-014), disabled 0.45 + default cursor + no hover (US4-5), 120 ms vs 0 s with reduced motion (US4-6)
- [X] T036 [P] [US4] Update `e2e/tests/keyboard.spec.ts` for tab order skip link → lockup → Plan → Practice → Exercises → account pill, each with the focus ring and pill `aria-expanded` (US4-1, SC-004)
- [X] T037 [P] [US4] Update `e2e/tests/a11y.spec.ts` to run axe (incl. `color-contrast`) with zero violations on the five screens at 1440 and 320 using `e2e/support/screens.ts` (US4-7, SC-002); update `e2e/tests/motion.spec.ts` to the 120 ms / reduced-motion rule

### Implementation for User Story 4

- [X] T038 [US4] Add the interaction-state section to `assets/css/app.css` in `@tokens-only` markers per contracts/styles.md § 6: `:focus-visible` ring, `:focus:not(:focus-visible)` none, hover one-step table, `:active`, selected rules (chips/keys vs segments/nav, all with `font-weight: 600` as the non-color cue), disabled (`opacity.disabled`, default cursor, hover excluded), transition on `background-color, border-color, color` with `motion.duration-fast`/`motion.easing-standard`, `prefers-reduced-motion` → `0s` (R-09); exclude timer, beat indicator and video bar from transitions
- [X] T039 [US4] Ensure every operable control in `assets/css/app.css` uses `--gr-color-border-control` and a `--gr-size-target-min` minimum size (FR-012, FR-013), including key/square chips, clip loop controls, pill segmented items, degree grid buttons and the library category filter (`#library-category`) — only tablature and fretboard cells are exempt (Principle V); fix any axe contrast failures reported by T037 by token choice only

**Checkpoint**: US4 complete — states and contrast verified.

---

## Phase 6: User Story 3 - Shared page structure and responsive layout (Priority: P2)

**Goal**: 1360 container, page header on all five screens, no sideways scroll 320–1920.

**Independent Test**: Resize each screen 1920 → 320; no horizontal scroll, header left/right then stacked, 16 px side padding at ≤ 480.

### Tests for User Story 3

- [X] T040 [P] [US3] Update `e2e/tests/layout.spec.ts` for widths 320/375/768/1024/1440/1920 on the five screens: no sideways scroll, container ≤ 1360 centered with full-width top-bar line, padding 32 → 16 at ≤ 480, title left/aside right then stacked, 44-point targets at 320 for every standalone control except tablature and fretboard cells (US3-1..4, SC-003, FR-012)

### Implementation for User Story 3

- [X] T041 [US3] Add layout CSS to `assets/css/app.css` in `@tokens-only` markers: `.gr-container`, `.page-main`, `.page-header*`, `min-inline-size: 0` on column children of the five screens, top-bar wrap gaps; no `overflow-x: hidden` on `html`/`body` (contracts/styles.md § 4; R-12)
- [X] T042 [P] [US3] Use `<.page_header>` in `lib/guitar_ritual_web/live/plan_live.ex` (`plan-header`, `#plan-heading`, aside `#plan-summary`) and `lib/guitar_ritual_web/live/exercises_live.ex` (`exercises-header`, aside "new exercise" link as primary), keeping existing ids (contracts/ui-shell.md § 4)
- [X] T043 [P] [US3] Use `<.page_header>` in `lib/guitar_ritual_web/live/exercise_editor_live.ex` (`exercise-editor-header`, title only) and `lib/guitar_ritual_web/live/practice_live.ex` (`practice-page-header`, aside day/progress meta), keeping existing ids
- [X] T044 [P] [US3] Use `<.page_header>` in `lib/guitar_ritual_web/controllers/page_html/sign_in.html.heex` (`sign-in-header`, title only) and verify terms/privacy pages keep one level-1 heading
- [X] T045 [US3] Fix any element that overflows at 320–375 found by T040 (inside screen-specific containers: internal scroll or `min-inline-size: 0` only; no size/shape change per FR-018) in `assets/css/app.css`

**Checkpoint**: All four stories independently functional.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T046 [P] Run the full existing Playwright suite `npm --prefix e2e test` and update selectors/expectations in any 001–009 spec broken by the new shell, without weakening assertions
- [X] T047 [P] Run `mix test` and Vitest (`npm --prefix assets test`) and fix regressions in existing suites
- [X] T048 Verify the production build: `MIX_ENV=prod mix assets.deploy`, digested fonts referenced by `priv/static/assets/css/app-*.css`, `docker build` without `docs/`, `production_build_test.exs` passes (quickstart § 6)
- T049 (moved out of the task list, see "Pre-merge manual verification" below)

### Pre-merge manual verification (operator, not an automated task)

This step needs a person judging the running app by eye, which no headless session can do. It gates merging this feature's pull request and is performed by the operator; it is deliberately NOT a checkbox task: do not re-add it as a task, do not record a "pending" result, and do not add a `## NEEDS HUMAN` section for it. (Chromium via Playwright and PostgreSQL via `docker compose up -d --wait db` ARE available to sessions; automated checks stay the session's job.)

- Walk through quickstart.md § 4 manually on `mix phx.server` and record the tab-icon legibility table in quickstart.md § 5 (FR-009; if illegible, raise at PR review — do not draw an alternative).
- [X] T050 Run `scripts/check.sh` and `mix precommit`; fix all reported issues

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → **Foundational (2)** → user stories → **Polish (7)**.
- Stories may start after Phase 2. Because all CSS lands in `assets/css/app.css`, run CSS tasks in order: T010 → T016/T017 → T033 → T038/T039 → T041/T045.

### User Story Dependencies

- **US1 (P1)**: after Phase 2; MVP.
- **US2 (P1)**: after Phase 2; CSS (T033) should follow T016/T017 to avoid conflicts; otherwise independent of US1.
- **US4 (P1)**: after Phase 2; T038 follows T033 (same file); tests T035–T037 need US2's shell for the top-bar assertions.
- **US3 (P2)**: after Phase 2; T042–T044 need `page_header` (T006) and the `gr-container` layout from T030.

### Within Each Story

Tests first (expected to fail), then implementation; CSS tasks sequential; component/template tasks on different files `[P]`.

### Parallel Opportunities

- Setup: T002, T003, T004 together.
- Foundational: T006, T008, T011, T012 together (T007 after T006).
- US1 tests T013–T015 together; T018 and T019 together.
- US2 tests T022–T027 together; T028 and T032 in parallel with T031.
- US4 tests T035–T037 together.
- US3 T042, T043, T044 together.

### Parallel Example: User Story 2

```text
Task: "Create test/guitar_ritual_web/shell_components_test.exs"          (T022)
Task: "Update test/guitar_ritual_web/live/account_menu_test.exs"          (T024)
Task: "Create e2e/tests/shell.spec.ts"                                    (T026)
Task: "Create priv/static/images/icon.svg"                                (T028)
```

---

## Implementation Strategy

### MVP First

1. Phase 1 + 2 (tokens, fonts, root, shell module).
2. Phase 3 (US1): every page dark with correct fonts → validate with `theme`/`fonts` specs and the stylesheet guard.
3. Phase 4 (US2) to deliver the new shell; stop and validate.

### Incremental Delivery

US1 → US2 → US4 (states, contrast) → US3 (layout/page header) → Polish. Each phase leaves the app working and the existing 001–009 suites green.

## Notes

- The ♭/♯ supplement face (R-04) and offline inline tokens are recorded deviations; do not change fonts or invent drawings.
- Do not add Gallery/Progress nav entries, a light theme or loading/offline states (FR-018).
- Commit after each task or logical group; stop at any checkpoint to validate.

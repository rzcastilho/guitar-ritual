---

description: "Task list for Design System Conformance Fixes (Local Audit, 2026-12-15)"
---

# Tasks: Design System Conformance Fixes (Local Audit, 2026-12-15)

**Input**: Design documents from `specs/045-design-system-conformance-audit-local/`

**Prerequisites**: plan.md, spec.md, research.md (decisions R-01 – R-30), data-model.md, contracts/ui-contract.md, contracts/catalog-keys.md, contracts/conformance-audit.md, quickstart.md

**Tests**: Requested by the spec and plan (SC-001 – SC-008, constitution VII). Test tasks sit inside each story, before or next to the fix they prove. Every browser run is targeted: `npm --prefix e2e run test:only -- <pattern>`. The full suite runs once, as the last task.

**Organization**: Tasks are grouped by user story (US1 – US5 from spec.md). Finding ids (H1, M4, L12, S1, P1, D1 …) are the ids of issue #95. "Contract §n" means `contracts/ui-contract.md` section n.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1 – US5, only in user-story phases
- Most CSS changes land in `assets/css/app.css`. Those tasks are never marked [P] against each other.

## Path Conventions

Single Phoenix project at the repository root: `lib/fretmonk_web/` (LiveViews, components), `assets/js/` and `assets/css/`, `assets/test/` (Vitest), `test/fretmonk_web/` (ExUnit), `e2e/` (Playwright), `docs/system-design/`, `priv/gettext/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Establish the baseline and the new test file skeleton.

- [X] T001 Run the baseline checks once to record the starting state (`mix test`, `npm --prefix assets test`, `npm --prefix e2e run test:only -- gallery-conformance-audit`) and note the two known audit failures (D1) in the PR description draft; no file change
- [X] T002 [P] Create the empty spec `e2e/tests/audit-045-layout.spec.ts` in the `chromium` project, modeled on `e2e/tests/audit-052-layout.spec.ts`, with shared helpers: sign-in, viewport matrix (320, 768, 1440, 1920), theme and language switches, and `rect()` / `clientRects()` readers
- [X] T003 [P] Create `test/fretmonk_web/page_titles_test.exs` with the failing test: every `page_title.*` literal under `lib/` has a translation in `priv/gettext/pt_BR/LC_MESSAGES/default.po` and `priv/gettext/en/LC_MESSAGES/default.po` (R-17, H2, FR-002)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Tokens, catalog entries and shared CSS that several stories use.

**⚠️ CRITICAL**: No user story work starts until this phase is complete.

- [X] T004 Add the three new tokens to `docs/system-design/tokens.json`, `docs/system-design/tokens.light.json` (color only), `docs/system-design/tokens.css` and `assets/css/tokens.css`, keeping both `tokens.css` copies byte-identical. Values and names come from `data-model.md` § 2: `color.bg.scrim` (dark and light), `radius.landing-card`, `radius.landing-panel` (R-02, R-24)
- [X] T005 Update `test/fretmonk_web/design_tokens_test.exs` and `test/fretmonk_web/stylesheet_tokens_test.exs` so they pin the three new tokens (`data-model.md` § 2) and still forbid raw values in `@tokens-only` blocks; run both (quickstart row 1)
- [X] T006 [P] Add the new and changed server Gettext ids from `contracts/catalog-keys.md` (new keys, changed values, removed keys, landing and sign-in tool lists) to `priv/gettext/default.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` and `priv/gettext/en/LC_MESSAGES/default.po`. Remove `progress.load_failed.retry` and `progress.row.headline`; remove `plan.copy.yes` only when no caller remains. Include `page_title.publish` and `page_title.publish_update` (H2) — NOTE: removal of `progress.load_failed.retry`, `progress.row.headline` and `plan.copy.yes` is deferred to T027, the M15 progress-row task and the S2 copy task, because live callers still use them; add all new and changed keys done
- [X] T007 [P] Update the client catalog `assets/js/i18n/locales/pt-BR.json` and `assets/js/i18n/locales/en-US.json` with the changed values in `contracts/catalog-keys.md` ("Client keys"): `editor.chords.labels.title`, `editor.chords.heard.none`, `practice.tempo_log.heading`, `offline.title`, `offline.text.practice`, `practice.summary.progress_link`, and `editor.chords.added` only if no announcement text exists (L12)
- [X] T008 [P] Mirror `offline.text`, `landing.hero.badge` and the landing tool lines into `docs/system-design/strings.pt-BR.json` and `docs/system-design/strings.en-US.json` (contracts/catalog-keys.md, "Design catalog" column)
- [X] T009 Update the pinned values in `test/fretmonk_web/catalog_test.exs` and `assets/test/catalog.test.ts` to the new catalog values; run `mix test test/fretmonk_web/catalog_parity_test.exs test/fretmonk_web/catalog_test.exs test/fretmonk_web/catalog_coverage_test.exs` and `npm --prefix assets test -- catalog` (depends on T006, T007)
- [X] T010 Add the shared CSS in `assets/css/app.css`, inside the existing `@tokens-only` blocks: `gap: space-3` on the base button rule with the three per-id icon-gap rules removed (R-21, L20); accent hover only on `.primary-button` and `.practice-primary` (R-18, M18); `.text-input` rule (R-19); `.inline-confirmation` class (R-13, L12). No raw values, no color literals

**Checkpoint**: Tokens, catalogs and shared CSS ready. User stories can start.

---

## Phase 3: User Story 1 - Readable, usable screens at every width (Priority: P1) 🎯 MVP

**Goal**: Close H1, H2, M1, M2, M14, M23, L4, P1 and S1/D5: no overlap, translated titles, one-line timer, one-row transport, centered dialogs, wrapping phone navigation.

**Independent Test**: Visit the named routes at 320, 768 and 1440 px in both themes and both languages (Contract § 2) and run `npm --prefix e2e run test:only -- audit-045-layout`.

### Tests for User Story 1

- [X] T011 [P] [US1] Add Contract § 2 checks to `e2e/tests/audit-045-layout.spec.ts`: H1 (name above description, hit area through `elementFromPoint`), M1 (one client rect, 72 px below 360 and 96 px from 360), M2 (equal tops, 44 px targets), S1/D5 (dialog center within 2 px, scrim color, 8 px title/text gap), M23 (every nav link inside `[0, 320]`, `scrollWidth === clientWidth`), M14, L4 ("Aquecimento" one rect), P1 (60-character unbroken name, `scrollWidth ≤ 320`)
- [X] T012 [P] [US1] Make `test/fretmonk_web/page_titles_test.exs` (T003) pass, and add the title assertions for `/plan/:id/publish` and `/plan/:id/publish/update` in `test/fretmonk_web/live/publish_plan_live_test.exs`

### Implementation for User Story 1

- [X] T013 [US1] P1 word breaking in `assets/css/app.css`: `body` to `overflow-wrap: break-word`, `[data-user-data]` keeps `anywhere` (R-01)
- [X] T014 [P] [US1] Mark user-entered text with `data-user-data` in `assets/js/practice/render.ts`, `assets/js/plan/render.ts` and `assets/js/plan/board.ts` (block names, exercise names, notes) (R-01, Principle IV)
- [X] T015 [US1] Dialogs in `assets/css/app.css`: `.confirm-dialog { margin: auto }`, `::backdrop` with `color.bg.scrim`, `.confirm-dialog-title` / `.confirm-dialog-text` with an 8 px gap (`space-4`) (R-02, S1)
- [X] T016 [P] [US1] Add the `confirm-dialog-title` and `confirm-dialog-text` classes in `lib/fretmonk_web/components/exercise_components.ex` and in `assets/js/fretboard/view.ts` (dialog markup built in TypeScript); update the gallery copy dialog markup in `lib/fretmonk_web/components/gallery_components.ex` (R-02)
- [X] T017 [US1] Timer and transport in `assets/css/app.css`: `white-space: nowrap` on `#practice-timer`, 72 px display size below 360 px through a token-based rule, transport one row at 320 px with 44 px targets (R-03, M1, M2)
- [X] T018 [US1] Phone navigation in `assets/css/app.css`: `#main-nav .main-nav-list` wraps, no horizontal scroll, phone header breakpoint at 1024 px showing only the avatar (R-20, M23, L3 phone part)
- [X] T019 [US1] Progress chart and week-block word safety in `assets/css/app.css`: `.progress-day-label` and category text `white-space: nowrap`, bars on one baseline (R-01, R-11 chart part, M14, L4)
- [X] T020 [US1] H1 in `assets/css/app.css` and `lib/fretmonk_web/components/gallery_components.ex`: the exercise row hit area uses `::before` instead of a negative margin, so the name never overlaps the description (R-15)
- [X] T021 [US1] H2 in `lib/fretmonk_web/live/publish_plan_live.ex`: literal `gettext` calls for `page_title.publish` and `page_title.publish_update` so they are extracted and translated (R-16, R-17)
- [X] T022 [US1] Update the changed expectations in `assets/test/practice_render.test.ts` (timer, transport) and run `npm --prefix e2e run test:only -- audit-045-layout`, `mix test test/fretmonk_web/page_titles_test.exs test/fretmonk_web/live/publish_plan_live_test.exs`

**Checkpoint**: High findings and the layout breaks are closed. This is the MVP.

---

## Phase 4: User Story 2 - Consistent buttons, one primary action, honest states (Priority: P2)

**Goal**: Close M4, M8, M16, M18, M20, M21, L16, L17, P4, P5.

**Independent Test**: Reproduce each state (tuner and recorder without permission, forced load failure, rename open, delete armed, offline) against Contract § 3.

### Tests for User Story 2

- [X] T023 [P] [US2] Add Contract § 3 checks to `e2e/tests/audit-045-layout.spec.ts`: M4 (both permission buttons secondary, tops within 1 px), M18 (hover background never the accent), M16 and M8 with `failNextLoad`, M20 (control border, 8 px label gap, secondary Save, column x unchanged), M21 (armed delete moves ≤ 1 px, second click at the same point deletes), L16, L17 at 320 and 1440
- [X] T024 [P] [US2] Update `test/fretmonk_web/live/progress_live_test.exs` for the shared load failure (`#progress-load-failed`, secondary retry, no `.progress-stat`, no `#progress-practice-today`) and `test/fretmonk_web/live/exercises_live_test.exs` (`refute has_element?` for `#exercises`, `#exercises-empty`, `.exercise-group-empty` while failed) (R-10, `data-model.md` § 4.1)
- [X] T025 [P] [US2] Update `assets/test/practice_render.test.ts` (`.secondary-button` on `#tuner-allow` and `#recorder-allow`, `.notice-icon` with `aria-hidden="true"` in the denied phase) and `assets/test/connection.test.ts` (offline text names all six tools in both languages) (R-05, R-09)

### Implementation for User Story 2

- [X] T026 [US2] Microphone buttons and refused notice in `assets/js/practice/render.ts`: `.secondary-button` for `#tuner-allow` and `#recorder-allow`, aligned in the well, `notice notice-error` with `.notice-icon` warning glyph (R-05, `data-model.md` § 4.6)
- [X] T027 [US2] Shared load failure: pass the navigate attribute through `load_failed/1` in `lib/fretmonk_web/components/state_components.ex`; use it in `lib/fretmonk_web/live/progress_live.ex` with `common.retry`; do not render progress groups or "Praticar hoje" while failed (R-10, M16)
- [X] T028 [US2] In `lib/fretmonk_web/live/exercises_live.ex` render no group and no empty-state message while the load has failed (R-10, M8)
- [X] T029 [US2] Remove `action-link` from secondary and outline buttons in `lib/fretmonk_web/components/plan_components.ex` and in `lib/fretmonk_web/live/plan_live.ex` if present (R-18, M18)
- [X] T030 [US2] My plans rename and delete in `lib/fretmonk_web/live/plans_live.ex` and `assets/css/app.css`: rename form takes the name's place, uses `.text-input`, label 8 px gap, secondary Save; delete hint on its own row with `aria-describedby` so the armed button keeps its box (R-19, M20, M21, `data-model.md` §§ 4.3–4.4)
- [X] T031 [US2] Offline banner: add the inner box class in `lib/fretmonk_web/components/state_components.ex` and `assets/js/states/connection.ts`; align it to the container edges in `assets/css/app.css`; `.fm-container` on the top bar in `lib/fretmonk_web/controllers/page_html/offline.html.heex` and padding in `assets/css/offline.css` (R-09, L17)
- [X] T032 [US2] Run the US2 tests: `mix test test/fretmonk_web/live/progress_live_test.exs test/fretmonk_web/live/exercises_live_test.exs test/fretmonk_web/live/plans_live_test.exs`, `npm --prefix assets test -- practice_render connection`, `npm --prefix e2e run test:only -- audit-045-layout offline`

**Checkpoint**: One primary action per view, and honest states.

---

## Phase 5: User Story 3 - Composed screens follow the documented components (Priority: P3)

**Goal**: Close M3, M5, M6, M7, M9–M13, M15, M17, M19, M22, L15, L21, L24.

**Independent Test**: Open each screen at 1440 and 320 px and compare the measured values of Contract § 4.

### Tests for User Story 3

- [X] T033 [P] [US3] Add Contract § 4 checks to `e2e/tests/audit-045-layout.spec.ts`: M3, M5, M6 at 1440 and 1920, M7, L15, M13, M15, M11, M22, M17 (title block ≥ 480 px with an 80-character name at 1440 and 1920)
- [X] T034 [P] [US3] Update `e2e/tests/chords-layout.spec.ts` (M9 label mode in the head, well and list in one row, ≥ 400 px well) and `e2e/tests/fretboard-layout.spec.ts` (M12 hollow plain scale notes, layer style under a highlighted chord)
- [X] T035 [P] [US3] Update `assets/test/chords_editor.test.ts`, `assets/test/chords_view.test.ts` and `assets/test/fretboard_view.test.ts` for M9, M10 (one orientation, one finger hint, bordered status with `editor.chords.heard.none`), M12 (`data-chord-highlight`), and L15 (`practice_render.test.ts` tempo-log head row)
- [X] T036 [P] [US3] Update `test/fretmonk_web/live/progress_live_test.exs` for L24 (none of "Tempo por exercício", "tempo limpo", " meta"; lower-case weekday; "Arpejos com sweep"), `test/fretmonk_web/live/publish_plan_live_test.exs` for L21 (`#publish-form` inside `.card`), and the practice no-plan state (M7) in the practice live test

### Implementation for User Story 3

- [X] T037 [US3] Practice tool wells, steppers and string buttons in `assets/css/app.css` and `assets/js/practice/render.ts`: well style (page background, subtle border, radius 12, padding 20, 16 apart), note beside the heading in `.practice-tools-head`, `.metronome-step` and `.tuner-string` as `radius.md` rectangles on `bg.raised` (R-04, M3, M5)
- [X] T038 [US3] Practice header and tempo log in `lib/fretmonk_web/live/practice_live.ex`, `assets/js/practice/render.ts` and `assets/css/app.css`: 6 px header gap, `#practice-instructions` in `text.secondary`, "Registro de andamento" title with the log button on the same row (R-08, L15)
- [X] T039 [US3] Remove the player cap: delete `--clip-player-measure` from `assets/css/app.css` so the player fills the card width (`data-model.md` § 2, M6, R-06)
- [X] T040 [US3] Empty states in `lib/fretmonk_web/live/practice_live.ex` (`#practice-no-plan.card`, `#practice-no-plan-link.primary-button`), `lib/fretmonk_web/components/plan_components.ex` (plan empty state in `text.secondary`) and `assets/css/app.css`; remove legacy `.practice-no-plan` (R-07, M7, M19)
- [X] T041 [US3] Progress screen in `lib/fretmonk_web/components/progress_components.ex`, `lib/fretmonk_web/live/progress_live.ex` and `assets/css/app.css`: cards (surface, radius 14, padding 24; stats 20), stat value 36/600, 24 px header-to-card gap, bars 24 wide with 4 px top radius on a `.progress-chart-baseline`, tempo row split into `.progress-row-latest` (18/600) and `.progress-row-target` (13 tertiary), 8 px meter, `.progress-row-note` (R-11, M13, M15)
- [X] T042 [US3] Progress copy in `lib/fretmonk_web/components/progress_components.ex` and `lib/fretmonk/progress/sample.ex` callers: use the `progress.weekday.in_sentence.*`, `progress.row.latest` and `progress.row.of_target` keys and the "andamento" / "alvo" terms; the sample name comes from the catalog (R-11, L24)
- [X] T043 [US3] Chord section in `lib/fretmonk_web/components/exercise_components.ex`, `assets/js/chords/editor.ts`, `assets/js/chords/view.ts` and `assets/css/app.css`: `#chord-labels-slot` with `phx-update="ignore"` in the section head, the editor hook mounts the label mode there, well and list side by side from 1024 px, one orientation line and one finger hint, bordered `.chord-status`, 28 px to the fretboard card (R-12, M9, M10, M11)
- [X] T044 [US3] Fretboard flag in `assets/js/fretboard/view.ts` and `assets/css/app.css`: set `data-chord-highlight` on `.fretboard`; the layer note style applies only under `"true"` (R-14, M12, `data-model.md` § 4.5)
- [X] T045 [US3] Gallery source filter in `lib/fretmonk_web/components/gallery_components.ex` and `assets/css/app.css`: `#gallery-source.segmented.segmented-rect`; remove legacy `.gallery-segmented` (R-15, M22)
- [X] T046 [US3] Publish form in a card in `lib/fretmonk_web/components/publish_components.ex` (R-16, L21)
- [X] T047 [US3] Plan header in `assets/css/app.css` and `lib/fretmonk_web/live/plan_live.ex`: `--page-header-main-measure` from 200 px to 480 px, actions wrap below the title, aside items aligned on their centers (R-18, M17, L5)
- [X] T048 [US3] Run the US3 tests: `mix test test/fretmonk_web/live`, `npm --prefix assets test -- practice_render chords_editor chords_view fretboard_view`, `npm --prefix e2e run test:only -- audit-045-layout chords-layout fretboard-layout`

**Checkpoint**: Composed screens use the documented components.

---

## Phase 6: User Story 4 - Low-severity polish: spacing, alignment, icons, copy (Priority: P4)

**Goal**: Close L1–L3, L5–L14, L18–L20, L22, L23, S2, S3, S5.

**Independent Test**: Per finding, check the expected value in Contract § 5.

### Tests for User Story 4

- [X] T049 [P] [US4] Add Contract § 5 checks to `e2e/tests/audit-045-layout.spec.ts`: L1, L2, L3, L5, L7, L8, L9, L11, L12, L13, L14, L20
- [X] T050 [P] [US4] Update `e2e/tests/landing-layout.spec.ts` (L22 radii 20/28 and equal lower card heights) and `e2e/tests/gallery-a11y.spec.ts` (L19 `landmark-unique` on `/gallery/plans/:key` and `/gallery/publications/:id`)
- [X] T051 [P] [US4] Update `test/fretmonk_web/live/plans_live_test.exs` and `test/fretmonk_web/live/plan_live_test.exs` (L10 team wording, L8 library before `#plan-main` in DOM), `test/fretmonk_web/live/gallery_report_live_test.exs` (L18 reason shown once in `#report-reason-error`, described by `aria-describedby`), `test/fretmonk_web/live/gallery_plan_live_test.exs` (S2 `#gallery-copy-yes` "Tornar ativo" / "Make active"), `test/fretmonk_web/landing_test.exs` (L23, S5)
- [X] T052 [P] [US4] Update `assets/test/practice_render.test.ts` for S3 (`#practice-summary-progress-link` is a `.secondary-button`), L6 (`hero-play-solid`) and L12 (`.inline-confirmation` on added lines)

### Implementation for User Story 4

- [X] T053 [US4] Frame in `assets/css/app.css`: one top bar padding rule so every top bar is 73 px high (L1); `justify-self: start` on the brand lockup (L2); `.library-item-icon` takes the text color (L7)
- [X] T054 [US4] Plan DOM order in `lib/fretmonk_web/live/plan_live.ex`: library before `#plan-main` in markup; keep the ≥ 900 px grid areas unchanged (R-18, L8)
- [X] T055 [US4] My plans in `lib/fretmonk_web/live/plans_live.ex`: back link into the header slot via `page_header :back`; team-copied plans use `plans.status.copied_from_team`; same wording in `lib/fretmonk_web/live/plan_live.ex` with `plan.origin.copied_from_team` (R-19, L9, L10)
- [X] T056 [US4] Gallery in `lib/fretmonk_web/live/gallery_plan_live.ex` and `lib/fretmonk_web/components/gallery_components.ex`: report reason message shown once and not copied into the form error (L18); week scroller as `role="group"` named with `gallery.week.scroll_label` (L19); copy confirm button uses `plan.copy.make_active` (S2)
- [X] T057 [US4] Editor labels and confirmations in `lib/fretmonk_web/components/exercise_components.ex`, `assets/js/chords/editor.ts` and `assets/css/app.css`: 8 px label gaps (L11), `.inline-confirmation` on the clip, audio and chord "added" lines (L12), `#tablature-status` 14 px and `.degree-quick` pill chips radius 999 (L13)
- [X] T058 [US4] Exercise list rows in `lib/fretmonk_web/components/exercise_components.ex` and `assets/css/app.css`: status weight 400 tertiary, dot on the name's first line, origin control on one row at 320 px (R-23, L14)
- [X] T059 [US4] Filled play icon: replace the outline play icon with `hero-play-solid` in `lib/fretmonk_web/live/progress_live.ex` (`#progress-practice-today`), `lib/fretmonk_web/components/plan_components.ex` (`#practice-today`) and `assets/js/practice/render.ts` (Start, recorder and player play buttons) (R-21, L6)
- [X] T060 [US4] Practice summary in `assets/js/practice/render.ts`: `#practice-summary-progress-link` as `.secondary-button` "Ver progresso" (R-25, S3)
- [X] T061 [US4] Account pages in `assets/css/app.css` and the account templates: icon-to-text gap 6 px (from the base button gap), delete-field hint 8 px below the field, label 8 px above (R-22, L20)
- [X] T062 [US4] Landing and sign-in in `assets/css/app.css`, `lib/fretmonk_web/components/landing_components.ex` and the sign-in template: `radius.landing-card` on `.landing-card` and `.landing-demo-frame`, `radius.landing-panel` on `.landing-closing-panel`, equal lower feature card heights, tempo shown once (S5), copy naming both languages and the real tools (L22, L23, S5, R-24)
- [X] T063 [US4] Run the US4 tests: `mix test test/fretmonk_web`, `npm --prefix assets test`, `npm --prefix e2e run test:only -- audit-045-layout landing-layout gallery-a11y`

**Checkpoint**: All Low findings and the suggestions are closed.

---

## Phase 7: User Story 5 - Design documents and conformance checks match the product (Priority: P5)

**Goal**: Close D1–D10: a passing audit baseline, new radius, spacing, well and title checks, and corrected documents.

**Independent Test**: `npm --prefix e2e run test:only -- gallery-conformance-audit` passes on the fixed build and fails when a radius, gap or well style is deliberately broken (SC-007).

### Tests and audit implementation for User Story 5

- [X] T064 [US5] In `e2e/support/conformance.ts` add the `/plan/:id/publish/update` key to `VISITS` (`signedIn: true`, `open` resolves the seeded published plan's update path), remove it from the `also` of `/plan/:id/publish`, and add `#plan-withdraw-confirm` to `DANGER_ALLOWED` (contracts/conformance-audit.md §§ 1–2, D1a)
- [X] T065 [US5] In `e2e/support/conformance.ts` make `readConformance` wait for `document.getAnimations().map(a => a.finished)` capped at 2 s, and remove the per-visit animation waits in `prepare` (D1b)
- [X] T066 [US5] In `e2e/support/conformance.ts` add the `radius`, `spacing`, `well` and `title` checks with the pass rules of contracts/conformance-audit.md § 3, the commented `SPACING_EXEMPT` list (each entry names its design doc section), and keep `ACCENT_EXCEPTIONS["/practice"]` at 2 (D10, R-26). Same file as T064 and T065, so run them in order
- [X] T067 [US5] In `e2e/tests/gallery-conformance-audit.spec.ts` add the "titles in both languages" describe (every `VISITS` path at 1440, dark, pt-BR and en-US) and the "audit detects drift" self-test with the three injected-style cases and the clean-page assertion (contracts/conformance-audit.md §§ 3–4, SC-007)
- [X] T068 [US5] Fix every remaining audit failure the new checks report in `assets/css/app.css` (and the owning component), recording any intentional exemption in `SPACING_EXEMPT` with a comment; run `npm --prefix e2e run test:only -- gallery-conformance-audit` until it reports 0 failures and the registry test has `missing = []` (SC-001)
- [X] T069 [P] [US5] Update `e2e/tests/a11y.spec.ts` and add axe A/AA scans of `/progress`, `/plans` (rename open) and `/practice` (tools on) to `e2e/tests/audit-045-layout.spec.ts` (Contract § 6, SC-008)

### Documentation for User Story 5

- [X] T070 [P] [US5] `docs/system-design/02-components.md`: new § 12 Dialog (position, maximum width, backdrop, title/text gap, button order), § 6.1 phone header at 1024 px, § 6.5 text links underlined, § 8 inline confirmation (R-27, D5, D7)
- [X] T071 [P] [US5] `docs/system-design/03-domain-components.md`: § 8 metronome start is secondary (D9), § 23 built deviations no longer say publishing is not built (D4), § 25.2 names the two landing radius tokens
- [X] T072 [P] [US5] `docs/system-design/04-patterns.md` § 4.1: close the open control-border item with a reference to 01 § 1.3 (D6)
- [X] T073 [P] [US5] `docs/system-design/06-screens.md`: cite `gallery-conformance-audit.spec.ts` (D2), update the registry statuses and deviations per `data-model.md` § 6 and drop "provisional" on Export and Delete account (D3), record that `plan.png` predates the selected-state rule (D8), update the landing cuts (D4)
- [X] T074 [US5] Run `mix test test/fretmonk_web/screen_registry_test.exs` and confirm every router page route has a registry row with an allowed status (depends on T073)

**Checkpoint**: Audit and documents match the product, and the audit catches the next drift.

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: Final verification across all stories.

- [X] T075 Check that no `@tokens-only` block contains a raw value and that `assets/css/tokens.css` is still byte-identical to `docs/system-design/tokens.css` (`mix test test/fretmonk_web/design_tokens_test.exs test/fretmonk_web/stylesheet_tokens_test.exs`)
- [X] T076 Remove dead code and orphan catalog keys left by the fixes (legacy `.practice-no-plan`, `.gallery-segmented`, per-id icon gap rules, removed Gettext ids) and re-run `mix gettext.extract --merge` only if the ids drift
- [X] T077 Run `mix precommit` and fix every warning, format change and test failure (quickstart row 10)
- [X] T078 Walk the quickstart automated checks (rows 1–9) in order and confirm every command exits 0 (`quickstart.md` § 2)
- [X] T079 Run `scripts/check.sh` once, as the final gate: full ExUnit, Vitest and Playwright suites, including `practice-metronome-timing`, `practice-timer` and `clip-player-real`, which must pass unchanged (quickstart row 11) — Result: name check, format, compile, gettext passed; ExUnit 2465/2466 on the single `check.sh` run, the one failure (`Fretmonk.YouTubeTest` "403 is unavailable", a stubbed-HTTP test this feature does not touch) passed on three reruns and was not seen again; typecheck, Vitest (1696) and the whole Playwright suite (1448 passed, 3 skipped, every project) passed after the 320 px layout fixes. ExUnit was not rerun in full.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependencies
- **Foundational (Phase 2)**: depends on Phase 1 and blocks all user stories (T004 → T005; T006/T007 → T009; T010 touches `app.css` and runs first in that file)
- **User Stories (Phases 3 – 7)**: depend on Phase 2
  - Each story can run in parallel if staffed, but `assets/css/app.css` is shared, so CSS tasks in different stories are applied one at a time
  - Sequential order: US1 → US2 → US3 → US4 → US5
- **Polish (Phase 8)**: depends on all stories

### User Story Dependencies

- **US1 (P1)**: starts after Phase 2. No dependency on other stories.
- **US2 (P2)**: starts after Phase 2. T031 and T030 share `app.css` with US1 tasks, which only affects ordering.
- **US3 (P3)**: starts after Phase 2. T041 builds on the chart baseline from T019; T043 and T057 share `exercise_components.ex` and `chords/editor.ts`, so T043 runs first.
- **US4 (P4)**: starts after Phase 2. T055 and T054 share `plan_live.ex` with T047 (US3); apply T047 first.
- **US5 (P5)**: T064 – T066 can start after Phase 2, but T068 needs the fixes of US1 – US4 so the audit baseline is clean. T074 depends on T073.

### Within Each User Story

- Tests are written first (or in the same step) and must fail before the fix
- CSS and component changes before the story's final test-run task

### Parallel Opportunities

- T002 and T003 in Phase 1; T006, T007 and T008 in Phase 2
- All test tasks in a story (T011/T012, T023 – T025, T033 – T036, T049 – T052)
- T014 and T016 in US1; T070 – T073 in US5 (separate documents)
- Different stories can run in parallel on different files, except the shared `app.css`

---

## Parallel Example: User Story 1

```bash
# Launch the US1 tests together:
Task: "Add Contract § 2 checks to e2e/tests/audit-045-layout.spec.ts"
Task: "Make test/fretmonk_web/page_titles_test.exs pass and add title assertions in publish_plan_live_test.exs"

# Then the independent file changes together:
Task: "Mark user-entered text with data-user-data in assets/js/practice/render.ts, assets/js/plan/render.ts, assets/js/plan/board.ts"
Task: "Add dialog title and text classes in exercise_components.ex, fretboard/view.ts, gallery_components.ex"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 and Phase 2
2. Complete Phase 3 (US1): both High findings, the dialog defect and the layout breaks
3. **Stop and validate**: `npm --prefix e2e run test:only -- audit-045-layout` and the ExUnit title tests
4. Continue only after US1 is green

### Incremental Delivery

1. Setup + Foundational → tokens, catalogs and shared CSS ready
2. US1 → validate (MVP)
3. US2 → validate (one primary action, honest states)
4. US3 → validate (documented components)
5. US4 → validate (polish and suggestions)
6. US5 → validate (audit and documents; the audit now fails on drift)
7. Polish → `mix precommit`, then `scripts/check.sh` once

### Notes

- S4 (language of team-exercise instructions in publications) is out of scope; list it as a follow-up in the PR description.
- No schema change, no new dependency and no timing or audio code change. `practice-metronome-timing`, `practice-timer` and `clip-player-real` must pass unchanged.
- Existing test expectations change on purpose; each is traced in `research.md` R-29.
- Commit after each task or logical group.

### Pre-merge manual verification

This list is for the operator and is not part of the task checklist. Record the results in the PR description.

- Compare each changed screen with its picture at 1440 px in both themes, and check it at 320 px: `session.png`, `progress.png`, `plan.png`, `my-plans.png`, `exercise-list.png`, `exercise-editor.png`, `gallery.png`, `published-plan.png`, `landing.png`, `sign-in.png`; the publish and account pages against 06 § 8; the frame changes (T018, T053) and the offline changes (T031) on `/offline`, `/terms`, `/privacy`, the 404 page and the offline banner on `/practice`, against the Frame pictures `plan.png` (top bar) and `brand.png` (ui-contract §1).
- Read the pt-BR copy on `/progress`, `/`, `/sign-in` and the offline banner for natural wording.
- Listen with a screen reader to one dialog opening, the report form error and the load failure on `/progress`.

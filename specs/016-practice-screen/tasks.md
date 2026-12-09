---

description: "Task list for the Practice Session Screen rebuild (016)"
---

# Tasks: Practice Session Screen

**Input**: Design documents from `/specs/016-practice-screen/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-18), data-model.md, contracts/ui-practice-screen.md, contracts/interactions.md, contracts/catalog-keys.md, quickstart.md

**Tests**: Included. plan.md (Testing, R-18) and the constitution's quality gates require Vitest, ExUnit and Playwright coverage of every acceptance scenario ([quickstart.md § 4](./quickstart.md)).

**Organization**: Tasks are grouped by user story. This feature is a presentation rebuild of one client hook; there is **no migration, no server change, no new dependency**. `data-model.md` defines no new stored entity or constrained field, so no `Entity.field` citations are needed.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US6 from spec.md
- Many tasks touch the same three files (`assets/js/practice/engine.ts`, `assets/js/practice/render.ts`, `assets/css/app.css`), so those are sequential within and across stories unless marked [P].

## Path Conventions

Single Phoenix project at the repository root:

- Client: `assets/js/practice/` (`engine.ts`, new `render.ts`, `session.ts`, `timer.ts`, `material.ts`), `assets/js/clip_player/view.ts` (reused, unchanged)
- Catalogs: `assets/js/i18n/locales/{pt-BR,en}.json`
- Styles: `assets/css/app.css`
- Vitest: `assets/test/`; ExUnit: `test/guitar_ritual_web/`; Playwright: `e2e/tests/`, `e2e/support/`
- Server shell `lib/guitar_ritual_web/live/practice_live.ex` is **unchanged**

---

## Phase 1: Setup

**Purpose**: Establish a green baseline and the new file skeletons.

- [X] T001 Run `mix test test/guitar_ritual_web/live/practice_live_test.exs test/guitar_ritual_web/catalog_coverage_test.exs test/guitar_ritual_web/stylesheet_tokens_test.exs` and `npm --prefix assets test -- practice_ catalog clip_view` to record the baseline (no code change)
- [X] T002 Create `assets/js/practice/render.ts` with the module skeleton: imports (`t` catalog helper, `el()` helper used by `engine.ts`, types from `session.ts`) and empty exported function stubs `renderHeader`, `renderBlockItem`, `renderTimerCard`, `renderToolsColumn`, `renderMetronomePanel`, `renderTempoLog`, `renderSummary` per research R-01 (pure `(view state) → HTMLElement`, text always via `textContent`)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Pure helpers, catalog, frame and CSS foundation that every story renders on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 [P] Change `formatClock` in `assets/js/practice/timer.ts` to `MM:SS` (minutes `padStart(2,"0")`, seconds rounded up, "00:00" only at true zero) per R-05, and update `assets/test/practice_timer.test.ts` with "07:42", "15:00", "00:09", "120:00", "00:00"
- [X] T004 [P] Add `adjacentBlock(state, focusId, "prev" | "next")` (neighbor in plan order, `null` at the ends, no wrap), `BUILT_TOOLS = ["metronome"]` and `toolTabs(block)` (fixed order metronome, tuner, recorder, fretboard_scales filtered by `BUILT_TOOLS`; metronome only when `hasMetronome(block)`) to `assets/js/practice/session.ts` per R-08/R-10 and data-model § 2; add tests to `assets/test/practice_session.test.ts` (first/middle/last/one-block, tools with/without tempos, unbuilt-only tools)
- [X] T005 [P] Update the client catalogs `assets/js/i18n/locales/pt-BR.json` and `assets/js/i18n/locales/en.json` exactly per `contracts/catalog-keys.md`: add the 9 new keys, revalue the listed existing keys, remove `practice.tools.soon`, `practice.tools.plan_link`, `practice.metronome.state_on`, `practice.metronome.state_off`; no value in capitals
- [X] T006 Update `assets/test/catalog.test.ts` (same keys in both locales, no all-caps values, removed keys absent, `{link}` placeholder present in `practice.tools.none`) and the practice key lists (`@metronome_keys` and the practice contract lists) in `test/guitar_ritual_web/catalog_coverage_test.exs` to match T005
- [X] T007 Add the new `@tokens-only practice-screen` block skeleton to `assets/css/app.css` (shared pieces first, then per-story sub-headers "US1 — …" … "US6 — …"), the "Practice screen layout lengths (016): not design tokens" section right after it, and the shared `.card-emphasis { border-color: var(--gr-color-accent-default) }` modifier in the `shared-components` block (R-15, R-17); keep `@import "tailwindcss" source(none)`, no `@apply`
- [X] T008 Add a `practice-screen` describe to `test/guitar_ritual_web/stylesheet_tokens_test.exs`: the block exists, no color literals / legacy vars / raw lengths / `@apply` inside it, `.card-emphasis` exists, `.metronome-mark` declares `transition: none` and no `transform`, the `.gr-container:has(#practice-engine)` 64rem cap is gone
- [X] T009 Rebuild `ensureFrame()` in `assets/js/practice/engine.ts` per contracts § 2: `#practice-header-slot`, then `div.practice-layout` with `section#practice-blocks-column[aria-labelledby=practice-blocks-heading]` (sr-only `h2#practice-blocks-heading`, `ol#practice-blocks`), `div#practice-main` (`#practice-summary-slot`, `#practice-focus-slot`, persistent `section#practice-material.card`, new `#practice-log-slot`) and `section#practice-tools-column` (empty and hidden when there is no tools content); wire the engine to call the `render.ts` functions as they are implemented
- [X] T010 Add the layout CSS to `assets/css/app.css`: `.practice-layout` as `display:flex; flex-wrap:wrap; gap: var(--gr-space-10)`, columns `flex: 1 1 260px` / `999 1 440px` / `1 1 340px` with `min-width:0` (lengths in the layout-lengths section), remove the `.gr-container:has(#practice-engine)` 64rem cap, and remove the legacy 2-column grid and `@media (min-width: 768px)` practice rules (R-02); the existing `(max-width: 480px)` shell rule is the only width rule

**Checkpoint**: Foundation ready; story phases can begin. Run `npm --prefix assets test -- practice_timer practice_session catalog` and the ExUnit trio.

---

## Phase 3: User Story 1 — Practice a block with everything in view (Priority: P1) 🎯 MVP

**Goal**: The timer card (overline, name, instructions, notes well, 96-pt `MM:SS`, prev/Start-Pause/next transport, restart/complete, polite notice at zero).

**Independent Test**: Open a session with several blocks; verify timer card content and order, start/pause, `MM:SS`, prev/next (pause + neighbor focus, `aria-disabled` at the ends), restart, complete and the once-only polite notice at zero.

### Tests for User Story 1

- [X] T011 [P] [US1] Create `assets/test/practice_render.test.ts` (timer-card part): child order overline → `h2` → instructions → notes well (only with notes) → `#practice-timer[aria-live=off]` → `.practice-transport` → `#practice-zero` → `.practice-timer-actions`; `#practice-overline` text "Técnica · 15 min"; prev/next `aria-label`; `aria-disabled="true"` on prev for the first block and next for the last; completed block shows `.practice-completed` instead of start/pause/complete
- [X] T012 [P] [US1] Update `assets/test/practice_engine.test.ts` for US1: prev/next pause the running timer, keep remaining time and select the neighbor with no wrap; `aria-disabled` clicks are ignored; focus stays on the activated button while still enabled, else `#practice-focus-heading`; zero notice inserted empty then filled on the next frame, re-render at zero inserts it pre-filled (no second announcement), flag resets on restart/complete/block change; nothing written to `#practice-alert` at zero; chime still fires; copy/format expectations moved to `MM:SS`
- [X] T013 [P] [US1] Update `e2e/tests/practice-timer.spec.ts` (fake clock: `MM:SS`, start/pause, zero notice inside `#practice-focus` below `.practice-transport`, starts with "Tempo esgotado.", body set once, `#practice-alert` empty, block not auto-completed, restart clears completed) and `e2e/support/practice.ts` (helpers `toolTab()`, `transport()`, `columns()`; `timerSeconds()` stays `m+:ss`)
- [X] T014 [P] [US1] Create `e2e/tests/practice-screen.spec.ts` with the US1 scenarios: timer card content (US1-1), prev/next (US1-6, no wrap, `aria-disabled` at the ends), only `#practice-overline` has computed `text-transform: uppercase` inside `#practice-engine` (US1-7)

### Implementation for User Story 1

- [X] T015 [US1] Implement `renderTimerCard` in `assets/js/practice/render.ts` per contracts § 4 / R-06 / R-07: `section#practice-focus.card.practice-timer-card`, `p#practice-overline`, `h2#practice-focus-heading[tabindex=-1]`, `p#practice-instructions`, `div#practice-notes-well.well` (h3 + `p#practice-notes`), `output#practice-timer`, `div.practice-transport` (`#practice-prev`, `#practice-start`/`#practice-pause` with icon, `#practice-next`), `div#practice-zero.notice.notice-info[role=status]` (`strong.notice-title`, message, `#practice-zero-complete`, `#practice-zero-restart`), `div.practice-timer-actions` (`#practice-restart` outline, `#practice-complete` secondary); `aria-disabled` (not `disabled`) on unavailable prev/next
- [X] T016 [US1] Rewire `assets/js/practice/engine.ts` to use `renderTimerCard`: add `#practice-prev`/`#practice-next` routing in `onClick` through `adjacentBlock` and the existing `selectBlock(id)` path (focus stays on the activated button when still enabled), add the `zeroAnnounced` flag with insert-empty-then-fill-on-next-frame behavior, stop writing time-up to `#practice-alert`, keep `updateLive()` rewriting only `#practice-timer` and the focused `.practice-remaining`, keep the zero chime and the completed-block rules (R-06 – R-09; contracts/interactions § 2)
- [X] T017 [US1] Add the US1 styles to the `practice-screen` block in `assets/css/app.css`: `.practice-timer-card` (padding `space.11`, centered, gap `space.9`), `#practice-overline` (the only `text-transform: uppercase`, letter-spacing `--gr-font-letter-spacing-overline`), notes well (`white-space: pre-line`, left aligned), 96-pt timer (`--gr-font-size-timer`, display 700, tabular), `.practice-transport` (gap `space.8`, 48-pt circular prev/next via `.icon-button-circular`, large primary Start/Pause), notice, timer actions; lengths (520 instruction width, 48 transport) in the layout-lengths section; visible focus; delete the legacy timer/focus rules

**Checkpoint**: US1 is demonstrable on its own: run `npm --prefix assets test -- practice_ catalog` and `npm --prefix e2e test -- practice-timer practice-screen`.

---

## Phase 4: User Story 2 — Follow progress through the block list (Priority: P1)

**Goal**: The block list buttons with number/check, name and "category · duration · state word", the zero-shift focus border and the 8-pt progress bar.

**Independent Test**: Open a session with pending, in-progress and completed blocks; verify item content, state words, check on completed, focus marking without layout shift, progress value/text, select-pauses and complete → next.

### Tests for User Story 2

- [X] T018 [P] [US2] Extend `assets/test/practice_render.test.ts` with the list part: one `button#practice-block-{id}` per block, `.practice-block-meta` "Técnica · 15 min · Pendente", focus block "Em andamento" with `aria-pressed=true`, completed block shows a check in `.practice-block-number` and "Concluído", `.practice-remaining` "MM:SS restantes" for partially practiced pending blocks, header progress (`progress#practice-progress` max/value/`aria-valuetext`, `#practice-progress-text` "{done} de {total} min", `#practice-progress-label`)
- [X] T019 [P] [US2] Update `e2e/tests/practice-today.spec.ts`, `practice-leave.spec.ts`, `practice-plan-change.spec.ts` and `practice-a11y.spec.ts` for the new list markup, `MM:SS` "restantes" text, state words, select-pauses-keeps-time, complete → next pending (wrapping) with `document.activeElement` on `#practice-focus-heading`; add to `practice-screen.spec.ts` a check that focusing another block leaves every other item's bounding box unchanged (US2-3)

### Implementation for User Story 2

- [X] T020 [US2] Implement `renderHeader` (with the `div.practice-progress` wrapper, `#practice-progress-label`, native `progress`, `#practice-progress-text`) and `renderBlockItem` in `assets/js/practice/render.ts` per contracts § 2–3 / R-03 / R-04: `li.practice-block-item > button#practice-block-{id}.practice-block[aria-pressed][data-status]` with `span.practice-block-number[aria-hidden]` (number, or check icon when completed), `.practice-block-name`, `.practice-block-meta` from `practice.block.meta` and `practice.state.*`, `.practice-remaining`, `.practice-pending-mark`; remove the swatch and state-icon spans
- [X] T021 [US2] Wire `renderHeader`/`renderBlockItem` into `assets/js/practice/engine.ts` (list rebuild, `updateLive()` still touching only the focused `.practice-remaining`, completion focus rule unchanged)
- [X] T022 [US2] Add the US2 styles to `assets/css/app.css`: item (`bg.surface`, focused `bg.day-selected`, `radius.lg`, padding 10 × 14, min-height 68, always-present 2-pt border `border.subtle` → `accent.default` when pressed), 28-pt number circle and completed check on `accent.default`, meta line 13 `text.tertiary`, 8-pt pill `progress` (`bg.selected` track, `accent.default` fill, `::-webkit-progress-*` / `::-moz-progress-bar`); delete the legacy list rules

**Checkpoint**: US1 + US2 work together; run the same Vitest and `npm --prefix e2e test -- practice-today practice-leave practice-plan-change practice-a11y`.

---

## Phase 5: User Story 3 — Metronome and tempo log beside the exercise (Priority: P1)

**Goal**: The restyled metronome panel (beats with no transition, 72-pt tempo, step grid, 2/3 + 1/3 actions, pill signature) and the tempo log card with token entries, preserving all 008 behavior.

**Independent Test**: Start the metronome, change tempo and signature, log a clean tempo; verify indicator, controls, labels, tokens and that blocks without the metronome show neither the panel nor the log.

### Tests for User Story 3

- [X] T023 [P] [US3] Extend `assets/test/practice_render.test.ts` with the metronome and tempo log parts: one `.metronome-mark` per beat (4/4 → 4, 3/4 → 3), `#metronome-toggle` text "Ligar metrônomo"/"Parar metrônomo" with no `aria-pressed` and no `#metronome-state`, `#metronome-tap`, 4 step buttons, `#metronome-signature` radios, mute switch/`#metronome-beat-text`/`#metronome-sound-message` kept in order; tempo log: `#tempo-log-hint` holds `#metronome-origin` and `#metronome-target`, `#tempo-log-add` "Registrar {bpm} bpm limpo", `li.tempo-token` oldest → newest with date, value, `#tempo-entry-delete-{id}` and pending text/`data-pending`, `#tempo-log-empty` when no entries
- [X] T024 [P] [US3] Update `assets/test/practice_engine.test.ts` for US3: `+5` → `#metronome-bpm` 101 and `#tempo-log-add` text follows `metroBpm`, `#tempo-log-add` appends a pending token, delete focus rule unchanged, no `#metronome`/`#tempo-log` for blocks without the tool or without both tempos, tempo log renders into `#practice-log-slot` after `#practice-material`
- [X] T025 [P] [US3] Update `e2e/tests/practice-metronome.spec.ts`, `practice-metronome-a11y.spec.ts`, `practice-metronome-mute.spec.ts`, `practice-tempo-log.spec.ts`, `practice-tempo-origin.spec.ts`, `practice-tempo-offline.spec.ts`, `practice-tempo-two-tabs.spec.ts` and `practice-tools.spec.ts` for the new labels, ids moved into the tab panel / tempo log header, tokens, and removed `aria-pressed`/`#metronome-state`
- [X] T026 [P] [US3] Update `e2e/tests/practice-metronome-timing.spec.ts`: add the assertion that `.metronome-mark` computed `transition-duration` is `0s` with no transform, and that `__metronomeProbe` paint lateness stays within one frame (≤ 17 ms); keep the existing 5 ms spacing and 10-min drift checks unchanged

### Implementation for User Story 3

- [X] T027 [US3] Implement `renderMetronomePanel` in `assets/js/practice/render.ts` per contracts § 6 / R-11 (move `metronomeView()` out of `engine.ts`): `section#metronome` with sr-only `h3#metronome-heading`, `ol#metronome-indicator[aria-hidden]` marks, `p.metronome-tempo` (`output#metronome-bpm[data-bpm]` + unit), `div.metronome-steps[role=group]` (`#metronome-step-{m5,m1,p1,p5}`), `div.metronome-actions` (`#metronome-toggle` with `aria-describedby=metronome-beat-text`, `#metronome-tap`), `fieldset#metronome-signature` radios, `#metronome-mute-video`, `#metronome-beat-text`, `#metronome-sound-message`; no `aria-pressed`, no `#metronome-state`, no origin/target here
- [X] T028 [US3] Implement `renderTempoLog` in `assets/js/practice/render.ts` per contracts § 7 / R-13 (move `tempoLogView()` out of `engine.ts`): `section#tempo-log.card`, `h3#tempo-log-heading`, `p#tempo-log-hint` with `#metronome-origin` and `#metronome-target`, `button#tempo-log-add.secondary-button`, `#tempo-log-save-indicator`, `ol#tempo-log-list.tempo-log-tokens` of `li#tempo-entry-{id}.tempo-token` (date, value, pending text, delete button with unchanged `aria-label`) or `p#tempo-log-empty`
- [X] T029 [US3] Wire the panel and log into `assets/js/practice/engine.ts`: render the log into `#practice-log-slot` only when `hasMetronome(block)`; keep `refreshMetronome()` rewriting the add-button text and `#metronome-bpm`, remove the `#metronome-state` and `aria-pressed` updates, keep scheduler, tap (`pointerdown`), bounds, signature change at bar start, mute while video plays and `data-metronome*` root attributes untouched; beat paint stays in the `onBeat` rAF frame toggling `data-current`
- [X] T030 [US3] Add the US3 styles to `assets/css/app.css` (replace legacy `.metronome-*` and `.tempo-log*` rules): 18-pt `.metronome-mark` with `border.strong`, `[data-current]` filled `accent.default`, `transition: none` unconditionally and no `transform`; 72-pt tempo (display 700, tabular) with `bpm` unit in `text.tertiary`; `.metronome-steps` 4-column grid (44-pt, `radius.md`, `bg.raised`, `border.control`); `.metronome-actions` 2fr/1fr grid (toggle height 48); pill signature control (`bg.raised` track, `radius.pill`, items at least 44 high, selected `bg.selected-on-raised`); `.tempo-log-tokens` wrapping flex, `.tempo-token` (`bg.page`, `border.subtle`, `radius.md`, padding 8 × 14, dashed when `data-pending`), date 13 `text.tertiary`, value display 600, 44 × 44 delete target

**Checkpoint**: US1–US3 work; run Vitest and `npm --prefix e2e test -- practice-metronome practice-tempo practice-tools`.

---

## Phase 6: User Story 4 — Watch the clip and use tool tabs (Priority: P2)

**Goal**: The clip player in the design layout in the middle column; a full-width tab set in the tools column (only "Metrônomo" this wave); one-sentence no-tools state with an inline plan link; no "coming soon" list.

**Independent Test**: Open blocks with a clip, with the metronome, with only unbuilt tools and with no tools; verify player placement, tablist semantics and keys, absence of unbuilt tools and the no-tools sentence.

### Tests for User Story 4

- [X] T031 [P] [US4] Extend `assets/test/practice_render.test.ts` with the tools part: `#practice-tool-tabs[role=tablist]` > `#practice-tool-tab-metronome[role=tab][aria-selected=true][aria-controls]` with roving `tabindex`, `#practice-tool-panel-metronome[role=tabpanel][aria-labelledby][tabindex=0]`, tab strip present with a single tab; no-tools case renders `p#practice-tools-none` built from text nodes plus `a#practice-tools-plan-link[href=/plan]` (one sentence, no `innerHTML`), no tablist, no "em breve" text, no `#practice-tools-list`
- [X] T032 [P] [US4] Update `assets/test/practice_engine.test.ts` and `assets/test/practice_material.test.ts`: ArrowLeft/ArrowRight/Home/End on a tab move selection and focus (wrap; single tab stays selected and focused), `selectedTool` resets to the first tab when a block takes focus, `#practice-main` order is `#practice-focus` → `#practice-material` → `#tempo-log` and `#practice-material` is not inside `#practice-tools-column`, the player uses the design layout (`-elapsed`/`-length`, no `#practice-player-position`, `#practice-player-play` is the media button)
- [X] T033 [P] [US4] Update `e2e/tests/practice-clips.spec.ts`, `practice-clips-a11y.spec.ts`, `practice-clips-failures.spec.ts`, `practice-clips-reopen.spec.ts` (assertions move from `#practice-player-position` to `#practice-player-elapsed`; failure message still says what happened and what to do while the timer and metronome keep running) and add to `e2e/tests/practice-screen.spec.ts` the US4 scenarios: tab semantics and keys, no-tools sentence and link, no unbuilt tools, player placement at 1440 (US4-1 – US4-5)

### Implementation for User Story 4

- [X] T034 [US4] Implement `renderToolsColumn` in `assets/js/practice/render.ts` per contracts § 5 / R-10: `section#practice-tools.card` with `h2#practice-tools-heading`, `p.practice-tools-note`, then either the tablist/tabpanel (panel content from `renderMetronomePanel`) or `p#practice-tools-none` split at the `{link}` placeholder into text nodes and `a#practice-tools-plan-link[href=/plan]`
- [X] T035 [US4] Add `selectedTool` state and tab keyboard handling in `assets/js/practice/engine.ts` (click on `#practice-tool-tab-{tool}`; ArrowLeft/Right wrap, Home/End; selection follows focus and moves DOM focus to the new tab; reset to the first tab when a block takes focus; empty and hide `#practice-tools-column` when there is nothing to show); remove the old tools list rendering
- [X] T036 [US4] Change `assets/js/practice/material.ts` to create the player with `createClipPlayerView("practice-player", …, {layout: "design"})`, make `#practice-material` a `.card` with `h2#practice-material-heading` (key `clip_player.material.heading`) and the DS-03 § 14 clip picker (`button#practice-clip-{key}.clip-pick[aria-current]`, min-height 48); behavior (loop, speed, restart, open on YouTube, failure box, pause on leaving) unchanged (R-14)
- [X] T037 [US4] Add the US4 styles to `assets/css/app.css`: full-width rectangular segmented tablist (`bg.page` track, selected `bg.selected` plus visible focus ring), tabpanel, `.practice-tools-note`, `#practice-tools-none`, folded-in `.clip-material`/`.clip-picker` rules (DS-03 § 14), removing the legacy practice-only clip rules and the `.practice-tool` list rules

**Checkpoint**: US1–US4 work; run `npm --prefix assets test -- practice_ clip_view` and `npm --prefix e2e test -- practice-clips practice-tools practice-screen`.

---

## Phase 7: User Story 5 — Finish the session and see the summary (Priority: P2)

**Goal**: The summary in an emphasis card (accent border) replacing the timer card; the list stays; tools/material/log slots hidden.

**Independent Test**: Complete every block and verify the summary card, figures and plan link and focus; open a fully completed day; restart a completed block from the list.

### Tests for User Story 5

- [X] T038 [P] [US5] Extend `assets/test/practice_render.test.ts` and `assets/test/practice_engine.test.ts`: `section#practice-summary.card.card-emphasis` keeps `#practice-summary-heading`, `#practice-summary-line`, `#practice-summary-tempos(-…)`, `#practice-summary-plan-link`; focus on `#practice-summary-heading` after the last completion; opening on a completed day shows the summary; `#practice-material`, `#practice-log-slot` and `#practice-tools-column` are empty and hidden while it shows; selecting a block restores the timer card
- [X] T039 [P] [US5] Update `e2e/tests/practice-summary.spec.ts` and `practice-today.spec.ts` for the emphasis card, focus on the summary heading, reopening a completed day, and restart-from-list returning to the timer card (US5-1 – US5-3)

### Implementation for User Story 5

- [X] T040 [US5] Implement `renderSummary` in `assets/js/practice/render.ts` (existing content and ids, `.card.card-emphasis`) and wire it in `assets/js/practice/engine.ts` so the summary renders in `#practice-summary-slot` while `#practice-focus-slot`, `#practice-material`, `#practice-log-slot` and `#practice-tools-column` are emptied and hidden (R-15); focus `#practice-summary-heading`
- [X] T041 [US5] Add the summary styles to `assets/css/app.css` (reuse `.card.card-emphasis`; remove the legacy summary rules)

**Checkpoint**: US1–US5 work; run `npm --prefix e2e test -- practice-summary practice-today`.

---

## Phase 8: User Story 6 — Rest day, no plan, and narrow screens (Priority: P3)

**Goal**: Rest-day and no-plan states keep working on the new frame; the three columns stack list → main → tools with no horizontal scroll from 320 to 1920.

**Independent Test**: Open the screen on a rest day, with no plan, and at widths 320, 375, 768, 1024, 1440, 1920.

### Tests for User Story 6

- [X] T042 [P] [US6] Add layout helpers (column rects, `scrollWidth <= innerWidth`) to `e2e/support/layout.ts` and the US6 scenarios to `e2e/tests/practice-screen.spec.ts`: at 1440 the three columns share one row (same `top`) with list ≈ 260, tools ≈ 340 and main taking the rest; at 320 they stack list → main → tools; no horizontal scroll at every width (SC-002)
- [X] T043 [P] [US6] Update `e2e/tests/practice-rest.spec.ts`, `practice-performance.spec.ts`, `practice-offline.spec.ts`, `practice-midnight.spec.ts` and `practice-two-tabs.spec.ts` for any changed copy/ids; confirm `test/guitar_ritual_web/live/practice_live_test.exs` stays green with no change to `practice_live.ex`

### Implementation for User Story 6

- [X] T044 [US6] Verify and adjust the rest-day (`#practice-rest-*`) and no-plan (`#practice-no-plan`) rendering in `assets/js/practice/engine.ts` and the header `renderHeader` so they use the new frame without leftover legacy classes; handle long names/instructions/notes wrapping (`overflow-wrap`) in `assets/css/app.css` so nothing breaks the layout (edge cases)
- [X] T045 [US6] Tune the narrow-width CSS in `assets/css/app.css`: page side margin 16 at 320 through the existing `(max-width: 480px)` shell rule only (no new breakpoint), verify no fixed width exceeds the viewport (`min-width:0` on columns, `.card` content wrapping)

**Checkpoint**: All six stories work; run the full Playwright practice suite.

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T046 [P] Add axe AA checks (dark and light themes at 320 and 1440) and the 44-pt target check (every button/link/tab and every time-signature radio label in `#practice-engine` has a box ≥ 44 high) to `e2e/tests/practice-screen.spec.ts` and `e2e/tests/practice-a11y.spec.ts`; verify `#practice-timer[aria-live=off]` and `#practice-status` unchanged while the timer runs (SC-005, SC-007)
- [X] T047 [P] Verify reduced motion: no transitions under `prefers-reduced-motion` and `.metronome-mark` never transitions (add a check to `e2e/tests/practice-a11y.spec.ts`)
- [X] T048 Remove all dead code and CSS left from the old layout in `assets/js/practice/engine.ts` and `assets/css/app.css` (legacy `.practice-*`, `.metronome-*`, `.tempo-log*` rules ≈ 2046–2827, `.practice-swatch`, `.practice-tool`, removed catalog keys); confirm `engine.ts` shrank and no catalog key is unused (`catalog_coverage_test.exs`)
- [X] T049 Run the focused suites from [quickstart.md § 3](./quickstart.md) (`mix test` trio, `npm --prefix assets test -- practice_ catalog clip_view`, `npm --prefix e2e test -- practice-`) and fix failures
- [X] T050 Run `scripts/check.sh` and `mix precommit` and fix any pending issue (format, `--warnings-as-errors`, gettext, ExUnit, typecheck, Vitest, Playwright)

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (Phase 1)** → **Foundational (Phase 2)** → user stories → **Polish (Phase 9)**.
- Foundational blocks everything: T003–T005 are independent of each other; T006 needs T005; T008 needs T007; T009 needs T002; T010 needs T007 and T009.

### Story dependencies

- **US1 (P1)**: needs Phase 2. MVP.
- **US2 (P1)**: needs Phase 2; independent of US1 in behavior but shares `render.ts`, `engine.ts` and `app.css`, so run after US1 (or coordinate edits).
- **US3 (P1)**: needs Phase 2; uses the transport/focus path from US1 but is otherwise independent. `renderMetronomePanel` is reused by US4.
- **US4 (P2)**: needs US3's `renderMetronomePanel` (T027) for the tab panel; the player change (T036) is independent.
- **US5 (P2)**: needs US1 (timer card slot) and the frame; emptying slots depends on US3/US4 slots existing.
- **US6 (P3)**: verification and polish of the frame from Phase 2; run after US1–US5.

### Within each story

Tests first (they fail until the implementation lands) → render function → engine wiring → CSS.

### Parallel opportunities

- Phase 2: T003, T004, T005 in parallel.
- Within each story, all test tasks marked [P] touch different files and can run in parallel (e.g. US3: T023, T024, T025, T026).
- `render.ts`, `engine.ts` and `app.css` tasks are sequential because they share files.

### Parallel example: User Story 3

```text
T023  assets/test/practice_render.test.ts      (metronome/tempo-log render tests)
T024  assets/test/practice_engine.test.ts      (engine behavior tests)
T025  e2e/tests/practice-metronome*.spec.ts, practice-tempo*.spec.ts, practice-tools.spec.ts
T026  e2e/tests/practice-metronome-timing.spec.ts
```

---

## Implementation Strategy

### MVP first (User Story 1)

1. Phase 1 → Phase 2 (helpers, catalog, frame, layout CSS).
2. Phase 3 (US1): the timer card with transport and notice. Validate with the Vitest and Playwright timer specs.
3. Stop and demo: the three-column frame with the new timer card.

### Incremental delivery

US1 → US2 (list) → US3 (metronome + log) → US4 (tabs + player) → US5 (summary) → US6 (widths, edge states) → Polish. Each phase ends with a checkpoint that keeps earlier suites green. Existing 006/007/008/012 specs are updated only where they assert deliberately changed copy, format or markup (SC-003).

---

### Pre-merge manual verification

Operator checks, not tasks (constitution v1.3.0):

- Compare `/practice` at 1440 in the dark theme against `docs/system-design/screens/session.png`: columns, timer card, transport, tabs, metronome panel, tempo tokens and the player. Record the result in the PR description.
- Screen reader pass (VoiceOver or NVDA): the running timer is silent, "Tempo esgotado." is announced once, and tab and block selection are announced. Record the result in the PR description.
- On a real device, check by ear and eye that the beat circle and the click coincide, including with a video playing. Record the result in the PR description.
- Resize a real browser window from 1920 down to 320 and confirm the columns stack with no sideways scroll. Record the result in the PR description.

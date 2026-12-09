# Research — Plan Screen (015, breakdown `008-design-system/006-plan-screen`)

Phase 0 of [plan.md](./plan.md). The Technical Context had no `NEEDS CLARIFICATION` left after
reading the existing code; the items below are the design decisions the rebuild needs, each with
the alternative that was rejected. Everything was decided headless (no human to ask).

## Starting point (what exists today)

Read from the code on 2026-12-09:

- `lib/guitar_ritual_web/live/plan_live.ex` renders the page header (plan name, save indicator,
  `#plan-summary` with `#week-total`/`#study-days`), a `#practice-today` link **below** the
  header, then `.plan-layout` with `#plan-board` (hook `PlanBoard`, `phx-update="ignore"`)
  **before** the library, the `#plan-alert` region and the leave dialog. It answers the hook's
  `load` and `change` events (005 sync protocol) and the library's `library_filter` /
  `clear_filters` / `create_plan` events.
- `lib/guitar_ritual_web/components/plan_components.ex` renders `empty_state/1` and
  `library_panel/1`: search input + category `<select>`, streamed items with origin badge,
  category badge, duration and tempo; empty library, no-results, invitation, "Novo exercício".
- `assets/js/plan/board.ts` (884 lines) draws the week and the block panel with DOM APIs
  (`textContent` only): day `section`s with an `h3 > button#day-N-select` (check icon + name +
  "Hoje" badge) and a separate `#day-N-total`; blocks as `li > button#block-{id}-select`
  (check icon, dot, name, origin badge, duration). The panel has number inputs, a notes textarea
  with a counter, a metronome toggle and six icon actions with `aria-disabled` + reason.
- `assets/js/plan/model.ts` holds the pure state (selection, add/move/duplicate/remove, limits,
  `formatMinutes` = "4 h 5 min"); `assets/js/plan/sync.ts` the change queue (coalesces pending
  `update`s of one field); `assets/js/plan/library.ts` labels library items and relays clicks.
- 012 states (`LoadState`, `SaveIndicator`, `listSkeleton`, `cardSkeleton`, `loadFailed`,
  connection banner, pending markers) and 014 pieces (`stepper/1` markup, `stepValue`,
  `syncSteppers`, `category_chip/1`, `.chip`, `.well`, `.icon-button-circular`) already exist.
- `assets/css/app.css` holds ≈ 400 legacy `.plan-*` lines (≈ 1333–1730) plus plan selectors inside
  the `interaction-states` block (≈ 2705–2800) and the pending rules (≈ 3076–3090).

Conclusion: this is a presentation rebuild of one LiveView, one component module and the board's
renderer. The model, the sync queue, the server protocol and the `Plans` context do not change.

---

## R-01 — Keep the server/client split; restyle in place

**Decision**: The server keeps rendering the header, the library and the empty state; the
`PlanBoard` hook keeps drawing the week card and the selected block editor card from the local
model. `board.ts` is reorganised into a renderer module (`assets/js/plan/render.ts`, pure
functions `PlanState → HTMLElement`) and the controller (`board.ts`: events, sync, focus). No
change to `load`/`change` payloads or to `GuitarRitual.Plans`.

**Rationale**: The week must update instantly on every edit and keep working offline (005
FR-012/Principle II); moving it to server rendering would put a round trip on each stepper press
and break the offline queue. Splitting the renderer out keeps `board.ts` readable and lets Vitest
test the markup without a socket.

**Alternatives rejected**: (a) Server-rendered week with LiveView streams — round trip per edit,
loses offline editing. (b) Leaving all rendering inside `board.ts` — the file would pass 1,100
lines and the render tests would need the whole controller.

## R-02 — Two-column layout with flex-wrap, library first

**Decision**: `.plan-layout` is `display:flex; flex-wrap:wrap; gap: var(--gr-space-10)` (24).
Children in source order: `#plan-library` (`flex: 1 1 260px; min-width: 0`) then `#plan-main`
(`flex: 999 1 560px; min-width: 0`) holding `#plan-board`. The hook root renders the week card
and, below it, the editor card. No media query: the columns wrap when 260 + 24 + 560 no longer
fit, library above the week (04 § 1.2–1.3). The library is not sticky. At ≤ 360 the shell's page
margin drops to 16 (existing shell token rule).

**Rationale**: Mirrors the 014 editor layout (R-14 there) and the spec's "no fixed breakpoint".
`min-width:0` is what keeps the 920-pt grid from forcing page overflow.

**Alternatives rejected**: CSS grid with `auto-fit` (cannot express the 1 : much-higher growth
ratio); keeping the library after the week (contradicts clarification "library first").

**Consequence**: Tab order becomes header → library → week → editor. `plan-a11y.spec.ts`
"Tab order" is updated accordingly.

## R-03 — Week card scrolls, page never does

**Decision**: `#plan-week-card` is a `section.card` (padding 20) with `overflow-x:auto`,
`tabindex="0"`, `role="region"` and `aria-labelledby="plan-week-heading"` (a visually hidden
`h2` "Semana", `plan.week.label`). Inside, `#plan-week` is
`display:grid; grid-template-columns: repeat(7, minmax(0, 1fr)); gap: 10px; min-width: 920px`.

**Rationale**: A scroll container that holds no focusable content at some widths fails axe
`scrollable-region-focusable`; `tabindex=0` + a label makes it keyboard-scrollable and named.
`minmax(0,1fr)` gives seven equal columns regardless of content.

**Alternatives rejected**: `overflow:auto` on the layout column (would scroll the editor too);
flex row of days (columns would size to content, not equal).

## R-04 — Day header button and "· today"

**Decision**: Each day is `section#day-N.plan-day` (`data-selected`, `data-rest`,
`data-pending`) containing `h3#day-N-heading > button#day-N-select.plan-day-select`
(min-height 52, frameless) with two lines: `span.plan-day-name` (display 600, 16) and
`span#day-N-total.plan-day-total` (13, `text.tertiary`). On today the total line text is
`t("plan.week.today_note", {total})` ("1h · hoje"), and the button keeps `aria-current="date"`.
The selected day's button has `aria-pressed="true"` (whether or not a block is selected; a day is
always selected), every other day `aria-pressed="false"`. The over-240 highlight (warning icon +
`plan.over_limit` text) is appended inside the total line. The "Hoje" badge and the check icon
are removed.

**Rationale**: 03 § 1 puts the total under the name inside the header; selection is a frame plus
`aria-pressed`, today is a word plus `aria-current` (never colour alone). Keeping `#day-N-total`
and `#day-N-select` ids keeps 005 tests' anchors.

**Alternatives rejected**: `aria-pressed` only when no block is selected (005 behavior) —
contradicts the spec's "a day is always selected and announced as selected"; `aria-selected`
(only valid on tab/option/row roles).

## R-05 — Block button and the two-line clamp

**Decision**: `li#block-{id}.plan-block > button#block-{id}-select.plan-block-select` with
`aria-pressed`, `data-block`, `data-origin`, three lines:
1. `span.plan-block-category` = dot (8, `aria-hidden`) + category name (12 `text.secondary`);
2. `span.plan-block-name` (14/500/1.3) with `display:-webkit-box; -webkit-line-clamp:2;
   -webkit-box-orient:vertical; overflow:hidden` (`line-clamp:2` as well);
3. `span.plan-block-meta` (12 `text.tertiary`) = `t("plan.block.meta", {duration, start, target})`
   → "15 min · 96→120 bpm", plus `span.pending-meta` " · ainda não salvo" when unsaved.

The 2-pt border is always present (`transparent`; `accent.default` when pressed), padding 10,
min-height 64, `bg.raised`, `radius.md`. No `aria-label`: the accessible name is computed from
the full text content, which CSS clamping does not truncate, so the 60-character name is always
announced in full. The visible origin badge is dropped (03 § 2 fixes three lines); `data-origin`
stays for tests.

**Rationale**: CSS clamping hides overflow visually only; the DOM text and therefore the
accessible name stay complete — the simplest way to meet FR-009 with no extra attribute to keep
in sync. Reserving the border meets SC-003.

**Alternatives rejected**: JS truncation with `aria-label` holding the full name (two sources of
truth, breaks on resize); `title` tooltip (not reliably announced, not keyboard reachable);
keeping the template badge on blocks (would make a fourth line; spec FR-007 fixes three). The
015 spec explicitly settles that origin is not shown on plan items, which supersedes 009 FR-001
for the Plan screen; the Exercises list keeps the 009 label.

## R-06 — Duration formats

**Decision**: `model.ts` replaces `formatMinutes` with `formatDuration(minutes)`:
`< 60` → `tn("plan.duration.minutes", m)` ("45 min"); `≥ 60` →
`t("plan.duration.hours", {hours: h, minutes: pad2(m)})` ("1h 05", "4h 05", "1h 00"). Day totals
and the week total use it. Block metadata always shows whole minutes through `plan.block.meta`
("120 min · …"), because 03 § 2 and FR-007 fix that format; the clarification's "block totals"
wording is read as "day totals" (a block has a duration, not a total). The practice-days value
is `t("plan.study_days_value", {count})` ("5 de 7").

**Rationale**: 04 § 5.3; zero-padding is numeric formatting, not string concatenation, so the
whole phrase stays one catalog entry per language.

**Alternatives rejected**: "X h Y min" (005, replaced by the spec); hours on block metadata
(contradicts the fixed 03 § 2 format and the spec's "{duration} min · …" scenarios).

## R-07 — Selection framing without layout shift

**Decision**: Day columns always carry a 1-pt border (`border.subtle` → `accent.default`) and
switch background to `--gr-color-bg-day-selected`; blocks always carry a 2-pt border. No
outline/box-shadow changes size; focus rings use `outline` with offset (existing interaction
state rules, rewritten for the new selectors). The pending appearance (04 § 3.2) swaps the border
style to `dashed` at the same width (2 pt on blocks; the day column's pending border uses
`outline: 1px dashed` inside its padding so the 1-pt border box does not grow).

**Rationale**: SC-003 "zero layout shift"; verified by Playwright comparing bounding boxes of
neighbours before and after a selection.

## R-08 — Selected block editor card

**Decision**: `#block-panel` becomes `section.card.block-editor` (`.card` = `bg.surface`, `border.subtle`, `radius.lg`, padding 20, defined once in the plan-screen block unless an equivalent shared rule exists) rendered by the hook below the
week. With a block: header row `div.block-editor-header` = left
(`p#block-context` "{categoria} · {dia}" 13 tertiary; `h2#block-heading` styled with `--gr-font-size-h2-large` (22) name, full,
not clamped) and right `div#block-actions[role=group][aria-label=plan.block.actions]` with
`#block-move-up`, `#block-move-down`, `#block-move-prev-day`, `#block-move-next-day`,
`#block-duplicate` (`.secondary-button` with the `.button-compact` 14-pt modifier) and `#block-remove` (`.outline-button.button-compact`), in
that DOM order, wrapping. Then `p#block-rule` (`plan.block.rule`, revalued to the design
`defaultsNote` copy, 14 tertiary). Then `div.block-steppers` (flex-wrap, gap 16, children
`flex: 1 1 200px; max-width: 240px`) with three steppers (R-09). Then `div.block-editor-columns`
(flex-wrap, two columns): `div#block-tools[role=group]` labelled "Ferramentas na hora de
praticar" with the `#block-metronome` chip, and the notes field (`label` "Notas para este bloco",
`textarea#block-notes` rows 3, `resize: vertical`, placeholder, existing counter and error).
Without a block: only `p#block-panel-empty` (`plan.block.empty_panel`, revalued to `none`).

Unavailable actions keep 005's mechanism: `aria-disabled="true"` plus a reason in
`#{id}-reason` referenced by `aria-describedby`, and a disabled look (`[aria-disabled=true]`
styles). The button stays focusable so the reason can be heard; a click on it only re-announces
the reason in `#plan-alert`.

**Rationale**: 03 § 4 order and button styles; `aria-disabled` is "disabled and announced"
(FR-014) and is what the 005 Playwright test already asserts. Steppers, by contrast, use real
`disabled` (R-09) because 02 § 4/014 settled that and SC-006 checks it.

**Alternatives rejected**: native `disabled` on the move buttons (removes them from the tab order,
so the reason is never heard; breaks the 005 test); keeping icon-only action styling (03 § 4 asks
for text buttons).

## R-09 — Steppers rendered on the client, logic shared with 014

**Decision**: Move `stepValue` and `syncSteppers` from `assets/js/exercise_editor.ts` to a new
`assets/js/stepper.ts` (re-exported by `exercise_editor.ts` so its imports/tests stay valid) and
add `renderStepper({id, inputId, field, label, unit, min, max, step})` that builds exactly the
014 `stepper/1` markup: `div#{id}.stepper.well > label[for] + div.stepper-row >
button#{id}-decrease.icon-button-circular[data-stepper-step=-1][aria-controls][aria-label=
"Diminuir {label}"] + span.stepper-value > input.stepper-input[type=number][inputmode=numeric]
[min][max][step][data-field] + span.stepper-unit + button#{id}-increase…` and
`p#{inputId}-error.field-error[role=alert][hidden]`. Icons are inline SVG copies of
`hero-minus`/`hero-plus` (the `<.icon>` component is server-side; the CSS mask classes
`hero-minus`/`hero-plus` already compiled by the heroicons Tailwind plugin are used on a `span`).

Ids: wrappers `#block-duration-stepper`, `#block-start-bpm-stepper`, `#block-target-bpm-stepper`;
inputs keep `#block-duration`, `#block-start-bpm`, `#block-target-bpm` (005 tests). Limits:
duration 5–120 step 5; tempos 40–240 step 1, independent.

Behavior: a −/+ click computes `stepValue(input.value, dir, min, max, step)`, writes it into the
input and commits through the existing `commitField` path (validate → `updateField` →
`sync.enqueue({op:"update"…})`, which coalesces with a still-pending update of the same field),
then `syncSteppers(panel)` disables the button at the limit and moves focus to the other button
if the pressed one became disabled. Typing keeps the 005 rule: committed on `change` (blur or
Enter); out-of-range or off-step shows the existing message under the stepper and is not stored.
Up/Down arrows are native number-input behavior and fire `change`. The steppers' disabled state is
also recomputed on every `syncPanel`.

**Rationale**: One stepper look and one stepping rule across the app (014 precedent); reuse is
cheaper than a second implementation and keeps SC-006 testable in Vitest.

**Alternatives rejected**: Server-rendered stepper inside the hook root (`phx-update="ignore"`
forbids it); a new stepper with different markup (two looks for one component).

## R-10 — Metronome chip and tools group

**Decision**: `#block-metronome` becomes `button.chip[aria-pressed]` with a check icon visible
only when pressed (state also in `aria-pressed` and text stays "Metrônomo"). It is the only chip
in the "Ferramentas na hora de praticar" group this wave.

**Alternatives rejected**: Showing tuner/fretboard/recorder chips disabled (picture) — the spec
says they arrive with their features; a checkbox (announces "checked", 02 § 2 asks "pressed").

## R-11 — Library on the design system

**Decision** (server, `PlanComponents.library_panel/1`):
- `section#plan-library.card.plan-library` with `h2#plan-library-heading` "Biblioteca", then
  `p#library-add-to` (hook-filled, R-12), then `a#library-new-exercise.outline-button`
  "Criar novo exercício" → `/exercises/new?from=plan`.
- Filter: `form#library-filter[role=search]` with only the search input (label
  "Buscar exercício", placeholder `plan.library.search_placeholder`), and below it
  `div#library-categories[role=group][aria-label=plan.library.filter_label]` of compact toggle
  chips: `#library-category-all` first then `#library-category-{category}`, rendered with
  `ExerciseComponents.category_chip/1` (toggle variant, `aria-pressed`) plus a `chip-compact`
  class (36 visual, `::before` hit area to 44). A chip sends `phx-click="library_category"` with
  `phx-value-category` (`""` for All); the server parses it with `Category.parse/1` and reloads
  the stream keeping `q`.
- Items: `li > button#library-exercise-{id}.library-add` (`bg.page`, `border.subtle`,
  `radius.md`, padding 8×12, min-height 56) with dot (10), `span.library-item-name` (500),
  `span.library-item-meta` "{categoria} · {n} min" (new id `plan.library.item_meta`), and a
  `hero-plus` icon (`aria-hidden`). `data-*` attributes unchanged; the origin badge, category
  badge and tempo line are removed.
- Empty library, invitation, no-results ("Nenhum exercício com esse filtro." + `.outline-button`
  "Limpar filtros") keep their 005/009 conditions; the old bottom "Novo exercício" link is
  replaced by the top "Criar novo exercício" button (same id, same address).

**Rationale**: 03 § 3, 02 § 2.1 minimum chip; reuses 014's chip component. A separate event for
chips avoids nesting buttons inside the `phx-change` form and keeps the search's debounce.

**Alternatives rejected**: Radio inputs inside the form (radio semantics are for the editor's
category field per 014; the list filter uses toggle buttons); keeping the `<select>`
(contradicts the spec).

## R-12 — "Tap to add to {day}" without concatenation

**Decision**: `p#library-add-to` is server-rendered empty with `phx-update="ignore"`; the
`PlanLibrary` hook fills it on every `plan:day-selected` event from one catalog entry
(`plan.library.add_to` = "Toque para adicionar em {day}"): the template string is split at the
`{day}` placeholder and the day name is inserted as a `<strong>` text node between the two parts.
The hook also keeps relabelling items `aria-label = "Adicionar {exercise} a {dia}"`
(`plan.block.add_to_day`, unchanged), now **without** appending the visible text (the visible
name is contained in the label already, WCAG 2.5.3 holds).

**Rationale**: Word order stays in the translation (no fragments), and the bold day comes from
markup, not from the catalog. The selected day lives only in the client model, so the client
renders this line.

**Alternatives rejected**: Two keys "Toque para adicionar em" + day (concatenation, forbidden by
Principle V); round-tripping the selected day to the server (needless event per selection).

## R-13 — Page header, stats, save indicator and "Practice today"

**Decision**: `<.page_header id="plan-header">` with `h1#plan-heading` (plan name, escaped),
subtitle slot `p#plan-intro` (`plan.intro`, new server id), and aside
`div.plan-header-aside` = `#plan-save-indicator` (unchanged, `phx-update="ignore"`) +
`dl#plan-summary.inline-stats` with two `div.inline-stat` (`dt` label 13 tertiary, `dd` value
display 600 24 tabular, `dd#week-total` and `dd#study-days` with `phx-update="ignore"`, filled by
the board) + `a#practice-today.primary-button` (`navigate={~p"/practice"}`). The aside wraps
under the title when width runs out (`flex-wrap`, baseline alignment). No "My plans" link.

**Rationale**: 02 § 7, § 10 inline stat; `dl/dt/dd` pairs each label with its value for screen
readers. Keeping ids `#week-total`/`#study-days`/`#practice-today` keeps 005 anchors.

## R-14 — Loading, failure, offline and pending states

**Decision**: The board's `LoadState` skeleton switches from `listSkeleton(7)` to two
`cardSkeleton()`s (week + editor) after 300 ms (012 rule unchanged); failure keeps
`loadFailed("plan", …)` with "Tentar de novo". The offline banner (`offline.text.plan`) and
`SaveIndicator` are unchanged. Pending blocks/days keep `data-pending` and the
" · ainda não salvo" meta; only the CSS changes (R-07).

## R-15 — Day names

**Decision**: The client and server `plan.day.*` pt_BR values are revalued to the design catalog
(`day.mon` … "Segunda", "Terça", "Quarta", "Quinta", "Sexta", "Sábado", "Domingo"); en values are
already the design's. Practice screen expectations that read "Segunda-feira" are updated.

**Rationale**: Design copy wins (014 precedent, R-15 there); "Segunda-feira" in display 600/16
does not fit a 920/7 ≈ 115-pt column minus padding, and the design's "Toque para adicionar em
**Sexta**" uses the short form.

**Alternatives rejected**: New plan-only day keys (two names for the same day in one app); short
three-letter names (`day.short.*`, the spec scenarios use full names "Wednesday").

## R-16 — Catalog changes

**Decision**: Existing ids are kept and revalued with design copy; only missing strings get new
ids (snake-cased design keys). Full table in [contracts/catalog-keys.md](./contracts/catalog-keys.md).
Every id the Plan screen renders gets an `en` msgstr; the client JSON catalogs stay key-identical.
Obsolete client keys (`plan.minutes`, `plan.hours`, `plan.hours_minutes`, `plan.study_days`,
`plan.today`, `plan.block.select`) are removed once nothing references them, and the 012
`catalog.test.ts` key-parity test keeps both locales in step. The two design JSON files gain the
new keys that do not exist there (`plan.library.itemMeta`, `plan.block.meta`,
`plan.block.unitMinutes`, `plan.block.unitBpm`) in both languages.

## R-17 — Styles

**Decision**: A new `/* @tokens-only begin plan-screen */ … end plan-screen */` block in
`assets/css/app.css` (tokens only, no literals except the 920/260/560 layout lengths, which go in
the existing non-token layout section next to the 014 literals) replaces the legacy `.plan-*`
rules and the plan selectors in `interaction-states`; pending rules move into the new block.
`stylesheet_tokens_test.exs`/`design_tokens_test.exs` already scan every `@tokens-only` block.
Reduced motion: transitions sit behind the existing global `prefers-reduced-motion` reset.

## R-18 — Tests

**Decision**:
- **Vitest**: `plan_model.test.ts` (`formatDuration` 0/45/59/60/65/245; practice days;
  unchanged move rules); new `plan_render.test.ts` (day header two lines, "· hoje" only on
  today, `aria-pressed` on the selected day with and without a block, rest day "Descanso"/"0 min",
  block three lines and full text content for a 60-char name, editor order of actions and
  steppers, empty prompt); `plan_board.test.ts` updated (stepper press commits a change,
  disabled at 5/120/40/240, independent tempos, focus after remove, library add selects new block);
  new `stepper.test.ts` (moved `stepValue` cases + `renderStepper` markup); `plan_library.test.ts`
  (add-to line with `<strong>`, item labels); `catalog.test.ts` parity.
- **ExUnit**: `plan_live_test.exs` (header subtitle, stats labels, practice-today inside the
  header aside, library chips `aria-pressed` + `library_category` event, item meta, create
  button, no-results copy, no "My plans"); `catalog_test.exs` en coverage for plan ids;
  `catalog_coverage_test.exs`.
- **Playwright** (Chromium 1.65.2): update `plan-*.spec.ts`, `templates-plan.spec.ts` and
  practice specs that read day names; new `plan-screen.spec.ts` covering US1 AS1–AS8 (header,
  "· hoje", rest, initial selection, zero shift via bounding boxes, widths 320/375/768/1024/1440/
  1920 with `scrollWidth <= innerWidth` and week card scrolling below 920, clamp ≤ 2 line boxes at
  1440 with full accessible name), US2 AS1–AS5 and US3 AS1–AS8; `plan-a11y.spec.ts` axe in both
  themes at 320 and 1440 plus keyboard-only flow with steppers.
- **Manual pre-merge** (not tasks): visual comparison with `screens/plan.png` in both themes and a
  screen-reader pass (VoiceOver/NVDA) over day headers, blocks, steppers and actions.

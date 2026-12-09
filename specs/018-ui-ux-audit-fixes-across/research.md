# Research: UI/UX Audit Fixes (018)

Phase 0 of [plan.md](./plan.md). The Technical Context has no open unknowns: the
stack is fixed by the constitution and by features 001–017, and the spec's Clarifications fix
every behavioral choice. The research below maps each of the 30 audit findings to its root
cause in the current code and records the technical decision. Line numbers refer to the tree at
commit `1f9c51d` and are approximate guides for the implementer, not contracts.

## 0. Starting point (facts from the code)

- **Buttons.** The shared pill rule is in the `@tokens-only` block `shared-components` of
  `assets/css/app.css` (≈ 3041–3166). It covers `.primary-button, .practice-primary,
  .action-link, .secondary-button, .practice-button, .outline-button, .block-action,
  .block-action-danger, .google-button`. Only `.primary-button, .practice-primary, .action-link`
  get `padding` (≈ 3064). None sets `white-space`. A global rule `a, button { min-height: 44px;
  min-width: 44px; display: inline-flex }` (≈ 98–104) gives every link, inline links included,
  a 44 px minimum block size. `.button-compact` (≈ 1781) is used by the plan block panel.
- **Stylesheet guard.** `test/guitar_ritual_web/stylesheet_tokens_test.exs` forbids colour
  literals everywhere and raw `px/rem/em/ms/s` inside `@tokens-only` blocks. The only exceptions
  are `(max-width: 480px)` and `transition-duration: 0s`. Literal lengths and breakpoints live
  outside those blocks, in commented blocks, as the plan, practice, sign-in and landing screens do.
- **Account menu** (`components/account_menu.ex`). This is a `Phoenix.LiveView.JS` disclosure
  with click-away and Escape. It sets no body scroll lock and uses no `scrollbar-gutter`. The
  trigger's accessible name is `account.menu.open` = "Menu da conta de %{name}". The avatar
  (`shell_components.ex` `avatar/1`) renders `<img>` when `photo_url` is set and a person-icon
  placeholder otherwise, with no load-error fallback. The e2e persona's picture
  `https://example.test/ana.png` never resolves, so every e2e run shows the broken image.
- **App header** (`Layouts.frame/1`, `.top-bar-inner` flex-wrap). There is no header breakpoint
  apart from the container padding at 480 px.
- **Plan board** is rendered entirely by TypeScript (`assets/js/plan/render.ts`, `board.ts`)
  inside `#plan-board[phx-update=ignore]`. Block cards, the block panel actions, the metronome
  toggle and the duration strings all come from TS and the JSON catalogs
  (`assets/js/i18n/locales/{pt-BR,en}.json`, which must keep identical key sets:
  `assets/test/catalog.test.ts`).
- **Clip player** is built by `assets/js/clip_player/view.ts` in `layout: "design"` for both
  practice (`practice-player`) and editor (`clip-preview-player`). The design-system rules exist
  only as `#clip-preview-player-*` id rules. Practice therefore falls back to generic
  `.clip-player-controls button, a` rules with `border: 2px; border-radius: 4px` (≈ 2982). Those
  rules also outrank `.chip`/`.secondary-button` in the editor.
- **Practice status.** `blockStatus()` (`practice/session.ts` ≈ 147) returns `in_progress` for
  the focused block, whatever the timer state.
- **Duration.** `formatDuration` (`plan/model.ts` ≈ 124) uses `plan.duration.hours` =
  `"{hours}h {minutes}"`. There is no Elixir formatter.
- **Gettext.** `scripts/check.sh` runs `mix gettext.extract --check-up-to-date`.
  `catalog_coverage_test.exs` renders screens in locale `xx` and requires every visible text,
  `aria-label`, `title`, `alt` and `placeholder` to be a key. `catalog_test.exs` pins some
  landing values.

## Decisions

### R-01 Button label inset and no-wrap (FR-001, FR-002; findings 1)

- **Decision.** In the `shared-components` block, give `.secondary-button, .practice-button,
  .outline-button, .block-action, .block-action-danger` `padding: var(--gr-space-5)
  var(--gr-space-8)` (10 px / 16 px), the same block padding as `.primary-button`. Give the
  whole shared group `white-space: nowrap`. `.button-compact` keeps `padding-inline:
  var(--gr-space-6)` (12 px). With the 1 px border the label inset is ≥ 13 px. The legacy
  `.block-action` (`padding: .5rem 1rem; min-inline-size: 44px`, ≈ 1999) and `.practice-button`
  (`padding-inline: 1rem`, ≈ 2773) rules are removed, so only one definition wins. The
  exercises-row "Editar"/"Excluir" pills use the compact inline padding (`space-6`) with
  `min-block-size` 44 px kept, so they are sized by label and padding and are no longer circles.
- **Rationale.** This is the smallest change that fixes every variant in one place, and it reuses
  the existing tokens (constitution V; spec assumption "existing tokens reused").
- **Alternatives.** Per-screen padding overrides were rejected because the issue measured the
  defect on 5 screens and the next new button would regress. `min-inline-size` sizing was
  rejected because it is what produced the near-circles.

### R-02 Filter chips must not overflow (FR-002; finding 1 "chips scrollWidth +4")

- **Decision.** `.chip-compact` keeps a 44 px border box (`min-block-size:
  var(--gr-size-target-min)`). It draws its 36 px visual pill on an inner `::before` layer
  (`position: absolute; inset-block: var(--gr-space-2); inset-inline: 0; z-index: -1` with
  `isolation: isolate` on the chip), which carries the border and background. The chip's own
  border and background become transparent. The current `::before` with negative insets
  (≈ 1663) is removed. It is the source of the extra 4 px of scrollable overflow.
- **Rationale.** The hit area stays 44 px (constitution V), the look stays 36 px, and
  `scrollWidth ≤ clientWidth` holds because nothing extends outside the border box.
  `e2e/support/targets.ts` measures the border box, which is now 44 px.
- **Alternatives.** `overflow: clip` on the chip was rejected: it hides the overflow but would
  also clip the focus ring. A plain 44 px tall chip was rejected because it changes the library
  density designed in 015.

### R-03 Destructive styling and editor placement (FR-003; finding 2)

- **Decision.** `two_press_delete_button/1` gets the class `block-action-danger` in addition to
  `delete-button`, replacing `outline-button`. This covers the list "Excluir", its armed state
  "Confirmar exclusão", and the editor `#delete-exercise`. Plan `#block-remove` changes from
  `outline-button` to `block-action-danger`. In the editor `.form-actions`, the delete button
  gets `margin-inline-start: auto` (pushed to inline-end). Because `.form-actions` already has a
  ≥ 24 px column gap (`space-10`), the distance to "Salvar exercício" is ≥ 24 px. The
  two-press confirmation is unchanged (`two_press_delete.ts`).
- **Alternatives.** A separate "danger zone" section was rejected (spec Clarifications). A new
  `.danger-button` class was rejected because `.block-action-danger` already exists.

### R-04 Clip player on the design system (FR-004, FR-005, FR-006; findings 3–5)

- **Decision.**
  1. Move every `#clip-preview-player-*` design rule to class selectors under
     `.clip-player-design` so that practice and editor share them. Delete the legacy generic
     `.clip-player-controls button/a` and `.clip-player-video button` rules (2 px border, 4 px
     radius). Both views use `layout: "design"`, so nothing relies on them.
  2. Restart gets `outline-button button-compact`. Loop becomes `outline-button button-compact`
     with `aria-pressed` (the accent state comes from the segmented/pressed rule), not `.chip`.
  3. Speeds become a segmented control: `div.segmented[role=group]` containing
     `button.segmented-option[aria-pressed]`. The ids `{p}-speed-{rate}` and `aria-disabled`
     handling are unchanged. Selected means accent fill (`--gr-color-accent-default` background,
     `--gr-color-text-on-accent` text), semibold weight, and a filled versus outlined segment
     (non-colour cue).
  4. "Abrir no YouTube" (`{p}-open`) gets class `external-link`, a new plain text-link rule
     (inline, underlined, no border) with `<span class="hero-arrow-top-right-on-square">`
     (16 px, `aria-hidden`). The existing sr-only hint `clip_player.open_new_tab_hint` stays, so
     the accessible name already says it opens a new tab.
  5. "Tocar" (`.clip-media-button`) sets explicit `background: var(--gr-color-bg-raised)` and
     `color: var(--gr-color-text-primary)` in both themes, so it no longer inherits
     `currentColor` from the dark media area. That pair is ≥ 4.5:1 in both themes (already
     verified by `design_tokens_test` contrast pairs).
  6. Time labels (`.clip-player-bar > span`) get `white-space: nowrap`, the body font,
     `font-variant-numeric: tabular-nums` and `min-inline-size: 5ch` (room for `mm:ss`). `ch`
     is not a forbidden raw unit.
  7. Loading overlap: the generic rule `.clip-player-video > p` centres *every* `p` in the video,
     including the title `p`. That is the root cause of finding 5. The overlay rule is narrowed
     to a new class `clip-player-loading` on `{p}-loading` and to the failure box. The title
     keeps its top-start position from the design rule.
- **Rationale.** Changes are presentation only, and the timing code (`controller.ts`,
  `youtube_adapter.ts`) is untouched (constitution III). Every id the e2e and Vitest suites use
  is kept.
- **Alternatives.** Hiding the title while loading was rejected: it treats the symptom, and the
  title is useful context. Keeping the speed buttons as pills with `::after` (the editor-only
  trick) was rejected because the spec asks for a segmented group.

### R-05 Avatar with initials fallback (FR-007; finding 6)

- **Decision.**
  1. Add a pure `ShellComponents.initials/1`. It trims the name, splits it on Unicode
     whitespace, takes the first grapheme of the first and last word, and upcases them. It
     returns one letter for one word and `nil` for a blank name.
  2. `avatar/1` renders a wrapper `span.avatar-frame` (`id="#{id}-frame"`,
     `phx-hook="AvatarFallback"`, `phx-update="ignore"`). The wrapper contains the `<img>` when
     `photo_url` is set, plus a sibling `span.avatar.avatar-initials[aria-hidden=true]` with the
     initials, which starts `hidden` when there is a photo. With no photo and a non-blank name,
     the initials are shown directly from the server. With a blank name, the existing person
     icon is shown.
  3. An external hook `assets/js/avatar.ts` (`AvatarFallback`), registered in `app.ts`. On
     `error`, or on mount when the image is `complete && naturalWidth === 0` (the error already
     fired before the hook mounted), it sets `img.hidden = true` and removes `hidden` from the
     initials.
  4. Initials are plain text (constitution IV), same size and shape as the photo
     (`--avatar-size`). They are `aria-hidden` because the trigger's accessible name already
     contains the user's name.
  5. The "stray divider" is not a separator element. No `hr` or `role=separator` exists in the
     trigger or panel. It is the broken-image frame and alt rendering beside the name. Hiding the
     failed `<img>` removes it in every image state. A Playwright check asserts that there is no
     visible `img` with `naturalWidth === 0` and no separator inside `#account-menu`.
- **Rationale.** The server decides the initials, so tests stay deterministic. The client only
  reacts to a network failure, which the server cannot see. `phx-update="ignore"` keeps the
  client's swap across LiveView patches.
- **Alternatives.** An inline `onerror` attribute was rejected: it is forbidden by the project
  rules (no inline script) and by CSP style. A server-side HEAD check of the photo URL was
  rejected: it adds a request per render and still cannot see the browser's failure. A colocated
  hook was rejected in favour of an external module so it gets a Vitest file like the other
  hooks.

### R-06 Empty live regions (FR-008; finding 7)

- **Decision.** `:empty` never matches because the `cond`/`if` blocks inside `#exercise-alert`
  and `#exercise-status` leave whitespace text nodes. Two changes:
  1. Replace `:empty` with `:not(:has(*))`. Both regions only ever show element children.
     Under it set `padding: 0; border: 0; background: none; min-block-size: 0; block-size: 0;
     margin: 0; overflow: hidden`. `display: none` is not used because some screen readers drop
     live regions toggled from `display: none`.
  2. The regions stay in the DOM with their roles.
  The same rule covers `#plan-alert` and `#clip-status`, which share the classes.
- **Alternatives.** Rewriting the HEEx to emit no whitespace was rejected as fragile under
  `mix format`. `display: none` was rejected because announcements become unreliable.

### R-07 Mobile header (FR-009; finding 9)

- **Decision.** Add an `@media (max-width: 639.98px)` block outside the tokens blocks (same
  precedent as sign-in). In it:
  - `.top-bar-inner` becomes a 2-row grid: areas `"brand account"` / `"nav nav"`.
  - `#main-nav .main-nav-list` becomes `flex-wrap: nowrap; overflow-x: auto`.
  - `.account-menu-name` and `.account-menu-chevron` are hidden visually. The trigger keeps its
    `aria-label` ("Menu da conta de {name}").
  - `.account-menu-trigger` padding shrinks to an avatar-only 44 × 44 target.
  - The panel's inline-end anchoring is unchanged.
  No bottom tab bar. Playwright asserts header height ≤ 120 px at 390 px on `/plan`,
  `/practice` and `/exercises`.
- **Alternatives.** A hamburger menu or a bottom tab bar was rejected (spec Clarifications; not
  designed).

### R-08 Plan: week first below 900 px, scroll to today (FR-010; finding 10)

- **Decision.**
  1. Move `#plan-main` before `<.library_panel>` in the DOM of `plan_live.ex`.
  2. Replace the flex-basis wrap of `.plan-layout` with an explicit layout. Below 900 px it is a
     single column in DOM order (week, then library). At `@media (min-width: 900px)` (outside
     the tokens block) it becomes a two-column grid with `grid-template-areas: "library main"`,
     so the desktop picture is unchanged.
  3. On the first render after the snapshot, `board.ts` scrolls `#plan-week-card` horizontally
     so that today's `section.plan-day` (the one whose `#day-N-select` has
     `aria-current="date"`) is in view. It uses
     `card.scrollTo({left, behavior: reduced ? "instant" : "smooth"})`, never `scrollIntoView`,
     so the page never moves vertically. `reduced` is read from
     `matchMedia("(prefers-reduced-motion: reduce)")`. It runs once per mount.
- **Consequence.** Tests pinning library-first order must change:
  - `plan_live_test.exs` (≈ 94–104) becomes "week before library".
  - `e2e/tests/plan-screen.spec.ts` (≈ 51–60) asserts that the week is above the library at
    600 px.
  - `e2e/tests/plan-a11y.spec.ts` (≈ 127–146): the Tab order puts the week before
    `#library-q`.
- **Rationale.** The spec requires DOM *and* visual order below 900 px. A single DOM order
  avoids the WCAG 2.4.3 mismatch that a CSS `order` swap would create on phones, the main use
  case. On desktop the library sits in the left column but comes after the week in focus order.
  That order is still meaningful: the primary task first, then the tool to add to it.
- **Alternatives.** Keeping library-first in the DOM and swapping it with CSS `order` below
  900 px was rejected: it violates the spec's DOM-order clause and gives a focus order that
  does not match the visual order. A drawer was rejected (spec). `scrollIntoView` was rejected
  because it can scroll the page vertically.

### R-09 Plan block cards: no mid-word breaks (FR-011; finding 8)

- **Decision.**
  1. `.plan-block-name` overrides the inherited global `overflow-wrap: anywhere` with
     `overflow-wrap: normal; word-break: normal; hyphens: manual`. It keeps the 2-line clamp
     (`-webkit-line-clamp: 2; line-clamp: 2; overflow: hidden`) and adds
     `text-overflow: ellipsis`. In Chromium's LayoutNG, line-clamp is implemented on the block
     flow, so a single overlong word overflows its line box and is cut with the ellipsis; it is
     not split.
  2. The label `span` inside `.plan-block-category` gets `min-inline-size: 0; white-space:
     nowrap; overflow: hidden; text-overflow: ellipsis`. The marker dot stays.
  3. The card's accessible name still comes from its text content, which holds the full
     category word. No `aria-label` is added (`plan_render.test.ts` asserts it is absent).
- **Alternatives.** `hyphens: auto` was rejected (spec Clarifications: no hyphenation). Hiding
  the category label was rejected under constitution V (colour alone). A horizontal scroll with
  160 px minimum columns was rejected because the week already scrolls below 920 px and the spec
  chose clamping.

### R-10 Tool toggle state (FR-018; finding 19)

- **Decision.** `metronomeButton()` renders `button#block-metronome.chip.tool-toggle` with a
  leading `span.hero-check.tool-toggle-check[aria-hidden=true]`. The CSS shows the check and the
  accent fill (`--gr-color-accent-default` / `--gr-color-text-on-accent`) only under
  `[aria-pressed="true"]`. The off state is outlined with no check. `aria-pressed` handling in
  `board.ts` is unchanged. The Heroicons class is picked up because `@source "../js"` already
  scans `assets/js`.
- **Alternatives.** A switch role was rejected: `aria-pressed` is already announced and tested.

### R-11 Block panel actions: icon buttons + "Mais ações" disclosure (FR-019; finding 20)

- **Decision** (`render.ts` `actions()`, `board.ts`):
  1. The move actions become `button.icon-button.block-icon-action`, 44 × 44. They keep
     `id`, `data-action` and `aria-describedby` (`-reason` spans unchanged). Each has
     `aria-label` = the existing catalog text, `title` = the same text, and a Heroicon:
     `hero-arrow-up`, `hero-arrow-down`, `hero-chevron-left` and `hero-chevron-right`.
  2. Then `button#block-more.outline-button.button-compact` with `aria-expanded="false"`,
     `aria-controls="block-more-menu"`, the text `plan.block.more_actions` ("Mais ações") and a
     `hero-ellipsis-horizontal` icon. It is followed by `div#block-more-menu.block-more-menu
     [hidden]` containing `button#block-duplicate` (unchanged id and `data-action`).
  3. Then `button#block-remove.block-action-danger.button-compact` outside the menu.
  4. The disclosure is handled in `board.ts`:
     - Clicking the trigger toggles `hidden` and `aria-expanded`.
     - Escape inside the panel closes the menu and focuses the trigger.
     - `pointerdown` outside `#block-more-menu`/`#block-more` closes it without moving focus.
     - Choosing Duplicate closes it and keeps the existing focus-to-new-block behaviour.
     - Every re-render resets it to closed.
  5. No `role="menu"`: this is the disclosure pattern the spec names, like the account menu.
     The account menu uses `Phoenix.LiveView.JS`, which cannot be used inside the
     `phx-update="ignore"` board.
- **Consequence.** These tests must be updated:
  - `plan_render.test.ts` (≈ 150–164): children are `block-move-up`, `block-move-down`,
    `block-move-prev-day`, `block-move-next-day`, `block-more`, `block-remove`; `#block-duplicate`
    is inside `#block-more-menu`; `#block-remove` has `block-action-danger`.
  - `e2e/tests/plan-reorder.spec.ts` and `e2e/tests/plan-limits.spec.ts` must open `#block-more`
    before `#block-duplicate`.
- **Alternatives.** A native `<details>` was rejected: it gives no Escape/outside-click
  behaviour without script and nests awkwardly in the action group. `role="menu"` was rejected
  because it needs roving focus that the spec does not ask for.

### R-12 Practice: "Próximo" status and tools copy (FR-020; findings 21, 22)

- **Decision.**
  1. Add the pure `displayStatus(status, {running, remainingMs, durationMs})` in
     `practice/session.ts`. It returns `"up_next"` when `status === "in_progress" && !running
     && remainingMs >= durationMs`, and `status` otherwise.
  2. `engine.ts` `listItems` passes the timer facts it already holds (`this.timer?.running`,
     the entry's `remainingMs`, `durationMs(block)`).
  3. `renderBlockItem` uses `t(\`practice.state.${display}\`)` for the meta text.
     `data-status` stays the fact status (`in_progress`), so the offline queue, facts and
     existing selectors do not change.
  4. Add the key `practice.state.up_next` = "Próximo" / "Up next".
  5. After "Reiniciar cronômetro" the timer is stopped and full, so it reads "Próximo" again
     without extra code.
  6. Tools copy: when a block has no tools but has clips, render a new key
     `practice.tools.none_with_video` = "Os vídeos vêm do exercício. Ferramentas do plano, como
     o metrônomo, não estão ligadas neste bloco — vincule-as {link}." (EN equivalent). It uses
     the same `{link}` split. `practice.tools.none` stays for blocks without clips. The engine
     already knows the block's clips (`material.ts`).
- **Consequence.** Update `practice_engine.test.ts` (≈ 99: fresh focused block → "Próximo") and
  `e2e/tests/practice-screen.spec.ts` (≈ 88: "10 min · Próximo"). Add Vitest cases for
  `displayStatus` and for start → "Em andamento" → restart → "Próximo".
- **Rationale.** Display only. No fact, timer or queue code path changes (constitution I, III).

### R-13 Duration format and numeral font (FR-021; findings 23, 24)

- **Decision.**
  1. Change the catalog value `plan.duration.hours` to `"{hours}h {minutes}min"` in both
     locales. `formatDuration` already zero-pads the minutes. Update the strings asserted in
     `plan_model.test.ts`, `plan_board.test.ts`, `plan-screen.spec.ts` and `plan-block.spec.ts`
     ("4h 05" → "4h 05min", and so on).
  2. `.gr-numeral` switches to `font-family: var(--gr-font-family-body)` with `tabular-nums`.
  3. The few large numbers that are meant to use the display font keep it through their own id
     rules, which already set the display font: `#practice-timer`, `.metronome-bpm`,
     `.landing-fact-value`, `.landing-demo-timer`. `.metronome-bpm` is the large bpm readout
     next to the timer. The spec names only the timer, but the bpm readout is a large display
     value, not a small numeral, and it keeps the display font; it is recorded as an assumption
     in plan.md.
  4. The stepper inputs (`.exercise-form .stepper-input`, `.block-steppers .stepper-input`) and
     `#clip-preview-player-length` switch to the body font.
- **Alternatives.** Changing each numeral's markup to a new class was rejected because it
  touches 12 call sites for the same effect as one rule change.

### R-14 Account menu: no shift, segmented theme switch (FR-014, FR-022; findings 14, 25)

- **Decision.** Add `html { scrollbar-gutter: stable; }` in the base tokens block (no units).
  The panel is absolutely positioned and can make the page taller, which toggles the scrollbar.
  A stable gutter removes the 8 px shift on pages with and without a scrollbar. The theme
  options get the shared `.segmented` / `.segmented-option` classes from R-04, in addition to
  `theme-option` so that `theme.ts` selectors still work. `aria-pressed` is unchanged. The
  rectangular `.theme-option` radius and border rules are removed.
- **Alternatives.** Measuring and compensating the scrollbar in JS was rejected as more code
  for the same result.

### R-15 Landing fixes (FR-015, FR-017; findings 15, 17, 26, 27)

- **Hero whitespace.** `hero_title/1` renders the parts with a one-line `:for` over a private
  `title_part/1` component: `<.title_part :for={p <- @parts} part={p} />`. `~H` trims the
  leading and trailing whitespace of each component template, so no text node is inserted
  between the gradient span and ", um bloco por vez." An ExUnit test asserts that the h1 text
  contains "ritual," with no space before the comma. `PageHTML.agreement/1` (sign-in) gets the
  same treatment for "privacidade.".
- **Bento.** At `@media (min-width: 900px)`, `.landing-cards` becomes `grid-template-columns:
  repeat(3, 1fr)` with `#landing-card-plan` at `grid-column: span 2; grid-row: span 2`.
  The clarification asks for a 3-column grid with the plan card spanning 2 rows, the other
  cards filling the remaining cells. With three cards, a plan card one column wide would leave
  two empty cells in row 2, so it spans 2 columns × 2 rows. The tools and video cards stack in
  the third column, so no row holds a single card and no card has an empty area. Below 900 px it
  stays a single column.
- **Facts.** Remove the `install` and `languages` facts and add `days`:
  `landing.facts.days.value` = "7", `landing.facts.days.label` = "dias no plano da semana" /
  "days in the weekly plan". Update `landing_catalog.ex`, `landing_test.exs` (values
  `["R$ 0", "3", "7"]`, count 3), `catalog_test.exs` (interim values), and
  `e2e/tests/landing.spec.ts` (count 3). Delete the obsolete msgids with `mix gettext.extract
  --merge`.
- **FAQ.** Add `p.landing-eyebrow` with the new `landing.faq.eyebrow` ("Perguntas" /
  "Questions"). Drop the 880 px `.landing-faq-inner` width cap so the section uses the standard
  1240 px container. Add `font-size: var(--gr-font-size-body-large)` and a 16 px box
  (`--gr-space-8`) to `summary::after`, so the `+`/`−` glyph is about 16 px.
- **Alternatives.** Putting the three cards in one row was rejected: the spec fixed the 2-row
  span.

### R-16 Inline text links keep 44 px without growing the line (FR-017; finding 18)

- **Decision.** Add a `.inline-link` class with `display: inline; min-height: 0; min-width: 0;
  padding-block: calc((var(--gr-size-target-min) - 1lh) / 2)`. Vertical padding on a
  non-replaced inline box does not change the line box height, but it is part of the hit area
  and of `getClientRects()`, so `expectTargetsLargeEnough` still measures ≥ 44 px (constitution
  V holds). Apply it to `#terms-link`, `#privacy-link` and `#practice-tools-plan-link`. The
  `#sign-in-agreement a` inline-block rule (≈ 3698) is removed.
- **Alternatives.** Changing the global `a, button` rule was rejected because it would regress
  every nav and button link. An exemption from the 44 px rule (WCAG 2.5.8 "inline") was rejected
  because constitution V has no such exemption.

### R-17 Sign-in header (FR-023; finding 28)

- **Decision.**
  1. `Layouts.public/1` gets an attr `home_link` (default `false`). When it is `true`,
     `public_chrome` renders `<.brand_lockup mode={:link} href={~p"/"} aria_label=…>` with
     `aria-label={gettext("brand.home_link")}` ("Guitar Ritual — página inicial" / "Guitar
     Ritual — home page"). `brand_lockup/1` gets an optional `aria_label` attr. Only
     `sign_in.html.heex` passes `home_link`.
  2. Its header container gets a modifier class `top-bar-inner-public-wide`, which caps it at
     the landing width. The literal `--public-bar-max: 1240px` lives outside the tokens block.
     The padding is the same as `.gr-container`'s `--gr-space-12` / 480 px rule, so the logo
     edge matches the landing header within 1 px at 1440 px.
  3. No `landing*` class is used on sign-in, because `public_pages_test.exs` forbids
     `[class*='landing']`.
- **Consequence.** These tests must change for the sign-in page only:
  - `page_controller_test.exs` (≈ 69–71: no `#top-bar a`)
  - `e2e/tests/sign-in-screen.spec.ts` (≈ 10–12)
  - `e2e/tests/shell.spec.ts` (≈ 88–92: "sign-in lockup is plain text")
  Both e2e specs become "lockup links to `/` with an accessible name". Terms, privacy, offline
  and the popup outcome page keep the text lockup.

### R-18 Static pages rhythm and legal copy (FR-016, FR-024; findings 16, 29)

- **Decision.** `.prose-page` becomes `display: flex; flex-direction: column; gap:
  var(--gr-space-6)`. Its `p` children get `max-inline-size: 65ch`. Update the values of
  `terms.body` and `privacy.body` in pt_BR and en. The new pt_BR value for `privacy.body` is:
  "Enquanto o produto estiver em construção, este texto é provisório. Ao entrar com o Google,
  guardamos apenas seu nome, e-mail e foto de perfil. Seu e-mail não é mostrado a outras
  pessoas. O áudio da prática nunca sai do seu dispositivo." `terms.body` gets an equivalent
  value keeping its first sentence. The full values are in
  [contracts/catalog-keys.md](./contracts/catalog-keys.md). The msgids stay the same, so no
  template change is needed.

### R-19 Exercises list and editor (FR-012, FR-013, FR-025; findings 11, 12, 13, 30)

- **Category picker.** The chips are `label.chip.category-option` inside
  `fieldset#exercise-category.field`. The `.exercise-form .field` column-flex rule competes with
  the `#exercise-category` row rule, and the chips stretch. Pin `#exercise-category {
  flex-direction: row; align-items: flex-start }` and `#exercise-category .category-option {
  flex: none; inline-size: auto }`. Playwright asserts that every chip is narrower than half of
  the fieldset and that the chips wrap.
- **Stepper unit.** Change `exercise.unit.minutes` to "min" (pt_BR and en). Add
  `white-space: nowrap` on `.stepper-unit`.
- **Filters.**
  - `.exercise-filter { align-items: flex-start; margin-block-end: 0 }`.
  - The search input is wrapped in `div.search-field` with
    `<.icon name="hero-magnifying-glass" class="search-field-icon" />` (decorative,
    `aria-hidden` via `<.icon>`). The input gets `padding-inline-start` and
    `placeholder={gettext("exercises.search.placeholder")}` = "Nome do exercício" / "Exercise
    name".
  - The filter form and `#exercises-count` are grouped in `div#exercise-toolbar.exercise-toolbar`
    (gap `--gr-space-6`), so the page's 28 px child gap no longer separates them.
- **Editor.**
  - Remove the `#exercise_instructions_hint` paragraph and its `aria-describedby`. The single
    label "Instruções" remains, and the msgid `exercise.field.instructions_hint` becomes
    obsolete.
  - Render `#clip-preview-selector` only when there are ≥ 2 clips (`clip_preview.ts`). With one
    clip the clip card already names it.
  - In `clip_field/1`, move the hint `p` after the input. `.clip-fields` becomes
    `align-items: flex-start`, so the four inputs share one top line.
  - Cap `#clip-preview .clip-player` at `max-inline-size: var(--exercise-preview-max-inline)`
    (480 px, declared in the `:root { --exercise-* }` block, which
    `stylesheet_tokens_test.exs` requires before the exercise-screens block). The video stays
    16:9.
- **Alternatives.** Collapsing the preview was rejected (spec).

### R-20 Testing strategy (FR-027)

- **New Playwright specs.**
  - `e2e/tests/audit-label-inset.spec.ts`: covers 1440 and 390 px × dark and light for `/`,
    `/sign-in`, `/plan` (with a selected block), `/practice`, `/exercises`, the editor and the
    account menu open. For every visible `button` and button-styled `a`
    (`.primary-button, .secondary-button, .outline-button, .practice-button, .block-action,
    .block-action-danger, .action-link, .chip, .segmented-option`) with a non-sr-only text
    node, it measures text rects with `Range.getClientRects()` against
    `getBoundingClientRect()` and asserts left and right inset ≥ 12 px and a single line.
    Icon-only buttons are skipped. It also asserts header height ≤ 120 px at 390 px.
  - `e2e/tests/audit-fixes.spec.ts`: account menu 0 px shift; broken avatar shows initials (the
    e2e persona's picture never resolves); clip time labels on one line; loading and title boxes
    not intersecting; plan week before library at 390 px with today's column inside the
    scroller viewport and `window.scrollY` unchanged; filter chips with
    `scrollWidth ≤ clientWidth`; the editor preview width ≤ 480 px.
- **Helper.** `e2e/support/inset.ts` holds the measurement function.
- **ExUnit.** `initials/1`; avatar markup (initials span, hook, frame); hero and agreement text
  without stray spaces; facts 3; FAQ eyebrow; legal copy (no "nenhum dado pessoal"; mentions of
  name, e-mail and foto); sign-in lockup link; editor single instructions label; stepper "min";
  search placeholder; delete button class; week-before-library order.
- **Vitest.** `avatar.test.ts` (new); `displayStatus`; tools copy with video; `formatDuration`;
  block panel structure and disclosure behaviour; metronome check icon; clip view classes,
  segmented group, external link icon and loading class; clip preview selector hidden with one
  clip.
- **Manual.** The SC-004 visual walkthrough goes under `### Pre-merge manual verification`
  (constitution, Development Workflow).

### R-21 No new dependency

All changes use Phoenix, LiveView, Gettext, Heroicons (already vendored through the Tailwind
plugin), TypeScript, Vitest and Playwright as pinned. No Hex or npm package, no migration, no
new tool in `.autonomous.toml`.

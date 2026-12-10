# Research: Design System Conformance Fixes Across All Screens (019)

**Feature**: `019-design-system-conformance-fixes-across` (GitHub issue #39) | **Date**: 2026-12-10

**Inputs**:
- [spec.md](./spec.md) and its Clarifications, including operator answer Q1 (build `/plans`)
- constitution v1.4.0
- `docs/system-design/` (01–06, `strings.*.json`, `tokens.*`, `screens/source/*.dc.html`)
- a read-only survey of the code at commit `5cde00b`

Line numbers below refer to `assets/css/app.css` at that commit. They are starting points only;
implementation must re-locate rules by selector.

No question in the Technical Context stayed open (no `NEEDS CLARIFICATION`). Each decision
below has the format **Decision / Rationale / Alternatives considered**.

---

## Part A — Code facts that shaped the decisions

1. **Token enforcement already exists.** `test/guitar_ritual_web/stylesheet_tokens_test.exs` reads
   `/* @tokens-only begin NAME */ … /* @tokens-only end NAME */` pairs.
   - **Inside a pair:** no `px|rem|em|ms|s` unit is allowed. The test first strips
     `(max-width: 480px)`, `transition-duration: 0s` and `url(...)`.
   - **Whole file:** colour literals are banned, except `white 8%` and the Google
     `#ffffff|#1f1f1f|#747775`.
   - **Current pairs:** base, shell, public-pages, exercise-screens, plan-screen,
     practice-screen, shared-components, interaction-states, sign-in-screen, landing.
   - **The four blocks the issue names are outside every pair**, so nothing checks them today:
     - plan block editor leftovers, 2107–2286
     - legacy practice rules, 2791–3125
     - landing literal measures, 4548–4773
     - gallery, 4931–5201
   - **Also unchecked:** the plan-list sidebar block (4782–4929) and the clip player block
     (3127–3266).
2. **There is no token generator.** `assets/css/tokens.css` is a byte-identical copy of
   `docs/system-design/tokens.css`, enforced by `design_tokens_test.exs`. The file header says
   "generated from tokens.json and tokens.light.json". 010 research rejected a Mix generator.
   Adding a token therefore means editing four files in step:
   - `tokens.json`
   - `tokens.light.json`, for colours only
   - `docs/system-design/tokens.css`
   - `assets/css/tokens.css`
3. **Container geometry.** `.gr-container` is `max-inline-size: var(--gr-size-container)`
   (1360) with `box-sizing: border-box` and `padding-inline: var(--gr-space-12)`, so the content
   box is 1296 wide.
   - The design wants a 1360 content box, with the padding outside it.
   - Headless Chromium under Playwright hides scrollbars, so the viewport is 1440. The brand
     then sits at (1440 − 1360) / 2 + 32 = 72 today. In a desktop browser with a 15 px gutter it
     is about 65, as the issue reports.
4. **Why the week strip overflows at 1440.**
   - The plan screen is a 3-level grid: the 16rem plan sidebar, then the library (≥ 260), then
     the week card.
   - The week card's inner width is about 690 px against `.plan-week { min-inline-size: 920px }`,
     so the strip scrolls inside `.plan-week-card`.
5. **Selected-state drift.**
   - **Accent fills:**
     - `.tool-toggle[aria-pressed=true]` (2018)
     - `.segmented-option` / `.outline-button[aria-pressed=true]` (3425–3432)
   - **Partial treatments:**
     - `.plan-block-select[aria-pressed=true]` is border only (1699)
     - `.practice-tool-tab[aria-selected=true]` uses `text-primary` (2720)
     - `.plan-list-select[aria-current=page]` is underline plus bold (4833)
     - `.clip-pick[aria-current=true]` has no `text-on-selected` (2652)
   - **Dead rules:**
     - 2231–2233 (`.block-toggle[aria-pressed]` outline, overridden at 3528; the whole
       `.block-toggle` family is unreferenced in `lib/` and `assets/js/`)
     - 2542 (`.metronome-signature-option:has(> input:checked)`, overridden at 3517)
     - 2553 (`.metronome-mute[aria-checked]`, overridden at 3516)
6. **`.practice-button` is still in use**, so it is not dead.
   - JS references:
     - `assets/js/practice/engine.ts:958` (rest-day buttons) and `:1014` (`#practice-choose-day`)
     - `assets/js/practice/render.ts:318` (`metronome-step`), `:353` (`metronome-mute`) and
       `:434` (`tempo-entry-delete`)
   - E2E references: `e2e/support/inset.ts:9` and `e2e/tests/audit-label-inset.spec.ts:16`.
   - Its looks already come from the shared `.secondary-button` rules (3309).
7. **Plan management today.**
   - It all lives on `/plan` in `PlanLive`: the `plan_list/1` sidebar and the `plan_header/1`
     action row.
   - Delete goes through a `<dialog>` (`#plan-delete-dialog`), not the two-press button.
   - `Plans.list_plans/1` already sorts in the 010 order (active first, then `NameKey.normalize`,
     then `inserted_at`, then id). It returns no per-plan summary.
   - `Plans.totals/1` works on one snapshot.
   - Plans store `origin`, `source_title` and `source_author` (gallery copies have the author
     `"team"`).
   - `two_press_delete.ts` is hard-wired to the exercise events.
8. **Tests that pin the old shape.**
   - `plan_live_test.exs:138` refutes "Meus planos" and `a[href='/plans']`.
   - `landing_test.exs` pins 3 facts, 4 FAQ items and no `#plans`. Its forbidden-terms list
     includes "galeria" and "plano pronto".
   - `sign-in-screen.spec.ts` pins a centred layout of at most 1120 px.
   - `practice_material.test.ts` pins `.clip-pick-selected`.
   - `practice-midnight.spec.ts` and `practice-leave.spec.ts` pin the `#practice-day` date
     text.
   - The ten `e2e/tests/plans-*.spec.ts` specs, `e2e/support/plans.ts` and
     `plans_logging_test.exs` drive the sidebar selectors (`#plan-items`, `#plan-new`,
     `#plan-select-*`, `#plan-activate-*`, `#plan-rename`, `#plan-duplicate`, `#plan-delete*`).
9. **Icons.** Heroicons v2.2.0 is a dependency. The CSS plugin turns every literal `hero-*` class
   it finds in `lib/guitar_ritual_web` and `assets/js` into a mask icon. `play`, `plus`,
   `backward`, `forward`, `chevron-down` and `clock` all exist but are unused today, so they must
   appear as literal class strings.
10. **The red artifact on the practice video** is YouTube's own centred play button.
    - The cued embed uses `controls: 1` (`youtube_adapter.ts:30`).
    - It shows around and behind our centred 72 px `.clip-media-button` ("Tocar").
    - None of our CSS draws red there.

---

## Part B — Decisions

### R-01 Page container (FR-001, SC-001/002)

**Decision**: Keep `.gr-container` as the one container class, and change it so that the
padding sits outside the 1360 content box:
`max-inline-size: calc(var(--gr-size-container) + 2 * var(--gr-space-12))`, keeping
`padding-inline: var(--gr-space-12)` and `box-sizing: border-box`.
- At a 1440 viewport, the box is 1424, the brand sits at 8 + 32 = **40** and the content box is
  **1360**.
- The `≤ 480 px` padding override (`space-8`) is unchanged.
- The landing's `.landing-container` (cap 1240) and the sign-in `top-bar-inner-public-wide`
  (cap 1240) switch to the same rule, so `/` and `/sign-in` align too.
- The `/offline` top bar is unchanged (no brand measurement there).
- `.page-main` keeps `gap: space-11`.

**Rationale**: `04-patterns.md` §1.1 and spec Clarification "page container". A single
container rule fixes every signed-in screen at once.

**Alternatives considered**:
- An outer wrapper element per layout: more markup in five layouts, for the same result.
- Dropping the padding at ≥ 1424: breaks the 32 px gutter between 1360 and 1424.

### R-02 One selected treatment (FR-002/003, SC-003)

**Decision**: Put one shared rule in the `interaction-states` token block. Its selector list is:
- `.tool-toggle[aria-pressed="true"]`
- `.segmented-option[aria-pressed="true"]`
- `.outline-button[aria-pressed="true"]`
- `.plan-block-select[aria-pressed="true"]`
- `.practice-tool-tab[aria-selected="true"]`
- `.clip-pick[aria-current="true"]`
- the speed control's `.segmented-option`, through the same class

Its declarations are: `background: var(--gr-color-bg-selected)`,
`border-color: var(--gr-color-accent-default)`, `color: var(--gr-color-text-on-selected)`.
- Hover on a selected item moves to `bg.selected-on-raised`, per 04 §2.
- The conflicting accent-fill and partial rules at 2018, 3425–3432, 1699 and 2720 lose their
  background, colour and border declarations. Other declarations, such as the check icon on
  `.tool-toggle`, stay.
- **Dead rules deleted:** 2231–2233, 2542 and 2553. The whole unreferenced `.block-toggle`
  family also goes, because a grep of `lib/` and `assets/js/` finds no use.
  `e2e/tests/theme.spec.ts:35`, which only lists selectors, is updated.
- `.plan-list-select` disappears with the sidebar (R-13).
- The ARIA state stays the carrier of meaning (Principle V). `.tool-toggle` keeps its check icon
  and `.plan-block-select` keeps its 2 px emphasis border width.
- **Accent fill** stays only on `.primary-button`. A new ExUnit assertion parses `app.css`. It
  fails if any rule whose selector contains `[aria-pressed`, `[aria-selected`, `[aria-current` or
  `:checked` sets `background` to `--gr-color-accent-default`.

**Rationale**: `02-components.md` §2 and constitution VIII. One rule avoids the four-way drift
coming back.

**Alternatives considered**: Fixing each rule in place. That leaves seven copies to drift
again, and the test cannot tell which one wins.

### R-03 Raw values → tokens, and the CI check (FR-004, SC-004)

**Decision**: Enforce the cleaned blocks with the existing token test, and map every value with
one rule.

**Enforcement.** Wrap each cleaned block in new `@tokens-only` pairs, so the existing test
enforces them from now on:
- `plan-block-editor` (old 2107–2286)
- `practice-legacy` (2791–3125)
- `landing-layout` (4548–4773)
- `gallery` (4931–5201)
- `clip-player` (3127–3266), because it is touched by R-17
- `sign-in-provider`, the Google button rules and the sign-in layout rules (old 3958–3980):
  `#sign-in-layout` 1120 → `--gr-size-container-narrow`, the phone `#sign-in-headline` 28 px →
  `--gr-font-size-title` (nearest font-size token), and the 380 / 360 / 440 column widths →
  named measures

**Test change.** `stylesheet_tokens_test.exs` changes in three ways:
1. It strips every `@media … {` prelude, not only `(max-width: 480px)`. A media condition cannot
   read a custom property, so breakpoints are the one structural literal. This is documented in
   the test and in `01-foundations.md`.
2. It requires the new block names to exist.
3. It extends the colour exception list to the Google neutral values `#f2f2f2` and `#1f1f1f`
   (R-12) and drops `#ffffff` / `#747775` once they are gone.

**Mapping rule** (spec Clarification "How are raw values replaced"), applied in this order:
1. **Equal token:**
   - `0.875rem` → `--gr-font-size-body-small`; `13px` → `--gr-font-size-caption`;
     `1rem` / `16px` spacing → `--gr-space-8`; `0.5rem` → `--gr-space-4`;
     `0.25rem` → `--gr-space-2`; `0.75rem` → `--gr-space-6`; `1.5rem` → `--gr-space-10`;
     `28px` → `--gr-space-11`; `48px` → `--gr-space-13`
   - `4px` radius → `--gr-radius-xs`; `999px` → `--gr-radius-pill`
   - `56px` height → `--gr-size-button-hero`; `44px` → `--gr-size-target-min`
   - `1px` / `2px` borders → `--gr-border-width-default` / `-emphasis`
   - `150ms ease` / `0.15s ease` → `var(--gr-motion-duration-fast) var(--gr-motion-easing-standard)`
     (120 ms)
   - `0.06em` letter spacing → `--gr-font-letter-spacing-overline`
2. **Otherwise the nearest token in the same scale:**
   - 20 / 28 px radii → `--gr-radius-xl`
   - `1.25rem` font size → `--gr-font-size-h2`; `1.5rem` → `--gr-font-size-title`;
     `1.125rem` → `--gr-font-size-h3`
   - the decorative landing shadows → `--gr-shadow-overlay`
   - The issue's `clamp(48px, 9vw, 96px)` example is handled under *fluid display sizes* below.
3. **Fluid display sizes** keep their `vw` middle term and snap both bounds to font-size tokens:
   - hero title `clamp(40px, 6.2vw, 84px)` → `clamp(var(--gr-font-size-h1), 6.2vw, var(--gr-font-size-numeral))`
   - facts `clamp(48px, 9vw, 96px)` → `clamp(var(--gr-font-size-hero), 9vw, var(--gr-font-size-timer))`
   - section titles `clamp(30px, 4vw, 48px)` → `clamp(var(--gr-font-size-title), 4vw, var(--gr-font-size-hero))`
   - A `vw` term is not a raw `px|rem|em|ms|s` unit, so the check accepts it.
4. **Layout measures** (widths, grid minimums, icon boxes, offsets) are not in the
   font/radius/space/colour/motion scales that constitution VIII lists.
   - They become named custom properties in the commented "measures" block placed right before
     each token block. This follows the existing `--exercise-row-identity-basis: 240px`
     precedent, which the test already requires.
   - Each measure that equals a size token uses the token instead: 1120 →
     `--gr-size-container-narrow`, 640 → `--gr-size-text-measure`, 280 → `--gr-size-menu-width`,
     1240 → removed by R-01.
5. **New token** only when the screen source gives that exact value and no token is within one
   step. Only one qualifies: `size.button-provider = 52px` (R-12; see
   [data-model.md](./data-model.md) §1).
- **Raw `font-weight` numbers** in these blocks (500 / 600 / 700) map to the
  `--gr-font-weight-*` tokens. The unit check does not cover them; this is done for consistency.

**Rationale**: It reuses the mechanism the team already trusts. "CI-runnable" is satisfied by
`mix test`, which runs in `mix precommit` and `scripts/check.sh`. The order of the mapping rule
is exactly the spec's rule.

**Alternatives considered**:
- A separate Node/stylelint script: a new tool and a new config, duplicating the test.
- Fixed display sizes for the clamps (the spec's example): rejected for the hero title and
  section titles, because a fixed 72 px title overflows at 320 (FR-025). The clamp with token
  bounds removes every raw value while keeping fluid type. This is recorded as an assumption in
  plan.md.
- New tokens for 880 / 420 / 240 measures: they are single-screen layout measures, not scale
  values, and adding them to the design token set would bloat it. Keeping them as named
  measures is a Principle VIII violation, justified in plan.md Complexity Tracking.

### R-04 `.practice-button` (FR-005)

**Decision**: Migrate every reference and delete all `.practice-button` rules.

| Reference | New class |
|---|---|
| Rest-day buttons (`engine.ts:958`) | `secondary-button practice-rest-day` |
| `#practice-choose-day` (`engine.ts:1014`) | `secondary-button` |
| `metronome-step` (`render.ts:318`) | `outline-button metronome-step` |
| `metronome-mute` (`render.ts:353`, which keeps its own `[aria-checked]` selected treatment) | `outline-button metronome-mute` |
| `tempo-entry-delete` (`render.ts:434`) | `outline-button button-compact tempo-entry-delete` |

- `e2e/support/inset.ts` and `audit-label-inset.spec.ts` replace `a.practice-button` with the
  classes now used.
- A test asserts that `app.css` and `assets/js` contain no `practice-button`.

**Rationale**: Spec Clarification: if referenced, migrate and delete. The button component
already provides min-height, `:focus-visible` and tokens.

**Alternatives considered**: Keeping the class as an alias of `.secondary-button`. The spec
requires the class to be gone.

### R-05 Tailwind utilities in exercise components (FR-006)

**Decision**: In `exercise_components.ex` `template_view/1`, replace:
- `template-actions flex flex-wrap gap-3` with the component class `template-actions`
  (flex, wrap, `gap: var(--gr-space-6)`)
- `#template-back`'s `inline-flex min-h-11 items-center px-4` with the existing `secondary-link`
  (the editor's back-link class, which already has the 44 px block size)
- `whitespace-pre-line` (line 287) with a component class `template-instructions`
  (`white-space: pre-line`)

An ExUnit test renders the template view and refutes the utility class names.

**Rationale**: Component classes exist or are trivial (AGENTS "write your own components").

**Alternatives considered**: None worth keeping.

### R-06 CTA icons (FR-007)

**Decision**: Add a decorative leading icon to each primary CTA. The accessible name stays the
visible label.

| CTA | Icon | Rendered by |
|---|---|---|
| "Praticar hoje" (`#practice-today`) | `<.icon name="hero-play" />` | server |
| "Novo exercício" (`#new-exercise`) | `<.icon name="hero-plus" />` | server |
| "Novo plano" (`#plans-new`) | `<.icon name="hero-plus" />` | server |
| "Iniciar" (`#practice-start`) | `span.hero-play[aria-hidden]`, replacing the Unicode `practice-icon-play` glyph | TS |
| Prev / next (`#practice-prev` / `#practice-next`) | `hero-backward` / `hero-forward`, replacing ⏮ / ⏭ | TS |

- All icons are `aria-hidden`. The prev / next buttons keep their catalog `aria-label`s
  (`practice.transport.previous` / `.next`).
- Pause uses `hero-pause`.
- Icon classes are written as string literals so the Heroicons plugin generates them.

**Rationale**: Spec Clarification "Which icons".

**Alternatives considered**: Inline SVG. Rejected because the AGENTS rule is to always use
`<.icon>` / `hero-*`.

### R-07 Field labels (FR-008)

**Decision**: Add one shared class `.field-label` to the `shared-components` token block:
`font-size: var(--gr-font-size-caption)`, `font-weight: var(--gr-font-weight-regular)`,
`color: var(--gr-color-text-tertiary)`. Apply it to every field `<label>` / `<legend>` /
label `<span>` on:
- the plan library search (`plan_components.ex` `#library-filter`)
- the exercise filters (`exercises_live.ex` search label and `#exercise-category-label`)
- the exercise editor (name, category legend, stepper labels, instructions, clip fields)

The old `.exercise-form legend, .exercise-form label` semibold rule (932–937, 3371) goes.
Labels keep their `for` / `aria-labelledby` association.

**Rationale**: The README's "Label text" style. A class avoids `.exercise-form label` also
matching `label.chip.category-option`.

**Alternatives considered**: An element selector (`.field > label`). Rejected because it misses
legends and the span label.

### R-08 Category names and filter dots (FR-009)

**Decision**: Change display values only. Identifiers, URLs and data are unchanged, so no
migration is needed.

| Catalog | Key | Old value | New value |
|---|---|---|---|
| pt-BR server (Gettext) | `exercise.category.improvisation` | "Improvisação" | "Improviso" |
| pt-BR server (Gettext) | `exercise.category.ear_training` | "Treino auditivo" | "Ouvido" |
| pt-BR server (Gettext) | `gallery.topic.improvisation` | "Improvisação" | "Improviso" |
| pt-BR server (Gettext) | `gallery.topic.ear_training` | "Percepção musical" | "Ouvido" |
| pt-BR client (JSON) | `category.improvisation` | "Improvisação" | "Improviso" |
| pt-BR client (JSON) | `category.ear_training` | "Treino auditivo" | "Ouvido" |
| pt-BR client (JSON) | `practice.category.improvisation` | "Improvisação" | "Improviso" |
| pt-BR client (JSON) | `practice.category.ear_training` | "Percepção" | "Ouvido" |

- The English values are unchanged.
- `category_chip/1` gets a `marker` attr (default `true`). `#exercise-category-chips` and
  `#library-categories` pass `marker={false}`.
- Exercise list rows, library items and plan block rows keep the `.category-marker` dot.

**Rationale**: Spec Clarifications "How are categories renamed" and "Where do category colour
dots appear".

**Alternatives considered**: Renaming the identifiers. Rejected because the spec says
display-only.

### R-09 Landing (FR-010, FR-011)

**Decision**: Fix the landing differences that describe built features, and record the rest as
scope cuts.

**Fixes:**
- **Bento grid.** Drop `grid-row: span 2` from `#landing-card-plan`. It keeps `span 2` columns,
  and the tools and video cards share the row beside and below it. `align-self: start` makes
  each card as tall as its content.
- **Facts.** Four facts, in this order: free (R$ 0), tools (3), days (7), and the new
  **install**. The install fact is `landing.facts.install.value` "0" with
  `landing.facts.install.label` "Instalações: roda no navegador" / "Installs: runs in the
  browser".
- **"Planos prontos" section.** New `section#plans` between `#how` and `#faq`:
  - eyebrow `landing.plans.eyebrow`
  - title `landing.plans.title`
  - text `landing.plans.text`, adapted to what is built: "A galeria tem planos prontos da
    equipe para cada nível. A cópia é sua: mude o que quiser." Publishing by other users is
    not built.
  - CTA `a#landing-plans-cta.outline-button` → `/sign-in` ("Entrar para ver a galeria")
  - The design's three plan cards are **not** rendered. The landing is a static signed-out
    controller page, and `GuitarRitual.Gallery` requires a `Scope`. Hard-coding plan titles
    would advertise content that can drift. This is recorded as a scope cut.
- **FAQ.** Add `#landing-q-beginners`, "Serve para quem está começando?", using the design's
  answer: the gallery has team plans for beginners, intermediate and advanced, matching
  `Gallery.Level`. That makes 5 items. The CSS `"+"` / `"−"` `::after` is replaced by a
  `hero-chevron-down` icon in the summary. The icon rotates 180° on `[open]`, with a
  `--gr-motion-duration-fast` transition, removed under reduced motion.
- **Steps.** `counter(landing-step, decimal-leading-zero)` gives "01 02 03", and each
  `li.landing-step` becomes a card (`bg.surface`, `border.subtle`, `radius.xl`).
- **Nav.** Add the `#plans` link `landing.nav.plans` "Planos prontos". The existing
  `#landing-start-free` "Começar grátis" CTA stays in the nav, with its 017 reveal (shown once
  the hero CTA leaves the viewport, so only one primary is in view).
- **Final CTA.** `#landing-closing-cta` gets `landing-cta-large` and the trailing
  `hero-arrow-right`, like the hero CTA.
- **Tests.** The `landing_test.exs` forbidden-terms list drops "galeria", "gallery",
  "plano pronto" and "ready-made plan", because the gallery is built. "afinador", "tablatura",
  "braço", "gráfico" and their English forms stay.

**Recorded in `06-screens.md` as scope cuts:**
- the tab, fretboard, progress and recorder cards
- the tuner half of the tools card
- the languages stat
- the recordings FAQ
- the footer language link
- the hero fretboard panel
- the gallery plan cards in "Planos prontos"
- the nav CTA reveal (017)

**Rationale**: Spec Clarification "landing differences" and the rule "never advertise unbuilt
features".

**Alternatives considered**:
- An always-visible nav primary. Rejected because it puts two primaries in view at the top. That
  conflicts with 017's tested "one primary in view" contract, and the spec does not ask to
  revoke it.
- Querying team plans on `/`. Rejected because it adds a DB call to the public page for
  decorative cards.

### R-10 Sign-in layout (FR-012)

**Decision**:
- **Layout.**
  - `sign_in.html.heex` drops `centered`.
  - `Layouts.public` with `home_link` uses the standard `.gr-container` (R-01) for both the
    top bar and the main area.
  - `#sign-in-layout` becomes left-aligned (`justify-content: flex-start`,
    `align-items: flex-start`), with `padding-block-start: var(--gr-space-13)`.
  - The `max-inline-size: 1120px` literal becomes `--gr-size-container-narrow`.
- **Brand alignment.** The content column then starts at the container edge, the same x as the
  brand, within ±2 px at 1440.
- **Icons.** Prática changes to `hero-clock` (the timer). Progresso keeps `hero-chart-bar`,
  the nearest Heroicon to `Login.dc.html`'s bar-with-baseline glyph. This is recorded in
  03 §19.
- **Copy.** `login.feature.practice.text` loses "tablatura e braço" (unbuilt): "Cronômetro,
  metrônomo e vídeos em uma tela." / "Timer, metronome and videos on one screen."
- **Legal links.** `#sign-in-agreement a` uses `color: var(--gr-color-text-secondary)` with
  `text-decoration: underline`. Hover moves to `text.primary`.
- **Docs.** 03 §19 changes "Vertically centered content" to "content starts `space.13` below the
  header, aligned with the brand".

**Rationale**: Spec Clarification "Sign-in layout".

**Alternatives considered**: Keeping `.page-main-centered` and adding a top offset. Rejected:
the result is still centred on tall screens.

### R-11 Plan week strip at 1440 (FR-013)

**Decision**:
- With the sidebar gone (R-13), `.plan-layout` at ≥ 900 px becomes
  `grid-template-columns: var(--gr-size-menu-width) minmax(0, 1fr)`: a 280 px library, and the
  week as the growing column.
- At 1440 the week card's inner width is about 1360 − 280 − 24 − 42 ≈ 1014 px, which is at least
  the 920 px `min-inline-size`. The strip fits, with no scrollbar.
- Below about 1290 px the existing scroll-inside-card behaviour stays, unchanged at 320.
- Day names and totals use `overflow-wrap: anywhere` with no `overflow: hidden` / `clip`, so
  text wraps instead of clipping.
- The Playwright layout spec asserts `scrollWidth <= clientWidth` on `#plan-week-card`, that all
  seven `#day-N` boxes are inside it at 1440, and that no clipped text appears (existing
  `expectLayoutSound`).

**Rationale**: Spec Clarification "Plan week strip at 1440" and `04-patterns.md` §1.2.

**Alternatives considered**: Lowering the 920 px minimum. Rejected because it squeezes
narrow-width day columns that 015 tuned.

### R-12 Google button (FR-012)

**Decision**:
- **Colours.** Google's *neutral* theme: `background: #f2f2f2`, `color: #1f1f1f`, no border
  (`border-color: transparent`), with hover `color-mix(in srgb, #1f1f1f 8%, #f2f2f2)`.
- **Logo.** The existing official four-colour `priv/static/images/google-g.svg` stays.
- **Height.** `min-block-size: var(--gr-size-button-provider)`, a new token of 52 px
  ([data-model.md](./data-model.md) §1).
- **Motion.** The transition becomes the motion tokens.
- **Exception.** The colour literals are the documented brand exception. The test's allow-list
  is updated (R-03), and 03 §19 records the decision.

**Rationale**: Spec Clarification "Google button"; 03 §19 already says the provider's
guidelines win.

**Alternatives considered**: The design's `bg.raised`-style surface with an outlined "G".
Rejected because it violates Google's branding rules.

### R-13 `/plans` "Meus planos" screen (FR-014, FR-016; operator Q1)

**Decision**: A new LiveView, `GuitarRitualWeb.PlansLive`, at `live "/plans", PlansLive,
:index`, in the existing `live_session :plan`. It shares that session with `/plan`, so every
navigation between them is a full page load that the leave guard can intercept.

- **Navigation.** It is added to `Navigation` under the `:plan` destination (`live_views:
  [PlanLive, PlansLive]`), so the "Plano" menu item stays current.
  `e2e/support/screens.ts` adds `/plans` to `SCREENS` and `isGated`.
- **Data.** A new context function, `Plans.list_plan_rows(scope)`, returns the 010-ordered list
  with `week_minutes`, `study_days` and the provenance fields. It runs one query, with an
  aggregate over `plan_blocks` grouped by `plan_id, day`
  ([data-model.md](./data-model.md) §2). It reuses `list_plans/1`'s ordering function. No schema
  change.
- **Actions** reuse the 010 context functions unchanged:
  - `activate_plan/3`, `duplicate_plan/3`, `rename_plan/4`, `delete_plan/3` and
    `create_plan/3`
  - their request ids, idempotency, limit (`{:limit, 100}`), `:gone` (not found → flash
    `plan.not_found` and reload the rows) and `:failed` (`plan.error.action_failed`) paths
- **Duplicate** stays on `/plans`. It inserts the copy row and opens its rename form in place,
  keeping 010's "duplicate, then rename with the name selected" flow.
- **Rename** is an in-row `name_form` (the `plan_components.ex` component is reused) with 010
  validation.
- **New plan** uses `create_plan` with the default name and then `push_navigate` to
  `/plan/:id` (spec).
- **Delete** is a two-press button in place (R-14). After the active plan is deleted, the
  `#plans-no-active-notice` banner shows `plan.list.no_active_notice`, and nothing is
  auto-activated (`delete_plan/3` already behaves this way).
- **Changes on `/plan`.**
  - `plan_list/1`, the `.plan-header-bar` action row and `#plan-delete-dialog` are removed.
  - `#plan-active-state` / `#plan-make-active` move to `/plans`.
  - `/plan` keeps `#plan-origin` and gains `a#plan-my-plans` ("Meus planos", `href="/plans"`).
  - The `create_plan` empty state is unchanged.
  - `practice_live.ex:118` (`/plan#plan-list`) changes to `/plans`.
- **`handle_params` on `/plan`** no longer needs `open_rename`. `confirm_delete`, `new_plan`,
  `rename_plan`, `duplicate_plan`, `activate_plan` and `save_*` move to `PlansLive`.
  `refresh_plans` stays for the board's `planGone`.
- **Other-tab deletion** (not-found): `PlansLive` re-reads the rows on every action result of
  `:gone` and shows `plan.not_found`.
- **Live updates** between tabs are not added. The 010 contract was refresh-on-action, and the
  `plans-two-tabs` spec keeps that.

**Rationale**: Operator answer Q1. It is the smallest change that keeps every 010 capability and
contract.

**Alternatives considered**:
- Keeping the sidebar and adding `/plans` too: two places to manage plans, and the design shows
  none on `/plan`.
- A LiveComponent: AGENTS says avoid it, and a separate route is what the design shows.
- Putting `/plans` in `live_session :frame`: the leave guard on `/plan` relies on `:plan` being
  its own session, so `/plans` joins `:plan` (a `navigate` from `/plans` to `/plan/:id` is then
  in-session and fast).

### R-14 Two-press delete for plans (FR-016)

**Decision**: Generalise `assets/js/two_press_delete.ts`.
- The hook reads `data-delete-event` (default `"delete_exercise"`) and a `data-*` payload from
  the button, so the exercise behaviour is unchanged.
- The plan row button is `button#plans-delete-<id>.delete-button.block-action-danger`, with
  `data-two-press-delete`, `data-delete-event="delete_plan"`, `data-plan-id` and
  `data-request-id`.
- **First press:** `data-state="armed"`, the visible label becomes "Confirmar exclusão"
  (`common.confirm_delete`), and the `aria-label` plus a visible hint
  `p#plans-delete-hint-<id>` name the plan. The active plan adds the `plan.delete.active_note`
  text.
- **Cancel:** Escape or blur (focusout) returns to idle.
- **Second press:** pushes `delete_plan`.
- The exercise-specific `delete_impact` pre-fetch stays exercise-only, behind its own data
  attribute.
- The hook keeps `phx-update="ignore"` semantics by being on the button only, as today.

**Rationale**: §23's in-place pattern, and reuse of the tested hook (Vitest
`two_press_delete.test.ts`).

**Alternatives considered**: Keeping the `<dialog>`. Rejected because §23 specifies the in-place
pattern, and the spec chooses it.

### R-15 Plan header: stats, link, empty days, library chips (FR-015, FR-017)

**Decision**:
- **Stats.** `dl#plan-summary` changes from `.inline-stats` to `.plan-stats`. Each `div` has a
  `dt` (caption, `text.tertiary`) above a `dd` (`font-family` display, `--gr-font-size-title`,
  `font-variant-numeric: tabular-nums`). The `dl` sits in the page header aside, right-aligned,
  in the same flex row as `#practice-today`, and wraps under 640.
- **Empty days.** `#day-N-total` shows the new client key `plan.week.free` ("Livre" / "Free")
  when the day has 0 min, as `Main.dc.html` does. The body keeps `p.plan-rest-label` with
  `plan.rest_day` "Descanso". That key is the app's equivalent of the design key
  `plan.week.rest`, with the same value, so no rename is needed.
- **Library chips.** `#library-categories` becomes `display: flex; flex-wrap: wrap;
  gap: var(--gr-space-4)` with intrinsic-width `chip-compact` chips. This removes the
  `grid-template-columns: 1fr`-like stacking. The shorter category names (R-08) help as well.

**Rationale**: Spec Clarification "Week stats, plan actions and empty days".

**Alternatives considered**: None.

### R-16 Practice header (FR-018)

**Decision**:
- **Title.** The server `h1#practice-heading` changes value only: `practice.heading` becomes
  "Sessão de hoje" / "Today's session". `page_title.practice` and `menu.practice` ("Praticar")
  stay.
- **Header row.** TS `renderHeader` replaces `p#practice-day` (long date) and `p.practice-meta`
  with one `p#practice-meta.practice-meta`, followed by a compact `div.practice-progress`. The
  meta line holds:
  - `span#practice-day`: the weekday only, capitalised, via `Intl.DateTimeFormat` with
    `weekday: "long"`
  - " · "
  - `span#practice-block-count` (`practice.header.blocks` plural)
  - " · "
  - `span#practice-total` (`practice.header.total`)
  - " · "
  - `a#practice-edit-plan` (new key `practice.header.edit_plan`, "Editar plano" / "Edit plan",
    `href="/plan"`, `.inline-link`)
- **Progress.** The progress block moves to the end of the header row, with
  `inline-size: var(--practice-progress-measure)`, a new measure of 240 px. It keeps its ids and
  the label key. The header row is `flex; justify-content: space-between; flex-wrap: wrap`.
- **Tests.** `practice-midnight.spec.ts` and `practice-leave.spec.ts` change to assert the
  weekday ("Terça-feira" → "Quarta-feira" for 2026-12-08 → 09), not the date.
  `practice_render.test.ts` is updated.

**Rationale**: Spec Clarification "Practice header copy" and `Sessao.dc.html`.

**Alternatives considered**: Moving the h1 into the TS engine. Rejected because the server h1 is
the page's accessible heading before the hook mounts.

### R-17 Practice timer, speed, clip chip and video overlay (FR-019)

**Decision**:
- **Icons.** Prev / next / start / pause use the Heroicons from R-06.
- **Start button.** `#practice-start` / `#practice-pause` get
  `min-block-size: var(--gr-size-button-hero)` (56) via `.practice-primary-large`.
- **Speed.** It is already a `.segmented[role=group]` of `.segmented-option[aria-pressed]`. It
  is restyled as the 02-components segmented control: one pill container with
  `border.control`, options `radius.pill`, and the selected option from R-02. The loop button
  keeps `outline-button[aria-pressed]`, which now shows the selected treatment.
- **Clip chip.** `material.ts` drops `span.clip-pick-duration` and the appended
  `span.clip-pick-selected`. The chip shows `.clip-pick-name` and `.clip-pick-interval` only.
  Selection is `aria-current="true"` plus the R-02 style. `practice_material.test.ts` changes
  to assert `aria-current` and the absence of the extra spans.
- **Video overlay.** In the design layout `view.ts` (practice and editor preview):
  - Before first play (`data-status` idle / ready), `.clip-player-video` gets a
    `div.clip-player-poster[aria-hidden]` layer over the iframe, filled with `bg.surface`. It
    covers the embed's own red play button, which removes the artifact.
  - The centred `#…-play.clip-media-button` becomes an accent circular button
    (`background: accent-default`, `color: text-on-accent`, `radius.circle`,
    `--gr-size-button-hero`). It holds `span.hero-play[aria-hidden]` and an `.sr-only` label
    (`clip_player.play`), so its accessible name is unchanged.
  - The poster is removed on the first `playing` state, so YouTube's controls are usable after
    that.
  - Play still calls the same controller method. Clip start / stop / loop timing is untouched
    (Principle III).

**Rationale**: Spec Clarification "Practice header copy" and FR-019. The poster is the only fix
that does not change the YouTube `playerVars`, which govern Principle III timing.

**Alternatives considered**:
- `controls: 0`: it changes the player behaviour that 007's timing specs cover, and removes the
  user's native controls.
- Enlarging the circle to cover the logo: it is fragile across YouTube UI changes.

### R-18 Exercises list (FR-020)

**Decision**:
- **Subtitle.** `page_header` subtitle `p#exercises-intro` uses the new msgid `exercises.intro`,
  adapted to what is built: "Sua biblioteca. Cada exercício guarda instruções e trechos de
  vídeo, e pode virar um bloco em qualquer dia do plano." / "Your library. Each exercise holds
  instructions and video clips, and can become a block on any day of the plan." The design copy
  names audio, tablature and fretboard, which are unbuilt.
- **Filter row.** `#exercise-filter-form` is one flex row, `flex-wrap: wrap`, `align-items: end`:
  - **Search field.** `inline-size: var(--exercise-search-measure)`, a new 420 px measure, with
    `max-inline-size: 100%`.
  - **Labels.** The search label is visually hidden (`sr-only`) but kept and associated. The
    "Categoria" span is removed, and the chip group keeps `aria-label`
    `exercises.category.label`. That gives the single label treatment.
  - **Chips.** They have no dots (R-08) and are compact, so at 1440 the row fits on one line.
    This is asserted by Playwright: every chip's `top` equals the search field's `top` ±2.
- **Rows.** `li.exercise-row` gets
  `border: var(--gr-border-width-default) solid var(--gr-color-border-subtle)`, `bg.surface` and
  `radius.xl`.
- **Delete.** "Excluir" keeps `.delete-button.block-action-danger`. That rule is checked against
  02-components' danger-button spec (`text.danger`, `border.danger`, transparent fill, pill,
  44 px; armed state with the same danger border) and aligned where it differs.

**Rationale**: Spec Clarification "Exercises list and editor".

**Alternatives considered**: A design token for 420. Rejected; see R-03 item 4.

### R-19 Exercise editor (FR-021)

**Decision**:
- **Top bar.** `exercise_editor_live.ex` puts `a#back-to-list.secondary-link`
  ("← Voltar aos exercícios") above the page header. The header aside holds `a#cancel-exercise`
  (outline link to the list URL, `common.cancel`) and `button#save-exercise[form=exercise-form]`
  (primary, "Salvar exercício").
- **Bottom row.** The bottom `form-actions` keeps only `#exercise-save-indicator` and
  `#delete-exercise`. Delete is not in the top row of the design source, so it stays with the
  form.
- **Section cards.** `section#exercise-info.card` ("Informações", new msgid
  `editor.info.title`) wraps name, category, steppers and instructions.
  `section#clips-section.card` keeps its heading. Both cards use `bg.surface`.
- **Clip row.**
  - `#clip-fields` becomes a grid: link (`1fr`), start, end (each
    `--exercise-clip-time-measure`), name (`1fr`), then the add button.
  - It is one label per field (`.field-label`).
  - `#clip_url_hint` spans the full row under the fields, with `grid-column: 1 / -1`.
  - It stacks to one column under 640.
- **Steppers.** `.stepper-group` is `display: grid; grid-template-columns: repeat(3, minmax(0, 1fr))`
  and fills the width. It becomes one column under 640. The fixed 200 / 240 px stepper bases
  are removed.
- **Preview card.** `#exercise-summary` holds:
  - a mini block card `div#summary-block.plan-block-preview`: category dot and label, name, and
    "N min · a→b bpm", reusing the plan block row styles
  - a "Material anexado" table `table#summary-material`: caption from the new msgid
    `editor.summary.material`, one row per video clip (name, interval), and the existing empty
    text when there are no clips
- **Unbuilt material** (audio, tablature, diagram) rows are omitted.
- **Tests.** `#summary-material` changes from `dl` to `table`. The test that pins the selector
  is updated, and the `stylesheet_tokens_test` required-selector list still matches
  `#summary-material`.

**Rationale**: Spec Clarification "Exercises list and editor".

**Alternatives considered**: Duplicating Save at the bottom. Rejected because the source shows
it only at the top.

### R-20 Gallery header and empty state (FR-022)

**Decision**:
- **Title.** `gallery.heading` becomes "Galeria" / "Gallery".
- **Subtitle.** New msgid `gallery.intro`, adapted (publishing unbuilt): "Planos prontos da
  equipe. Copie um plano para a sua conta e adapte como quiser." / "Ready-made plans from the
  team. Copy a plan to your account and adapt it as you like." It is shown as the
  `page_header` subtitle `p#gallery-intro`.
- **Empty state.** `#gallery-empty` uses the 04-patterns empty-state pattern:
  - `section.empty-state` with `bg.surface`, `radius.xl` and padding `space-12`
  - a centred `hero-squares-2x2` icon, the heading and the body
  - one outline action back to `/plan`, reusing `plan.empty`-style copy via the new msgid
    `gallery.empty.action` ("Voltar ao plano")
- **Other panels.** `.gallery-panel` (load error / unavailable) is tokenised by R-03.

**Rationale**: Spec Clarification "Gallery header and empty state".

**Alternatives considered**: Keeping "Galeria de planos". Rejected because the design string is
`gallery.title` = "Galeria".

### R-21 Design docs (FR-023, FR-011, FR-016)

**Decision**: `06-screens.md`:
- **Routes table**, re-read from the router on 2026-12-10:
  - `/gallery` and `/gallery/plans/:key` (+ `/exercises/:template_key`) are built
  - `/plans` is built, with deviations: Delete on the active plan, publication actions and tags
    omitted, Rename added
  - `/progress` is not built
  - new rows for `/terms`, `/privacy`, `/offline` and the 404 / 500 error pages
- **A "Landing scope cuts" list** (R-09).
- **Recorded deviations:**
  - the Google-button decision (R-12)
  - the sign-in layout
  - the gallery / exercises intro copy adaptations
  - the practice video poster

`03-domain-components.md`:
- §19 gets the neutral theme, the 52 px token and content top-aligned at `space.13`.
- §23 gets a deviation note pointing to `06-screens.md`.

`01-foundations.md` notes that media-query breakpoints are the one structural literal.

`tokens.json`, `tokens.css` and the `assets/css/tokens.css` copy gain `size.button-provider`.

**Rationale**: Constitution VIII: a deviation is documented in the same PR.

**Alternatives considered**: None.

### R-22 Playwright layout specs (FR-024, FR-001, FR-013, FR-010)

**Decision**: Add a new spec, `e2e/tests/design-conformance-layout.spec.ts`, with the helper
`e2e/support/container.ts` (`brandX`, `mainContentBox`).
- **Screens:**
  - signed in: `/plan` (populated), `/plans` (populated and empty), `/practice`, `/exercises`,
    `/exercises/new`, `/gallery`
  - signed out: `/` and `/sign-in`
- **Every screen at 1440:**
  - brand left ≈ 40 ±2
  - the main content box (`#main` content-box, or the landing container) ≈ 1360 ±2
  - no horizontal overflow
  - targets ≥ 44 (`expectTargetsLargeEnough`)
- **Every screen at 320:** no horizontal overflow and targets ≥ 44.
- **Extra assertions at 1440:**
  - `/plan`: all 7 `#day-N` visible inside `#plan-week-card`, with
    `scrollWidth <= clientWidth`, and no clipped text.
  - `/`: `#landing-card-plan` height ≤ its content height + 2.
  - `/exercises`: one filter row.
  - `/sign-in`: content-column x equals brand x ±2.
- **Selected state, dark and light:** computed `background-color` / `border-color` of one pressed
  instance of each control equal the `--gr-color-bg-selected` / `--gr-color-accent-default`
  values read from `:root`, and no pressed non-primary control has the accent background.
- Existing specs pinned to the old shape are updated (see plan.md § Project Structure).

**Rationale**: FR-024. These are the measurable parts. The visual picture comparison is
pre-merge manual verification (constitution quality gates).

**Alternatives considered**: Screenshot diffs against the PNGs. Rejected because the pictures are
artboards with mock data and fonts, so diffs would be noise.

### R-23 Unit-test coverage (constitution quality gates)

**Decision**:
- **ExUnit, new:**
  - `PlansLive` tests in `test/guitar_ritual_web/live/plans_live_test.exs`: order, active tag,
    each action, two-press delete including the active plan, empty state, not-found, limit
  - `Plans.list_plan_rows/1` in `test/guitar_ritual/plans/management_test.exs`
  - the stylesheet rules (R-02/R-03/R-04)
- **ExUnit, updated:** `plan_live_test`, `plans_logging_test`, `landing_test`,
  `page_controller_test`, `exercises_live_test`, `exercise_editor_live_test`,
  `exercise_components_test`, `gallery_live_test`, `catalog_test`, `catalog_coverage_test`,
  `navigation_test`.
- **Vitest:** `two_press_delete`, `practice_render`, `practice_material`, `clip_view`,
  `plan_render`, `catalog`.

**Rationale**: The constitution requires automated tests for server domain logic and the client
engine.

**Alternatives considered**: None.

### R-24 Dependencies

**Decision**: No new Hex or npm package. Heroicons, Phoenix, LiveView, Gettext, Vitest,
`@playwright/test` 1.65.2 and `@axe-core/playwright` are already present.

**Rationale**: Principle VI (simplest solution).

**Alternatives considered**: None.

# Research: Visual foundations and app shell

**Feature**: `010-foundations-and-shell` (breakdown id 001 of wave 008-design-system) | **Date**: 2026-12-08

Phase 0 of [plan.md](./plan.md). Each decision lists what was chosen, why, and what was rejected.
The stack is the one fixed by the constitution and `mise.toml` (Elixir 1.20.5 / OTP 28.5.0.9,
Phoenix 1.8, LiveView 1.1, Tailwind 4.3.3 via the `tailwind` Hex package, esbuild 0.25.4, Node
24.23.0, PostgreSQL 18 in Compose, Playwright 1.65.2). The Technical Context in `plan.md` had no
`NEEDS CLARIFICATION` items left after the decisions below.

Facts established while researching (measured in this session, not assumed):

- The Docker build (`Dockerfile`) copies only `priv`, `lib`, `assets`, `config`, `rel` and never
  runs `npm`. Anything the production asset build needs must live under `assets/` or `priv/`, and
  must not need an npm install.
- `GuitarRitualWeb.static_paths/0` already serves `fonts`, and the esbuild config already marks
  `/fonts/*` and `/images/*` external. `priv/static/fonts/` does not exist yet.
- `assets/css/app.css` (≈ 2,060 lines) defines its own light palette in `:root` (`--color-*`,
  121 uses) plus ≈ 30 raw color literals (`#fff`, `#9b1c1c`, `#f0f0f0`, …).
- The upstream variable fonts (google/fonts `ofl/`, parsed `cmap` and `GSUB` with a script):
  Inter has 2,849 code points, Space Grotesk 735, JetBrains Mono 976. **All three cover Basic
  Latin and Latin-1 Supplement (Portuguese diacritics) and none contains U+266D ♭ or U+266F ♯.**
  Inter and Space Grotesk carry the `tnum` feature; JetBrains Mono is monospaced (all figures are
  already tabular).
- `docs/system-design/06-screens.md` § 4 claims that "in a browser with the web fonts they come
  from the design's own families". The measurement above shows that claim is false.

---

## R-01 Delivering the design tokens to the stylesheet

**Decision**: Copy `docs/system-design/tokens.css` verbatim into `assets/css/tokens.css` and
`@import "./tokens.css";` at the top of `assets/css/app.css` (after the Tailwind import). An ExUnit
test (`test/guitar_ritual_web/design_tokens_test.exs`) asserts the two files are byte-identical,
so the docs stay the single source and drift fails CI. All slice CSS references tokens as
`var(--gr-…)`.

**Rationale**: The Docker build has no `docs/` directory, so the stylesheet cannot import from
there. A verbatim copy keeps the "generated, do not edit" header honest and costs one assertion.

**Alternatives considered**:
- `@import "../../docs/system-design/tokens.css"` — breaks the production image build
  (`docs/` is not copied) and makes the asset build depend on documentation.
- Re-declaring tokens in a Tailwind v4 `@theme` block — duplicates every name under a second
  naming scheme and drifts silently; the app styles with semantic classes, not utilities.
- Generating CSS from `tokens.json` in a Mix task — the design already ships the generated CSS.

## R-02 Only the dark set is applied (light is slice 002)

**Decision**: The root element always carries `data-theme="dark"` (root layout, the two error
pages and the offline page). With that attribute, the `:root[data-theme="light"]` block and the
`@media (prefers-color-scheme: light) :root:not([data-theme])` block in `tokens.css` never match,
so the light values are present in the file but inert. `color-scheme: dark` comes from the dark
`:root` block, so native form controls and scrollbars render dark.

**Rationale**: Lets the verbatim token file be used unchanged and gives slice 002 a ready switch
(`data-theme`), while guaranteeing a light-OS user still sees dark in this slice.

**Alternatives considered**: stripping the light blocks from the copy (breaks R-01's drift
check); omitting the attribute (a user whose system prefers light would get the unfinished light
theme, violating the clarified scope).

## R-03 Self-hosted font files

**Decision**: Vendor (commit) WOFF2 files into `priv/static/fonts/`, taken from the Fontsource
**variable** packages pinned at `@fontsource-variable/inter@5.3.1`,
`@fontsource-variable/space-grotesk@5.3.1` and `@fontsource-variable/jetbrains-mono@5.3.1`:
the `latin` and `latin-ext` subsets, `wght` axis, normal style (Inter: the `wght` file, not
`opsz`). Sizes: Inter 48 KB + 85 KB, Space Grotesk 22 KB + 19 KB, JetBrains Mono 40 KB + 15 KB.
Each family's `LICENSE` (SIL OFL 1.1) is committed next to its files as
`priv/static/fonts/<family>/OFL.txt`, and `priv/static/fonts/SOURCES.md` records package,
version, file name and SHA-256 of every file. `@font-face` rules live in
`assets/css/fonts.css` (imported by `app.css`), use `font-display: swap`, `font-weight` ranges
(display `500 700`, body `400 600`, mono `400 500`) and the Fontsource `unicode-range` of each
subset, and declare the family names exactly as the tokens reference them (`'Space Grotesk'`,
`Inter`, `'JetBrains Mono'`), so `var(--gr-font-family-*)` falls through to the token's fallback
stack if a file fails. `url()`s are absolute (`/fonts/...`); `mix phx.digest` rewrites them to
digested names in production.

The root layout preloads the two files needed for first paint of every screen
(`inter/…latin…woff2`, `space-grotesk/…latin…woff2`) with `<link rel="preload" as="font"
type="font/woff2" crossorigin>`, via `~p` so digested paths are used.

**Rationale**: Same-origin files satisfy FR-004 / SC-006 with no third-party request; vendoring
avoids adding npm to the Docker build; variable files cover all required weights in one request
per subset; `latin` (U+0000–00FF) covers Latin and Latin-1 Supplement, `latin-ext` costs nothing
unless a name needs it (it is fetched only when such a character is on the page).

**Alternatives considered**:
- Google Fonts / any CDN — forbidden by FR-004 and fails SC-006.
- Adding the Fontsource packages to `assets/package.json` and copying at build time — the
  production image never runs `npm`; would need a Dockerfile change and Node in the build stage.
- Static (per-weight) files — eight files instead of three per subset, no benefit.
- Full upstream TTF/variable files (≈ 0.2–0.9 MB) — far heavier for no coverage the spec needs.

## R-04 Flat (♭) and sharp (♯) glyphs

**Decision**: Serve one more OFL file, the `music` subset of Noto Music
(`@fontsource/noto-music@5.3.2`, `noto-music-music-400-normal.woff2`, 39.7 KB, unicode-range
`U+25CC, U+2669-266F, U+1D000-1D0F5, U+1D100-1D245`), with its OFL text and SOURCES entry. In
`fonts.css` it is declared **three more times under the design family names** (`'Space Grotesk'`,
`Inter`, `'JetBrains Mono'`) with `unicode-range: U+266D, U+266F`, `font-weight` matching each
family's range and `font-display: swap`. The browser then resolves ♭/♯ inside each design family
to this same-origin face, so no system fallback glyph appears. Declaring the family's weight
range on the supplement face (rather than `400`) makes the browser treat it as a match for every
served weight, so headings do not get a synthesized faux-bold sharp.

**Rationale**: The spec (FR-004, clarification "served files cover … plus ♭ (U+266D) and ♯
(U+266F)") requires coverage; measurement shows none of the three families provides it. A
`unicode-range` supplement is the standard way to extend a family without altering its files, keeps
everything same-origin and OFL, and changes no design family. Note letters in mono context
(`F♯`) may get a sharp whose advance differs from JetBrains Mono's cell; the tablature and
fretboard renderers (slices 004–007) do not lay out by character cell, so this is accepted and
recorded for PR review.

**Alternatives considered**:
- Accept the system fallback (the design pictures did) — contradicts FR-004 and the clarification;
  rendering would vary by operating system.
- Draw ♭/♯ into the three families (font editing) — invents design and breaks the OFL "Reserved
  Font Name" rules for modified versions.
- Noto Sans Symbols 2 — its `symbols` subset is 3× larger for the same two glyphs.
- Switching families — contradicts 01 § 2.1.

**Verification**: the Playwright font spec renders "♭3 F♯" in each family and asserts, via
`document.fonts` and a width comparison against two generic fallbacks, that no system fallback is
used (see [contracts/static-assets.md](./contracts/static-assets.md) § 3).

## R-05 Typography mapping and tabular figures

**Decision**: Base rules in `app.css` after the tokens: `body` uses `--gr-font-family-body`,
`--gr-font-size-body`, `--gr-font-line-height-body`, `--gr-color-text-primary` on
`--gr-color-bg-page`; `h1`–`h3` and the wordmark use `--gr-font-family-display` with the
`h1`/`h2`/`h3` sizes and weights from 01 § 2.2; `code, kbd, pre, samp` and the existing tablature,
note-letter and keypad classes use `--gr-font-family-mono`. A single utility class
`.gr-numeral { font-family: var(--gr-font-family-display); font-variant-numeric: tabular-nums; }`
is added to the existing number elements (timer, tempo/bpm, clip times and ranges, block
durations, day totals, adjustment values) **without** changing their size or layout (clarified
boundary; sizes are slices 004–007). The implementation enumerates those elements in `tasks.md`
from `practice_live.ex`, `plan_components.ex`, `exercise_components.ex` and the practice TS views.

**Rationale**: Tokens + one class give FR-003 everywhere with a minimal diff and no re-layout.

**Alternatives considered**: per-component font rules (dozens of edits inside screen-specific
components, crossing the slice boundary); `font-feature-settings: "tnum"` (lower-level than
`font-variant-numeric`, same effect).

## R-06 Where the shell lives

**Decision**: A new function-component module `GuitarRitualWeb.ShellComponents`
(`lib/guitar_ritual_web/components/shell_components.ex`) holding `pick_symbol/1`,
`brand_lockup/1`, `main_nav/1`, `avatar/1` and `page_header/1`. It is imported in the
`html_helpers` of `guitar_ritual_web.ex`. `Layouts.frame/1`, `Layouts.public/1` and the two error
templates use it; `GuitarRitualWeb.AccountMenu` keeps owning the account menu and uses `avatar/1`.
`GuitarRitualWeb.Navigation` stays the single source of destinations and current-page mapping.

**Rationale**: Keeps `layouts.ex` small, makes each shell piece unit-testable with
`rendered_to_string`, and follows the existing split (`AccountMenu`, `ExerciseComponents`,
`PlanComponents`). No LiveComponent is needed (no state).

**Alternatives considered**: everything inside `layouts.ex` (large module, harder to test);
`core_components.ex` (that file is the Phoenix generator's and contains only `icon/1` here).

## R-07 Account menu behavior

**Decision**: Keep the existing `Phoenix.LiveView.JS` disclosure (it is patch-safe: JS-command
DOM changes survive LiveView patches) and extend it:

- open/close by trigger: `JS.toggle_attribute` on `aria-expanded` and `hidden`, then
  `JS.focus_first(to: "#account-menu-panel")`. When the toggle closes the panel, the panel is
  hidden, so the focus attempt has no target and focus stays on the trigger the user just
  activated (that is the required "return to the pill").
- Escape: existing `phx-window-keydown` + `phx-key="Escape"` → close + `JS.focus(to: trigger)`.
- outside click: existing `phx-click-away` → close (focus is where the user clicked).
- Sign out becomes a full-width outline **button** inside a `<form method="post">` with
  `_method=delete` (it is an action, 02 § 1), keeping the id `sign-out` and the `/sign-out`
  route.
- Panel: `position: absolute; inset-inline-end: 0; top: calc(100% + var(--gr-space-4))`,
  `inline-size: min(var(--gr-size-menu-width), calc(100vw - 2 * var(--gr-space-8)))`.
- The pill's name truncates with `text-overflow: ellipsis`; the full name stays in the existing
  `aria-label` (`account.menu.open`) and in the panel.

**Risk and fallback**: if Playwright shows `focus_first` on a just-hidden panel moves focus
anywhere (browser difference), replace the trigger's command with a tiny external hook
`assets/js/account_menu.ts` (registered in `app.ts`, Vitest-tested like `dialog.ts`) that only
decides where focus goes, leaving state in JS commands. The contract (ids, ARIA, focus outcome)
does not change.

**Alternatives considered**: a LiveView server round trip (`phx-click` + assign) — adds latency
and server state for a pure presentation toggle; a native `<details>` — no Escape/focus
management and inconsistent `aria-expanded` semantics; the Popover API — would work, but the
existing tested disclosure already meets every requirement.

## R-08 Navigation labels, region name and catalog

**Decision**: Keep the existing Gettext ids (`menu.label`, `menu.plan`, `menu.practice`,
`menu.exercises`, `account.provider.google`, `account.sign_out`, `account.menu.open`, `app.name`)
and update their values to the design copy in `docs/system-design/strings.*.json`:

| id | pt-BR | en |
|---|---|---|
| `menu.label` | Principal | Main |
| `menu.practice` | Praticar | Practice |
| `account.provider.google` | Conectado com Google | Signed in with Google |

`menu.plan`, `menu.exercises`, `account.sign_out` already match. The wordmark uses `app.name`,
whose value is "Guitar Ritual" in both catalogs; a catalog test asserts the two values are
identical (never translated). No new message id is needed; the existing
`catalog_coverage_test.exs` keeps guarding that every id exists in both locales.

**Rationale**: FR-017 and the clarification allow keeping ids; reusing them avoids churn in
tests and in other screens that already use them.

**Alternatives considered**: new `nav.*` / `account.connectedWithGoogle` ids copied from the
design string files — duplicate keys with the same meaning, plus migration of every caller.

## R-09 Interaction-state layer (hover, focus, selection, disabled, motion)

**Decision**: One "states" section in `app.css`, written once and reused by every shared
component class:

- **Focus**: `:focus-visible { outline: var(--gr-focus-ring-width) solid var(--gr-focus-ring-color);
  outline-offset: var(--gr-focus-ring-offset); }` and `:focus:not(:focus-visible) { outline: none; }`.
  Browsers' `:focus-visible` heuristic already shows the ring on text fields whenever focused and
  hides it after pointer clicks on buttons and links (clarified rule).
- **Hover / pressed**: per-variant `:hover:not(:disabled, [aria-disabled="true"])` and `:active`
  rules mapping transparent → `bg-raised` → `bg-selected` → `bg-selected-on-raised`. Primary:
  `color-mix(in srgb, var(--gr-color-accent-default), white 8%)` — the only derived value, the
  rule defined in 04 § 3. Links: `--gr-color-text-link` → `--gr-color-text-link-hover`. No
  `transform` anywhere (no displacement). Hover rules are not applied to static cards.
- **Selection**: one selector group for `[aria-pressed="true"]`, `[aria-checked="true"]`,
  `:checked`-labelled chips and `[aria-selected="true"]` on chip/key classes →
  `bg-selected` + `accent-default` border; segments and nav items: background step +
  `text-on-selected`.
- **Disabled**: `:disabled, [aria-disabled="true"]` → `opacity: var(--gr-opacity-disabled);
  cursor: default;` no layout change.
- **Motion**: shared `transition-property: background-color, border-color, color;
  transition-duration: var(--gr-motion-duration-fast);
  transition-timing-function: var(--gr-motion-easing-standard);` only on operable control
  classes and links; `@media (prefers-reduced-motion: reduce)` sets `transition-duration: 0s` on
  the same selectors. Existing transitions/animations elsewhere in `app.css` that animate other
  properties on shared components are removed; screen-specific ones (timer, metronome) are
  untouched.

**Rationale**: Centralizing makes FR-014–FR-016 checkable in one place and keeps components small.

**Alternatives considered**: JavaScript modality tracking (`focus-visible` polyfill) — all
supported browsers implement `:focus-visible`; Tailwind variant utilities on every element —
scatters the rule across templates.

## R-10 Shared component restyle (02 §§ 1–3, 6–7)

**Decision**: Restyle the existing shared classes in place, keeping their names (so tests and
templates keep working) and adding the design variants they lack:

| Design component | Existing classes restyled |
|---|---|
| Primary button | `.primary-button`, `.practice-primary` (color only, size kept), `.action-link` when it is the page action |
| Secondary button | `.secondary-button`, `.practice-button`, `.library-add` (colors/border only) |
| Outline button | new `.outline-button` (sign out, cancel), `.block-action` (colors/border only) |
| Danger confirmation | `.block-action-danger`, confirm-dialog danger buttons |
| Light (provider) | `.google-button` |
| Text field | `.exercise-form` inputs/textarea, `.block-input`, `.exercise-filter select`, `.clip-loop-input` |
| Toggle chip | `.category-option`, `.block-toggle`, `.clip-loop-switch` |
| Key / square chip | keypad/key classes present in practice/clip views (colors/border/mono only) |
| Navigation | `.menu-link`, `.menu-link-current` |

For screen-specific classes, only color properties are re-pointed (R-11); their size, layout and
shape stay. Shared components get their full 02 measurements (pill radius, 44 min height, padding,
text size, weight).

**Rationale**: FR-005/FR-013/FR-014 with the smallest template churn; the clarified boundary
separates "shared component" (full restyle) from "screen-specific" (colors only).

**Alternatives considered**: introducing new `gr-*` classes and migrating every template —
larger diff across slices 004–007's territory.

## R-11 Re-pointing every existing color

**Decision**: Delete the legacy `:root` palette in `app.css` and replace every `var(--color-*)`
and every raw color literal with a dark token, by role:

| Legacy value | Role | Dark token |
|---|---|---|
| `--color-background`, `#fff`, `#ffffff` (surfaces) | page / card | `--gr-color-bg-page`, `--gr-color-bg-surface` (cards, panels) |
| `#f0f0f0`, `#f6f6f6`, `#f1f5f9`, `#eeeeee`, `#e8f1fb` | raised / selected surfaces | `--gr-color-bg-raised`, `--gr-color-bg-selected` |
| `--color-text`, `#1a1a1a`, `#1f1f1f`, `#000` (text) | text | `--gr-color-text-primary` |
| `--color-muted`, `#4a4a4a`, `#747775` | secondary text | `--gr-color-text-secondary` / `-tertiary` |
| `--color-accent` on links | link | `--gr-color-text-link` |
| `--color-accent`, `#0b5cad`, `#084a8d`, `#084a8c` on buttons/selection | action / selected border | `--gr-color-accent-default` (+ `--gr-color-text-on-accent`) |
| `--color-border`, black borders on controls | control border | `--gr-color-border-control` |
| borders on containers | container border | `--gr-color-border-subtle` / `-default` |
| `#9b1c1c` | error text / border | `--gr-color-text-danger` / `--gr-color-border-danger` |
| `--color-offline-*`, `#fff4cc` | offline/notice banner | `--gr-color-bg-raised` + `--gr-color-text-primary` (states restyle is slice 003) |
| `--color-category-warm-up` … `-ear-training` | category marks | `--gr-color-category-warmup`, `-technique`, `-theory`, `-repertoire`, `-improvisation`, `-ear` |
| `--focus-width`, `--focus-offset` | focus | `--gr-focus-ring-width`, `--gr-focus-ring-offset`, `--gr-focus-ring-color` |
| `--target-size` | target | `--gr-size-target-min` |
| `--container-width`, `--gutter` | layout | `--gr-size-container`, `--gr-space-12` / `--gr-space-8` |

Any text drawn **on** a category/accent fill uses `--gr-color-text-on-accent` (04 § 4.1).
`forced-colors` blocks keep system colors (they are not design values).

A guard test (`test/guitar_ritual_web/stylesheet_tokens_test.exs`) reads `assets/css/app.css`
and fails on any color literal (`#hex`, `rgb(`, `rgba(`, `hsl(`, named colors other than
`transparent`, `currentColor`, `inherit`, `Canvas*`/system colors inside `@media (forced-colors)`),
except the single allowed `white` inside the primary-hover `color-mix`. For non-color values,
every section this slice adds or edits is wrapped in `/* @tokens-only begin <name> */ … end` markers
and the same test fails on raw `px`/`rem`/`ms` values inside those markers (only `0`, `100%`,
`1px` hairlines expressed as `--gr-border-width-default`, `calc()` of tokens and percentages are
allowed).

**Rationale**: Makes FR-005 and SC-001 mechanically checkable rather than a review judgment.

**Alternatives considered**: aliasing the legacy variables (`--color-text: var(--gr-…)`) — one
role per legacy variable is wrong (`--color-accent` is both link and fill), and keeps two
vocabularies alive; stylelint — adds an npm toolchain the image's asset build does not have.

## R-12 Layout, page header, responsiveness

**Decision**:

- `.gr-container`: `max-inline-size: var(--gr-size-container); margin-inline: auto;
  padding-inline: var(--gr-space-12)`; `@media (max-width: 480px)` → `var(--gr-space-8)` (the
  breakpoint value 480 is the clarified rule, not a token; it is recorded as the single allowed
  raw media-query value). Used by the top bar's inner container and by `<main>`.
- Top bar: `<header class="top-bar">` full-width with `border-block-end: var(--gr-border-width-default)
  solid var(--gr-color-border-subtle)`, inner `.gr-container.top-bar-inner` flex,
  `flex-wrap: wrap; align-items: center; row-gap: var(--gr-space-6); column-gap: var(--gr-space-12);
  padding-block: var(--gr-space-7)`; nav `flex: 1 1 auto`.
- `<main>`: `display: flex; flex-direction: column; gap: var(--gr-space-11);
  padding-block: var(--gr-space-12)`, and `min-block-size: 100dvh` on body with `bg-page`.
- `page_header/1`: `display: flex; flex-wrap: wrap; align-items: baseline;
  justify-content: space-between; gap: var(--gr-space-6) var(--gr-space-10)`; left block
  `max-inline-size: var(--gr-size-text-measure)`; wraps title-first because the title is first
  in source order. Mapping on the five screens (existing elements move into the slots, their
  own styling unchanged): Plan → title = plan name / "Plan", aside = `#plan-summary`;
  Exercises → title, aside = "New exercise" link (primary); Exercise editor → title only;
  Practice → title, aside = the existing day/progress meta; Sign-in → title only.
- Columns: existing grid/flex column containers get `min-inline-size: 0` on children so they can
  shrink; areas that cannot shrink already scroll internally (plan week). No `overflow-x: hidden`
  on `html`/`body` (it would hide, not fix, overflow and defeat the sideways-scroll test).

**Rationale**: FR-010–FR-012 with token values only; no fixed breakpoints except the clarified
480 rule.

**Alternatives considered**: Tailwind container utilities (would need a parallel token mapping);
CSS container queries (not needed for page-level wrapping).

## R-13 Tab icon

**Decision**: `priv/static/images/icon.svg` — the reduced pick (64 view box, stroke 5, dot r 6 at
32, 28; geometry from 05 § 2) with the outline in `text.primary` and the dot in
`accent.default`. Because the tab strip can be light or dark and the outline must remain visible,
the SVG carries an internal `@media (prefers-color-scheme: light)` rule switching outline and dot
to the published **light** token values (`#14151c`, `#4f52c9`); both color pairs are published
tokens, so nothing is invented. Raster fallback: `priv/static/favicon.ico` replaced by a 16 + 32
PNG-in-ICO rendered from the same SVG with the light-scheme colors (the fallback is mostly used by
browsers with light tab strips). The ICO is produced by `scripts/favicon.mjs`, a small Node script
that uses the Playwright Chromium already in the image (`@playwright/test` from `e2e/node_modules`)
to render the SVG to 16 and 32 px PNGs and writes the ICO header around them; the output is
committed and the command is in [quickstart.md](./quickstart.md) § 5. Root layout links:
`<link rel="icon" href={~p"/images/icon.svg"} type="image/svg+xml">` and
`<link rel="icon" href={~p"/favicon.ico"} sizes="32x32">`.

Legibility at 16 and 32 px on one standard and one high-density display is a manual check
recorded in `quickstart.md` before merge (FR-009); an illegible result is raised at PR review.

**Alternatives considered**: a PNG-only icon (no scaling); drawing a filled/background variant
for tabs (invents a drawing, which the clarification forbids).

## R-14 Testing strategy

**Decision**:

- **ExUnit** (against compose `db`): `ShellComponents` render tests (lockup link vs. plain text,
  `aria-hidden` symbol, nav order, exactly one `aria-current="page"`, page header slots);
  `frame_test.exs` / `account_menu_test.exs` / `navigation_test.exs` updated for the new ids and
  ARIA; `design_tokens_test.exs` (R-01 drift, R-02 `data-theme="dark"` on every layout, offline
  page inline values equal `tokens.css`); `stylesheet_tokens_test.exs` (R-11 lint);
  `static_fonts_test.exs` (every `url()` in `fonts.css` exists under `priv/static/fonts`, each
  family directory has `OFL.txt`, served with `font/woff2`); catalog value tests (R-08).
- **Vitest**: only if the R-07 fallback hook is needed.
- **Playwright** (`MIX_ENV=e2e`, `@playwright/test` 1.65.2 + `@axe-core/playwright`):
  new `shell.spec.ts` (US2), `fonts.spec.ts` (US1-3…6, SC-006), `states.spec.ts` (US4: focus
  modality, hover step, disabled, selection rule, reduced motion with computed
  `transition-duration`), `theme.spec.ts` (US1-1/2: computed colors of page/surface/raised, light
  OS still dark); `a11y.spec.ts` extended to 1440 and 320 widths with `color-contrast` enabled;
  `layout.spec.ts` widths extended to 320, 375, 768, 1024, 1440, 1920 plus the 1360 container and
  16 px padding checks; `keyboard.spec.ts` updated for the order lockup → Plan → Practice →
  Exercises → pill (after the skip link). Existing specs that select `.brand`, `.menu-link` or
  the sign-out link are updated to the contract ids.

**Rationale**: Each FR/SC maps to at least one automated check; the one manual check (tab icon
legibility) is the one the spec requires to be done on real screens.

## R-15 Dependencies

**Decision**: No new Hex or npm package. Font files and the Noto Music subset are vendored assets
(R-03, R-04); the ICO generation uses the Playwright Chromium already declared in
`.autonomous.toml`. `.autonomous.toml`, `mise.toml` and `compose.yaml` are unchanged.

**Rationale**: Constitution "simplest solution"; no tool installation by hand.

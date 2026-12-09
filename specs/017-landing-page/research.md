# Research: Public Landing Page

**Feature**: `017-landing-page` (breakdown `008-design-system/008-landing-page`) | **Date**: 2026-12-09

The Technical Context of [plan.md](./plan.md) has no open `NEEDS CLARIFICATION` items: the stack is
fixed by the constitution and `.autonomous.toml`, and the spec's Clarifications settle every
behavioral question. The decisions below settle *how* each requirement is built on the existing
code base.

## Starting point (what exists today)

- `GET /` is `PageController.sign_in` behind the `:redirect_if_authenticated` pipeline
  (`lib/guitar_ritual_web/router.ex`). It renders `page_html/sign_in.html.heex` in
  `Layouts.public centered`, sets `cross-origin-opener-policy: same-origin-allow-popups`, reads
  `return_to` (through `GuitarRitualWeb.ReturnTo.sanitize/1`), `outcome` and the `:restricted`
  flash.
- Everything that "goes to sign-in" points at `/`:
  - `UserAuth.sign_in_path/1` (`~p"/"` and `"/?" <> URI.encode_query(return_to: …)`) used by the
    `require_authenticated` plug and the LiveView `on_mount`/revalidate hook (session expiry).
  - `UserAuth.log_out_user/1` redirects to `~p"/"` (sign-out).
  - `AuthHTML.continue_href/2` (`~p"/?#{[outcome: outcome]}"`) — the popup-in-a-tab fallback.
  - `assets/js/sign_in.ts` line ~113 navigates to `` `/?outcome=${…}` ``.
  - `assets/js/practice/engine.ts` line ~1022 renders `#practice-sign-in-link` with `href: "/"`.
- `ReturnTo.excluded?/1` rejects `""` (root), `/sign-out`, `/auth`, `/auth/*`,
  `/__simulated_google/*`, `/__test__/*`; `sign_in.ts#isSafeInternalPath` mirrors it.
- Back links on terms, privacy, 404, 500 and the root layout's `#server-error` point at `~p"/"`
  (spec: they stay).
- Signed-out documents carry no `data-theme` (`Layouts.theme_attrs(nil, _) == []`), so they follow
  the system scheme through `tokens.css`' `@media (prefers-color-scheme: light)` block.
- `assets/css/app.css` is split into `/* @tokens-only begin X */ … end X */` blocks that
  `stylesheet_tokens_test.exs` checks for color literals and raw units; literal lengths live in
  separate commented blocks after each one.
- `assets/css/tokens.css` must be byte-identical to `docs/system-design/tokens.css`
  (`design_tokens_test.exs`), whose values come from `tokens.json` / `tokens.light.json`.
- `catalog_coverage_test.exs` renders each screen with locale `xx` and requires every visible
  text node and text attribute to look like a catalog key — so even sample numbers must be
  catalog strings.
- The practice screen is client-rendered by `assets/js/practice/render.ts` with classes such as
  `practice-block-item`, `practice-timer-card`, `metronome-indicator`; there is no server
  component for it.
- E2E helpers: `e2e/support/screens.ts` (`SCREENS`, `SIGNED_OUT_SCREENS`, `FOUNDATION_SCREENS`,
  all listing `/` as "sign-in"), `e2e/support/layout.ts#expectLayoutSound`, `@axe-core/playwright`.

## R-01 — Routes: `/` is the landing page, `/sign-in` is the sign-in screen

**Decision**: In `router.ex`, the `[:browser, :redirect_if_authenticated]` scope gains
`get "/sign-in", PageController, :sign_in` and `get "/", PageController, :landing` replaces the
old root route. `PageController.landing/2`:

1. (signed-in visitors never reach it: the pipeline already sends them to `/plan`);
2. if `params["return_to"]` is present, redirects to `/sign-in` with
   `return_to=ReturnTo.sanitize(value)` (or bare `/sign-in` when the value is not a safe path);
3. otherwise renders `:landing` with the landing layout.

A stale or expired session is already turned into "signed out" by `fetch_current_scope/2`
(token removed from the cookie), so it falls through to step 2/3 with no notice.

All producers of "go to sign-in" move to `/sign-in` in the same change:
`UserAuth.sign_in_path/1`, `UserAuth.log_out_user/1`, `AuthHTML.continue_href/2`,
`sign_in.ts` fallback navigation, `practice/engine.ts` sign-in link.
`ReturnTo.excluded?/1` and `isSafeInternalPath` add `/sign-in` (and keep `/`).

**Rationale**: Reuses the existing gate pipeline unchanged; one new action; the sign-in action
keeps its COOP header and assigns byte-for-byte. Forwarding the *sanitized* value means the
redirect never reflects an arbitrary string into `Location`, while every legitimate old link
(`/?return_to=%2Fpractice`) arrives unchanged.

**Alternatives considered**:
- *Keep sign-in at `/` and put the landing at `/welcome`*: contradicts the breakdown ("the root
  address now shows a public landing page").
- *Forward the raw `return_to`*: `/sign-in` re-sanitizes anyway, but reflecting unvalidated input
  into a redirect is avoidable at no cost.
- *Also forward `/?outcome=`*: every producer of that link moves in the same deploy; the spec
  only requires `return_to` forwarding (FR-001). An `outcome` param on `/` is ignored and the
  landing page renders.

## R-02 — Rendering: a controller page with its own layout, not a LiveView

**Decision**: `PageController.landing` renders `page_html/landing.html.heex` (embedded by
`PageHTML`) inside a new `Layouts.landing/1` function component (sticky top bar, `<main id="main">`,
footer), not `Layouts.public`. Landing-specific pieces (fact, feature card, step, question,
illustrations, demo frame) are function components in a new
`lib/guitar_ritual_web/components/landing_components.ex`, imported by `PageHTML`.

**Rationale**: The page has no server state and no events; a LiveView would open a websocket
per anonymous visitor for nothing (Principle VI: simplest solution). A dedicated layout keeps the
public layout of sign-in/terms/privacy untouched and keeps every landing-only class out of the
other screens (FR-013).

**Alternatives considered**: LiveView (`live "/", LandingLive`) — rejected, no benefit, more load;
reusing `Layouts.public` — rejected, its top bar has no anchor links or actions, and changing it
would affect the sign-in screen.

## R-03 — The demo: a pure TypeScript state model plus a small DOM driver

**Decision**: New `assets/js/landing.ts` exporting:

- `DemoState = {running, remainingMs, beat, beatElapsedMs}` with
  `TIMER_START_S = 462` (07:42), `BPM = 104`, `BEAT_MS = 60000 / 104 ≈ 576.92`, `BEATS = 4`;
- pure `advance(state, dtMs)`: when running, subtracts `dt` from `remainingMs` (wrapping from
  `0` back to `TIMER_START_S * 1000`) and advances `beat` by whole `BEAT_MS` periods modulo 4;
  when paused returns the state unchanged;
- `formatTimer(ms)` → `"mm:ss"` (ceil to the second shown, so it reads 07:42 → 07:41 after 1 s);
- `initLanding(doc)` called from `app.ts` (no-op unless `#landing-demo` exists), which
  (a) reads `matchMedia("(prefers-reduced-motion: reduce)")` once to choose the initial
  `running`, (b) drives `advance` from `requestAnimationFrame`, resetting the last timestamp on
  resume and on `visibilitychange → visible` so hidden time is never counted, (c) writes only the
  timer text and the `data-current` attribute of the current beat element, (d) wires the
  pause/resume toggle, (e) runs the top-bar controller of R-04.

No `AudioContext`, no import of `practice/metronome.ts` or `practice/audio.ts` — a Vitest test
asserts both.

**Rationale**: The demo is a picture, not the metronome (spec Clarifications): Principle III
limits do not apply, so a frame-loop is adequate and the audio engine must not be used. The pure
model makes every acceptance scenario (count-down, 104 bpm, wrap at 00:00, pause/resume, hidden
tab, reduced motion) a deterministic Vitest test with fake time. `requestAnimationFrame` is
naturally suspended in background tabs; resetting the timestamp on return makes "continues from
where it stopped" exact rather than jumping.

**Alternatives considered**:
- *CSS animation only*: cannot count a timer down in text, and pausing/resuming from exact values
  needs script anyway.
- *`setInterval`*: keeps firing (throttled) in background tabs, so the demo would advance while
  hidden.
- *A LiveView hook*: the page has no LiveView (R-02). The constitution's "practice engine as a
  LiveView hook" row governs the practice engine, which this is not.

## R-04 — "Start free" visibility (single primary in view) with `IntersectionObserver`

**Decision**: The top bar's `#landing-start-free` is server-rendered with the `hidden` attribute
(not visible, not focusable, not in the accessibility tree). `landing.ts` observes
`#landing-hero-cta` and `#landing-closing-cta` with one `IntersectionObserver`
(`threshold: 0`, root = viewport) and keeps a set of intersecting targets; `hidden` is removed
only when the set is empty. The sticky top bar's own height is excluded through
`rootMargin: "-<bar height>px 0px 0px 0px"`, measured on init and on resize, so a CTA hidden
behind the bar counts as out of view. No JS → stays hidden (spec edge case).

**Rationale**: Exactly the spec rule ("hidden while either primary button is at least partly in
the viewport"); event-free, no scroll listeners; `hidden` satisfies "not rendered visibly and not
focusable" with no extra ARIA.

**Alternatives considered**: scroll-position thresholds (fragile with fluid type and zoom);
CSS-only `animation-timeline: view()` (cannot express "either of two elements", and not all
supported browsers implement it; it would also not remove focusability).

## R-05 — Reduced motion and anchor scrolling

**Decision**: The demo reads `prefers-reduced-motion` once at load (R-03). Smooth anchor scrolling
is CSS: `html:has(body.landing) { scroll-behavior: smooth }` inside
`@media (prefers-reduced-motion: no-preference)`; with reduce it stays `auto` (instant).
Section `scroll-margin-top` equals the top-bar height so headings are not hidden under the sticky
bar. The topbar.js progress bar is unaffected (no navigation happens on anchors).

**Rationale**: No script for scrolling; the preference is honored by the platform; `:has()` keeps
the rule scoped to the landing document only (FR-013).

**Alternatives considered**: JS `scrollIntoView({behavior})` on every anchor click — more code,
breaks middle-click/copy-link semantics.

## R-06 — Landing-only effects isolated by class prefix and stylesheet block

**Decision**: All landing styles live in `app.css` in a new
`/* @tokens-only begin landing */ … /* @tokens-only end landing */` block, followed by a
commented literal block "Landing page lengths and effects (017)" for values that are not tokens:
fluid sizes (`clamp(40px, 6.2vw, 84px)`, `clamp(30px, …, 48px)`), radii 20 / 28, the glow shadow
geometry (`0 12px 40px -8px`, `0 60px 140px -40px`), the 104 px fret spacing, the 82 % bar
opacity / 14 px blur, widths 1240 / 1120 / 880 / 640 and the nav-links breakpoint. Colors never
appear as literals: glows and the translucent bar use
`color-mix(in srgb, var(--gr-color-accent-default) 20%, transparent)` etc., fret lines use
`color-mix(in srgb, var(--gr-color-text-primary) 3%, transparent)`, so both themes adapt and the
color-literal test keeps passing.

Every selector in both landing blocks starts with `.landing` (or `html:has(body.landing)`);
the classes rendered by the landing templates for effects are `landing-*`. Enforcement:

1. ExUnit `stylesheet_tokens_test.exs` — every selector inside the landing blocks is scoped to
   `.landing…`; no selector outside them uses a `landing-` class; the values `20px`/`28px` radius,
   the gradient-word and glow declarations appear only inside the landing blocks.
2. ExUnit `public_pages_test.exs` (extended) — sign-in, terms, privacy, offline, 404, 500, plan,
   exercises, exercise editor and practice render no element whose class contains `landing`.
3. Playwright `landing-isolation.spec.ts` — on the same screens in the browser, no element has
   a `landing-` class, a computed `border-radius` of 20 px or 28 px, a `background-clip: text`
   gradient, or the glow box-shadow.

**Rationale**: Makes FR-013 mechanically verifiable at three levels (source, server HTML, computed
style) without a second stylesheet bundle (AGENTS.md: only `app.css`/`app.js` are supported).

**Alternatives considered**: a separate `landing.css` bundle (not supported by the asset
pipeline guidelines); inline `style` attributes (untestable, and duplicates per element).

## R-07 — Two new color tokens: `color.bg.band` and `color.bg.surface-tint`

**Decision**: Add to `docs/system-design/tokens.json` (dark) and `tokens.light.json` (light),
regenerate the matching lines in `docs/system-design/tokens.css`, and copy the file byte-for-byte
to `assets/css/tokens.css` (all three theme blocks: `:root`, `:root[data-theme="light"]`,
`@media (prefers-color-scheme: light) :root:not([data-theme])`):

| Token | CSS variable | Dark | Light |
|---|---|---|---|
| `color.bg.band` | `--gr-color-bg-band` | `#181922` | `#e9e9f1` |
| `color.bg.surface-tint` | `--gr-color-bg-surface-tint` | `#1f2030` | `#eef0fb` |

Contrast on the band (the only surface text sits on): `text.tertiary` `#a3a5b8` on `#181922`
≈ 7.2:1; `text.tertiary` `#5b5e73` on `#e9e9f1` ≈ 5.3:1; `text.primary` higher in both. A new
ExUnit test computes WCAG relative-luminance contrast for `text.{primary,secondary,tertiary}` on
both new tokens in both themes and asserts ≥ 4.5:1; axe repeats it in the browser.

**Rationale**: DS-03 § 25.2 asks for exactly these token names; spec FR-018 requires light values.
The design-token test pins docs and assets together, so the docs files are the source.

**Alternatives considered**: `color-mix()` from existing tokens (would not match the designed
`#181922`/`#1f2030` exactly and leaves the design's proposal unimplemented); literals in the
landing block (forbidden by the stylesheet test, and DS-03 says to add tokens).

## R-08 — Copy: Gettext `landing.*` ids, interim values, nothing hard-coded

**Decision**: Every landing string is a Gettext id in `priv/gettext/default.pot` with `pt_BR` and
`en` translations. Design camelCase keys are snake-cased (`landing.signIn` → `landing.sign_in`,
`landing.startFree` → `landing.start_free`, `landing.hero.titleHighlight` →
`landing.hero.title_highlight`) as `catalog_test.exs` requires `^[a-z0-9_]+(\.[a-z0-9_]+)+$`
(same rule as 013 R-06). Ids naming unshipped capabilities get the interim values listed in
[contracts/catalog-keys.md](./contracts/catalog-keys.md); the design catalog
`docs/system-design/strings.*.json` is left unchanged (it is the target copy for when those
waves ship), and the two new tokens are its only docs change besides `06-screens.md`'s status
line.

Sample values shown in the demo and illustrations (block names, `07:42`, `104`, `bpm`, beat
numbers, fact values `3`/`0`/`1`) are catalog strings too (`landing.demo.*`,
`landing.facts.*.value`), so `catalog_coverage_test.exs` covers the landing page with no
exception added. The headline is one interpolated id (`landing.hero.title` with `%{ritual}`)
rendered by the sentinel-split technique already used for `PageHTML.agreement/1`, so the
gradient word is wrapped in `<span class="landing-gradient-word">` without `raw/1`.

Pause/resume labels are server-rendered into `data-label-pause` / `data-label-resume` on the
toggle button; `landing.ts` swaps the visible label from those attributes, so the client catalog
(`assets/js/i18n/locales/*.json`) needs no landing keys.

**Rationale**: Principle V (no hard-coded text, PT and EN); a single source per string; reuses the
existing coverage test as the enforcement for FR-016; forbidden-word scan (SC-007) is a simple
ExUnit/Playwright text assertion over the rendered page.

**Alternatives considered**: client-catalog keys for the two labels (duplicates the strings in a
second catalog); editing `strings.*.json` to interim copy (loses the designed target copy).

## R-09 — Demo and illustrations: static markup that reuses the product's classes

**Decision**: The demo frame and the three card illustrations are server-rendered HEEx in
`landing_components.ex` with fixed sample data, using the product's real component classes:
practice block list (`practice-block-item`, `practice-block-number`, `practice-block-name`,
`practice-block-meta`, category color custom properties), timer card (`card practice-timer-card`,
`gr-numeral`), metronome (`metronome`, `metronome-indicator`, `metronome-bpm`), the plan board's
day columns/blocks for "Weekly plan", the clip position bar for "Video clips" and the
clean-tempo entry token for "Metronome and clean tempo". Where an existing selector is scoped
to its screen (e.g. `.practice-screen …`), the landing markup includes that scope class on the
frame wrapper rather than duplicating rules. Only layout/scale rules are added under `.landing-*`.

Accessibility shape:

```text
<figure id="landing-demo" role="img" aria-label={landing.demo.alt}>
  <div class="landing-demo-frame" inert aria-hidden="true"> … sample parts … </div>
</figure>
<button id="landing-demo-toggle" type="button" class="outline-button" aria-pressed="false" hidden …>
```

`inert` removes focus and pointer interaction from the contents; the image role with
`aria-label` gives the single description (role `img` makes children presentational, and
`aria-hidden` on the inner wrapper backs that up). Illustrations are `aria-hidden="true"` and
`inert`. The timer is never in a live region. The toggle is `hidden` in the server HTML and
revealed by `landing.ts`, so without script the demo shows its starting (paused) state and no
dead button.

**Rationale**: "Built from the product's real components" (FR-009) while staying static and
cheap; the practice engine is not mounted (it needs a signed-in session and the audio engine).

**Alternatives considered**: screenshots/SVG images (go stale as the product changes; not "real
components"); mounting `PracticeEngine` with sample data (pulls in audio, outbox and storage).

## R-10 — Responsive layout 320–1920

**Decision**: Container `min(1240px, 100% - 2 × gutter)`; sections use CSS grid with
`repeat(auto-fit, minmax(…, 1fr))` so they collapse to one column without breakpoints: feature
cards (`minmax(min(100%, 340px), 1fr)`, wide card spans 2 columns only when 2+ columns exist via
`@container`/`:has` rule), facts (`minmax(min(100%, 140px), 1fr)` → 4/2/1 per row), demo panels
(`minmax(min(100%, 260px), 1fr)` → stacked list, timer, metronome). The top-bar anchor nav is
`display: none` below 900 px (the width at which the lockup, three links and two buttons fit one
line at 200 % text zoom is checked by the layout spec). Long words wrap with
`overflow-wrap: anywhere` on headings; the headline uses `text-wrap: balance`.

**Rationale**: Spec Clarification "every section stacks into a single column"; the existing
`expectLayoutSound` helper (no horizontal overflow, overlap or clipping) checks it at
320/360/768/1280/1920 (SC-005).

**Alternatives considered**: a separate mobile template (duplication); many fixed breakpoints
(harder to keep overflow-free at 200 % zoom).

## R-11 — Theme

**Decision**: No code change: the landing page is rendered only signed out, so
`Layouts.theme_attrs/2` emits no `data-theme` and `tokens.css` follows the system scheme. All
landing colors are tokens or `color-mix()` of tokens (R-06, R-07). `theme_pages_test.exs` adds the
landing (`/`) and `/sign-in` to the "signed-out root has no `data-theme`" checks; Playwright runs
axe with `colorScheme: "light"` and `"dark"`.

**Alternatives considered**: forcing dark on the landing (spec FR-018 requires following the
system).

## R-12 — Test strategy

**Decision** (all automatable; nothing manual is a task):

- **ExUnit** (against compose `db`):
  `page_controller_test.exs` (landing signed out/stale session; signed in → `/plan`;
  `/?return_to=/practice` → `/sign-in?return_to=%2Fpractice`; unsafe `return_to` → `/sign-in`;
  `/sign-in` renders sign-in with COOP header; signed in `/sign-in` → `/plan`), new
  `landing_test.exs` (section order by id, exactly 3 cards / 4 facts / 3 steps (ordered list) /
  4 `<details>` closed, single gradient word, CTA hrefs, nav landmark label, no forbidden words in
  pt_BR and en, no testimonials/user counts, demo `role=img` + `inert`, toggle and Start free
  `hidden`), `user_auth_test.exs` (restricted and session-expiry redirects now `/sign-in…`),
  `session_controller_test.exs` (sign-out → `/sign-in`), `return_to_test.exs` (`/sign-in`
  rejected), `auth_controller_test.exs` (continue href `/sign-in?outcome=…`),
  `catalog_test.exs` (landing ids have en + pt_BR msgstrs; interim values), `catalog_coverage_test.exs`
  (`landing: "/"`, `sign_in: "/sign-in"`), `public_pages_test.exs` (no `landing` class elsewhere),
  `stylesheet_tokens_test.exs` (landing block scoping), `design_tokens_test.exs` + new contrast test
  (R-07), `theme_pages_test.exs`.
- **Vitest**: new `assets/test/landing.test.ts` (advance/format/wrap/104 bpm/pause-resume/hidden
  tab/reduced motion/no AudioContext/no metronome import/top-bar controller with a fake
  `IntersectionObserver`/no-op without `#landing-demo`); `sign_in.test.ts` (`/sign-in` is not a
  safe destination; fallback navigates to `/sign-in?outcome=…`); `practice_engine` or render test
  for the sign-in link href.
- **Playwright 1.65.2**: new `landing.spec.ts` (US1, US2), `landing-demo.spec.ts` (US3, SC-004),
  `landing-layout.spec.ts` (US4, SC-005 at 320/360/768/1280/1920 + 200 % zoom), `landing-a11y.spec.ts`
  (axe dark/light, keyboard tab order, single primary in view at several scroll positions,
  JS-disabled context), `landing-isolation.spec.ts` (FR-013). Existing specs that `goto("/")`
  expecting the sign-in screen switch to `/sign-in`; `screens.ts` lists `/` as "landing" and
  `/sign-in` as "sign-in".

**Alternatives considered**: relying on axe alone for the single-primary rule (axe cannot know
it); visual snapshot tests (brittle; the designer's review is a pre-merge manual check instead).

## R-13 — Dependencies and tooling

**Decision**: No new Hex or npm package and no new tool. `IntersectionObserver`, `inert`,
`:has()`, `color-mix()`, `backdrop-filter`, `text-wrap: balance` are supported by the browsers
the product targets and by Playwright 1.65.2 Chromium (declared in `.autonomous.toml`). Where
`backdrop-filter` is unsupported the bar falls back to the opaque `bg.page` (`@supports`).

**Alternatives considered**: a scroll-spy / carousel library (not needed); an animation library
(the demo is two text/attribute updates per frame).

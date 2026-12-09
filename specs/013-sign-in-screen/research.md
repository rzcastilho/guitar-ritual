# Research: Sign-in Screen

**Feature**: `013-sign-in-screen` (breakdown `008-design-system/004-sign-in-screen`) | **Date**: 2026-12-09

No item in Technical Context was left as NEEDS CLARIFICATION; the decisions below settle every
design choice the spec leaves to the plan. Each lists the decision, why, and what was rejected.

## Starting point (what exists today)

| Surface | File | Current state |
|---|---|---|
| Sign-in screen | `lib/guitar_ritual_web/controllers/page_html/sign_in.html.heex` | `Layouts.public` + `.page_header` with "Bem-vindo…" `h1`, three loose paragraphs (`#introduction`, `#social-only`, `#data-used`), one polite region `#sign-in-notice` holding all four notices (`#notice-restricted` via `:if`, `#notice-canceled/failed/blocked` via `hidden`), `#google-sign-in` dark (inverse) pill button with `google-g.svg`, `ul.legal-links`. |
| Controller | `lib/guitar_ritual_web/controllers/page_controller.ex` | `sign_in/2` assigns `return_to` (sanitized), `outcome` (`:canceled`/`:failed`/nil from `?outcome=`), `restricted?` (flash `:restricted`); sets COOP `same-origin-allow-popups`. Unchanged by this feature. |
| Client | `assets/js/sign_in.ts` | State machine `idle → waiting → canceled/failed/blocked`; `render()` toggles `hidden` on the four notice ids, swaps the button label between `data-label-initial` / `data-label-retry` (retry only for canceled/failed), hides restricted when `state !== "idle"`. Already satisfies FR-006 clearing and "restricted never comes back". |
| Terms / privacy | `page_html/{terms,privacy}.html.heex` | `Layouts.public`; legacy `.provisional-notice` (2 px `currentColor` box, `0.5rem` radius). |
| Popup outcome page | `auth_html/outcome.html.heex` + `Layouts.popup/1` | `<main class="container">` (legacy `.container`, rem paddings), no top bar. |
| 404 / 500 | `error_html/{404,500}.html.heex` | Already use the 010 shell (`top-bar`, `brand_lockup mode={:text}`, `gr-container page-main`). Only their link/paragraph styling needs a check. |
| Offline page | `page_html/offline.html.heex` | Self-contained document (served by the service worker), inline `<style>` with **hand-copied** token values, no top bar, `max-width: 36rem`. |
| Styles | `assets/css/app.css` | Legacy block lines ~185–260 (`.provisional-notice`, `.legal-links`, first `.google-button`, `#sign-in-notice:empty`, `.sign-in-notice*`, `#sign-in-outcome`), plus `.container` (~93). Shared-components `.google-button` (~2309) paints the inverse (dark) surface. |
| Catalog | `priv/gettext/{default.pot, pt_BR, en}` | `sign_in.*` ids with pre-design copy; English server catalog is partial (28 entries). Key pattern enforced by `test/guitar_ritual_web/catalog_test.exs`: `^[a-z0-9_]+(\.[a-z0-9_]+)+$`. |

## R-01 — Layout: flex-wrap two columns, no breakpoint

- **Decision**: The sign-in `<main>` content is one `div#sign-in-layout` (`display: flex;
  flex-wrap: wrap; gap: var(--gr-space-10); justify-content: center; align-items: center;
  max-inline-size: var(--gr-size-container-narrow); margin-inline: auto`) with two children:
  `section#sign-in-intro` (`flex: 1 1 380px`) and `section#sign-in-card` (`flex: 1 1 360px;
  max-inline-size: 440px`). Vertical centering: `Layouts.public/1` gains
  `attr :centered, :boolean, default: false`; when true, the top bar, banner and `<main>` are
  wrapped in `div.public-page` (`display: flex; flex-direction: column; min-block-size: 100dvh`)
  and `<main>` gets the modifier `page-main-centered` (`flex: 1; justify-content: center`).
  Only the sign-in page and the popup page pass `centered`. Both `flex-basis` values are
  `min()`-clamped (`flex-basis: min(380px, 100%)`) so neither column forces overflow at 320.
- **Rationale**: Matches the clarified rule exactly (P §1.2 "no fixed breakpoint"): side by side
  while 380 + 24 + 360 fits, wrap otherwise; DOM order gives introduction first when stacked.
- **Alternatives**: CSS grid with `auto-fit`/`minmax` (equal tracks; cannot express 380 vs 360
  bases with a 440 cap on one column); a media query at ~800 px (contradicts "no fixed
  breakpoint").

## R-02 — Headline size: 28 below 640, 44 otherwise

- **Decision**: `#sign-in-headline { font: var(--gr-font-weight-bold) var(--gr-font-size-hero)/
  var(--gr-font-line-height-display) var(--gr-font-family-display) }` and
  `@media (max-width: 639.98px) { font-size: 28px }`. 28 has no font-size token (closest are
  `h1` 36 and `title` 26); the literal is placed in a block **outside** the `@tokens-only`
  markers with a comment citing `05-brand.md` §1.1 (phone wordmark size), so
  `stylesheet_tokens_test.exs` stays green.
- **Rationale**: Spec clarification fixes 28/640 as testable values; this is the only literal
  size the feature adds.
- **Alternatives**: `calc(var(--gr-font-size-h1) - var(--gr-space-4))` (= 28 but obscures
  intent; couples type to spacing); `clamp()` fluid type (headline would not be exactly 28 at
  360 / 44 at 1440 as SC-008 checks).

## R-03 — Notices: one shared component, two live regions

- **Decision**: New function component `notice/1` in
  `lib/guitar_ritual_web/components/state_components.ex` (the module already holding shared
  state components) with `attr :kind, :atom, values: [:info, :neutral, :error]`, `attr :id`,
  `attr :hidden`, slots `:title` and `:inner_block`. Markup:
  `<div id class="notice notice-{kind}" hidden>` + optional decorative icon
  (`hero-information-circle` for neutral, `hero-exclamation-triangle` for error, none for info;
  `aria-hidden="true"`) + `<p><strong class="notice-title">title</strong> text</p>`.
  The card holds two sibling regions at its top:
  - `div#sign-in-notice` `role="status" aria-live="polite" aria-atomic="true"` → restricted
    (`:if={@restricted?}`), canceled, blocked;
  - `div#sign-in-alert` `role="alert" aria-live="assertive" aria-atomic="true"` → failed.
  Both regions collapse when they contain no visible notice (`:not(:has(> :not([hidden])))
  { display: none }`) so an empty region adds no gap. Notice ids stay `notice-restricted`,
  `notice-canceled`, `notice-failed`, `notice-blocked` so `sign_in.ts` and the 002 specs keep
  their selectors.
- **Rationale**: FR-008 needs separate polite/assertive regions; regions must exist in the DOM
  before content changes for screen readers to announce toggled content, so notices are toggled
  with `hidden` inside always-present regions (current pattern). Title and text sit in one
  paragraph so the announcement reads as one sentence pair. The component is reused by "block
  time is up" later (N §8).
- **Alternatives**: one region whose role flips between `status` and `alert` (role changes are
  not reliably re-announced; clarification explicitly requires separate regions); rendering
  notices client-side from the JS catalog (duplicates server Gettext strings; breaks no-JS
  `?outcome=` fallback).

## R-04 — Client changes in `sign_in.ts`: none to the state machine

- **Decision**: Keep `initSignInScreen` logic; it already (a) hides every notice while
  `waiting`, (b) never re-shows restricted after an attempt, (c) uses the retry label only for
  `canceled`/`failed`, (d) shows `blocked` with the initial label. Only change: the failed notice
  now lives in `#sign-in-alert`, which the code reaches by id already. Add Vitest cases in
  `assets/test/sign_in.test.ts` that pin these four behaviours against the new markup (two
  regions; failed in the alert region; at most one visible notice for every transition).
- **Rationale**: FR-015 "keep existing sign-in, session and return-address behavior"; the
  presentation change is in markup and CSS.
- **Alternatives**: rewriting the hook as a LiveView (the page is a controller page with
  COOP/popup handling; no benefit, more risk).

## R-05 — Google button: light variant, brand-fixed colors

- **Decision**: `button#google-sign-in.google-button` becomes the Google "light" button: `#FFFFFF`
  fill, 1 px `#747775` border, `#1F1F1F` label, Roboto-like weight via `--gr-font-family-body`
  500, multicolor "G" `google-g.svg` at 20 (unchanged asset), `inline-size: 100%`,
  `min-block-size: var(--gr-size-target-min)`, `border-radius: var(--gr-radius-pill)` (Google
  permits pill and rectangle shapes), hover `#F8FAFF`-ish overlay per Google guidelines
  (`#1F1F1F` at 8 %), focus ring from `--gr-focus-ring-*`. The three Google colors are literal
  hex values in a block **outside** `@tokens-only`, commented "fixed by Google's sign-in branding
  guidelines; identical in both themes". The legacy first `.google-button` block (~line 203) and
  the inverse-surface rule in shared components (~line 2309) are removed/replaced.
  `aria-busy="true"` while waiting keeps the existing `cursor: progress`.
- **Rationale**: FR-005 requires the light variant, identical in both themes; tokens would flip
  with the theme. Contrast `#1F1F1F` on `#FFFFFF` ≈ 16.8:1; the `#747775` border on the dark
  surface `#1c1d27` and light surface `#ffffff` both exceed the 3:1 non-text contrast.
- **Alternatives**: theme tokens `bg.inverse`/`text.on-inverse` (today's look; flips with theme,
  violates FR-005); Google's GIS-rendered iframe button (needs Google's script, changes the
  sign-in flow — FR-015).

## R-06 — Catalog keys: design keys mapped to the Gettext key pattern

- **Decision**: Server Gettext (`default` domain) is the catalog for this server-rendered screen.
  Design keys are used verbatim when they already match the enforced pattern and are
  snake-cased otherwise: `login.withGoogle` → `login.with_google`, `login.retryWithGoogle` →
  `login.retry_with_google`, `login.dataUse` → `login.data_use`. `login.restricted` is split into
  `login.restricted.title` + `login.restricted.text` (first / second sentence, copy unchanged).
  New `login.feature.plan.title` ("Plano"/"Plan") and `login.feature.progress.title`
  ("Progresso"/"Progress"). The blocked notice keeps its existing ids
  `sign_in.notice.blocked.title/body` (copy unchanged; it is not a design key), and the popup
  page keeps `sign_in.popup.*`. The full mapping is in
  [contracts/catalog-keys.md](./contracts/catalog-keys.md). All keys get pt_BR **and** en
  `msgstr`s (the en server catalog is otherwise partial). The design files
  `docs/system-design/strings.{pt-BR,en-US}.json` gain the two new feature titles and the split
  restricted keys so the design catalog and the product catalog list the same copy.
  Obsolete ids removed in the same change: `sign_in.heading`, `sign_in.introduction`,
  `sign_in.social_only`, `sign_in.data_used`, `sign_in.google_button`,
  `sign_in.google_button_retry`, `sign_in.notice.restricted`, `sign_in.notice.canceled.*`,
  `sign_in.notice.failed.*`, `legal.terms_link`, `legal.privacy_link` (only used by the sign-in
  template).
- **Rationale**: `catalog_test.exs` rejects camelCase msgids; keeping one key family (`login.*`)
  per design section makes SC-006 checkable by prefix.
- **Alternatives**: relaxing the key regex (weakens an existing gate for one screen); keeping
  the `sign_in.*` ids with new copy (loses the 1:1 trace to the design catalog the spec asks
  for).

## R-07 — Agreement line with two links from one interpolated string

- **Decision**: `login.agreement` msgstr keeps the design placeholders as Gettext bindings:
  "Ao entrar, você concorda com os %{terms} e a %{privacy}." / "By signing in, you agree to the
  %{terms} and the %{privacy}.". A `PageHTML.agreement/1` component translates it with sentinel
  bindings (`terms: "\u001Fterms\u001F"`, `privacy: "\u001Fprivacy\u001F"`), splits on
  `\u001F`, and renders text segments as escaped text and the `terms` / `privacy` segments as
  `<.link id="terms-link" href={~p"/terms"}>` / `<.link id="privacy-link" href={~p"/privacy"}>`
  with `login.terms` / `login.privacy` labels. A catalog test asserts both placeholders occur
  exactly once in pt_BR and en.
- **Rationale**: keeps word order translatable (Principle V: a third language needs only new
  text) with no `raw/1` on translated content.
- **Alternatives**: three msgids concatenated (breaks word order in other languages); `raw` with
  HTML in the msgstr (unsafe pattern; links inside catalog text).

## R-08 — Introduction list icons

- **Decision**: Heroicons via the existing `<.icon>`: plan `hero-calendar-days`, practice
  `hero-musical-note`, progress `hero-chart-bar`, each `size-[22px]`, color
  `--gr-color-accent-default`, `aria-hidden="true"` (the `<.icon>` span gets it explicitly).
- **Rationale**: the design's icon set lists calendar, music note and bar chart (`01-foundations`
  §6); 22 is in the "feature lists" range; icons are decorative so the title carries meaning.
- **Alternatives**: hand-drawn inline SVGs at 1.8 stroke (more markup for no testable gain;
  the product already uses Heroicons everywhere else). *Note:* `01-foundations` §6 says "an icon
  takes the color of the text beside it"; the screen-level spec (§19) overrides that here with
  the accent color, which meets 3:1 non-text contrast in both themes (`#a5a8ff` on `#14151c`,
  `#4f52c9` on `#f4f4f8`).

## R-09 — Public pages adopt the foundations

- **Decision**:
  - **Terms / privacy**: keep `Layouts.public`; wrap content in an `article.prose-page`
    (max `--gr-size-text-measure` 640, body 15/1.45, `h1` `--gr-font-size-h1` display 700); the
    provisional note becomes `<.notice kind={:info} id="provisional-notice">` keeping
    `role="note"` on the wrapper (content unchanged); "Voltar ao início" link uses the 010
    link styles. Legacy `.provisional-notice` and `.legal-links` rules deleted.
  - **Popup outcome page**: `Layouts.popup/1` renders the brand-only top bar (`brand_lockup
    mode={:text}` — no account data) and `<main id="main" class="gr-container page-main
    page-main-centered">`; `.container` and `#sign-in-outcome { text-align }` legacy rules
    deleted (the outcome block is centered by the new modifier). `Layouts.popup/1` is the only
    remaining user of `.container` (verified with `grep`), so the `.container` rule and its two
    dead `.container:has(...)` selectors (~lines 506 and 1450 of `app.css`, whose screens now
    render inside `gr-container`) are deleted too.
  - **404 / 500**: already on the shell; aligned with terms/privacy via the same
    `article.prose-page` wrapper; no other change.
  - **Offline page**: stays self-contained (one cached response; Principle I), but its inline
    `<style>` is generated at compile time in `PageHTML` from `assets/css/tokens.css` (all three
    theme blocks, byte-identical to the design file) + `assets/css/fonts.css` (same-origin
    `@font-face`, `font-display: swap`; system fallback when offline and not in HTTP cache) + a
    new `assets/css/offline.css` written only with `var(--gr-*)` tokens (body, top bar,
    lockup, centered main, `h1`, pill primary link). `@external_resource` on all three files
    recompiles on change. The page gains the brand-only top bar (inline `pick_symbol` SVG + text
    wordmark; no `src`). The hand-copied token block is deleted.
- **Rationale**: FR-012 + SC-008 "no legacy old-look classes"; the service worker caches only
  `/offline`, so linking `app.css` would break the page offline (assets are digested and not
  cached). Generating from the token files removes the duplicated values that were the "old
  look" risk. The Dockerfile copies `assets/` before `mix compile`, so compile-time reads work
  in release builds.
- **Alternatives**: precache `app.css` + fonts in the service worker (digested URLs change per
  deploy, cache invalidation logic, larger SW surface; R-13 of 001 limited the SW to one
  response); linking `app.css` on the offline page (fails exactly when the page is needed).

## R-10 — Legacy-class check (SC-008)

- **Decision**: A single list `@legacy_classes ~w(container provisional-notice legal-links
  sign-in-notice sign-in-notice-title)` checked by an ExUnit test over the six pages (`/`,
  `/terms`, `/privacy`, `/offline`, 404, 500) and the popup outcome page, and by a Playwright
  assertion in `sign-in-screen.spec.ts`; a stylesheet test asserts none of these selectors
  remains in `app.css`. The offline page's `<style>` must equal the compiled
  tokens + fonts + offline string (no hand-written values). `page-header` is a current 010
  shell component (plan, practice) and is not legacy; the sign-in page simply stops using it.
- **Rationale**: turns "no page keeps the old look" into a mechanical check; the visual side
  stays a pre-merge manual check (SC-005).
- **Alternatives**: screenshot diffs (flaky across font rendering; SC-005 is explicitly a human
  check).

## R-11 — Theme on public pages

- **Decision**: No change. Signed-out pages, error pages, the popup page and the offline page
  render no `data-theme` and follow `prefers-color-scheme` through `tokens.css`; signed-in
  visits to terms/privacy keep `theme_attrs/2` (011). The sign-in top bar has no theme control.
- **Rationale**: spec clarification "same theme resolution the public pages already use".
- **Alternatives**: adding a theme toggle to public pages (out of scope: "brand only").

## R-12 — Tests and tooling

- **Decision**: ExUnit (`page_controller_test.exs`, `error_html_test.exs`, `offline_test.exs`,
  `auth_controller_test.exs` outcome page, `state_components_test.exs` notice, `catalog_test.exs`
  login keys both locales + no `!` + placeholders, `catalog_coverage_test.exs` unchanged list,
  `stylesheet_tokens_test.exs`, new `public_pages_test.exs` legacy classes); Vitest
  `assets/test/sign_in.test.ts` (two regions, single notice per state, labels); Playwright
  1.65.2 + `@axe-core/playwright` already in `e2e/`: new `e2e/tests/sign-in-screen.spec.ts`
  (structure order, three items, notices per state with roles, headline 28/44, stacking and
  side-by-side via bounding boxes, 1120 max, button ≥44 tall and full card width, overflow at
  320/360/1440 on six pages) and updates to `sign-in.spec.ts` (ids `#introduction` →
  `#sign-in-intro-text`, `#sign-in-header` gone), `sign-in-failures.spec.ts`, `restricted.spec.ts`,
  `google-sign-in.spec.ts` (copy-independent selectors), `layout.spec.ts` (header entry for `/`
  becomes `#sign-in-layout`), `a11y.spec.ts` (already covers the six pages in both schemes —
  add the four notice states on `/`). No new dependency.
- **Rationale**: every SC-004/006/007/008 check is automatable in the existing toolchain.
- **Alternatives**: visual regression tooling (new dependency; SC-005 is human).

## R-13 — No new dependencies, no data changes

- **Decision**: No Hex/npm package, no migration, no new route, no new live session, no Oban
  job. Sign-in, session, `ReturnTo`, flash and popup protocol unchanged.
- **Rationale**: Principle VI (simplest solution); FR-015.

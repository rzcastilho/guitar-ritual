# Implementation Plan: Sign-in Screen

**Branch**: `feature/013-sign-in-screen` (feature id `013-sign-in-screen`; breakdown `008-design-system/004-sign-in-screen`) | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/013-sign-in-screen/spec.md`

## Summary

Rebuild the sign-in screen to the design system (§19): a brand-only top bar; vertically centered
content up to 1120 wide in two wrapping columns — an introduction (44/28 headline, 17 paragraph,
three icon items: plan, practice, progress) and a card (≤ 440, padding 32) with an optional
notice, "Entrar", explanation, the Google **light** button, privacy note, divider and the
agreement line linking terms and privacy. Notices use one shared component in three kinds
(informational, neutral, error) inside two separate live regions (polite / assertive). All copy
moves to the design catalog keys (`login.*`) in pt_BR and en. The terms, privacy, offline,
404, 500 and popup outcome pages drop the remaining legacy styles. Presentation only: sign-in,
session, popup protocol and return-address behavior are unchanged (FR-015).

**Approach** (decisions in [research.md](./research.md)):

- **Layout** (R-01, R-02): `div#sign-in-layout` flex-wrap with bases 380 / 360 (card max 440),
  gap 24, no breakpoint; `Layouts.public centered` adds a full-height column wrapper so `<main>`
  centers vertically. Headline 44, 28 below 640 (only literal size added).
- **Notices** (R-03, R-04): `StateComponents.notice/1` (`:info | :neutral | :error`, title slot,
  decorative Heroicon). `#sign-in-notice` (`role=status`) holds restricted, canceled, blocked;
  new `#sign-in-alert` (`role=alert`) holds failed. Existing notice ids kept; `sign_in.ts` state
  machine unchanged (it already clears notices while waiting and never restores restricted).
- **Google button** (R-05): light variant with Google's fixed colors, full width, ≥ 44, same in
  both themes; replaces the inverse-surface rules.
- **Copy** (R-06, R-07): Gettext ids `login.*` mapped from the design keys (camelCase →
  snake_case), restricted split into title/text, two new feature titles, en `msgstr`s for every
  key; agreement rendered from one interpolated string with two links; obsolete `sign_in.*` ids
  removed.
- **Other pages** (R-09, R-10): terms/privacy/404/500 in an `article.prose-page`; provisional note
  becomes an informational notice; popup layout gets the brand-only bar and `gr-container`; the
  offline page stays self-contained but its inline style is compiled from `tokens.css` +
  `fonts.css` + new token-only `offline.css`, plus the brand-only top bar. Legacy selectors
  (`container`, `provisional-notice`, `legal-links`, `sign-in-notice*`) are deleted and checked
  absent.

**Headless assumptions** (no human to ask; each records the rejected alternative):

- *Gettext ids vs design keys*: design camelCase keys are snake-cased (`login.with_google`)
  because `catalog_test.exs` enforces `^[a-z0-9_]+(\.[a-z0-9_]+)+$`. Rejected: relaxing the
  regex for one screen.
- *Blocked notice keys*: keep `sign_in.notice.blocked.{title,body}` with unchanged pt copy and add
  en copy. Rejected: inventing `login.blocked.*` design keys (not in the design catalog; spec
  says "existing strings").
- *Offline page foundations*: compile tokens/fonts/offline CSS into its inline `<style>` rather
  than linking `app.css`. Rejected: service-worker precaching of digested `app.css` and fonts
  (cache invalidation per deploy; widens the one-response SW of 001 R-13).
- *Google button shape*: pill (`radius.pill`), matching the product's action shape; Google's
  guidelines allow pill or rectangle. Rejected: 4 px rectangle (reads as a field, not an action,
  in this design system).
- *List icons*: Heroicons `calendar-days`, `musical-note`, `chart-bar` (the design's icon set
  names calendar, music note, bar chart). Rejected: hand-drawn SVGs at 1.8 stroke (no testable
  difference; the product already uses Heroicons).
- *Server-rendered retry label*: when `?outcome=` is present the server already renders
  `login.retry_with_google` so the no-JS fallback agrees with the client. Rejected: relying on
  the client to swap it (a flash of the wrong label).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; HEEx templates; TypeScript ~5.9 bundled by esbuild (`assets/js/sign_in.ts`); CSS via the Tailwind v4 CLI with `@import "tailwindcss" source(none)` kept; Node 24.23.0 for Vitest and Playwright. All versions pinned in `mise.toml` / `config/config.exs` / lockfiles (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8 (controllers + function components), Phoenix LiveView ~> 1.1 (only for shared components; the sign-in page is a controller page), Gettext, Heroicons via the existing `<.icon>`; Oban, Req and Ecto untouched. Client: no new module; happy-dom + Vitest. Browser: `@playwright/test` 1.65.2 + `@axe-core/playwright` already in `e2e/`. No new Hex or npm package (R-13).

**Storage**: No schema change, no migration. PostgreSQL 18 as the Docker Compose service `db` (`compose.yaml`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns only when it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`) is used by the test suite as before. Sessions, flash and `return_to` unchanged ([data-model.md](./data-model.md)).

**Testing**: ExUnit against compose `db` (page/auth/error/offline controller tests, notice component, new `public_pages_test.exs` legacy-class sweep, stylesheet tokens, theme pages, catalog + coverage); Vitest `assets/test/sign_in.test.ts`; Playwright 1.65.2 — new `e2e/tests/sign-in-screen.spec.ts` and updates to `sign-in`, `sign-in-failures`, `restricted`, `google-sign-in`, `a11y`, `layout`, `theme`, `offline` specs. Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–012 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 wide (flex-wrap, `:has()`, `100dvh`, `role=alert/status` all supported).

**Project Type**: Web application — single Phoenix project at the repository root; client code in `assets/js/`, styles in `assets/css/`, browser tests in `e2e/`.

**Performance Goals**: No new request, script or font on the sign-in page; first render is server HTML (no client-drawn content); the only added CSS is a few dozen rules. Offline page stays one cached response with no subresource required.

**Constraints**: FR-015 (no change to sign-in, session, popup protocol, `ReturnTo`, COOP header, routes); Google light button identical in both themes; at most one notice; separate polite/assertive regions present in the initial DOM; 320–1920 without horizontal scroll; WCAG 2.x AA, 44 px targets, visible focus, reduced motion (Principle V); no inline `<script>`, only the `app.js`/`app.css` bundles (the offline page keeps its existing inline `<style>` exception); `tokens.css` byte-identical to the design file; every string from Gettext in pt_BR and en, no `!`; existing 001–012 suites keep passing (updated where they assert replaced ids/copy).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent) — unaffected. This feature: 1 template rewritten (sign-in), 5 templates restyled (terms, privacy, offline, 404, 500) + popup layout, 1 new component (`notice/1`), `Layouts.public` `centered` attr, `PageHTML` agreement component + compiled offline CSS, 1 new CSS file (`offline.css`), `app.css` ~120 lines added / ~80 legacy lines removed, ~26 Gettext ids × 2 locales added and 13 removed, design `strings.*.json` +4 keys each; ~8 ExUnit files updated + 1 new; 1 Vitest file updated; 1 new + 8 updated Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.3.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations (Complexity Tracking empty).

- [x] **I. Practice never stalls** — No practice code touched; the offline page remains a single self-contained cached response (no subresource required), and its failure message keeps saying what happened and what to do without codes; sign-in notices name the situation and the next step with no codes.
- [x] **II. Durable data on the server, timing and audio on the device** — No data, endpoint or ownership rule changes; the screen renders from existing assigns (`return_to`, `outcome`, flash) and the client only toggles visibility as before.
- [x] **III. Timing and audio accuracy** — N/A: the feature cannot affect metronome, timer, tuner or clip timing (public pages only; no practice module is edited); existing timing specs stay in the gate.
- [x] **IV. Privacy and untrusted content** — Collects nothing new; the privacy note states exactly name, email and photo; the return address is never displayed; the popup page's new top bar shows no user data; all text is catalog text rendered escaped (agreement links built without `raw/1`, R-07).
- [x] **V. Accessible and bilingual by construction** — Separate `status`/`alert` regions, bold title words carry notice meaning (not color), decorative icons hidden, 44 px targets, visible focus, reduced motion, 320–1920 without scroll, axe in dark and light on six pages and four notice states; every string in pt_BR and en Gettext with no hard-coded text ([contracts/ui-sign-in.md](./contracts/ui-sign-in.md) § 5, [contracts/catalog-keys.md](./contracts/catalog-keys.md)).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — spec.md stays technology-free; all technical choices are here and in research.md; the design reuses the 010 shell, 012 state-components module and the existing client state machine; no new dependency, route, table or service.
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline; every acceptance scenario maps to an ExUnit, Vitest or Playwright check ([quickstart.md](./quickstart.md) § 4); human-only checks (SC-005 visual review, real Google sign-in) are listed for `### Pre-merge manual verification`, and SC-001 is a post-release outcome.
- [x] **Technology Stack** — Elixir + Phoenix controllers/components, Gettext PT/EN, TypeScript client module unchanged in shape, OAuth with Google untouched, PostgreSQL via compose unchanged; Oban and LiveView practice engine not involved; no deviation, no amendment.
- [x] **Repository language** — All artifacts of this feature are en-US; Portuguese appears only as catalog values and test expectations.
- [x] **Quality gates: automated tests** — Server rendering changes (templates, components, catalog, compiled offline CSS) have ExUnit tests; the sign-in client module keeps Vitest coverage extended to the new regions; Playwright covers each user story and SC-004/006/007/008.
- [x] **Quality gates: PR review of accessibility and data exposure** — New screen; the review checklist is [contracts/ui-sign-in.md](./contracts/ui-sign-in.md) § 5; no new data exposure (popup bar shows no account data).
- [x] **Timing/audio features demonstrate Principle III limits** — N/A: no timing or audio behavior changes (see III).
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL via `compose.yaml`, Playwright 1.65.2 Chromium already declared.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` is untouched by this feature.
- [x] **Human-only verification kept out of task lists (v1.3.0)** — The checks in [quickstart.md](./quickstart.md) § 5 are bullets for `### Pre-merge manual verification`; everything automatable is a task.
- [x] **Wave 006 gallery gate** — N/A: this feature does not touch the gallery (not built yet).

## Project Structure

### Documentation (this feature)

```text
specs/013-sign-in-screen/
├── plan.md              # This file
├── research.md          # Phase 0: starting point + decisions R-01 – R-13
├── data-model.md        # Phase 1: sign-in outcome states, return address, notice, catalog string, compiled offline CSS
├── quickstart.md        # Phase 1: validation guide (ExUnit, Vitest, Playwright, manual pre-merge list)
├── contracts/
│   ├── ui-sign-in.md        # DOM ids/order, appearance, responsive rules, notice states, other public pages, a11y checklist
│   └── catalog-keys.md      # Gettext ids ↔ design keys, pt_BR/en copy, removed ids
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual_web/components/
├── state_components.ex                     # NEW notice/1 (:info | :neutral | :error)
└── layouts.ex                              # public/1 `centered` attr (.public-page wrapper); popup/1 brand-only top bar + gr-container
lib/guitar_ritual_web/controllers/
├── page_controller.ex                      # unchanged behavior (assigns as today)
├── page_html.ex                            # agreement/1 component; offline_css/0 compiled from tokens.css + fonts.css + offline.css (@external_resource)
├── page_html/sign_in.html.heex             # rewritten: intro column + card, two live regions, login.* keys
├── page_html/{terms,privacy}.html.heex     # article.prose-page, provisional note as <.notice kind={:info}>
├── page_html/offline.html.heex             # brand-only top bar, compiled <style>; hand-copied token block removed
├── error_html/{404,500}.html.heex          # article.prose-page wrapper
└── auth_html/outcome.html.heex             # (ids unchanged; layout change only)

assets/css/app.css                          # sign-in layout/intro/card, notice, light Google button (brand-fixed block), prose-page,
                                            #   page-main-centered; legacy .container/.provisional-notice/.legal-links/.sign-in-notice*/
                                            #   first .google-button/#sign-in-outcome rules removed
assets/css/offline.css                      # NEW token-only rules for the offline document
assets/js/sign_in.ts                        # unchanged state machine (comment/contract refs only if needed)

priv/gettext/default.pot, {pt_BR,en}/LC_MESSAGES/default.po   # login.* added (pt_BR + en), obsolete sign_in.*/legal.*_link removed
docs/system-design/strings.{pt-BR,en-US}.json                 # + login.feature.{plan,progress}.title, login.restricted.{title,text}

test/guitar_ritual_web/public_pages_test.exs                  # NEW legacy-class sweep over the 7 public documents
test/guitar_ritual_web/controllers/{page_controller,auth_controller,error_html,offline}_test.exs,
  state_components_test.exs, stylesheet_tokens_test.exs, theme_pages_test.exs,
  catalog_test.exs, catalog_coverage_test.exs                 # updated
assets/test/sign_in.test.ts                                   # updated (two regions, single-notice invariant)
e2e/tests/sign-in-screen.spec.ts                              # NEW
e2e/tests/{sign-in,sign-in-failures,restricted,google-sign-in,a11y,layout,theme,offline}.spec.ts   # updated
e2e/support/screens.ts                                        # add /offline to the signed-out sweep where relevant
```

**Structure Decision**: Single Phoenix project at the repository root, unchanged. Server
rendering lives in the existing `lib/guitar_ritual_web/components/` and
`lib/guitar_ritual_web/controllers/` (`page_html/`, `error_html/`, `auth_html/`); styles in
`assets/css/` (one new file `offline.css`); the client module `assets/js/sign_in.ts` with tests in
`assets/test/`; catalogs in `priv/gettext/` and the design catalog in `docs/system-design/`;
server tests in `test/guitar_ritual_web/`; browser tests in `e2e/tests/` + `e2e/support/`. No
migration, no new context, route, live session or dependency.

## Complexity Tracking

No Constitution Check violations; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

Recorded design choices beyond the minimum (not constitution violations): two literal values
outside the token set — Google's fixed button colors (R-05) and the 28 px phone headline (R-02) —
kept outside `@tokens-only` blocks with comments; a small token-only `offline.css` that restates
the shell rules the self-contained offline page needs (R-09), because the page cannot load
`app.css` while offline; the design catalog JSON gains four keys so it lists the same copy as the
product catalog (R-06).

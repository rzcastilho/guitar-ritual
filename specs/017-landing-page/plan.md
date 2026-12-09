# Implementation Plan: Public Landing Page

**Branch**: `feature/017-landing-page` (feature id `017-landing-page`; breakdown `008-design-system/008-landing-page`) | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/017-landing-page/spec.md`

## Summary

The root address becomes a public landing page for signed-out visitors (DS-03 § 25); signed-in
visitors still go to `/plan`, and the sign-in screen moves unchanged to `/sign-in`, which every
call to action, the restricted-area and session-expiry redirects, sign-out and the popup fallback
now target. Old `/?return_to=…` links are forwarded to `/sign-in`. The page is a
controller-rendered document with its own layout: sticky translucent top bar, hero with the
single gradient word, a framed non-interactive demo of the practice screen (block list, timer,
metronome — shipped parts only) animated by a small TypeScript module with a pause/resume toggle,
four facts, three feature cards, three steps, four native questions, a closing call and a footer.
Claims are limited to shipped features with interim catalog copy (Portuguese only). Landing-only
effects are confined to `.landing`-scoped CSS and verified absent on every other screen.

**Approach** (decisions in [research.md](./research.md)):

- **Routes** (R-01): `GET /` → `PageController.landing` and new `GET /sign-in` →
  `PageController.sign_in`, both behind `:redirect_if_authenticated`. `UserAuth.sign_in_path/1`,
  `UserAuth.log_out_user/1`, `AuthHTML.continue_href/2`, `sign_in.ts` fallback and the practice
  sign-in link move to `/sign-in`; `ReturnTo` and `isSafeInternalPath` exclude `/sign-in`.
- **Rendering** (R-02, R-09): `page_html/landing.html.heex` in a new `Layouts.landing/1`; function
  components in new `landing_components.ex`; demo and illustrations are static HEEx reusing the
  product's practice/plan/metronome classes with fixed catalog sample data; demo is
  `figure[role=img][aria-label]` with an `inert`, `aria-hidden` frame.
- **Client** (R-03, R-04, R-05): new `assets/js/landing.ts` — pure `advance`/`formatTimer` model
  (07:42 countdown, 104 bpm, wrap at 00:00), `requestAnimationFrame` driver that never counts
  hidden time, reduced-motion read once at load, `aria-pressed` toggle, and an
  `IntersectionObserver` that un-hides "Start free" only when neither primary CTA is in view.
  No audio, no practice imports. Smooth scrolling is CSS, disabled under reduced motion.
- **Styles and tokens** (R-06, R-07, R-10, R-11): `@tokens-only begin landing` block plus a
  commented literal block in `app.css`; colors only from tokens or `color-mix()` of tokens; new
  tokens `color.bg.band` / `color.bg.surface-tint` with dark and light values in the design token
  files and the byte-identical `assets/css/tokens.css`; auto-fit grids give one column at narrow
  widths; system light/dark through the existing signed-out token cascade.
- **Copy** (R-08): `landing.*` Gettext ids in pt_BR and en with interim values for every string
  that named an unshipped capability ([contracts/catalog-keys.md](./contracts/catalog-keys.md));
  sample numbers are catalog strings too, so the existing coverage test applies unchanged.
- **Tests** (R-12): ExUnit (routing, content, isolation, tokens, catalog), Vitest (demo model,
  top-bar controller, destination rules), Playwright (5 new landing specs + updates to specs that
  opened `/` as the sign-in screen).

**Headless assumptions** (no human to ask; each records the rejected alternative):

- *Forwarded `return_to` is sanitized*: `/?return_to=X` → `/sign-in?return_to=sanitize(X)` (or
  bare `/sign-in`). Rejected: forwarding the raw value (reflects unvalidated input into a
  redirect; `/sign-in` would discard it anyway).
- *`/?outcome=` is not forwarded*: all producers move to `/sign-in` in this change; FR-001 only
  names `return_to`. Rejected: forwarding `outcome` too (no in-flight producer survives deploy).
- *Controller page, not LiveView*: no server state or events. Rejected: `LandingLive` (a
  websocket per anonymous visitor for nothing).
- *Demo driven by `requestAnimationFrame`*: suspended in background tabs by the browser. Rejected:
  `setInterval` (keeps firing throttled while hidden) and the product metronome (forbidden by
  FR-006).
- *Light values of the new tokens*: `#e9e9f1` (band) and `#eef0fb` (surface tint), chosen for
  ≥ 4.5:1 with all text tokens; DS-03 § 25.6 marks the light landing as "not designed". Rejected:
  reusing `bg.raised`/`bg.surface` (would make the tokens aliases and the band invisible against
  the light page).
- *Design catalog JSON untouched*: interim copy lives only in the Gettext catalogs; the design
  JSON keeps the target copy for when the waves ship. Rejected: editing `strings.*.json` (loses
  the designed copy).
- *Feature card titles*: the "Video clips" card keeps the design title "Vídeo no ponto certo"
  (true today); the "Metronome and clean tempo" card gets an interim title replacing "e afinador".
  Rejected: inventing a new video title (catalog reuse where already true, per spec).
- *Nav links breakpoint 900 px*: the width at which lockup, three links and two buttons fit on
  one line. Rejected: a hamburger menu (not designed; three anchor links are also reachable by
  scrolling and "See how it works").
- *Toggle and Start free start `hidden` in server HTML*: no dead control without script.
  Rejected: server-rendering a visible toggle (does nothing without JS).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; HEEx templates; TypeScript ~5.9 bundled by esbuild (`assets/js/landing.ts`); CSS via the Tailwind v4 CLI with `@import "tailwindcss" source(none)` kept; Node 24.23.0 for Vitest and Playwright. All versions pinned in `mise.toml` and lockfiles (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8 (controller + function components), Phoenix LiveView ~> 1.1 (untouched by the landing page, which has no LiveView; only the route change touches `UserAuth`'s LiveView hooks), Gettext, Heroicons via `<.icon>`; Oban, Req and Ecto untouched. Client: browser `IntersectionObserver`, `requestAnimationFrame`, `matchMedia`; happy-dom + Vitest. Browser tests: `@playwright/test` 1.65.2 + `@axe-core/playwright` already in `e2e/`. No new Hex or npm package (R-13).

**Storage**: No schema change, no migration, nothing persisted (demo state is in-memory only). PostgreSQL 18 runs as the Docker Compose service `db` (`compose.yaml`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns only when it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`) for the test suite as before. Sessions, flash and `return_to` semantics unchanged except the new excluded destination ([data-model.md](./data-model.md) § 1).

**Testing**: ExUnit against compose `db` — `page_controller_test`, new `landing_test`, `user_auth_test`, `session_controller_test`, `auth_controller_test`, `return_to_test`, `catalog_test`, `catalog_coverage_test`, `public_pages_test`, `stylesheet_tokens_test`, `design_tokens_test` (+ contrast), `theme_pages_test`; Vitest — new `assets/test/landing.test.ts`, updated `sign_in.test.ts` and the practice engine/render test for the sign-in link; Playwright 1.65.2 — new `landing`, `landing-demo`, `landing-layout`, `landing-a11y`, `landing-isolation` specs and updates to specs that opened `/` as sign-in. Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–016 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers, 320–1920 wide (`inert`, `:has()`, `color-mix()`, `IntersectionObserver`, `text-wrap: balance` supported; `backdrop-filter` behind `@supports`).

**Project Type**: Web application — single Phoenix project at the repository root; client code in `assets/js/`, styles in `assets/css/`, browser tests in `e2e/`.

**Performance Goals**: The landing page is one server-rendered document using the existing `app.css`/`app.js` bundles and preloaded fonts — no new request, image or font. The demo updates one text node and one attribute per frame and stops entirely when hidden or paused. First screen is readable without script (SC-003).

**Constraints**: Sign-in screen behavior at `/sign-in` identical to the old `/` (COOP header, assigns, popup protocol); single primary button in view (FR-005); demo never uses audio or the practice engine (FR-006); only shipped features named (FR-011, SC-007); landing effects never on other screens (FR-013); 320–1920 without horizontal scroll (FR-014); WCAG 2.x AA, 44 px targets, visible focus, reduced motion (FR-015, Principle V); every string from Gettext pt_BR + en (FR-016); `tokens.css` byte-identical to the design file; no color literals or raw units inside `@tokens-only` blocks; no inline `<script>`, only `app.js`/`app.css`; existing suites keep passing.

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent) — the public page adds one cacheable-shape GET with no database query beyond the existing session lookup. This feature: 1 new controller action + 1 route added + 1 route repointed; ~6 redirect/link producers repointed; 1 new template, 1 new layout component, 1 new components module (~10 components); 1 new TS module (~200 lines) wired from `app.ts`; ~350 lines of landing CSS; 2 tokens × 3 theme blocks; ~70 Gettext ids × 2 locales; 1 new + ~11 updated ExUnit files; 1 new + 2 updated Vitest files; 5 new + ~12 updated Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.3.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations (Complexity Tracking lists none).

- [x] **I. Practice never stalls** — No practice code path changes; the only practice edit is the expired-session link target (`/` → `/sign-in`), which keeps its message and next step; the demo is a static picture and cannot affect a session.
- [x] **II. Durable data on the server, timing and audio on the device** — No data, endpoint or ownership rule changes; demo and Start-free state live only in the browser and are never sent; sign-in/session ownership checks unchanged.
- [x] **III. Timing and audio accuracy** — N/A for limits: the demo is explicitly not the metronome (spec Clarifications) and creates no audio context; a Vitest test asserts no `AudioContext` and no import from `assets/js/practice/`, so the real metronome/timer/clip code and their timing specs are untouched and stay in the gate.
- [x] **IV. Privacy and untrusted content** — Page is signed-out only and shows no user data; demo uses fixed catalog sample data; `return_to` forwarding re-sanitizes and never displays the value; no tracking added; FAQ restates the existing name/email/photo statement.
- [x] **V. Accessible and bilingual by construction** — Landmarks, one h1, ordered steps, native `details`, demo as one `img` with `inert` contents, `aria-pressed` toggle, decorative parts hidden, 44 px targets, visible focus, reduced motion (paused demo, instant scroll), 320–1920 without scroll, ≥ 4.5:1 checked for new tokens in both themes, axe dark/light with and without JS; every string is a Gettext id with pt_BR and en ([contracts/ui-landing.md](./contracts/ui-landing.md) § 8, [contracts/catalog-keys.md](./contracts/catalog-keys.md)).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — spec.md stays technology-free; decisions live here and in research.md; a controller page (no LiveView, no new dependency, route family or table) is the simplest shape that meets the spec.
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline; every acceptance scenario maps to an ExUnit, Vitest or Playwright check ([quickstart.md](./quickstart.md) §§ 2–5); designer review, screen-reader walkthrough and SC-003 comprehension are listed for `### Pre-merge manual verification` (§ 7).
- [x] **Technology Stack** — Elixir + Phoenix controller/components, Gettext PT/EN, TypeScript client module bundled into `app.js`, PostgreSQL via compose unchanged, OAuth with Google untouched; the "practice engine as a LiveView hook" row does not apply (the demo is not the practice engine and the page has no LiveView); Oban not involved; no deviation, no amendment.
- [x] **Repository language** — All artifacts of this feature are en-US; Portuguese appears only as catalog values and test expectations.
- [x] **Quality gates: automated tests** — Server routing/rendering changes have ExUnit tests; the client module has Vitest coverage of every demo and visibility scenario; Playwright covers US1–US4 and SC-002/004/005/006/007.
- [x] **Quality gates: PR review of accessibility and data exposure** — New public screen; review checklist in [contracts/ui-landing.md](./contracts/ui-landing.md) § 8; no data exposure (no user data on the page).
- [x] **Timing/audio features demonstrate Principle III limits** — N/A: no timing or audio behavior of the product changes (see III).
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL via `compose.yaml`, Playwright 1.65.2 Chromium already declared.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` is untouched by this feature.
- [x] **Human-only verification kept out of task lists (v1.3.0)** — The checks in [quickstart.md](./quickstart.md) § 7 are bullets for `### Pre-merge manual verification`; everything automatable is a task.
- [x] **Wave 006 gallery gate** — N/A: no gallery exists or is mentioned; the gallery and ready-made plans sections are explicitly excluded (FR-011).

## Project Structure

### Documentation (this feature)

```text
specs/017-landing-page/
├── plan.md              # This file
├── research.md          # Phase 0: starting point + decisions R-01 – R-13
├── data-model.md        # Phase 1: session state per route, demo state machine, Start-free visibility, new tokens, catalog rules, sample content
├── quickstart.md        # Phase 1: validation guide (ExUnit, Vitest, Playwright, manual pre-merge list)
├── contracts/
│   ├── routes.md            # route table, redirects, excluded destinations, client navigations
│   ├── ui-landing.md        # DOM ids/order, CTAs, behavior, demo frame, cards, effects, responsive rules, a11y checklist
│   └── catalog-keys.md      # landing.* Gettext ids, pt_BR/en values (design vs interim), forbidden terms
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual_web/
├── router.ex                               # GET "/" → :landing; NEW GET "/sign-in" → :sign_in (both :redirect_if_authenticated)
├── user_auth.ex                            # sign_in_path/1 and log_out_user/1 → /sign-in
├── return_to.ex                            # excluded?/1 adds "/sign-in"
├── components/
│   ├── layouts.ex                          # NEW landing/1 (top bar with nav + CTAs, main, footer)
│   ├── landing_components.ex               # NEW fact, feature_card, step, question, demo_frame, illustrations, hero_title
│   └── shell_components.ex                 # reused: brand_lockup/1, pick_symbol/1 (unchanged)
└── controllers/
    ├── page_controller.ex                  # NEW landing/2 (return_to forward or render); sign_in/2 unchanged
    ├── page_html.ex                        # imports LandingComponents; hero title sentinel split (as agreement/1)
    ├── page_html/landing.html.heex         # NEW
    └── auth_html.ex                        # continue_href/2 → /sign-in?outcome=…

assets/js/
├── landing.ts                              # NEW demo model + driver, toggle, Start-free IntersectionObserver
├── app.ts                                  # calls initLanding()
├── sign_in.ts                              # fallback → /sign-in?outcome=…; isSafeInternalPath excludes /sign-in
└── practice/engine.ts                      # #practice-sign-in-link href → /sign-in
assets/css/
├── app.css                                 # NEW @tokens-only "landing" block + landing lengths/effects block
└── tokens.css                              # + --gr-color-bg-band, --gr-color-bg-surface-tint (3 theme blocks)

docs/system-design/
├── tokens.json, tokens.light.json, tokens.css   # + color.bg.band, color.bg.surface-tint
└── 06-screens.md                                # landing row status: built at "/"; sign-in at "/sign-in"

priv/gettext/default.pot, {pt_BR,en}/LC_MESSAGES/default.po   # + landing.*, page_title.landing

test/guitar_ritual_web/
├── landing_test.exs                        # NEW content/structure/forbidden terms/a11y attributes
├── controllers/{page_controller,session_controller,auth_controller}_test.exs   # updated
├── live/user_auth_test.exs, return_to_test.exs                                 # updated
├── catalog_test.exs, catalog_coverage_test.exs, public_pages_test.exs,
│   stylesheet_tokens_test.exs, design_tokens_test.exs, theme_pages_test.exs    # updated
assets/test/
├── landing.test.ts                         # NEW
└── sign_in.test.ts, practice_engine.test.ts   # updated
e2e/
├── tests/landing.spec.ts, landing-demo.spec.ts, landing-layout.spec.ts,
│   landing-a11y.spec.ts, landing-isolation.spec.ts                             # NEW
├── tests/{restricted,session-expiry,sign-in,sign-in-screen,sign-in-failures,google-sign-in,
│   a11y,layout,theme,theme-preference,keyboard,shell,states,offline}.spec.ts   # updated: sign-in at /sign-in
└── support/screens.ts, support/auth.ts                                         # "/" = landing, "/sign-in" = sign-in
```

**Structure Decision**: Single Phoenix project at the repository root, unchanged. Server
rendering lives in the existing `lib/guitar_ritual_web/components/` (new `landing_components.ex`,
new `Layouts.landing/1`) and `lib/guitar_ritual_web/controllers/` (`page_html/landing.html.heex`);
routing and auth in `lib/guitar_ritual_web/router.ex`, `user_auth.ex`, `return_to.ex`; the client
module `assets/js/landing.ts` with tests in `assets/test/`; styles in `assets/css/app.css` and
tokens in `assets/css/tokens.css` mirrored from `docs/system-design/`; catalogs in
`priv/gettext/`; server tests in `test/guitar_ritual_web/`; browser tests in `e2e/tests/` and
`e2e/support/`. No migration, no new context, live session or dependency.

## Complexity Tracking

No Constitution Check violations; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

Recorded design choices beyond the minimum (not constitution violations):

- Literal lengths/effects (fluid type clamps, radii 20/28, glow shadow geometry, 104 px fret
  spacing, 82 % / 14 px bar, widths 1240/1120/880/640, 900 px nav breakpoint) sit in a commented
  block outside `@tokens-only`, following the precedent of the plan and practice screens; DS-03
  § 25.3 says these sizes exist only on this page, so they are not promoted to tokens.
- Two new design tokens (`color.bg.band`, `color.bg.surface-tint`) as DS-03 § 25.2 asks, with
  light values chosen here because the light landing is not designed (§ 25.6); verified by a
  contrast test.
- A small client module instead of zero JS: the spec's demo, pause toggle and single-primary
  rule cannot be met with CSS alone (R-03, R-04); it is not loaded as a hook and is a no-op on
  every other page.

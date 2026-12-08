# Implementation Plan: Visual foundations and app shell

**Branch**: `feature/010-foundations-and-shell` (feature id `010-foundations-and-shell`; breakdown `008-design-system/001-foundations-and-shell`) | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/010-foundations-and-shell/spec.md`

## Summary

Apply the design system's **dark foundations** to every page and **rebuild the app shell** —
top bar with the pick + "Guitar Ritual" lockup, main navigation (Plan, Practice, Exercises) with
the current page marked, the account menu as an outline pill with a floating panel, a shared page
header and a 1360-wide responsive container — plus one shared layer of interaction states
(hover step, keyboard-only focus ring, single selection rule, disabled, 120 ms color transitions
off under reduced motion). Screen-specific components keep their layout, sizes and shapes; only
their colors are re-pointed to dark tokens (slices 004–007 restyle them).

**Approach** (decisions in [research.md](./research.md)):

- **Tokens (R-01, R-02)**: `docs/system-design/tokens.css` is copied verbatim to
  `assets/css/tokens.css` (a test fails on drift, since the Docker build has no `docs/`) and
  imported by `app.css`. `<html data-theme="dark">` on every document keeps the light blocks of
  the file inert, so only the dark set applies.
- **Fonts (R-03, R-04)**: Space Grotesk, Inter and JetBrains Mono variable WOFF2 files (`latin`
  + `latin-ext`, Fontsource 5.3.1) are vendored in `priv/static/fonts/` with their OFL texts and a
  SHA-256 manifest, declared with `font-display: swap` under the exact token family names.
  **Measured finding**: none of the three families contains ♭ (U+266D) or ♯ (U+266F); the
  same-origin OFL Noto Music `music` subset is declared under each family name with
  `unicode-range: U+266D, U+266F`, so the families cover them as FR-004 requires.
- **Stylesheet (R-09 – R-12)**: the legacy light palette in `app.css` is deleted and every color
  is re-pointed to a `--gr-*` token by role; shared components (buttons, fields, chips, keys,
  nav, account menu, page header) get their full 02 §§ 1–3, 6–7 measurements; a guard test fails
  on any color literal and on raw lengths/times inside the sections this slice adds or edits.
- **Shell (R-06 – R-08)**: new `GuitarRitualWeb.ShellComponents` (`pick_symbol`,
  `brand_lockup`, `main_nav`, `avatar`, `page_header`) used by `Layouts.frame/1`,
  `Layouts.public/1` and the error pages; `AccountMenu` keeps its patch-safe `JS` disclosure,
  adds focus-first on open, a chevron, the no-photo `bg.selected` person avatar and a real
  sign-out button. Existing Gettext ids are kept; three values change to the design copy.
- **Tab icon (R-13)**: reduced pick as `images/icon.svg` (dark/light token colors via
  `prefers-color-scheme`) plus a 16/32 PNG-in-ICO fallback generated with the image's Playwright
  Chromium; legibility on real screens is recorded in [quickstart.md](./quickstart.md) § 5.

**Headless assumptions** (no human to ask; each records the rejected alternative):

- *♭/♯ coverage*: the spec assumes the families include the glyphs; they do not. Chosen: an OFL
  same-origin supplement face under each family name (R-04). Rejected: accepting system fallback
  (violates FR-004/US1-4), editing the fonts (invents design, OFL reserved-name issues).
- *Light theme present in the token file*: kept inert by pinning `data-theme="dark"` (R-02).
  Rejected: stripping it from the copy (breaks drift check, slice 002 needs it).
- *Nav copy*: pt-BR "Praticar" (design string file) replaces "Prática"; region name becomes
  "Principal"/"Main"; provider line "Conectado com Google"/"Signed in with Google" (R-08).
  Rejected: new `nav.*` ids duplicating existing ones.
- *Sign out*: becomes a `<button>` in a `DELETE` form (an action, 02 § 1) keeping id `sign-out`.
  Rejected: a link styled as a button.
- *Tab-strip visibility*: the SVG icon switches to the published light token colors when the
  browser is in a light scheme; the ICO fallback uses the light colors. Rejected: drawing a
  background tile (an invented drawing, forbidden by the clarification).
- *Offline page*: it renders without network, so it keeps an inline `<style>` that redeclares
  the `--gr-*` values it needs (equal to `tokens.css`, tested) and uses the fallback font stacks.
  Rejected: linking `app.css` (not available offline).
- *Page actions*: existing elements move into `page_header`'s aside without restyling their
  insides (plan summary, "new exercise" link as primary, practice day meta); the editor and
  sign-in have no aside.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; HEEx templates; CSS via Tailwind CLI 4.3.3 (`tailwind` Hex package, `@import "tailwindcss" source(none)` kept); TypeScript ~5.9 via esbuild 0.25.4 (only if the R-07 fallback hook is needed); Node 24.23.0 for tests and the favicon script — all pinned in `mise.toml` / `config/config.exs` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (`Phoenix.LiveView.JS` commands incl. `focus_first`), Gettext ~> 1.0, heroicons v2.2.0 (`hero-user`, `hero-chevron-down`). Vendored static assets (not packages): Fontsource variable WOFF2 subsets of Inter, Space Grotesk, JetBrains Mono 5.3.1 and the Noto Music 5.3.2 `music` subset, all SIL OFL 1.1. No new Hex or npm package (R-15). Oban, Req, Ecto untouched.

**Storage**: N/A for this feature — no migration, schema or query change. PostgreSQL 18 remains the compose service `db` (`localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns once it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`) and is used only by the existing test suites. Static files: `priv/static/fonts/**`, `priv/static/images/icon.svg`, `priv/static/favicon.ico`.

**Testing**: ExUnit (render tests for `ShellComponents`; `LiveViewTest` for frame, nav and account menu using the ids in [contracts/ui-shell.md](./contracts/ui-shell.md); token-drift, stylesheet-lint and static-font tests; catalog tests) against compose `db`; Vitest only for the optional R-07 hook; Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` on the `MIX_ENV=e2e` build: new `theme`, `fonts`, `shell`, `states` specs and extended `a11y` (1440 + 320, color-contrast), `layout` (320–1920) and `keyboard` specs. Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–009 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 px wide (all support `:focus-visible`, `color-mix()`, `unicode-range`, WOFF2, SVG favicons with ICO fallback).

**Project Type**: Web application — single Phoenix/LiveView project at the repository root; styles in `assets/css/`, static files in `priv/static/`, browser tests in `e2e/`.

**Performance Goals**: First paint of any screen needs at most two font requests (Inter + Space Grotesk `latin`, preloaded, ≈ 70 KB together); other subsets load only when their characters appear; text is visible immediately (`font-display: swap`). No new server work per request; no new LiveView round trip (account menu is client-side JS commands).

**Constraints**: Dark tokens only; no visual value without a token in anything added or edited (FR-005, lint-tested); same-origin fonts only (FR-004); WCAG 2.x AA — axe zero violations at 1440 and 320, 44-point targets, keyboard-modality focus ring, reduced motion (FR-012 – FR-016); no layout/size/shape change to screen-specific components, no light theme, no loading/saving/offline states, no Gallery/Progress (FR-018); every string from the PT/EN catalog (FR-017); the existing 001–009 test suites keep passing.

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent) — unaffected. This feature: 1 new component module, 2 layouts + 2 error templates + offline page + root layout edited, `AccountMenu` and 5 screen headers adjusted, `app.css` palette rewrite (~2,060 lines, ≈ 150 color references) + 2 new CSS files, 7 WOFF2 files + 4 OFL texts + manifest, 1 SVG + 1 ICO + 1 Node script, 3 catalog values × 2 locales, ~5 new ExUnit files and 4 new Playwright specs plus updates to existing ones.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations (Complexity Tracking empty).

- [x] **I. Practice never stalls** — No practice logic changes; the session engine, outbox and offline page keep working (offline page keeps inline styles and fallback fonts, needing no network), and a failed font file falls back to the token stacks instead of blocking text (`font-display: swap`).
- [x] **II. Durable data on the server, timing and audio on the device** — No data, ownership or timing path changes; the account menu toggles on the client with no server round trip; the email is still rendered only in the signed-in user's own panel.
- [x] **III. Timing and audio accuracy** — N/A: no timer, metronome, tuner, recorder or clip behavior changes; only colors/families of their displays change and transitions are explicitly excluded from the timer, beat indicator and video bar (01 § 7), so no Principle III limit needs new measurement.
- [x] **IV. Privacy and untrusted content** — No new data collected or shown; user name and email remain escaped plain text (`data-user-data`), photo keeps `referrerpolicy="no-referrer"`; fonts come from the own origin, so no third-party font host learns who visits (FR-004).
- [x] **V. Accessible and bilingual by construction** — The feature is mostly this principle: axe zero violations incl. contrast at 1440/320, `:focus-visible` ring, `aria-current` / `aria-expanded`, named nav region, 44-point targets, reduced motion, 320–1920 without sideways scroll, current page shown by weight + background (not color alone), and all strings from the PT/EN catalog (R-08, [contracts/ui-shell.md](./contracts/ui-shell.md) § 6).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — spec stays technology-free; all choices live here and in research; no new dependency, service or runtime (vendored files, existing `JS` commands, one function-component module).
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline; spec, plan and the coming `tasks.md` are the audit trail; every rule is verifiable from the tests listed in [quickstart.md](./quickstart.md); the single manual check (tab icon legibility) is required by the spec and has a recording table.
- [x] **Technology Stack** — Elixir + Phoenix, LiveView for the shell and account menu, Gettext PT/EN; practice engine, Web Audio, IndexedDB, Oban, OAuth untouched; no deviation, no amendment.
- [x] **Repository language** — All artifacts of this feature are en-US; Portuguese appears only as catalog values and test fixtures ("Exercício", "ação", "Técnica").
- [x] **Quality gates: automated tests** — No server domain logic changes; shell components, layouts, account menu, catalog values and stylesheet rules get ExUnit/Playwright tests covering every acceptance scenario; the practice engine is unchanged, so its client suites keep covering it.
- [x] **Quality gates: PR review of accessibility and data exposure** — Every screen changes visually; contracts list the a11y checks for review, and the account panel remains the only place the email appears.
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL via `compose.yaml`, Playwright 1.65.2 Chromium already declared (also used by `scripts/favicon.mjs`); font files are committed, so no download at build time.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` is untouched by this feature.

## Project Structure

### Documentation (this feature)

```text
specs/010-foundations-and-shell/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 – R-15 (incl. measured ♭/♯ gap)
├── data-model.md        # Phase 1: tokens, surface steps, font families, lockup, nav, account menu state (no persistence)
├── quickstart.md        # Phase 1: validation guide + tab-icon legibility record
├── contracts/
│   ├── ui-shell.md      # document root, top bar, lockup, nav, account menu, page header, keyboard order, catalog
│   ├── styles.md        # token rules + lint, base, layout, shared components, interaction states, contrast
│   └── static-assets.md # font files, @font-face table, licenses, verification hooks, tab icon
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
assets/css/
├── app.css                               # imports tokens.css + fonts.css; legacy :root palette removed; colors re-pointed;
│                                         #   base, layout, shell, shared components, states (@tokens-only sections)
├── tokens.css                            # NEW: verbatim copy of docs/system-design/tokens.css
└── fonts.css                             # NEW: @font-face rules (3 families × latin/latin-ext + ♭/♯ supplement)

lib/guitar_ritual_web.ex                  # html_helpers: import GuitarRitualWeb.ShellComponents
lib/guitar_ritual_web/components/
├── shell_components.ex                   # NEW: pick_symbol, brand_lockup, main_nav, avatar, page_header
├── layouts.ex                            # frame/public rebuilt on ShellComponents; gr-container main
├── layouts/root.html.heex                # data-theme="dark", icon links, font preloads
└── account_menu.ex                       # pill + chevron, avatar component, focus_first, sign-out button form
lib/guitar_ritual_web/controllers/
├── error_html/404.html.heex, 500.html.heex   # data-theme, static top bar with text lockup, icon links
├── page_html/offline.html.heex           # data-theme, inline dark token values
└── page_html/sign_in.html.heex           # page_header
lib/guitar_ritual_web/live/
├── plan_live.ex, exercises_live.ex, exercise_editor_live.ex, practice_live.ex   # page_header; .gr-numeral on number displays
lib/guitar_ritual_web/components/
├── plan_components.ex, exercise_components.ex  # .gr-numeral on durations/totals/times (no size change)
assets/js/practice/*.ts, assets/js/clip_player/view.ts  # .gr-numeral class on client-rendered timer/tempo/time text (class only)

priv/static/
├── fonts/                                # NEW dir (already in static_paths): inter/, space-grotesk/, jetbrains-mono/, noto-music/ + OFL.txt each, SOURCES.md
├── images/icon.svg                       # NEW: reduced pick tab icon
└── favicon.ico                           # replaced: 16 + 32 PNG-in-ICO
priv/gettext/{pt_BR,en}/LC_MESSAGES/default.po   # menu.label, menu.practice, account.provider.google values

scripts/favicon.mjs                       # NEW: renders icon.svg → favicon.ico with Playwright Chromium

test/guitar_ritual_web/
├── design_tokens_test.exs                # NEW (R-01, R-02)
├── stylesheet_tokens_test.exs            # NEW (R-11 lint)
├── static_fonts_test.exs                 # NEW (R-03, R-04, R-13)
├── shell_components_test.exs             # NEW
├── live/frame_test.exs, live/account_menu_test.exs, navigation_test.exs, catalog_test.exs   # updated
e2e/
├── tests/theme.spec.ts, fonts.spec.ts, shell.spec.ts, states.spec.ts   # NEW
├── tests/a11y.spec.ts, layout.spec.ts, keyboard.spec.ts, frame.spec.ts, account-menu.spec.ts, motion.spec.ts   # updated
└── support/screens.ts                    # five-screen list + widths shared by the new specs
```

**Structure Decision**: Single Phoenix/LiveView project at the repository root, unchanged. Server
rendering lives in the existing `lib/guitar_ritual_web/components/`,
`lib/guitar_ritual_web/controllers/` and `lib/guitar_ritual_web/live/`; styles in the existing
`assets/css/`; static files in the existing `priv/static/` (`priv/static/fonts/` is the one new
directory, already whitelisted by `GuitarRitualWeb.static_paths/0`); Gettext catalogs in
`priv/gettext/`; tests in the existing `test/guitar_ritual_web/` and `e2e/tests/`; tooling script
in the existing `scripts/`. No new context, migration, LiveView route or top-level directory.

## Complexity Tracking

No Constitution Check violations; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

Recorded deviations from the design source (not constitution violations): the ♭/♯ supplement face
(R-04) exists because the design's claim that its families contain those glyphs is false; the
480-wide padding rule and the tab-icon light-scheme switch are the clarified/derived choices
listed under *Headless assumptions* above.

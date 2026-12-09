# Implementation Plan: Light Theme and Theme Preference

**Branch**: `feature/011-theme-preference` (feature id `011-theme-preference`; breakdown `008-design-system/002-theme-preference`) | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/011-theme-preference/spec.md`

## Summary

Turn on the **light theme** that `tokens.css` already carries (inert since slice 010 pinned
`data-theme="dark"`), make every existing screen correct in it, and add an **account-level theme
preference** ("System" / "Dark" / "Light", default System) chosen with a segmented control in the
account menu panel, applied instantly, announced, and saved with the product save indicator.

**Approach** (decisions in [research.md](./research.md)):

- **Storage (R-01)**: `users.theme` text column, `NOT NULL DEFAULT 'system'`, check constraint
  `users_theme_allowed`; `Ecto.Enum` field; `Accounts.update_theme(scope, value)` writes only the
  scope's own user; the sign-in upsert never overwrites it.
- **Application without flash (R-02, R-03)**: the root layout renders `data-theme` (`dark`/`light`)
  from the signed-in user's preference, or **omits it** for "System" and every page without a
  signed-in user (sign-in, terms/privacy signed out, 404, 500, offline). `tokens.css`'s existing
  `prefers-color-scheme` block then follows the system live, with no JavaScript. Because the
  attribute is in the server HTML and `app.css` is render-blocking, the first frame is already
  correct. The offline page's inline styles gain the light values under the same media query.
- **Control and save (R-04, R-05, R-08, R-09)**: a `theme_control` function component in
  `AccountMenu` (labeled group of three `aria-pressed` buttons, above sign-out) owned on the client
  by a `ThemeControl` hook in `assets/js/theme.ts`. The hook applies the theme synchronously, then
  pushes LiveView event `theme:set` (`{theme, seq}`), handled for every frame LiveView by a
  `handle_event` hook attached in `FrameHooks`. Not connected, `ok:false` or a 5 s timeout → "Not
  saved" with "Try again"; the latest `seq` wins.
- **Unsaved choice across full-document navigation (R-06)**: Plan lives in its own `live_session`, so
  some in-app navigations are full loads. While a choice is unsaved, a same-origin link click writes a
  10-second, user-bound `_gr_theme_visit` cookie that the next server render honors (and deletes); a
  reload has no click, so it renders the stored preference, as the clarification requires.
- **No animation (R-07)**: `data-theme-switching` on `<html>` disables transitions for two frames
  around user and system switches.
- **Light correctness (R-10, R-11)**: re-point operable borders to `border.control`, remove forbidden
  text/surface pairs, keep text on `bg.media` light via a `.gr-media` scope, replace the hard-coded
  topbar color; prove it with axe in both themes and a dark-vs-light bounding-box comparison.

**Headless assumptions** (no human to ask; each records the rejected alternative):

- *Save transport*: LiveView event through the hook (the account menu is a LiveView screen per the
  stack table). Rejected: a JSON `PUT /account/theme` endpoint (second auth path for no gain).
- *"In-app navigation" includes Plan ↔ other screens* (full loads caused by the separate Plan
  `live_session`): handled with the visit cookie. Rejected: `sessionStorage` applied by deferred
  `app.js` (would paint one wrong frame, violating FR-009), merging live sessions (breaks the slice
  005 leave guard).
- *Segmented control width*: the 02 § 2.3 item padding (16) does not fit "Sistema / Escuro / Claro"
  in the 246-point content box of the panel at 320 wide; the track spans the panel and items use
  12-point inline padding (R-09). Rejected: wrapping (FR-004), smaller text (off the type scale).
- *Selected item border*: segmented items in 02 § 2.3 have no per-item border, but the clarification
  fixes the single-selection rule (accent border) for this control; the clarification wins, and
  unselected items get `border.control` to be visibly operable in light (FR-011).
- *Language coverage of the fit check*: the UI cannot switch to English until
  005-account-and-languages; Playwright measures Portuguese (longest labels) and a catalog test
  asserts every English label is no longer than its Portuguese one. Rejected: adding a locale switch
  (FR-019, out of scope).
- *"Saving…" delay*: shown only after 300 ms without a reply, reusing the 04 § 3.1 anti-flash
  proposal. Rejected: showing it on every click (flashes on fast saves).
- *Text on video areas*: a new `assets/css/media-scope.css` keeps dark text tokens inside `.gr-media`
  because `tokens.css` must stay a verbatim copy. Rejected: editing `tokens.css` (breaks drift test).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; HEEx templates; TypeScript ~5.9 bundled by esbuild 0.25.4 (`assets/js/theme.ts`); CSS via Tailwind CLI 4.3.3 with `@import "tailwindcss" source(none)` kept; Node 24.23.0 for Vitest and Playwright — all pinned in `mise.toml` / `config/config.exs` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (`attach_hook/4` for `:handle_event`, hook `pushEvent` with reply, `phx-update="ignore"`), Ecto SQL + Postgrex (`Ecto.Enum`), Gettext ~> 1.0, heroicons v2.2.0 (`hero-check`, `hero-exclamation-triangle`). No new Hex or npm package. Oban and Req untouched.

**Storage**: PostgreSQL 18 as the Docker Compose service `db` (`compose.yaml`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns only when it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). One migration: `users.theme text NOT NULL DEFAULT 'system'` + check constraint `users_theme_allowed` ([data-model.md](./data-model.md) § 1). One transient client cookie `_gr_theme_visit` (§ 3); nothing in browser storage.

**Testing**: ExUnit against compose `db` (accounts theme functions, constraint, upsert preservation, root-layout attributes, visit cookie, error/offline pages, `theme:set` via `render_hook/3`, catalog); Vitest for `assets/js/theme.ts` (fake timers, fake `pushEvent`); Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`, the version in `.autonomous.toml`) + `@axe-core/playwright` on the `MIX_ENV=e2e` build: new `theme-preference.spec.ts`, updated `theme`, `a11y`, `layout`, `account-menu`, `keyboard`, `offline`, `not-found` specs. Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–010 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 wide (all support `prefers-color-scheme` and its `change` event, `aria-pressed`, `document.getAnimations()`).

**Project Type**: Web application — single Phoenix/LiveView project at the repository root; client modules in `assets/js/`, styles in `assets/css/`, browser tests in `e2e/`.

**Performance Goals**: Theme change visible in the same frame as the click, far under SC-003's 1 s (synchronous attribute change, no reload, no round trip before applying). Zero added work per request beyond reading one already-loaded struct field and one cookie. One small DB `UPDATE` per explicit choice.

**Constraints**: No frame in the wrong theme (FR-009); no color transition on switch (FR-005); only color differs between themes (FR-010); light contrast limits of 01 § 8.3 (FR-011 – FR-013); video area dark (FR-014); WCAG 2.x AA, 44-point targets, keyboard operation, 320–1920 (Principle V); no inline `<script>`, only the `app.js`/`app.css` bundles (project rules); `tokens.css` byte-identical to the design file; every string from Gettext / the client catalog in PT and EN; the existing 001–010 test suites keep passing.

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent) — unaffected. This feature: 1 migration, `User`/`Accounts` additions, `Layouts.theme_attrs/1` + root layout, 2 error templates + offline page, `AccountMenu` theme control, `FrameHooks` event hook, 1 test route + 1 fault seam, 1 new TS module + `app.ts` wiring, `app.css` audit (~2,500 lines) + 1 new CSS file, 4 Gettext ids + 7 client catalog keys × 2 locales, ~3 new/updated ExUnit files, 1 Vitest file, 1 new + 7 updated Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.3.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations (Complexity Tracking empty).

- [x] **I. Practice never stalls** — The practice engine, outbox and offline page are untouched in behavior; a failed theme save never blocks anything (the theme applies on the device first), and the offline page still renders with no network, now following the system scheme from inline styles.
- [x] **II. Durable data on the server, timing and audio on the device** — The preference is durable account data stored on the server (source of truth on reload/sign-in); applying it is purely on the device; `update_theme/2` takes the user from the scope, never from input, so a user reads and changes only their own preference (FR-016).
- [x] **III. Timing and audio accuracy** — N/A: no timer, metronome, tuner, recorder or clip logic changes; the switching rule disables only CSS transitions for two frames and the timer/beat/video bar already have none, so no Principle III limit needs new measurement.
- [x] **IV. Privacy and untrusted content** — No new personal data collected or shown; the theme value is not published anywhere; the visit cookie holds only the user's own id and one of three words, is validated against the signed-in user and an allowlist, and is never echoed as HTML.
- [x] **V. Accessible and bilingual by construction** — Labeled group of native buttons with `aria-pressed`, Tab/Enter/Space, 44-point items, visible focus in both themes, polite theme announcement, immediate "Not saved" alert, no animation on switch, axe (incl. contrast) zero violations in both themes at 1440 and 320, operable borders on `border.control`, data colors keep their text names, all strings from Gettext and the client catalog in PT/EN.
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — spec stays technology-free; one column, server-rendered attribute + existing token CSS (no JS needed to follow the system), no new dependency, service or table; the one extra mechanism (visit cookie) is justified in R-06 by FR-009 + US4-3.
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline; every rule maps to an ExUnit, Vitest or Playwright check in [quickstart.md](./quickstart.md); human-only steps (first light review, placement confirmation, real-device OS toggle) are listed for the `### Pre-merge manual verification` section, not as tasks.
- [x] **Technology Stack** — Elixir + Phoenix, PostgreSQL, LiveView for the account menu (event handled in LiveView), TypeScript hook on the client, Gettext + client catalog PT/EN; Oban, OAuth, practice engine untouched; no deviation, no amendment.
- [x] **Repository language** — All artifacts of this feature are en-US; spec.md contains no Portuguese UI strings (it refers to catalog equivalents); Portuguese appears only as catalog values, test expectations and the plan/research width measurements of the Portuguese labels.
- [x] **Quality gates: automated tests** — Server domain logic (`Accounts.theme/1`, `parse_theme/1`, `update_theme/2`, constraint, upsert) has ExUnit tests; the new client module has Vitest tests; every acceptance scenario of the spec has a Playwright test (quickstart § 4 table).
- [x] **Quality gates: PR review of accessibility and data exposure** — The control and every screen in light are new visual surfaces; [contracts/ui-theme-control.md](./contracts/ui-theme-control.md) § 5 lists the a11y review checklist; no new data exposure (the email stays only in the panel).
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL via `compose.yaml`, Playwright 1.65.2 Chromium already declared.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` is untouched by this feature.
- [x] **Human-only verification kept out of task lists (v1.3.0)** — The three manual checks in [quickstart.md](./quickstart.md) § 5 are bullets for `### Pre-merge manual verification`; everything automatable is a task.

## Project Structure

### Documentation (this feature)

```text
specs/011-theme-preference/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 – R-12
├── data-model.md        # Phase 1: users.theme, applied theme, visit cookie, client save state, catalog keys
├── quickstart.md        # Phase 1: validation guide (ExUnit, Vitest, Playwright, manual pre-merge list)
├── contracts/
│   ├── theme-application.md   # <html> attributes per document, stylesheet guarantees, theme.ts exports
│   ├── ui-theme-control.md    # control DOM/ids, appearance, save indicator, keyboard, a11y checklist
│   └── live-events.md         # theme:set request/reply, failure rules, test seam route
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
priv/repo/migrations/
└── <timestamp>_add_theme_to_users.exs        # NEW: theme column, default 'system', users_theme_allowed check

lib/guitar_ritual/accounts/user.ex            # theme Ecto.Enum field; theme_changeset/2
lib/guitar_ritual/accounts.ex                 # theme/1, parse_theme/1, update_theme/2 (scope-owned, fault seam, db rescue)
lib/guitar_ritual/exercises/fault_injection.ex   # documents the :theme_save key (no code change needed beyond docs)

lib/guitar_ritual_web/components/
├── layouts.ex                                # theme_attrs/1 (scope + visit override → html attributes)
├── layouts/root.html.heex                    # drop data-theme="dark"; spread theme_attrs
└── account_menu.ex                           # theme_control/1 inside the panel, before sign-out
lib/guitar_ritual_web/live/frame_hooks.ex     # attach_hook(:theme, :handle_event) for "theme:set"
lib/guitar_ritual_web/user_auth.ex            # read + delete _gr_theme_visit on full loads (fetch_current_scope)
lib/guitar_ritual_web/controllers/
├── error_html/404.html.heex, 500.html.heex   # drop data-theme="dark"
├── page_html/offline.html.heex               # drop data-theme; inline light values under prefers-color-scheme
└── test_support_controller.ex                # fail_next_theme_save action
lib/guitar_ritual_web/router.ex               # POST /__test__/account/fail-next-theme-save (test_routes only)

assets/js/
├── theme.ts                                  # NEW: initTheme, applyPreference, ThemeControl hook, visit cookie
├── app.ts                                    # register ThemeControl; initTheme(); topbar color from --gr-color-accent-default
└── i18n/locales/{pt-BR,en}.json              # theme.announce.*, state.saving/saved/not_saved, common.retry
assets/css/
├── app.css                                   # theme control + save indicator styles; switching rule; light audit (border.control, forbidden pairs, .gr-media use)
└── media-scope.css                           # NEW: .gr-media keeps dark text tokens on bg.media

priv/gettext/{pt_BR,en}/LC_MESSAGES/default.po, default.pot   # account.theme.label, account.theme.option.*

test/guitar_ritual/accounts/theme_test.exs                       # NEW
test/guitar_ritual_web/theme_attrs_test.exs                      # NEW
test/guitar_ritual_web/design_tokens_test.exs, stylesheet_tokens_test.exs, live/account_menu_test.exs,
  catalog_test.exs, catalog_coverage_test.exs                    # updated
test/support/accounts_fixtures.ex                                # theme option on user fixture
assets/test/theme.test.ts                                        # NEW
e2e/tests/theme-preference.spec.ts                               # NEW
e2e/tests/theme.spec.ts, a11y.spec.ts, layout.spec.ts, account-menu.spec.ts, keyboard.spec.ts,
  offline.spec.ts, not-found.spec.ts                             # updated
e2e/support/theme.ts                                             # NEW: set preference, emulate scheme, read applied theme, first-paint probe
```

**Structure Decision**: Single Phoenix/LiveView project at the repository root, unchanged. Domain
code in the existing `lib/guitar_ritual/accounts/` context (no new context: the preference is an
attribute of the account); web code in the existing `lib/guitar_ritual_web/components/`,
`lib/guitar_ritual_web/live/` and `lib/guitar_ritual_web/controllers/`; one migration in
`priv/repo/migrations/`; client code in `assets/js/` with tests in `assets/test/`; styles in
`assets/css/`; catalogs in `priv/gettext/` and `assets/js/i18n/locales/`; tests in `test/` and
`e2e/tests/` + `e2e/support/`. No new top-level directory, route (besides one test-only route),
live session or dependency.

## Complexity Tracking

No Constitution Check violations; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

Recorded deviations from the design source (not constitution violations): full-width track and
12-point item padding for the segmented control in the account panel (R-09, measured fit at 320);
accent border on the selected segmented item (clarification overrides 02 § 2.3); the
`media-scope.css` file outside the verbatim token copy (R-10); the visit-override cookie (R-06) is
the one mechanism beyond "column + attribute", required by FR-009 together with US4-3.

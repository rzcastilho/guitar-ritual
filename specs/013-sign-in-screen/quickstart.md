# Quickstart: Sign-in Screen

**Feature**: `013-sign-in-screen` | **Plan**: [plan.md](./plan.md) | Contracts:
[ui-sign-in](./contracts/ui-sign-in.md), [catalog-keys](./contracts/catalog-keys.md) |
Data: [data-model.md](./data-model.md)

A validation guide: how to prove the feature works end to end. It contains no implementation.

## Prerequisites

```bash
mise install                    # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 (mise.toml)
docker compose up -d --wait db  # PostgreSQL 18 on localhost:5432; returns once pg_isready passes
mix setup                       # deps, ecto.create + migrate (no new migration here), assets
npm --prefix assets ci && npm --prefix e2e ci   # @playwright/test pinned to 1.65.2
```

No schema change: `docker compose exec db psql -U postgres guitar_ritual_dev -c '\dt'` lists the
same tables as before.

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit
```

Expected: exit code 0, including every pre-existing 001–012 spec (updated where they asserted the
replaced ids or copy).

## 2. Server checks (ExUnit)

```bash
mix test test/guitar_ritual_web/controllers/page_controller_test.exs \
         test/guitar_ritual_web/controllers/auth_controller_test.exs \
         test/guitar_ritual_web/controllers/error_html_test.exs \
         test/guitar_ritual_web/controllers/offline_test.exs \
         test/guitar_ritual_web/state_components_test.exs \
         test/guitar_ritual_web/public_pages_test.exs \
         test/guitar_ritual_web/stylesheet_tokens_test.exs \
         test/guitar_ritual_web/theme_pages_test.exs \
         test/guitar_ritual_web/catalog_test.exs test/guitar_ritual_web/catalog_coverage_test.exs \
         test/guitar_ritual_web/live/user_auth_test.exs
```

Expected:

- `GET /`: `#top-bar` contains only `#brand-lockup` (no `nav`, no account menu, no theme
  control); `#sign-in-features li` count is 3; `#sign-in-card` children are in the order of
  [ui-sign-in § 1](./contracts/ui-sign-in.md); no visible notice.
- Restricted: signed-out `GET /plan` redirects to `/?return_to=%2Fplan`; following it renders
  `#notice-restricted` inside `#sign-in-notice[role=status]` and `data-return-to="/plan"`;
  `GET /` directly does not render it (US2-3).
- `GET /?outcome=failed`: `#notice-failed` visible inside `#sign-in-alert[role=alert]`, the label
  is `login.retry_with_google`; `?outcome=canceled`: `#notice-canceled` visible in the status
  region; restricted flash + outcome → only the outcome notice.
- Signed-in `GET /` keeps the existing redirect to the product (US1-5).
- Notice component: each kind renders its class, border, icon (none / circled info / triangle)
  with `aria-hidden="true"`, and a `strong.notice-title`.
- Public pages (`/`, `/terms`, `/privacy`, `/offline`, 404, 500, popup outcome page): no element
  has a legacy class (`container`, `provisional-notice`, `legal-links`, `sign-in-notice`,
  `sign-in-notice-title`); the popup page has the brand-only top bar and no user data.
- Offline: still self-contained (no script, stylesheet link, `src` or absolute URL); has
  `#top-bar`; its single `<style>` equals `PageHTML.offline_css/0`; the response contains none of
  the old hand-copied hex values outside that compiled string.
- Stylesheet: no legacy selector remains in `app.css`; `offline.css` uses only `var(--gr-*)`;
  the only literals added are the Google colors and the 28 px headline, outside `@tokens-only`.
- Catalogs: every key in [catalog-keys § 1](./contracts/catalog-keys.md) exists in pt_BR and en,
  non-empty, without `!`; `login.agreement` has `%{terms}` and `%{privacy}` once each; obsolete
  ids are gone; coverage test (`xx` locale) shows only keys on all public pages.

## 3. Client checks (Vitest)

```bash
npm --prefix assets test -- sign_in.test.ts
```

Expected: with the new markup (two regions), every transition in
[data-model § 1](./data-model.md) leaves at most one notice visible; `failed` shows the notice
inside the alert region; restricted is hidden on the first click and never comes back after
canceled/failed/blocked; retry label only after canceled/failed; blocked keeps the initial label.

## 4. Browser checks (Playwright, `MIX_ENV=e2e`)

```bash
npm --prefix e2e test -- tests/sign-in-screen.spec.ts tests/sign-in.spec.ts \
  tests/sign-in-failures.spec.ts tests/restricted.spec.ts tests/google-sign-in.spec.ts \
  tests/a11y.spec.ts tests/layout.spec.ts tests/theme.spec.ts tests/offline.spec.ts
```

(`e2e/playwright.config.ts` starts the app with `scripts/e2e/start_prod.sh`, test routes and the
local fake Google provider on.)

| Scenario | Spec | Expected |
|---|---|---|
| US1-1, SC-008 structure | `sign-in-screen` | brand-only top bar; 3 feature items each with icon, title, text; card children order. |
| US1-3 / US2-2, SC-002 | `restricted`, `google-sign-in` | signed out → `/practice` → restricted notice (status) → sign in via fake provider → URL is `/practice`. |
| US1-4 | `sign-in` | terms/privacy links open the pages in the shell; back link returns to `/`. |
| US3-1, US3-6 | `sign-in-failures` | cancel at the fake provider → `#notice-canceled` with circled-info icon, label "Tentar de novo com Google", button opens a new popup. |
| US3-2 | `sign-in-failures` | fake provider failure → `#notice-failed` inside `[role=alert]`, warning triangle, retry works. |
| US3-3 | `sign-in-screen` | with a notice shown, click → while the popup is open no `.notice` is visible. |
| US3-4 | `sign-in-screen` | `window.open` stubbed to `null` → `#notice-blocked` in the status region, label unchanged. |
| US3-5, SC-006 | `sign-in-screen` | no visible text on `/` in any state contains `!`. |
| US4-1/2, FR-011 | `sign-in-screen` | at 360: card below intro, headline computed `font-size` 28px, button width = card content width, height ≥ 44. |
| US4-3 | `sign-in-screen` | at 1440: headline 44px, intro and card on one row, layout ≤ 1120 wide and centered. |
| US4-4, SC-004 | `sign-in-screen`, `layout` | no horizontal scroll at 320/360/1440 on `/`, `/terms`, `/privacy`, `/offline`, 404, 500. |
| US5, SC-008 | `sign-in-screen` | no legacy classes on the six pages; offline page shows the top bar. |
| SC-007 | `a11y` | axe: no critical violations on the six pages in dark and light, and on `/` in each notice state. |
| US5-2 | `theme` | signed-out pages follow `prefers-color-scheme` (emulated dark and light). |

## 5. Pre-merge manual verification (operator; not tasks)

These go under `### Pre-merge manual verification` in `tasks.md`:

- SC-005: side-by-side comparison of `/` (each notice state), terms, privacy, offline, 404, 500 and
  the popup page against `docs/system-design/screens/sign-in.png`, `sign-in-error.png` and
  `themes.png` in dark and light at 1440 and 360; record the result in the PR description.
- Real Google: one sign-in with real credentials in a staging deployment confirms the light
  button and the popup flow still complete; record in the PR description.
- SC-001 is a post-release usability outcome, not a merge gate.

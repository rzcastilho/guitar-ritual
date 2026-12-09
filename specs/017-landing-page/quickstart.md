# Quickstart: Public Landing Page

**Feature**: `017-landing-page` | **Plan**: [plan.md](./plan.md) | Contracts:
[routes](./contracts/routes.md), [ui-landing](./contracts/ui-landing.md),
[catalog-keys](./contracts/catalog-keys.md) | Data: [data-model.md](./data-model.md)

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

Expected: exit code 0, including every pre-existing spec (those that opened `/` expecting the
sign-in screen now open `/sign-in`).

## 2. Routing (ExUnit — US2, FR-001, FR-002)

```bash
mix test test/guitar_ritual_web/controllers/page_controller_test.exs \
         test/guitar_ritual_web/controllers/session_controller_test.exs \
         test/guitar_ritual_web/controllers/auth_controller_test.exs \
         test/guitar_ritual_web/live/user_auth_test.exs \
         test/guitar_ritual_web/return_to_test.exs
```

Expected (table in [routes § 2](./contracts/routes.md)):

- Signed out `GET /` → 200 with `#landing-hero`; signed in → 302 `/plan`; a revoked token → 200
  landing page, no restricted notice, token removed from the session.
- `GET /?return_to=/practice` → 302 `/sign-in?return_to=%2Fpractice`; unsafe value → `/sign-in`.
- `GET /sign-in` signed out → sign-in screen with COOP header; signed in → `/plan`.
- Signed out `GET /plan` → `/sign-in?return_to=%2Fplan` with the restricted notice rendered there.
- `DELETE /sign-out` → `/sign-in`, no notice. Popup continue href → `/sign-in?outcome=…`.
- `ReturnTo.sanitize("/sign-in")` and `("/sign-in?x=1")` → `nil`.

## 3. Page content (ExUnit — US1, FR-003 – FR-013, FR-016)

```bash
mix test test/guitar_ritual_web/landing_test.exs \
         test/guitar_ritual_web/catalog_test.exs test/guitar_ritual_web/catalog_coverage_test.exs \
         test/guitar_ritual_web/public_pages_test.exs test/guitar_ritual_web/stylesheet_tokens_test.exs \
         test/guitar_ritual_web/design_tokens_test.exs test/guitar_ritual_web/theme_pages_test.exs
```

Expected:

- Section ids appear in the order of [ui-landing § 1](./contracts/ui-landing.md); no `#plans`.
- 3 feature cards, 4 facts (`R$ 0`, `3`, `0`, `1`), 3 steps in an `ol`, 4 `details` without `open`.
- Exactly one `.landing-gradient-word` with text `ritual`, inside `h1`.
- Every CTA except "See how it works" has `href="/sign-in"`; `#landing-see-how` → `#how`.
- `#landing-start-free` and `#landing-demo-toggle` carry `hidden`; `#landing-demo` has
  `role="img"` and an `aria-label`; its frame has `inert`.
- No forbidden term ([catalog-keys § 9](./contracts/catalog-keys.md)) in the pt_BR or en render.
- Locale `xx`: every visible text of `/` and `/sign-in` is a catalog key.
- No element with a `landing` class on any other screen; landing CSS selectors are all
  `.landing`-scoped; new tokens present in docs and assets, identical, ≥ 4.5:1 contrast.
- `<html>` of `/` and `/sign-in` has no `data-theme`.

## 4. Client logic (Vitest — US3, FR-006, FR-007, FR-005)

```bash
npm --prefix assets test -- landing sign_in practice_engine
```

Expected: timer 07:42 → 07:41 after 1000 ms of `advance`; beat advances every ≈ 577 ms through
1–4 and wraps; 00:00 wraps to 07:42; paused state ignores `advance`; toggle flips
`aria-pressed` and label; hidden-then-visible does not count hidden time; reduced motion starts
paused; no `AudioContext` constructed, no `practice/` import; Start free toggles `hidden` from a
fake `IntersectionObserver` (hidden while hero or closing CTA intersects); `/sign-in` rejected by
`isSafeInternalPath`; popup fallback navigates to `/sign-in?outcome=…`; the practice sign-in
link points to `/sign-in`.

## 5. Browser (Playwright 1.65.2)

```bash
npm --prefix e2e test -- landing restricted sign-in session-expiry a11y layout   # server via scripts/e2e/start_prod.sh (playwright.config.ts)
```

Expected:

- `landing.spec.ts` (US1, US2): section order; sticky bar stays at top while scrolling; at
  several scroll positions at most one `.primary-button` intersects the viewport; Start free
  appears only between the hero and the closing call; each CTA lands on `/sign-in` in one step;
  anchors scroll to `#features`, `#how`, `#faq` without leaving the page; questions open and close
  with keyboard; signed-in visit to `/` lands on `/plan`; `/?return_to=/practice` →
  `/sign-in?return_to=%2Fpractice`.
- `landing-demo.spec.ts` (US3, SC-004): timer text changes and beat `data-current` moves; after
  "Pause demo" neither changes for 2 s, button reads "Retomar demonstração" with
  `aria-pressed=true`; resume continues from the paused values; `reducedMotion: "reduce"` →
  starts paused on 07:42 and beat 1; no `AudioContext` created (init script spy).
- `landing-layout.spec.ts` (US4, SC-005): `expectLayoutSound` at 320, 360, 768, 1280, 1920 and at
  200 % text zoom; at 360 the nav links are hidden, lockup and "Entrar" visible.
- `landing-a11y.spec.ts` (SC-006): axe zero AA violations in dark and light, JS enabled and
  disabled; Tab order reaches every link/button with visible focus; demo exposed as one `img`;
  JS disabled → toggle and Start free absent, questions still toggle.
- `landing-isolation.spec.ts` (FR-013): on sign-in, terms, privacy, offline, 404, 500, plan,
  exercises, exercise editor and practice, no `landing-` class, no 20/28 px radius, no text-clip
  gradient, no glow shadow.
- Updated: `restricted`, `session-expiry`, `sign-in*`, `google-sign-in`, `a11y`, `layout`,
  `theme*`, `keyboard`, `shell`, `states`, `offline` specs use `/sign-in` for the sign-in screen
  and include `/` as "landing" in the screen sweeps.

## 6. Manual run

```bash
iex -S mix phx.server   # http://localhost:4000
```

Signed out, `/` shows the landing page; "Entrar" → `/sign-in`; sign in with the simulated Google
provider → `/plan`; `/` now redirects to `/plan`; sign out → `/sign-in`.

## 7. Pre-merge manual verification (operator, not tasks)

For `### Pre-merge manual verification` in `tasks.md`; results recorded in the PR description:

- Designer's visual review of the landing page against `docs/system-design/screens/source/Landing.dc.html`
  at 1440 and of the undesigned 320/360 and light-theme layouts.
- Screen-reader walkthrough (VoiceOver or NVDA): landmarks, heading outline, demo announced as
  one image, toggle state announced, questions operable.
- SC-003 first-screen comprehension check with one person who has not seen the product.

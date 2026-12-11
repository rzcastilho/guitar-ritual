# Quickstart: validating the Weekly Progress Screen

**Feature**: `027-progress-screen` | **Plan**: [plan.md](plan.md) | Contracts:
[progress-context.md](contracts/progress-context.md), [ui-progress-screen.md](contracts/ui-progress-screen.md) |
Data: [data-model.md](data-model.md)

## Prerequisites

- Toolchain from `mise.toml` (`mise install`): Erlang 28, Elixir 1.20, Node 24.
- PostgreSQL 18 through Docker Compose: `docker compose up -d --wait db` (healthcheck uses
  `pg_isready`, so the command returns when the database accepts connections).
- Dependencies: `mix deps.get`, `npm ci --prefix assets`, `npm ci --prefix e2e`.
- Playwright 1.65.2 browsers are provided by the image (`@playwright/test` pinned to 1.65.2).

## 1. Server domain checks (ExUnit)

```bash
mix test test/fretmonk/progress_test.exs test/fretmonk/progress/meter_test.exs
```

Expected: all pass, covering US1 #1–9 (totals 95 min / 4 sessions / 6 tempos, week boundary,
deleted entry, two sessions one date, unknown zone → America/Sao_Paulo), US2 #1–10 (80→104 of 120
gives fill 60 and remaining 16; reached; below first; single entry; deleted exercise; last block
in week order wins 110 over 100; target ≤ first; ordering; rename), and SC-006 (same results with
the DB session time zone set to `UTC` and `Pacific/Kiritimati`, for device zones
America/Sao_Paulo and Asia/Tokyo with an entry near local midnight).

## 2. LiveView checks

```bash
mix test test/fretmonk_web/live/progress_live_test.exs test/fretmonk_web/navigation_test.exs
```

Expected: dead render shows `#progress-loading` and no `#progress-stats`; connected render (with
`put_connect_params`) shows the populated, sample (`#progress-sample-tag`), no-tempo
(`#progress-no-tempos`), deleted-row (no `-bar` element) and reached states; `#progress-practice-today`
links to `/practice` in every state; the menu item has `aria-current="page"`.

## 3. Client checks (Vitest)

```bash
npm --prefix assets run typecheck && npm --prefix assets test -- time_zone practice_render
```

Expected: `connectZoneParams()` returns the resolved zone and local date (fallback zone when the
zone is unknown); the practice summary renders `#practice-summary-progress-link` to `/progress`.

## 4. End-to-end (Playwright)

```bash
npm --prefix e2e test -- progress
```

Expected: menu → `/progress`; completing a session → summary link → `/progress`; with
`timezoneId: "Asia/Tokyo"` vs `"America/Sao_Paulo"` and a pinned clock, a near-midnight entry is
counted on the device's day; every day column reachable with Tab and shows "<day>: <n> min";
no horizontal overflow at 320 px; targets ≥ 44 px; content aligned to the page container; axe
reports no violations in sample and populated states.

## 5. Manual run

```bash
docker compose up -d --wait db && mix ecto.setup && mix phx.server
```

Sign in (simulated Google in dev), open **Progress** in the main menu: a brand-new account shows the
tagged sample week; complete one practice session and reload: sample data is gone and real totals
appear. Compare with `docs/system-design/screens/progress.png` at 1440 and check 320 wide (pre-merge
manual verification).

## 6. Before finishing

```bash
mix precommit
```

Expected: compiles without warnings, formatted, full test suite green.

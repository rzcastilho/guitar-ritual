# Quickstart: validating Previous Weeks on the Progress Screen

**Feature**: `028-previous-weeks` | **Plan**: [plan.md](plan.md) | Contracts:
[progress-context.md](contracts/progress-context.md), [ui-week-navigation.md](contracts/ui-week-navigation.md) |
Data: [data-model.md](data-model.md)

## Prerequisites

- Toolchain from `mise.toml` (`mise install`): Erlang 28, Elixir 1.20, Node 24.
- PostgreSQL 18 through Docker Compose: `docker compose up -d --wait db` (the `pg_isready`
  healthcheck makes the command return only when the database accepts connections). Ad-hoc SQL:
  `docker compose exec db psql -U postgres fretmonk_dev`.
- Dependencies: `mix deps.get`, `npm ci --prefix assets`, `npm ci --prefix e2e`.
- Playwright 1.65.2 browsers come from the image (`@playwright/test` pinned to 1.65.2).

## 1. Context (ExUnit)

```bash
mix test test/fretmonk/progress_test.exs test/fretmonk/progress/week_navigation_test.exs
```

Expected, all green:

- `normalize_week/3`: every row of the table in [progress-context.md](contracts/progress-context.md).
- `earliest_monday/2`: sign-up week only; an older completed session or tempo entry moves it
  earlier; a deleted older entry does not; never later than the current Monday.
- Three seeded weeks return their own minutes, sessions, tempos and seven per-day values (SC-002);
  past weeks have no `today?` day (SC-004); an empty week has `empty?: true`; a tempo-only week
  has `empty?: false`.
- An entry at Sunday 23:30 local counts in that week for its zone only (US1-7), with Asia/Tokyo
  and America/Sao_Paulo.
- Another user's data never appears (FR-015).
- Retention: running the three configured cron workers leaves `practice_sessions` and
  `practice_tempo_entries` counts unchanged (FR-011).

## 2. Performance (ExUnit, FR-012)

```bash
mix test test/fretmonk/progress/performance_test.exs
```

Expected: seeding five years of daily sessions and 5 tempo entries/day over 20 exercises, then
loading the current week, a week ~2.5 years back and the earliest week, each
`week_summary/2 + exercise_rows/1` completes in under 2 000 ms (the test prints the timings).

## 3. Week label (ExUnit)

```bash
mix test test/fretmonk_web/week_label_test.exs
```

Expected in EN and PT: "Nov 24 – 30" / "24 – 30 de nov.", "Sep 29 – Oct 5" /
"29 de set. – 5 de out.", "Nov 24 – 30, 2025" / "24 – 30 de nov. de 2025",
"Dec 29, 2025 – Jan 4, 2026" / "29 de dez. de 2025 – 4 de jan. de 2026" (SC-008), and the
accessible sentences ("Week of November 24 to 30").

## 4. LiveView (ExUnit)

```bash
mix test test/fretmonk_web/live/progress_live_test.exs
```

Expected:

- `#progress-week-previous` click → `assert_patch` to `/progress?week=<previous Monday>`, label and
  totals of that week; `#progress-week-next` back → `/progress`, `#progress-week-next` has
  `aria-disabled="true"`.
- At the earliest week `#progress-week-previous` has `aria-disabled="true"` and clicking it keeps
  the address.
- `?week=` normalization: Thursday, future, before-earliest and garbage values are replaced
  (`assert_patch`) with the canonical address and no flash.
- Past week: `#progress-stat-minutes` label "Minutes", no `[data-today]`, caption without weekday,
  `#progress-week-empty` on an empty week ("that week"), none on a tempo-only week.
- `#progress-rows` children identical for three different weeks (SC-006).
- No data ever + `?week=2026-11-23`: `#progress-sample-tag` shown, no `#progress-week-nav`.
- Simulated DB failure on a week: `#progress-load-failed` with `#progress-retry` href equal to that
  week's address, `#progress-week-label` still the requested week, no `#progress-stats`.

## 5. End-to-end (Playwright)

```bash
npm --prefix e2e test -- progress
```

Expected: with seeded data in three weeks, keyboard-only Tab to `#progress-week-previous`, Enter
twice, Shift+Tab/Tab to next, Enter — the label text in `#progress-week-label` changes each time
and focus stays on the control; `page.goBack()`, `page.goForward()` and `page.reload()` keep the
week; at 320 px the week bar has no horizontal overflow and both buttons are ≥ 44 px; axe reports
no violations on current, past, empty and earliest weeks.

## 6. Manual run

```bash
docker compose up -d --wait db && mix ecto.setup && mix phx.server
```

Sign in, complete a practice session, open **Progress**, press "Previous week" a few times, use the
browser back button, reload. Compare the week bar with the design at 1440 and check 320 wide
(pre-merge manual verification, recorded in the PR).

## 7. Before finishing

```bash
mix precommit
```

Expected: compiles without warnings, formatted, full suite green.

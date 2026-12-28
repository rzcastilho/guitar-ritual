# Contract: streak functions of the Progress context

Server-side, read-only. Owner-scoped: every function takes the `Scope` and reads only
`scope.user.id` rows (Principle II). All Repo calls use `log: false`.

## `Fretmonk.Progress.Streak.compute(mondays, current_monday)`

Pure. No database.

- `mondays`: `[Date.t()]`, ascending, unique, each a Monday `<= current_monday`.
- `current_monday`: `Date.t()`, a Monday.
- Returns:

```elixir
%{
  ever?: boolean(),
  current_counts?: boolean(),
  run_before: non_neg_integer(),
  current: non_neg_integer(),
  longest: non_neg_integer(),
  last_run: non_neg_integer()
}
```

Rules: data-model.md § 2.2. Consecutive = `Date.diff(b, a) == 7`. Invariants:
`longest >= current`, `longest >= last_run`, `current > 0 -> last_run == current`,
`ever? == (mondays != [])`.

## `Fretmonk.Progress.Streak.state(figures)`

Pure. Returns `:none | :running | :pending | :ended` (data-model.md § 2.3).

## `Fretmonk.Progress.streak(scope, week)`

- `week`: the **base** (current) week from `resolve_week/3`, never a browsed week.
- Queries: counted Mondays with `date <= week.sunday`; distinct dates in `[week.monday, week.sunday]`.
- Returns the view model of data-model.md § 2.5.
- Raises `DBConnection.ConnectionError` / `Postgrex.Error` on database failure; callers rescue.
- Never reads the tier, tempo entries or the sample week.

## `Fretmonk.Progress.streak_snapshot(scope, date)`

- `date`: the device date from the practice `load` / `streak` event, already inside
  `Practice.date_in_window?/1`.
- Computes with `current_monday = Date.beginning_of_week(date, :monday)`.
- Returns the JSON-ready map of data-model.md § 3 (without `owner_id` and `received_at`):

```elixir
%{week: "2026-12-28", practiced: [1, 3], run_before: 4, longest: 9, last_run: 5, ever: true}
```

## Test obligations

- `test/fretmonk/progress/streak_test.exs`: ≥ 12 histories (SC-003) incl. weekends only, gap of one
  week, year turn, 2026 (53 ISO weeks), ≥ 100 weeks, older longer run (7 then 3), future-week
  session ignored, Monday with no session yet, first session ever, two sessions one day.
- `test/fretmonk/progress/streak_query_test.exs`: zone placement (session dated Sunday counts for
  that week), Free account with 40 weeks (no tier filter), deleted plan keeps the streak, tempo
  entries only → `:none`, another user's sessions never counted.
- `test/fretmonk/progress/performance_test.exs`: five years of daily sessions, `streak/2` under the
  SC-004 budget.

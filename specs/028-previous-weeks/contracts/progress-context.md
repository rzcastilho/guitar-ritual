# Contract: `Fretmonk.Progress` additions

Extends [027 progress-context](../../027-progress-screen/contracts/progress-context.md). Read-only,
owner-scoped (`%Scope{}`), every Repo call with `log: false`, time zone arithmetic in PostgreSQL.

## Changed

```elixir
@type week :: %{
  zone: String.t(),
  today: Date.t(),
  monday: Date.t(),
  sunday: Date.t(),
  today_weekday: 1..7 | nil,   # nil on past weeks
  current?: boolean()          # new
}

@type summary :: %{
  mode: :real | :sample,
  minutes: non_neg_integer(),
  sessions: non_neg_integer(),
  tempos: non_neg_integer(),
  days: [day()],               # today? false on every day of a past week
  today_weekday: 1..7 | nil,
  current?: boolean(),         # new
  empty?: boolean()            # new: real mode, no session and no tempo entry in the week
}
```

- `resolve_week/3` — unchanged inputs; result now includes `current?: true`.
- `week_summary/2` — accepts any week built by `week_for/2`. Tempo count filters by a half-open
  UTC range derived from the week's local Monday 00:00 and next Monday 00:00 (research R-06).
  Results for the current week are identical to 027.

## New

```elixir
@spec week_for(week(), Date.t()) :: week()
```
The week whose Monday is the given date, keeping the base week's `zone` and `today`. Caller
guarantees the date is a Monday within bounds (use `normalize_week/3`).

```elixir
@spec earliest_monday(Scope.t(), week()) :: Date.t()
```
Monday (in `week.zone`) of the earliest of: account creation instant, earliest completed session
date, earliest non-deleted tempo entry. Never later than `week.monday` of the base week. One query.

```elixir
@spec normalize_week(String.t() | nil, week(), Date.t()) :: {Date.t(), canonical? :: boolean()}
```
Pure. Maps the `week` URL parameter to a Monday within `[earliest_monday, base.monday]`:

| Input | Monday | canonical? |
|---|---|---|
| `nil` | base Monday | true |
| `"2026-11-24"` (a Monday, in range, past) | 2026-11-24 | true |
| base Monday as ISO string | base Monday | false (current week's address is `/progress`) |
| `"2026-11-27"` (Thursday) | 2026-11-24 | false |
| a future date | base Monday | false |
| a date before the earliest week | earliest Monday | false |
| `"nope"`, `"2026-13-01"`, `""` | base Monday | false |

```elixir
@spec week_path(week()) :: String.t()
```
Lives in `FretmonkWeb.ProgressLive` (verified routes): `/progress` when `current?`, else
`/progress?week=YYYY-MM-DD`.

## Guarantees (tested)

- Same counting rules for every week (FR-004); deleted entries never counted.
- A tempo entry belongs to the week of its logged instant in the zone (US1-7).
- Only the user's own rows (FR-015).
- `exercise_rows/1` unchanged and independent of the selected week (FR-009).
- Five years of daily data: `week_summary/2 + exercise_rows/1` under 2 s for any week (FR-012).
- Nothing in the codebase deletes completed sessions or tempo entries except account deletion and
  the user's own soft delete (FR-011).

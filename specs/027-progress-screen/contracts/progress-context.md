# Contract: `Fretmonk.Progress` context

Internal Elixir API consumed by `FretmonkWeb.ProgressLive`. Every function takes `%Scope{}` first
and reads only that user's rows; every Repo call uses `log: false` (names are user content).
Database errors raise (`DBConnection.ConnectionError`, `Postgrex.Error`); the LiveView rescues them
into the failed state.

## `resolve_week(scope, time_zone, today) :: Week.t()`

| Input | Type | Notes |
|---|---|---|
| `time_zone` | `String.t() \| nil` | Raw device value from connect params. |
| `today` | `String.t() \| nil` | Device ISO date (`YYYY-MM-DD`). |

Returns `%{zone: String.t(), today: Date.t(), monday: Date.t(), sunday: Date.t(), today_weekday: 1..7}`.

- Zone unknown to `pg_timezone_names`, empty or `nil` → `"America/Sao_Paulo"`.
- `today` missing, malformed or outside the date window (`Fretmonk.Practice.date_in_window?/1`) →
  `Fretmonk.Clock.utc_now()` converted to `zone` in PostgreSQL.
- Never reads the server OS or DB session time zone.

## `week_summary(scope, week) :: summary`

Returns `%{mode: :real | :sample, minutes:, sessions:, tempos:, days: [7 maps], today_weekday:}`
as defined in [data-model.md § 3](../data-model.md). `mode: :sample` returns
`Fretmonk.Progress.Sample` values with the real `today_weekday`.

## `exercise_rows(scope) :: [row]`

Returns the rows of [data-model.md § 4](../data-model.md), sorted. Returns the sample rows only when
called through `sample_rows/0`; `exercise_rows/1` never returns sample data. Empty list when the
user has no non-deleted entry.

## `has_data?(scope) :: boolean`

`true` iff the user has any completed session or any non-deleted tempo entry, ever.

## `Fretmonk.Progress.Meter.fill(first, last, target) :: 0..100`

Pure. Integer round-half-up; `last >= target → 100`; `target <= first → 0` otherwise; clamped.
Examples (must be ExUnit cases):

| first | last | target | fill | reached? | remaining |
|---|---|---|---|---|---|
| 80 | 104 | 120 | 60 | no | 16 |
| 80 | 120 | 120 | 100 | yes | — |
| 80 | 130 | 120 | 100 | yes | — |
| 100 | 90 | 120 | 0 | no | 30 |
| 80 | 80 | 120 | 0 | no | 40 |
| 110 | 105 | 100 | 100 | yes | — |
| 120 | 120 | 120 | 100 | yes | — |
| 120 | 110 | 100 | 100 | yes | — |
| 120 | 90 | 100 | 0 | no | 10 |
| 80 | 81 | 120 | 3 (2.5 rounds up) | no | 39 |

## `Fretmonk.Practice.date_in_window?(date) :: boolean`

Extracted from the existing private `check_window/2` (no behavior change for Practice): whether
`date` is within `practice_date_window_days` of the server UTC date.

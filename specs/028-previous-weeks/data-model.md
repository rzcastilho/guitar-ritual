# Data Model: Previous Weeks on the Progress Screen

No table, column, index or migration is added. The feature reads the tables used by 027
(`users`, `practice_sessions`, `practice_tempo_entries`, `exercises`, `plans`, `plan_blocks`) and
extends the in-memory maps returned by `Fretmonk.Progress`. See [research.md](research.md) for the
reasons.

## 1. Stored data read (unchanged)

| Table | Columns used | Index used | Notes |
|---|---|---|---|
| `users` | `id`, `inserted_at` (UTC) | pkey | Sign-up instant for the earliest week (R-04). |
| `practice_sessions` | `user_id`, `date` (device-local), `minutes` | `practice_sessions_user_id_date_index` | Immutable; counted on `date`. |
| `practice_tempo_entries` | `user_id`, `logged_at` (UTC), `deleted_at`, `exercise_id`, `exercise_name`, `bpm` | `practice_tempo_entries_user_logged_index` | Soft-deleted rows (`deleted_at` not null) never count. Check constraint `logged_at >= 2026-01-01` (R-08). |

## 2. Base week (assign `base_week`, from connected mount)

The existing `Progress.week()` map, resolved once per mount by `resolve_week/3`:

| Field | Type | Rule |
|---|---|---|
| `zone` | `String.t()` | Device zone validated against `pg_timezone_names`, else `America/Sao_Paulo`. |
| `today` | `Date.t()` | Device date within the practice window, else server now in `zone`. |
| `monday` / `sunday` | `Date.t()` | Current week bounds. |
| `today_weekday` | `1..7` | Weekday of `today`. |
| `current?` | `true` | New field; always true for the base week. |

## 3. Selected week (`Progress.week_for(base_week, monday)`)

Same shape as the base week, for any Monday `m` with `earliest_monday <= m <= base_week.monday`:

| Field | Value |
|---|---|
| `zone`, `today` | Copied from base week (labels compare years with `today`). |
| `monday` | `m` |
| `sunday` | `m + 6` |
| `current?` | `m == base_week.monday` |
| `today_weekday` | `base_week.today_weekday` when current, else `nil` |

Identity: a week is identified by its Monday (`Date.t()`), rendered as `YYYY-MM-DD` in the URL.

States: `current` (Monday = base Monday), `past` (earliest ≤ Monday < base Monday), `future`
(never reachable; normalized to current).

## 4. Earliest Monday (`Progress.earliest_monday(scope, base_week)`)

```
earliest_date = least(
  (users.inserted_at AT TIME ZONE 'UTC' AT TIME ZONE zone)::date,
  min(practice_sessions.date),                                        -- user's, may be NULL
  min((logged_at AT TIME ZONE 'UTC' AT TIME ZONE zone)::date)          -- non-deleted, may be NULL
)
earliest_monday = min(Date.beginning_of_week(earliest_date), base_week.monday)
```

`least()` ignores NULLs in PostgreSQL. Owner-scoped by `scope.user.id`.

## 5. Week summary (`Progress.week_summary(scope, week)`) — extended

Existing fields unchanged (`mode`, `minutes`, `sessions`, `tempos`, `days`, `today_weekday`).
Added:

| Field | Type | Rule |
|---|---|---|
| `current?` | `boolean()` | `week.current?`; sample mode is always `true`. |
| `empty?` | `boolean()` | `mode == :real and sessions == 0 and tempos == 0`. |

Day map (`days`, seven entries Monday→Sunday): `today?` is `true` only when
`weekday == today_weekday` (never on past weeks); `show_value?` is `value > 0 and (value == week_max or today?)`.

Counting rules (unchanged, FR-004):

- minutes / sessions: `practice_sessions` with `date BETWEEN monday AND sunday`.
- tempos: non-deleted `practice_tempo_entries` with `logged_at` in
  `[local monday 00:00, local (sunday+1) 00:00)` of `zone`, bounds computed in PostgreSQL (R-06).

## 6. Week page state (LiveView assigns)

| Assign | Type | Meaning |
|---|---|---|
| `base_week` | `week() \| nil` | Nil until connected mount. |
| `earliest_monday` | `Date.t() \| nil` | Nil in sample mode or before load. |
| `has_data?` | `boolean()` | Gate for week bar and sample mode. |
| `week` | `week() \| nil` | Week whose label is shown (the last requested). |
| `requested_monday` | `Date.t() \| nil` | Last week asked for by an event; stepping base (R-02). |
| `summary` | `summary() \| nil` | Nil while loading or when the load failed. |
| `rows_loaded?` | `boolean()` | Exercise rows streamed once (R-09). |
| `load_failed?` | `boolean()` | Failed state with retry to `canonical_path(week)`. |

Transitions:

```
dead render ──connect──▶ resolve base_week ─▶ has_data? ─no─▶ sample (no bar, ?week ignored)
                                                   │yes
                                                   ▼
                                    earliest_monday ─▶ handle_params(week param)
                                                   │ normalize (R-03); non-canonical → push_patch replace
                                                   ▼
                       load_week ──ok──▶ showing(week)   ──error──▶ failed(week) (bar + retry)
showing/failed ──previous_week / next_week (in bounds)──▶ push_patch ─▶ handle_params ─▶ load_week
showing/failed ──previous_week at earliest / next_week at current──▶ no-op
```

## 7. Week label (`FretmonkWeb.WeekLabel`)

Input: `monday`, `today`. Derived: `sunday = monday + 6`; `same_month? = monday.month == sunday.month and monday.year == sunday.year`;
`with_year? = monday.year != today.year or sunday.year != today.year`.

| Case | EN visible | PT visible |
|---|---|---|
| same month | Nov 24 – 30 | 24 – 30 de nov. |
| cross month | Sep 29 – Oct 5 | 29 de set. – 5 de out. |
| same month, other year | Nov 24 – 30, 2025 | 24 – 30 de nov. de 2025 |
| with years (cross month) | Dec 29, 2025 – Jan 4, 2026 | 29 de dez. de 2025 – 4 de jan. de 2026 |

Accessible text uses long month names, e.g. EN "Week of November 24 to 30", PT
"Semana de 24 a 30 de novembro" (patterns in [contracts/ui-week-navigation.md](contracts/ui-week-navigation.md)).

## 8. Validation rules

- `week` param: ISO 8601 `YYYY-MM-DD` only; anything else is "unparseable" (R-03).
- Navigation bounds: `earliest_monday <= monday <= base_week.monday`, enforced in
  `normalize_week/3` and in both event handlers.
- All queries filter by `scope.user.id` (FR-015) and use `log: false`.

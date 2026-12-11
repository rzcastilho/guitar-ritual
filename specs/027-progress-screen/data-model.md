# Data Model: Weekly Progress Screen

**Feature**: `027-progress-screen` | **Date**: 2026-12-11 | **Plan**: [plan.md](plan.md)

This feature adds **no table, column, index or migration**. It reads existing tables and derives
two in-memory views. Everything is scoped to the signed-in user (`%Scope{}`), FR-015.

## 1. Stored entities read (existing)

| Table (schema) | Fields used | Notes |
|---|---|---|
| `practice_sessions` (`Fretmonk.Practice.CompletedSession`) | `user_id`, `date`, `minutes` | Only completed sessions are ever stored, so an unfinished session contributes nothing (US1 #6). `date` is already the user's local date (DM-10). Index `practice_sessions_user_id_date_index`. |
| `practice_tempo_entries` (`Fretmonk.Practice.TempoEntry`) | `user_id`, `exercise_id` (nullable), `exercise_name`, `bpm`, `logged_at` (UTC µs), `inserted_at`, `deleted_at` | Rows with `deleted_at` set are tombstones and are always excluded. `exercise_id` is `NULL` after the exercise is deleted (name frozen in `exercise_name`, R-03 of 008). Indexes `…_user_logged_index`, `…_user_exercise_logged_index`. |
| `exercises` (`Fretmonk.Exercises.Exercise`) | `id`, `name`, `default_target_bpm` (40–240, not null) | Current name for an existing exercise (renames regroup automatically). May be a listed template (`user_id` NULL); its name is public, so reading it leaks nothing. |
| `plans` (`Fretmonk.Plans.Plan`) | `id`, `user_id`, `active` | At most one active plan per user. |
| `plan_blocks` (`Fretmonk.Plans.Block`) | `plan_id`, `exercise_id`, `day` (1–7), `position`, `target_bpm` (40–240, not null) | Last block in week order = max `day`, then max `position`. |

## 2. Resolved request context

`Fretmonk.Progress.Week` (plain map/struct built per mount):

| Field | Type | Rule |
|---|---|---|
| `zone` | string | Device zone if present in `pg_timezone_names`, else `"America/Sao_Paulo"` (research R-04). |
| `today` | `Date` | Device `today` if a valid ISO date within the date window of the server UTC date, else server now converted to `zone` (R-03). |
| `monday` / `sunday` | `Date` | `today` shifted to ISO weekday 1 / 7 (R-05). |
| `today_weekday` | 1..7 | `Date.day_of_week(today)`. |

## 3. Derived view: Week summary

`%{mode: :real | :sample, minutes: integer, sessions: integer, tempos: integer, days: [day], today_weekday: 1..7}`

`day = %{weekday: 1..7, minutes: integer, bar_height: 0..140, show_value?: boolean, today?: boolean}`

| Field | Rule |
|---|---|
| `minutes` | Sum of `practice_sessions.minutes` with `date BETWEEN monday AND sunday`. |
| `sessions` | Count of the same rows (several per date allowed, US1 #7). |
| `tempos` | Count of non-deleted entries with `(logged_at AT TIME ZONE zone)::date BETWEEN monday AND sunday`, any exercise, including deleted exercises. |
| `days` | Seven entries Monday→Sunday; zero when no session that date. |
| `bar_height` | `0` when minutes is 0; else `max(4, round(minutes / week_max * 140))` (03 §17). |
| `show_value?` | `minutes > 0 and (minutes == week_max or today?)`. |
| `mode` | `:sample` iff the user has no completed session **and** no non-deleted entry, ever. Sample values come from `Fretmonk.Progress.Sample` (R-09). |

## 4. Derived view: Exercise progress row

`%{key: string, name: string, deleted?: boolean, first: bpm, last: bpm, entries: pos_integer, first_at: DateTime, target: bpm | nil, remaining: integer | nil, reached?: boolean | nil, fill: 0..100 | nil}`

| Field | Rule |
|---|---|
| grouping | Existing exercise: by `exercise_id`. Deleted: by frozen `exercise_name` (two deleted exercises with one name share a row). Only non-deleted entries; all history. |
| `name` | Current `exercises.name` if it exists, else frozen `exercise_name`. Rendered as plain text (Principle IV). |
| `first` / `last` | `bpm` of the oldest / newest entry by `logged_at`, ties by `inserted_at`. |
| `entries` | Count of non-deleted entries in the group. |
| `target` | Existing: `target_bpm` of the active plan's last block for the exercise (max `day`, then max `position`); else `exercises.default_target_bpm`. Deleted: `nil`. |
| `reached?` | `last >= target`. |
| `remaining` | `target - last` when not reached; `nil` when reached or deleted. May exceed `target - first` when last < first (neutral wording, US2 #3). |
| `fill` | `Fretmonk.Progress.Meter.fill(first, last, target)` (R-08); `nil` for deleted rows (no bar). |
| order | `first_at` ascending, then normalized name (`NameKey.normalize/1`) ascending. No limit. |
| `key` | `"ex-<exercise_id>"` or `"deleted-<index>"` — stream id, never the raw name. |

### Validation / invariants

- `fill ∈ 0..100`; `reached? ⇒ fill == 100`; `last < first and not reached? ⇒ fill == 0`;
  `target <= first ⇒ fill ∈ {0, 100}`; no division happens when `target <= first`.
- `entries == 1 ⇒ first == last`.
- A row exists iff the group has at least one non-deleted entry; deleting the last entry removes it,
  and deleting every entry and having no sessions returns sample mode.

## 5. State transitions (screen)

```text
dead render ──► :loading (placeholder, no numbers)
connected mount ──► :sample   (no session and no entry ever)
                ├─► :real     (rows ≥ 1)
                ├─► :real + :no_tempos (sessions, no entries → empty text in exercise section)
                └─► :failed   (database error → load_failed state with retry link)
```

No live updates: the screen recomputes only on the next mount (FR-019).

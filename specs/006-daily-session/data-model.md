# Data model: Day's practice session (006-daily-session)

Phase 1 of [plan.md](./plan.md). Decisions referenced as R-nn are in [research.md](./research.md).
Existing tables (`users`, `exercises`, `plans`, `plan_blocks`) are unchanged; one migration
`<timestamp>_create_practice.exs` (generated with `mix ecto.gen.migration create_practice`) adds two
tables. All ids are `binary_id` (UUID), as in 003–005.

## 1. `practice_day_states` — Day's session state (DM-9)

One row per user × session date × practiced weekday. Server copy of the state; the device keeps a
mirror (§ 4). Schema module `GuitarRitual.Practice.DayState`.

| Column | Type | Null | Rules |
|---|---|---|---|
| `id` | uuid PK | no | server-generated |
| `user_id` | uuid FK → `users` `ON DELETE CASCADE` | no | from `Scope`, never cast |
| `plan_id` | uuid FK → `plans` `ON DELETE SET NULL` | yes | the user's plan at write time, never cast |
| `date` | date | no | session date in the user's zone, fixed at screen load (FR-012); `CHECK (date >= '2026-01-01')`; context also requires `date ≤ utc_today + 1` |
| `weekday` | smallint | no | practiced weekday, `CHECK (weekday BETWEEN 1 AND 7)` (Monday = 1, as `plan_blocks.day`) |
| `blocks` | jsonb | no | `{ "<block_id>": {"remaining_ms": int, "completed": bool} }`; ≤ 60 keys; `remaining_ms` 0–7 200 000 (120 min); default `{}` |
| `focus_block_id` | uuid | yes | block in focus; not a FK (blocks may be removed, R-11) |
| `counted_block_ids` | uuid[] | no | blocks whose completion is already in a `practice_sessions` row; default `{}`; changed only by `block_restarted` (remove) and `session_completed` (add) — never by `day_state` (R-09) |
| `saved_at` | timestamptz(µs) | no | device time of the snapshot; last-write-wins key (R-07) |
| `inserted_at`, `updated_at` | timestamptz(µs) | no | |

Indexes and constraints:
- `UNIQUE (user_id, date, weekday)` — `practice_day_states_user_date_weekday_index` (upsert target).
- `CHECK` constraints named `practice_day_states_weekday_range`, `practice_day_states_date_floor`,
  `practice_day_states_blocks_object` (`jsonb_typeof(blocks) = 'object'`).
- Index `(date)` for the prune worker.

Validation in the context (before any write; a failure is `{:invalid, field}` → HTTP 422):
`blocks` keys are UUIDs, values have exactly integer `remaining_ms` in range and boolean
`completed`; `focus_block_id` nil or UUID; `saved_at` ISO-8601 parseable.

Lifecycle: created by the first fact of the day (upsert); updated by `day_state`,
`block_completed`, `block_restarted` (state part only if `saved_at` is not older) and
`session_completed` (counted set only); deleted by `Practice.Workers.PruneDayStates` when
`date < utc_today − 3` (R-17) or by user deletion cascade. Never read for another date than the one
requested (FR-011: next day starts from scratch).

## 2. `practice_sessions` — Completed session (DM-10)

Immutable: the context exposes insert and read only; there is no update or delete function.
Schema module `GuitarRitual.Practice.CompletedSession`.

| Column | Type | Null | Rules |
|---|---|---|---|
| `id` | uuid PK | no | client-generated `session_id` of the `session_completed` fact — idempotency key (R-09) |
| `user_id` | uuid FK → `users` `ON DELETE CASCADE` | no | from `Scope` |
| `plan_id` | uuid FK → `plans` `ON DELETE SET NULL` | yes | plan the blocks came from; may later no longer exist |
| `date` | date | no | the session date (day it started, FR-012/FR-014) — **not** the practiced weekday's date |
| `weekday` | smallint | no | practiced weekday 1–7 (another day's blocks on a rest day) |
| `minutes` | integer | no | Σ full planned durations of the blocks this record counts; `CHECK (minutes BETWEEN 5 AND 3600)` |
| `block_count` | smallint | no | number of blocks this record counts; `CHECK (block_count BETWEEN 1 AND 30)` |
| `inserted_at` | timestamptz(µs) | no | server time |

Indexes: `(user_id, date)` for per-day totals (Progress, later). Several rows per user and date are
allowed (Q-17 default, FR-014).

## 3. Read model: session blocks (no table)

`Plans.day_blocks(scope, weekday)` returns the practiced weekday's blocks ordered by `position`,
joined with the exercise at read time (FR-013: current values):

```text
%{id, position, duration_minutes, notes, tools, exercise_name, category, instructions}
```

plus `Plans.day_counts(scope) → %{1 => n, …, 7 => n}` for the rest-day picker. Only the owner's plan
is read (FR-019).

## 4. Device-side records (IndexedDB database `guitar-ritual`, version 1)

| Store | Key | Value | Notes |
|---|---|---|---|
| `day_states` | `"<owner_id>|<date>|<weekday>"` | the day state as in § 1 plus `running_since` (epoch ms, set while a timer runs) and `checkpoint_at` | local mirror, written on every event and every 1 s while running (R-07); entries of other dates deleted on load |
| `outbox` | auto-increment (send order) | pending fact (§ 5) + `owner_id`, `attempts`, `created_at` | removed on `2xx`/`422`; held on `401/403`; never sent under another owner (R-08) |

If IndexedDB is unavailable (private mode quota), the engine keeps both in memory, shows the
"não será possível guardar neste dispositivo" notice once, and still sends facts while connected.

## 5. Pending fact (device → server)

| Field | Type | Rules |
|---|---|---|
| `id` | uuid | client-generated, unique per fact |
| `kind` | `day_state` \| `block_completed` \| `block_restarted` \| `session_completed` | |
| `date`, `weekday` | `"YYYY-MM-DD"`, 1–7 | session identity |
| `plan_id` | uuid | from the `load` reply; must be the owner's plan or is stored as `NULL` |
| `state` | `{focus_block_id, blocks, saved_at}` | present on every kind except `session_completed` |
| `block_id` | uuid | `block_completed`, `block_restarted` |
| `session_id` | uuid | `session_completed` |
| `blocks` | `[{block_id, duration_minutes}]` | `session_completed`: 1–30 items, durations 5–120 step 5 |

Full wire format: [contracts/practice-protocol.md](./contracts/practice-protocol.md).

## 6. Client session model (`assets/js/practice/session.ts`, in memory)

```text
Session {
  date, weekday, planId, restDay, dayCounts[1..7]
  blocks: SessionBlock[]          // plan order: id, exerciseName, category, instructions,
                                  // durationMinutes, notes, tools
  entries: Map<blockId, {remainingMs, completed}>
  focusBlockId, countedBlockIds: Set
  runningSince?: number           // only for the focus block
  view: "rest" | "session" | "summary"
}
```

Derived (never stored): block status `pending | in_progress | completed` (R-12); `totalMinutes =
Σ duration`; `completedMinutes = Σ duration of completed`; progress = completed / total;
`summary = {blocks: completed count, minutes: completedMinutes}`.

### State transitions of a block

```text
            select (focus)              start            reach 0:00
 pending ───────────────▶ in_progress ───────▶ running ───────────▶ at_zero (choice shown, sound once)
    ▲  ◀── select other ──┘   ▲  │ pause ◀──────┘  │                 │
    │  (timer paused, time    │  │                 │ complete        │ complete / restart
    │   kept: "m:ss left")    │  ▼ complete        ▼                 ▼
    │                         │ completed ◀────────────────────── (complete)
    └──── restart (full duration, paused, completed=false, counted mark cleared) ◀── completed / any
```

- `complete` is allowed from pending-in-focus, running, paused or at zero (FR-008); it stops the
  timer, cancels the chime, sets `completed`, moves focus to `nextPending` or opens the summary.
- A completed block cannot start until restarted (FR-023).
- Session view: `session → summary` when no pending block remains (and triggers
  `pendingCompletion`, R-10); `summary → session` on restart of any block; `rest → session` on day
  choice; `session → rest` on "Escolher outro dia" (rest days only).

## 7. Ownership

Every `Practice` function filters by `scope.user.id`; `plan_id` in a fact is accepted only if it is
the scope's plan (else stored `NULL`); block ids are opaque keys inside the user's own row, so a
foreign block id cannot reach another user's data. Missing and foreign rows are indistinguishable
(FR-019).

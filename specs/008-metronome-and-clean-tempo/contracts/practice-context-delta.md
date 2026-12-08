# Contract: `GuitarRitual.Practice` and `Exercises` context delta (008)

Extends [006 practice-context.md](../../006-daily-session/contracts/practice-context.md). Every
function takes a `%Scope{}` first, touches only that user's rows and uses `log: false`.

## `GuitarRitual.Practice`

### `record_fact(scope, raw)` (existing, new kinds)

`raw["kind"] in ["tempo_logged", "tempo_deleted"]` → `Fact.decode/1` returns
`%{kind: :tempo_logged | :tempo_deleted, date, weekday, plan_id, entry: %{id, exercise_id, exercise_name, bpm, logged_at}}`
or `{:invalid, :entry}`. Then:

- `exercise_id` is kept only if `Exercises` reports it as the scope's (single `exists?` query
  scoped by `user_id`); otherwise `nil` (R-04).
- `:tempo_logged` → `insert_all(TempoEntry, [row], on_conflict: :nothing, conflict_target: :id)`;
  `{1, _}` → `{:ok, :applied}`, `{0, _}` → `{:ok, :duplicate}`.
- `:tempo_deleted` → `insert_all` with `deleted_at: now` and
  `on_conflict: from(t in TempoEntry, where: t.user_id == ^user_id and is_nil(t.deleted_at), update: [set: [deleted_at: ^now, updated_at: ^now]])`,
  `conflict_target: :id`; `{1, _}` and `{0, _}` → `{:ok, :applied}` (unknown, own and foreign ids
  answer alike, FR-022).

Returns `{:ok, :applied | :duplicate} | {:invalid, :entry}`; DB errors raise (controller → 503).

### `open(scope, date, weekday)` / `open_day(scope, date, weekday)` (existing)

Result maps gain `tempo_entries: [map]` (protocol-delta § 1), computed by
`tempo_entries_for(scope, exercise_ids, date)`:

```elixir
from t in TempoEntry,
  left_join: e in Exercise, on: e.id == t.exercise_id,
  where: t.user_id == ^user_id and is_nil(t.deleted_at),
  where: t.exercise_id in ^exercise_ids or
         (t.logged_at >= ^window_start and t.logged_at < ^window_end),
  order_by: [asc: t.logged_at, asc: t.inserted_at],
  select: %{id: t.id, exercise_id: t.exercise_id, exercise_name: coalesce(e.name, t.exercise_name),
            bpm: t.bpm, logged_at: t.logged_at}
```

`window_start = date − 1 day 00:00Z`, `window_end = date + 2 days 00:00Z`. A rest day with no
chosen weekday still returns the window part (summary is not shown then, but the payload is cheap).

### `detach_exercise_entries(scope, exercise_id) :: :ok` (new)

`UPDATE practice_tempo_entries SET exercise_name = <exercise's current name>, updated_at = now
WHERE user_id = scope.user.id AND exercise_id = exercise_id`. Called inside the deletion
transaction before the exercise row goes; the FK then sets `exercise_id` to `NULL` (R-03).

### `list_tempo_entries(scope)` (new, used by test routes and tests)

All of the scope's rows including tombstones, ordered by `logged_at`.

## `GuitarRitual.Exercises`

### `delete_exercise(scope, id)` (changed)

Wrapped in `Repo.transaction/2`: look up the owned exercise (`FOR UPDATE`), call
`Practice.detach_exercise_entries/2`, delete it. Return values unchanged (`:ok` /
`{:error, :not_found}`), so `ExercisesLive` and the 003/005 behavior are untouched.

### `owned_exercise_ids(scope, ids) :: MapSet.t()` (new)

Ids from `ids` that belong to the scope (one query). Used by `record_fact/2`.

## `GuitarRitual.Plans`

### `day_blocks(scope, weekday)` (changed)

Each block map gains `start_bpm` and `target_bpm`. Nothing else changes.

## Errors and privacy

- No function returns or logs another user's rows; ownership tests cover read, log, delete,
  foreign exercise link and foreign entry delete (FR-022).
- Tempo entries are never part of publications (Principle IV): no gallery code exists yet, and the
  table is not referenced by any plan copy/export path.

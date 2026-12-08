# Contract: `GuitarRitual.Practice` context (and `Plans` additions)

Server API used by `PracticeLive` and `PracticeFactController`. Every function takes a
`%GuitarRitual.Accounts.Scope{}` first and only touches that user's rows; foreign, missing and
malformed ids are indistinguishable (FR-019). No function logs payloads (`log: false`, R-16).
Data shapes: [data-model.md](../data-model.md).

## `GuitarRitual.Plans` (additions, read-only)

| Function | Returns |
|---|---|
| `day_blocks(scope, weekday)` | `nil` without a plan; else `%{plan_id, blocks: [block]}` with blocks of `weekday` ordered by `position`, each `%{id, position, duration_minutes, notes, tools, exercise_name, category, instructions}` (current exercise data, FR-013) |
| `day_counts(scope)` | `%{1..7 => non_neg_integer}` (all zeros without a plan) |

## `GuitarRitual.Practice`

### `open(scope, date, weekday) :: {:ok, opening} | :no_plan | {:invalid, :date}`

`date` must be a `Date` within `[utc_today − 1, utc_today + 1]` (R-03); `weekday` 1–7 (today's
weekday in the user's zone, computed by the client).

```elixir
%{
  plan_id: uuid,
  today_weekday: 1..7,
  rest_day: boolean,                  # today's weekday has no blocks
  day_counts: %{1..7 => n},
  practiced_weekday: 1..7 | nil,      # today's; on a rest day the most recently saved other weekday for `date`, else nil
  blocks: [block],                    # blocks of practiced_weekday ([] when nil)
  state: day_state_view | nil         # server state for (date, practiced_weekday)
}
# day_state_view = %{focus_block_id, blocks: %{id => %{remaining_ms, completed}},
#                    counted_block_ids: [uuid], saved_at: iso8601}
```

### `open_day(scope, date, weekday) :: {:ok, %{plan_id, practiced_weekday, blocks, state}} | :no_plan | {:invalid, field} | {:empty, weekday}`

Rest-day choice (FR-014/FR-024). `{:empty, weekday}` when that day has no blocks.

### `record_fact(scope, fact) :: {:ok, :applied | :duplicate} | {:invalid, field}`

`fact` is the decoded JSON map of [practice-protocol.md § 2](./practice-protocol.md). Behaviour
by `kind` (R-09):

| kind | Effect (one transaction) |
|---|---|
| `day_state` | upsert `(user, date, weekday)`; replace `blocks`, `focus_block_id`, `saved_at` only if incoming `saved_at` ≥ stored; returns `:applied` either way (an older snapshot is acknowledged, not an error) |
| `block_completed` | as `day_state` with its `state` |
| `block_restarted` | as `day_state`, then `counted_block_ids := counted_block_ids − [block_id]` (unconditional) |
| `session_completed` | upsert + `SELECT … FOR UPDATE` the row; `new = blocks − counted_block_ids`; empty → `:duplicate`; else insert `practice_sessions` (`id = session_id`, `ON CONFLICT DO NOTHING`; conflict → `:duplicate`) with `block_count = length(new)`, `minutes = Σ duration_minutes(new)`, `date`, `weekday`, `plan_id`; `counted_block_ids ∪= new`; `:applied` |

`plan_id` not equal to the scope's plan → stored as `NULL` (never another user's id). Validation
failures return `{:invalid, field}` with `field` in `:kind | :date | :weekday | :state | :block_id |
:session_id | :blocks`. Database failures raise (`DBConnection.ConnectionError`/`Postgrex.Error`)
so the controller answers `503`. Calls `FaultInjection.maybe_fail!(:practice_fact)` first (R-18).

### `list_sessions(scope, date) :: [CompletedSession.t()]`

Completed sessions of `date`, oldest first (used by tests and by the summary of future features).

### `day_totals(scope, date) :: %{sessions: n, minutes: m}`

Sum over `list_sessions/2` (FR-014 "minutes add up").

## `GuitarRitual.Practice.Workers.PruneDayStates` (Oban)

Cron `45 3 * * *`, queue `default`, `max_attempts: 3`. Deletes `practice_day_states` with
`date < Date.utc_today() − 3`. Never touches `practice_sessions`.

## Guarantees verified by tests

- Two `session_completed` facts with different ids for the same uncounted blocks (two tabs) → one
  record; the second returns `:duplicate`.
- Same fact twice → one record.
- Finish 60 min (record 1) → `block_restarted` of a 5-min block → `session_completed` of that
  block → record 2 `{1, 5}`, record 1 unchanged; `day_totals` = `%{sessions: 2, minutes: 65}`.
- `day_state` with older `saved_at` never overwrites a newer one; never changes `counted_block_ids`.
- Session date stored is the fact's `date`, independent of `weekday` and of server time (midnight).
- User A's facts never read or change user B's rows; B's `plan_id` sent by A is stored as `NULL`.

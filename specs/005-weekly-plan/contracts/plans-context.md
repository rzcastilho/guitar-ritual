# Contract: `GuitarRitual.Plans` context

Every public function takes the 002 `%Scope{}` first and touches only that user's rows. Missing,
malformed and foreign ids are indistinguishable (`nil`, `{:error, :not_found}` or `:gone`). All Repo
calls use `log: false`; nothing logs notes, names or change payloads.

## Reading

| Function | Returns |
|---|---|
| `get_plan(scope)` | `%Plan{}` or `nil` (the user's single plan) |
| `snapshot(scope)` | `nil` or `%{plan_id, name, blocks: [%{id, day, position, exercise_id, exercise_name, category, duration_minutes, start_bpm, target_bpm, tools, notes}]}` ordered by `day, position`; exercise name/category joined at read time |
| `totals(snapshot)` | `%{week_minutes, study_days, days: %{1..7 => minutes}, over_limit: [day]}` — oracle for tests (R-15) |
| `count_blocks_using_exercise(scope, exercise_id)` | non-negative integer (0 for foreign/missing ids) |

## Writing

| Function | Behaviour |
|---|---|
| `create_plan(scope)` | Inserts the plan (name = `gettext("plan.default_name")`, origin `:own`) with `ON CONFLICT (user_id) DO NOTHING`, returns `{:ok, plan}` — the existing one on repeat (FR-001) |
| `apply_change(scope, change)` | One transaction: lock plan `FOR UPDATE` → ledger insert → op. Returns one of the results below. Calls `FaultInjection.maybe_fail!(:plan_change)` first (no-op outside test builds) |

`change` is a map with string keys as received from the client (validated here, never trusted):

| `op` | Arguments | Effect |
|---|---|---|
| `add` | `block_id`, `exercise_id`, `day` | Insert at end of `day`, values seeded from the exercise |
| `duplicate` | `block_id` (source), `new_block_id` | Insert copy (exercise, duration, tempos, notes, tools) at source position + 1; later blocks shift |
| `update` | `block_id`, `field` ∈ `duration_minutes`/`start_bpm`/`target_bpm`/`notes`, `value` | Last write wins for that field |
| `set_tool` | `block_id`, `tool` (= `"metronome"` only), `on` boolean | Adds/removes the tool |
| `move` | `block_id`, `direction` ∈ `up`/`down`/`prev_day`/`next_day` | Swap with neighbour in the stored order, or append at end of adjacent day |
| `remove` | `block_id` | Delete and renumber the day |

**Results**

| Result | When | Client reaction |
|---|---|---|
| `{:ok, payload}` | applied, or the change id was already in the ledger (`payload.duplicate: true`) | clear marker; for `add`/`duplicate` payload holds the canonical block |
| `{:invalid, %{field => message_key}}` | changeset/validation error, unknown op/field/tool, malformed ids or values | revert field to last valid value, show message; never resent |
| `{:full, day}` | add/duplicate/move into a day with 30 blocks | revert, show "day is full" |
| `{:unavailable, direction}` | `move` impossible in the stored order (first/last, Monday prev, Sunday next) | revert to stored order on next snapshot, announce |
| `:gone` | block, source block or exercise missing/foreign, or no plan | remove the item locally, notice "removed elsewhere"; never resent |
| raises `DBConnection.ConnectionError` / `Postgrex.Error` | database failure | `PlanLive` rescues → `retry` |

Invariants after any result: positions per day are contiguous `0..n-1`; no day exceeds 30 blocks;
a block's exercise belongs to the plan's user; an id in the ledger is applied exactly once.

## Workers

`GuitarRitual.Plans.Workers.PruneChanges` (Oban, queue `default`, cron `30 3 * * *` in
`config/config.exs` only): deletes `plan_changes` older than 7 days; returns `:ok`.

## Changes to existing modules

- `GuitarRitual.Exercises.FaultInjection`: `fail_next_save!/0`/`maybe_fail!/0` keep their behaviour
  (key `:exercise_save`); new arities `fail_next!(key)`/`maybe_fail!(key)`.
- `GuitarRitual.Exercises.delete_exercise/2`: unchanged code; blocks disappear by FK cascade.

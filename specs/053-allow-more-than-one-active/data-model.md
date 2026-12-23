# Data Model: Allow More Than One Active Plan

Phase 1 of [plan.md](./plan.md). Only the changes are listed; tables not named here are unchanged.
Decisions are justified in [research.md](./research.md) (R-xx).

## Migration `allow_multiple_active_plans` (one file, `mix ecto.gen.migration allow_multiple_active_plans`)

`up`:

1. `drop index(:plans, [:user_id], name: :plans_user_id_active_index)` (the partial **unique**
   index created by `20261209181257_support_multiple_plans.exs:15`).
2. `create index(:plans, [:user_id], where: "active", name: :plans_user_id_active_index)` — same
   name, no longer unique, kept for the active-set lookups.
3. `plan_changes_action_valid`: drop and recreate with the current action list (latest definition in
   `20261212125053_add_publication_status.exs:38`) plus `'deactivate'`.
4. `practice_sessions_block_count_range`: drop, recreate as `block_count BETWEEN 1 AND 90`.
5. `practice_sessions_minutes_range`: drop, recreate as `minutes BETWEEN 5 AND 10800`.

No backfill: existing users keep their one active plan (FR-009, SC-007).

`down` (guarded, as in `20261209181257`): raise if any user has more than one active plan, any
`plan_changes` row has action `'deactivate'`, or any `practice_sessions` row has
`block_count > 30` or `minutes > 3600`; otherwise restore the unique index and the old checks.

## Plan (`plans`, `Fretmonk.Plans.Plan`)

| Field | Change |
|---|---|
| `active :boolean` | Unchanged column. Meaning: member of the user's **active set**. Up to 3 rows per user may be `true`. |

Rules (enforced in `Fretmonk.Plans`, under the `Ledger` user-row lock, R-01):

- `count(active) per user ≤ 3` (`@max_active_plans 3` in `lib/fretmonk/plans.ex`).
- Created from scratch: `active = not exists(active plan of user)` (unchanged).
- Duplicate, gallery copy, community copy: `active = false` (unchanged).
- Delete: no other plan changes; `was_active` and the remaining active count are returned so the UI
  can pick its note.
- Moduledoc of `Plan` drops "at most one is active".

State transitions of one plan:

```text
inactive --activate (active count < 3)--> active
inactive --activate (active count = 3)--> inactive   {:limit, :active_plans}, not recorded
active   --activate-->                    active     no-op success (even at 3)
active   --deactivate-->                  inactive
inactive --deactivate-->                  inactive   no-op success
any      --delete-->                      (gone)     others unchanged
```

## Active set (derived, no table)

`Plans.list_active_plans(scope)` → `[%Plan{}]`, at most 3, sorted by plan order
`{NameKey.normalize(name), inserted_at, id}` (R-03). Source of: the combined session, day counts,
the default selected plan (`default_plan/1` = first active, else most recently updated), the
header's "Practice today" text and Progress targets. `get_active_plan/1` is removed (it uses
`Repo.one` and would raise).

## Plan change ledger (`plan_changes`, `Fretmonk.Plans.Change`)

| Field | Change |
|---|---|
| `action` | New allowed value `"deactivate"`; result stored `%{plan_id: id}` like `"activate"`. |

A refused activation (`{:limit, :active_plans}`) rolls back its ledger row (FR-024a); `:gone`
behaves as today.

## Combined session (device + load reply, no table)

| Field | Type | Notes |
|---|---|---|
| `plan_id` | uuid \| null | the single contributing plan, `null` when 2+ plans contribute (unchanged shape for 1 plan) |
| `plans` | `[{id, name}]` | **new**; contributing plans in plan order; group headings |
| `blocks[]` | `ServerBlock` | each **gains `plan_id`**; ordered by group, then `position`; at most 90 |

Block identity stays `plan_blocks.id` (UUID, unique across plans), so entries never collide
(FR-012). Rest day ⇔ `blocks == []` across all active plans. `day_counts[weekday]` = sum over the
active plans.

## Day state (`practice_day_states`, `Fretmonk.Practice.DayState`)

No column change. Behavior changes:

| Aspect | Before | After |
|---|---|---|
| Save (`day_state`, `block_completed`, `block_restarted`) | `blocks` replaced | `blocks = stored || sent` (per-block merge), still only when `saved_at` is not older (R-05) |
| Snapshot size sent by device | ≤ 60 entries | ≤ 90 entries (`Fact.@max_state_blocks`) |
| Stored size | ≤ 60 | unbounded by a check; bounded in practice by the user's blocks for the weekday |
| `plan_id` | the session's plan | the single contributing plan or `NULL` (cosmetic; nilified on plan delete as today) |
| `counted_block_ids` | union of completed sessions' blocks | unchanged |

Restarting a block is the only way to reset its entry.

## Completed session (`practice_sessions`, `Fretmonk.Practice.CompletedSession`)

| Field | Before | After |
|---|---|---|
| `block_count` | 1..30 (SQL), ≤ 30 (`Fact.@max_session_blocks`) | 1..90 both |
| `minutes` | 5..3600 (SQL) | 5..10800 (SQL); per block `5..120//5` unchanged |
| `plan_id` | the session's plan if owned | the plan shared by all counted blocks if owned, else `NULL` (R-07) |

One row per `session_completed` fact (id = device `session_id`), so a combined session is one
history entry (FR-018, SC-006).

## Device mirror (the device's existing IndexedDB database, version 1, `day_states` store)

Key and record shape unchanged (`owner|date|weekday`, `DayStateRecord`). Restore lays the newer of
mirror/server entries over the older per block instead of choosing one wholesale (R-05). No version
bump (R-13).

## Exercise target (derived, `Fretmonk.Progress.plan_targets/2`)

For each exercise in any active plan: the `target_bpm` of the block with the greatest
`{day, position}`; ties across plans go to the plan first in plan order (R-08). No active plan → no
targets (unchanged).

## Data export (`Fretmonk.DataExport`)

Unchanged shape: `"active": boolean` per plan; with N active plans exactly N are `true` (SC-009).

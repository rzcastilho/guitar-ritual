# Data Model: Switch Between Active Plans and Choose Their Order

Phase 1 of [plan.md](./plan.md). Decisions in [research.md](./research.md) R-01 to R-04.

## Changes

### `plans` (existing table, `Fretmonk.Plans.Plan`)

| Field | Type | Null | Rule |
|---|---|---|---|
| `order_position` | `integer` | yes | `NULL` when `active = false` or when the owner has no custom order. When the owner's `custom_plan_order = true`, every active plan has a value `>= 1`. Gaps are allowed; only relative order counts. Never cast from user input. |

Check constraint `plans_order_position_inactive_null`: `active OR order_position IS NULL`.
Check constraint `plans_order_position_positive`: `order_position IS NULL OR order_position >= 1`.

### `users` (existing table, `Fretmonk.Accounts.User`)

| Field | Type | Null | Rule |
|---|---|---|---|
| `custom_plan_order` | `boolean` | no, default `false` | Set to `true` by the first successful move (FR-006a); never set back by this feature (no reset action). Never cast from user input. |

### `plan_changes` (existing ledger)

Check constraint `plan_changes_action_valid` gains `'move'`. Stored `result` for a move:
`%{"plan_id" => id, "order" => [plan_id, ...]}`.

### Migration

One migration `add_plan_order` (generated with `mix ecto.gen.migration add_plan_order`):
adds the two columns with defaults (`NULL`, `false`), the two plan check constraints, and
re-creates `plan_changes_action_valid` with `'move'`. Existing rows need no backfill: every user
starts with `custom_plan_order = false`, so order stays by name (FR-017, SC-007). `down` drops
the columns and restores the previous action list.

## Entity: Active plan order (derived)

For user U: `active_order(U)` is the list of U's active plans sorted by

- `plan_order_key(plan)` (accent- and case-free name, `inserted_at`, `id`) when
  `U.custom_plan_order = false`;
- `{order_position, plan_order_key(plan)}` when `U.custom_plan_order = true`.

`plan_ranks(U)` maps each active plan id to its 1-based index in `active_order(U)`.

**Invariant (FR-016)**: `active_order(U)` contains each active plan of U exactly once and no other
plan. Holds after every committed transaction because every write that changes `active` or
`order_position` runs under the per-user row lock (`Plans.Ledger`).

## State transitions

| Event | `custom_plan_order = false` | `custom_plan_order = true` |
|---|---|---|
| Move up/down of active plan P | Write positions `1..n` of name order with the swap applied; set flag `true` | Swap P's position with its neighbour's in `active_order` |
| Move at an edge, or P inactive | Refused (`{:stale, :edge}` / `{:stale, :inactive}`), nothing written | Same |
| Activate P (incl. gallery/community copy "Activate", first plan auto-active on create) | `active = true`, position stays `NULL` | `active = true`, `order_position = max(active positions, 0) + 1` |
| Deactivate P | `active = false` | `active = false`, `order_position = NULL` |
| Rename P | Name order changes (as today) | No change |
| Delete P | Row removed | Row removed; others keep relative order |

## Consumers of `active_order` / `plan_ranks`

| Consumer | Use |
|---|---|
| `Plans.list_active_plans/1` | returns `active_order` |
| `Plans.default_plan/1` | first of `active_order`, else most recently changed plan (053 FR-022) |
| `Plans.list_plans/1`, `Plans.list_plan_rows/1` | active plans in `active_order`, then inactive by `plan_order_key` |
| `Plans.active_day_blocks/2` | groups sorted by rank; blocks by `position` |
| `Progress.plan_targets/2` | tie on day and position goes to the lower rank |
| `DataExport` plans | `"order_position"`: rank or `null` |
| `PlanLive` switcher | `list_active_plans/1` |

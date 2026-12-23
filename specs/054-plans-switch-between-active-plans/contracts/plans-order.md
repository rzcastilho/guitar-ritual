# Contract: `Fretmonk.Plans` plan order

Context functions added or changed by this feature. Every function takes a `%Scope{}` first and
touches only that user's rows (Principle II). Decisions in [../research.md](../research.md) R-01
to R-04; data in [../data-model.md](../data-model.md).

## New

### `move_plan(scope, request_id, plan_id, direction)`

- `direction`: `"up"` or `"down"` (any other value: `{:invalid, %{direction: "plans.error.move_invalid"}}`).
- Runs in `Plans.Ledger.run/5`, action `"move"`, under the per-user row lock; at most once per
  `request_id`.
- Without a custom order: takes the name order of the active plans, applies the one-step move,
  writes positions `1..n`, sets `users.custom_plan_order = true` (FR-006a).
- With a custom order: swaps the plan with its neighbour in the effective order.

| Return | When |
|---|---|
| `{:ok, %{order: [plan_id], plan_id: id, position: 1..3, count: 2..3, duplicate: false}}` | moved |
| `{:ok, %{..., duplicate: true}}` | repeated `request_id`; returns the current order, moves nothing |
| `{:stale, :inactive}` | the plan is not active (deactivated in another tab) |
| `{:stale, :edge}` | already first (`"up"`) or last (`"down"`), or fewer than 2 active plans |
| `:gone` | malformed, missing or foreign `plan_id` |
| `{:invalid, %{request_id: key}}` | malformed `request_id` |

Refusals write nothing and do not record the request (same as `{:limit, _}` in `activate_plan/3`).

### `plan_ranks(scope) :: %{plan_id => pos_integer}`

Effective 1-based position of each active plan. Empty map without active plans.

### `custom_plan_order?(scope) :: boolean`

## Changed (same signatures and returns)

| Function | Change |
|---|---|
| `list_active_plans/1` | effective order instead of name order |
| `default_plan/1` | unchanged rule, now over the effective order |
| `list_plans/1`, `list_plan_rows/1` | active first in effective order, inactive by name |
| `active_day_blocks/2` | groups in effective order |
| `activate_plan/3`, `create_plan/3` | with a custom order, a newly active plan gets the last position |
| `deactivate_plan/3` | clears the plan's position |
| `Fretmonk.Progress` targets | tie-break by `plan_ranks/1` |
| `Fretmonk.DataExport` plans | each plan gains `"order_position"`: `1..3` or `null` |

## Data export entry (FR-019)

```json
{"id": "…", "name": "Repertoire", "active": true, "order_position": 1, "origin_kind": "own", "…": "…"}
{"id": "…", "name": "Old", "active": false, "order_position": null, "…": "…"}
```

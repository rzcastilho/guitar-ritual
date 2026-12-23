# Contract: Plan activation (context API and LiveView events)

Server-side contract of `Fretmonk.Plans` and the screens that call it. Covers FR-001–FR-009,
FR-022, FR-024a. See [data-model.md](../data-model.md) for the state transitions.

## `Fretmonk.Plans`

```elixir
@max_active_plans 3

@spec activate_plan(Scope.t(), request_id :: String.t(), plan_id :: String.t()) ::
        {:ok, %{plan: Plan.t(), duplicate: boolean}}
        | {:limit, :active_plans}
        | {:invalid, map}
        | :gone

@spec deactivate_plan(Scope.t(), request_id :: String.t(), plan_id :: String.t()) ::
        {:ok, %{plan: Plan.t(), duplicate: boolean}}
        | {:invalid, map}
        | :gone

@spec list_active_plans(Scope.t()) :: [Plan.t()]          # ≤ 3, plan order
@spec active_count(Scope.t()) :: 0..3
@spec active_day_blocks(Scope.t(), 1..7) :: [%{plan_id: binary, plan_name: String.t(), blocks: [map]}]
@spec day_counts(Scope.t()) :: %{1..7 => non_neg_integer}  # summed over active plans
@spec default_plan(Scope.t()) :: Plan.t() | nil            # first active in plan order, else latest updated
@spec delete_plan(Scope.t(), String.t(), String.t()) ::
        {:ok, %{plan_id: binary, was_active: boolean, active_left: 0..3, duplicate: boolean}} | :gone
```

Removed: `get_active_plan/1`, `day_blocks/2` (single-plan).

Behavior:

| Call | Precondition | Result | Ledger row |
|---|---|---|---|
| `activate_plan` | plan inactive, active count < 3 | `{:ok, …}`, plan active, others unchanged | recorded (`activate`) |
| `activate_plan` | plan inactive, active count = 3 | `{:limit, :active_plans}`, nothing changes | **not** recorded (rollback) |
| `activate_plan` | plan already active (any count) | `{:ok, …}`, no change, `updated_at` untouched | recorded |
| `deactivate_plan` | plan active | `{:ok, …}`, plan inactive, others unchanged | recorded (`deactivate`) |
| `deactivate_plan` | plan inactive | `{:ok, …}`, no change | recorded |
| either | plan missing / foreign / malformed id | `:gone` | not recorded |
| either | request id already used for the same action by this user | replay `{:ok, %{…, duplicate: true}}` | unchanged |
| either | request id used for another action or user | `:gone` | unchanged |

Concurrency: both run inside `Ledger.run/5`, which locks the user row first; the active count is
read after the lock, so concurrent activations from several tabs never exceed 3 (SC-004).

`create_plan/3`, `duplicate_plan/3`, `copy_ready_plan/4`, `copy_publication/4`: unchanged
contracts; they never change another plan's `active`.

## LiveView events

### `/plans` (`FretmonkWeb.PlansLive`)

| Event | Params | Success | `{:limit, _}` | `:gone` |
|---|---|---|---|---|
| `activate_plan` | `plan_id`, `request_id` | status "Plan activated.", list refreshed, new request id | error notice `plans.error.active_limit` (count 3), list unchanged | not-found notice, list refreshed (as today) |
| `deactivate_plan` (new) | `plan_id`, `request_id` | status "Plan deactivated.", list refreshed | — | as above |

Row controls (DOM ids for tests):

- `#plans-active-tag-<id>`: text tag "Active" on every active row (unchanged id).
- `#plans-activate-<id>`: on inactive rows; text "Activate", `aria-label` "Activate “<name>”".
- `#plans-deactivate-<id>` (new): on active rows; text "Deactivate", `aria-label` "Deactivate “<name>”".
- Delete note: `plan.delete.only_active_note` when `active_left` would be 0, `plan.delete.other_active_note` when other plans stay active, none on inactive rows.
- The "no plan is active" notice after a delete shows only when the deleted plan was the last active one.

### `/plan/:id` (`FretmonkWeb.PlanLive`, `plan_components.ex` header)

- State text `#plan-active-state`: "Active" / "Inactive" (catalog), always present.
- `#plan-activate` / `#plan-deactivate` (new): same events and outcomes as on `/plans`.
- `#practice-today` → `/practice`; text by active set (see [ui-text.md](./ui-text.md)).
- Default plan on `/plan`: `default_plan/1`.

### Gallery and community copy (`FretmonkWeb.GalleryPlanLive`)

- `#gallery-copy-question` dialog after a copy: title "Activate “%{name}”?", buttons
  `#gallery-copy-yes` ("Activate", event `activate_copy`) and "Not now".
- `activate_copy` → `Plans.activate_plan/3`:
  - `{:ok, _}` → navigate to `/practice` (as today);
  - `{:limit, :active_plans}` → close the dialog, error notice `plans.error.active_limit`, stay on
    the page; the copy stays saved and inactive.

## Test support (`FretmonkWeb.TestSupportController`, test env only)

`insert_seed_plan` with `active: true` no longer deactivates other plans; it returns 422 when the
user already has 3 active plans. Seeding of up to 30 blocks per day per plan is unchanged and is
used three times for the 3 × 30 scenario.

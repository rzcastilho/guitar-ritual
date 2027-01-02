# Contract: server contexts (internal API)

All functions take the owner from the `Scope` (or a user id inside a transaction), never from input.
Writes read the tier with `Entitlements.for_user_id/1` inside the transaction that counts, under
`SELECT 1 FROM users WHERE id = $1 FOR UPDATE` (FR-021, FR-022). Screens use
`Entitlements.for_scope/1`.

## `Fretmonk.Entitlements` (one addition)

| Function | Returns | Rule |
|---|---|---|
| `growth_allowed?(stored_count, new_count, limit)` | `boolean()` | `true` if `limit == :unlimited`, or `new_count <= limit`, or `new_count <= stored_count` |

No new number; no other module gains a tier value (057 R-11 single-source test still applies and is
extended to the new modules and `assets/js/practice/`).

## `Fretmonk.Exercises`

| Function | Change | Returns |
|---|---|---|
| `count_own_exercises(scope_or_user_id)` | new: `user_id = ^id and is_nil(source_key)` | `non_neg_integer()` |
| `create_exercise(scope, attrs, opts)` | wrapped in a transaction with the user-row lock; refuses at the limit before insert (every route: new, customize team template; any future duplicate) | `{:ok, exercise}` \| `{:error, changeset}` \| `{:limit, :exercises, %{limit: n, count: c}}` |
| `editable_exercise_ids(scope)` | new; `MapSet` of ids or `:all` | `:all \| MapSet.t()` |
| `read_only?(scope_or_user_id, exercise)` | new; `false` for copied exercises and when `:all` | `boolean()` |
| `update_exercise(scope, id, version, attrs)` | refuses a read-only exercise before applying (inside the lock) | adds `{:read_only, :exercise, %{limit: n}}` |
| `delete_exercise/2` | unchanged; never refused | as today |

`Exercise.changeset/3`: the `validate_max_length` calls for `:clips`, `:audio_items` and
`:tablatures` become the growth rule with the stored count from `changeset.data` (0 for a new
exercise). Error keys unchanged (`clip.error.limit`, `audio.error.limit`, `tablature.error.limit`,
binding `count:`).

## `Fretmonk.Templates`

The "refresh own version from the team template" update (`templates.ex:281`) goes through the same
read-only check and returns `{:read_only, :exercise, %{limit: n}}`.

## `Fretmonk.Plans`

| Function | Change | Returns |
|---|---|---|
| `list_active_plans(scope)` | returns the **effective** active plans (stored-active in practice order, cut to the tier limit) | `[Plan.t()]` |
| `active_count(scope)`, `plan_ranks(scope)` | derive from `list_active_plans/1` | as today |
| `effectively_active?(scope, plan)` | new | `boolean()` |
| `activate_plan/3`, `deactivate_plan/3` | count and decide on the effective set; on Free with hidden stored-active plans, first store the activation as seen (data-model, transitions) | as today, `{:limit, :active_plans}` unchanged |
| `create_plan/3`, `duplicate_plan/3`, `copy_ready_plan/4`, `copy_publication/4` | unchanged rule; `{:limit, max}` gains the count: `{:limit, %{limit: n, count: c}}` | all or nothing (one transaction, as today) |
| `editable_plan_ids(scope)` | new | `:all \| MapSet.t()` |
| `read_only?(scope_or_user_id, plan)` | new | `boolean()` |
| `rename_plan/4`, block ops via `apply_change`/`dispatch/2` | refuse a read-only plan before running the op; not recorded in the ledger (as other refusals) | adds `{:read_only, :plan, %{limit: n}}` |
| `move_plan/4`, `delete_plan/3` | unchanged; never refused for read-only | as today |

Every reader of `plans.active` outside `Plans` (plan components, plans list notes,
`Progress` query at `progress.ex:427`, practice today, kept week payload) uses
`list_active_plans/1` / `effectively_active?/2`. `DataExport` keeps the stored `active` value.

## `Fretmonk.Publications`

Unchanged: publish/withdraw are not edits and are allowed on read-only plans.

## `Fretmonk.Progress`

| Function | Change |
|---|---|
| `history_floor(scope, base)` | new: `nil` or `Date.t()` (base Monday minus `7 * (limit - 1)` days) |
| `normalize_week/3` → `normalize_week/4` | takes the floor; returns `{monday, canonical?, :visible \| :beyond_limit}` |
| `week_summary/2` | never called for a `:beyond_limit` week |
| `streak/2`, `exercise_rows/1`, this week's totals | unchanged (all history) |

## Result shapes the LiveViews handle

| Result | Shown as |
|---|---|
| `{:limit, :exercises, %{limit, count}}` | `limit_notice kind=:exercises` next to the Save button; form kept |
| `{:limit, %{limit, count}}` (plans) | `kind=:plans` next to the create / duplicate / copy action |
| `{:limit, :active_plans}` | `kind=:active_plans` next to Activate |
| changeset error `clip.error.limit` / `tablature.error.limit` | `kind=:clips` / `:tablatures` in the material section |
| `{:read_only, :plan \| :exercise, %{limit}}` | `kind=:read_only_plan` / `:read_only_exercise` at the top of the item |

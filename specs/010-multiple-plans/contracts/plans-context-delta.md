# Contract: `Plans` and `Practice` context delta

Extends `specs/005-weekly-plan/contracts/plans-context.md` and
`specs/006-daily-session/contracts/practice-context.md`. Every function takes `%Scope{}` first,
touches only that user's rows, and treats missing, malformed and foreign ids alike. Every Repo
call keeps `log: false` (names and notes are never logged).

## `GuitarRitual.Plans` — reads

| Function | Returns | Notes |
|---|---|---|
| `list_plans(scope)` | `[%{id, name, active, inserted_at, updated_at}]` | ordered: active first, then `NameKey.normalize(name)`, `inserted_at`, `id` (R-11); one query |
| `get_plan(scope, id)` | `%Plan{} \| nil` | **signature change**: 005's `get_plan(scope)` (single plan) is removed; `nil` for malformed/missing/foreign |
| `get_active_plan(scope)` | `%Plan{} \| nil` | |
| `default_plan(scope)` | `%Plan{} \| nil` | active plan, else most recently changed (`updated_at DESC, inserted_at DESC, id`) |
| `owns_plan?(scope, id)` | `boolean` | used by `Practice` for facts (FR-012b) |
| `practice_status(scope)` | `:active \| :no_active \| :no_plans` | for `PracticeLive` and the Plan screen notice |
| `snapshot(scope, plan_id)` | `%{plan_id, name, active, blocks} \| nil` | **signature change**: snapshot of one given plan (005 read the single plan) |
| `day_blocks(scope, weekday)` | `%{plan_id, blocks} \| nil` | now reads the **active** plan; `nil` when none (R-07) |
| `day_counts(scope)` | `%{1..7 => n}` | now of the **active** plan; zeros when none |
| `count_blocks_using_exercise(scope, exercise_id)` | `integer` | unchanged — already across all the user's plans (R-15) |
| `max_plans()` | `100` | FR-006a |
| `max_name_length()` | `100` | FR-006 |

## `GuitarRitual.Plans` — plan-management writes

All run in one transaction: lock `users` row `FOR UPDATE` → record `request_id` in
`plan_changes` (`action`, `result`) → act (R-02, R-03). A request id already recorded for this user
with the same action returns the stored outcome with `duplicate: true` and changes nothing. A
request id recorded for another user, or for another action, returns `:gone`. Malformed request
ids return `{:invalid, %{request_id: "plan.error.change_invalid"}}`. Database failures raise
(the LiveView rescues and shows `plan.error.action_failed`).

| Function | Success | Refusals |
|---|---|---|
| `create_plan(scope, request_id, name_or_default)` (`name` binary or `:default` → catalog `plan.default_name`) | `{:ok, %{plan: %Plan{}, activated: boolean, duplicate: boolean}}` — `active: true` only when the user had no active plan | `{:invalid, %{name: key}}`, `{:limit, 100}` |
| `rename_plan(scope, request_id, plan_id, name)` | `{:ok, %{plan: %Plan{}}}` — blocks and `active` unchanged, `updated_at` touched | `{:invalid, %{name: key}}`, `:gone` |
| `duplicate_plan(scope, request_id, plan_id)` | `{:ok, %{plan: %Plan{}}}` — copy `active: false`, `origin: :own`, all blocks copied (R-09) | `{:limit, 100}`, `:gone` |
| `delete_plan(scope, request_id, plan_id)` | `{:ok, %{plan_id: id, was_active: boolean}}` — no other plan activated | `:gone` |
| `activate_plan(scope, request_id, plan_id)` | `{:ok, %{plan: %Plan{}}}` — exactly this plan active afterwards; re-activating the active plan is `:ok` | `:gone` |

On a duplicate request whose first outcome created a plan that has since been deleted,
`create_plan`/`duplicate_plan` return `:gone` (the stored `result` points nowhere).

## `GuitarRitual.Plans` — block changes

| Function | Change |
|---|---|
| `apply_change(scope, change)` | the change map now **requires** `"plan_id"`; the plan is locked with `id = plan_id AND user_id = scope.user.id FOR UPDATE`. New return value `:plan_gone` when the plan is malformed, missing or foreign — returned before the ledger row is written. All 005 ops and replies otherwise unchanged. |

## `GuitarRitual.Practice` — delta

| Function | Change |
|---|---|
| `open(scope, date, weekday)` / `open_day/3` | unchanged signatures; build from the active plan through `Plans.day_blocks/2`; `:no_plan` when there is no active plan |
| `record_fact(scope, raw)` | `plan_id` kept when `Plans.owns_plan?(scope, plan_id)` (any own plan, active or not), else stored as `NULL`; never rejected for that reason |

## Removed

- `Plans.create_plan/1` (005 one-plan idempotent create) — replaced by `create_plan/3`.
- `Plans.get_plan/1` and the private `lock_plan/1` by user.
- `Plan.create_changeset/2`'s `unique_constraint(:user_id)`.

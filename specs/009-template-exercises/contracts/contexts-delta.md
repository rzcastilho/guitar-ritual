# Contract: Context API Delta

**Feature**: `009-template-exercises` | Decisions: research R-01, R-02, R-07 – R-10, R-14

All user-facing functions take `%Scope{}` first. "Visible template" = `user_id IS NULL AND listed`.
Missing, malformed, hidden and foreign ids are indistinguishable (`nil` / `{:error, :not_found}`).
All queries use `log: false`.

## `GuitarRitual.Exercises` (additions)

| Function | Returns | Notes |
|---|---|---|
| `list_library(scope, q: q, category: c)` | `[%Exercise{}]` with `clip_count` | own ∪ visible templates; filters and order of `list_exercises/2` (`name_key, inserted_at, id`); one query |
| `library_counts(scope)` | `%{own: n, templates: m}` | unfiltered; `M = own + templates` for "N of M" |
| `get_library_item(scope, id)` | `{:own, %Exercise{clips}}` \| `{:template, %Exercise{}}` \| `nil` | resolves `/exercises/:id` |
| `get_visible_template(scope, id)` | `%Exercise{}` \| `nil` | Customize prefill |
| `usable_exercise_ids(scope, ids)` | `MapSet` | owned ∪ visible templates (tempo-log linking, add-block) |
| `Exercise.origin(exercise)` | `:own` \| `:template` | derived from `team_key` |

Changed behavior:

| Function | Before | After |
|---|---|---|
| `update_exercise/4` | template id → `{:error, :not_found}` | template id → `{:error, :template}`; template unchanged |
| `delete_exercise/2` | template id → `{:error, :not_found}` | template id → `{:error, :template}`; template unchanged |

Unchanged (owner-only by design): `list_exercises/2`, `count_exercises/1`, `get_exercise/2`,
`create_exercise/2`, `owned_exercise_ids/2`, `duplicate_name?/3` (so the same-name warning compares
only with own exercises).

## `GuitarRitual.Templates` (new context)

| Function | Returns |
|---|---|
| `authenticate(token)` | `{:ok, %TeamIdentity{}}` \| `:error` (unknown, revoked, expired, malformed) |
| `apply_batch(%TeamIdentity{}, params)` | `{:ok, [%{key, status: :loaded \| :updated \| :unchanged}]}` \| `{:error, [%{key, index, field, code, message}]}` |
| `list_changes(key)` | `{:ok, [%TemplateChange{}]}` \| `{:error, :key_invalid}` |
| `grant_identity(label, days \\ 180)` | `{:ok, %TeamIdentity{}, token}` \| `{:error, changeset}` |
| `list_identities()` | `[%TeamIdentity{}]` |
| `revoke_identity(id)` | `:ok` \| `{:error, :not_found}` |
| `display_language()` | `"pt"` (the one shown language this wave) |

Invariants: `apply_batch/2` is all or nothing (validation before the transaction; writes and
records in one transaction); a record is written iff status is `:loaded` or `:updated`; the display
copy and `listed` are recomputed on every write (data-model § 1).

## `GuitarRitual.Plans` (changed)

- `apply_change/2` `add_block`: `fetch_exercise/2` accepts an exercise owned by the plan's user
  **or** a visible template; otherwise `plan.error` "not found" as today. The new block copies the
  template's default duration and tempos (existing code path).
- `snapshot/1`, `day_blocks/2`: unchanged queries; they already join name/category/instructions
  at read time. The block view adds `origin` (`"own"`/`"template"`) so the Plan board can label it.

## `GuitarRitual.Practice` (changed)

- `tempo_logged` fact: link `exercise_id` when it is in `Exercises.usable_exercise_ids/2`
  (previously `owned_exercise_ids/2`). Otherwise stored unlinked as in 008. Entry `user_id` is
  always the sender.
- `tempo_entries_for/3`, `list_tempo_entries/1`: unchanged (filtered by `user_id`; name via
  `coalesce(e.name, t.exercise_name)` shows the template's current Portuguese name).

## `GuitarRitual.Release` (additions)

`grant_team_identity(label, days \\ 180)`, `list_team_identities()`, `revoke_team_identity(id)` —
load the app, start the repo, delegate to `Templates`, print results.

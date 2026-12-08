# Contract: `GuitarRitual.Exercises` context API

Internal Elixir interface consumed by the LiveViews (and later by 005 plan, 009 templates). Every
function takes `%GuitarRitual.Accounts.Scope{}` first and touches only rows where
`user_id == scope.user.id` (FR-019). Ids that are missing, malformed or owned by another user are
indistinguishable: they all produce `nil` / `{:error, :not_found}`.

| Function | Returns | Notes |
|---|---|---|
| `new_exercise_defaults()` | `%{name: "", category: :technique, default_duration_minutes: 15, default_start_bpm: 60, default_target_bpm: 120, instructions: ""}` | R-15 |
| `list_exercises(scope, q: q, category: c)` | `[%Exercise{}]` | Ordered by `name_key, inserted_at, id`; `q` blank → all; `c` nil → all (R-04, R-08) |
| `count_exercises(scope)` | `non_neg_integer` | Total M |
| `get_exercise(scope, id)` | `%Exercise{} \| nil` | `id` may be any string; non-UUID → `nil` |
| `change_exercise(exercise, attrs \\ %{})` | `Ecto.Changeset.t()` | For forms |
| `create_exercise(scope, attrs)` | `{:ok, %Exercise{}, warnings} \| {:error, Ecto.Changeset.t()}` | `warnings` is `[] \| [:duplicate_name]` |
| `update_exercise(scope, id, expected_version, attrs)` | `{:ok, %Exercise{}, warnings} \| {:error, Ecto.Changeset.t()} \| {:error, :stale, %Exercise{}} \| {:error, :not_found}` | Optimistic lock (R-05); invalid attrs are reported before the version check |
| `delete_exercise(scope, id)` | `:ok \| {:error, :not_found}` | Hard delete; already-gone → `:not_found` |
| `duplicate_name?(scope, name, except_id)` | `boolean` | Same `name_key`, other row of the same user |

Failure behavior: database unavailability raises (`DBConnection.ConnectionError`/`Postgrex.Error`);
callers (the editor) rescue and present the "not saved" message (R-06). Each write is one SQL
statement, so nothing partial is stored.

Logging: none of these functions log names, instructions or search terms (contracts/observability.md).

## Test seams (compiled only when `config :guitar_ritual, :test_routes` is `true`)

- `GuitarRitual.Exercises.FaultInjection.fail_next_save!/0` — the next `create_exercise` /
  `update_exercise` raises `DBConnection.ConnectionError` once (R-06). In prod the module's
  `maybe_fail!/0` is a no-op compiled away.
- `POST /__test__/exercises/seed` (see [http-routes.md](./http-routes.md)) — bulk-inserts N
  exercises for the signed-in user (R-16).

# Contract: LiveView Events and Test Seams

Changes to the server ↔ client messages. Payloads are never logged (existing rule). Everything
not listed here is unchanged.

## 1. Exercise list (`GuitarRitualWeb.ExercisesLive`)

### Server → client: `exercises:loaded`

Pushed with `push_event/3` at the end of every **connected** `handle_params/3` and of
`retry_load`.

```json
{"status": "ok"}      // the stream was reset with the new rows
{"status": "failed"}  // the query raised DBConnection.ConnectionError / Postgrex.Error
```

On `failed` the server also assigns `load_failed?: true` and renders `#exercises-load-failed`
(contracts/ui-states.md § 2) in place of `#exercises`; the counts and filter form keep their last
values. On `ok`, `load_failed?: false`.

### Client → server: `retry_load`

`phx-click="retry_load"` on `#exercises-load-retry`, or `pushEvent("retry_load", {})` from the
`ExerciseList` hook after a client-side 10 s timeout. Re-runs the query for the current `q` /
`category` and replies with `exercises:loaded`.

## 2. Exercise editor (`GuitarRitualWeb.ExerciseEditorLive`)

### Server → client: `exercise:save_result`

Pushed by `attempt_save/3` for every save attempt (`save`, `overwrite`, `save_as_new`).

| `status` | When | Client effect |
|---|---|---|
| `saved` | `{:ok, exercise, warnings}` | indicator **Saved** (3 s) |
| `invalid` | changeset errors (`attempted?: true`) | indicator cleared; field errors + existing focus event |
| `stale` | lock-version conflict | indicator cleared; existing dialog |
| `deleted_elsewhere` | exercise gone | indicator cleared; existing notice |
| `failed` | `:failed` (DB error, `exercise.save_failed` log) | indicator **Not saved** + Try again; fields keep the submitted values |

The `@save_state == :failed` paragraph in `#exercise-alert` and the `@saved?` paragraph in
`#exercise-status` are removed; the duplicate-name warning stays in `#exercise-status`.

## 3. Plan (`GuitarRitualWeb.PlanLive`)

### `load` reply

Unchanged `ok` / `no_plan`, plus:

```json
{"status": "retry"}   // DBConnection.ConnectionError / Postgrex.Error rescued, or the load fault seam
```

The board treats `retry` and 10 s without a reply as a failed load.

### `change` reply

Unchanged (contracts of slice 005). Indicator mapping: research.md R-02.

## 4. Practice (`GuitarRitualWeb.PracticeLive`)

`load` / `load_day` replies unchanged (`retry` already exists). The `load` path additionally honors
the load fault seams (§ 6).

## 5. Practice facts (`POST /practice/facts`)

Unchanged. The client `Outbox` only emits extra observation events (contracts/client-modules.md
§ 4).

## 6. Test-only routes (compiled only with `config :guitar_ritual, :test_routes, true`)

| Method | Path | Params | Effect |
|---|---|---|---|
| `POST` | `/__test__/loads/fail-next` | `screen` ∈ `exercises`, `plan`, `practice` | arms `FaultInjection.fail_next!({:load, screen})`; the next load of that screen raises once |
| `POST` | `/__test__/loads/delay-next` | `screen`, `ms` (integer 0–15000) | the next load of that screen sleeps `ms` once before answering |

Both answer `204`; invalid `screen` or `ms` → `422`. Load call sites call
`FaultInjection.maybe_fail!({:load, screen})` and `FaultInjection.maybe_delay!({:load, screen})`,
which compile to no-ops when `:test_routes` is false (same pattern as the existing seams).

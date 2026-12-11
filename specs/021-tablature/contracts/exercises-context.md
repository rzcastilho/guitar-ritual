# Contract: `Fretmonk.Exercises`, `Fretmonk.Plans` and `Fretmonk.Gallery` changes

Server-side public behaviour that tests drive directly. The data shapes are in
[../data-model.md](../data-model.md).

## 1. `Exercises.create_exercise(scope, attrs)` and `Exercises.update_exercise(scope, id, version, attrs)`

`attrs` can now hold two more keys:

| Key | Value | When absent |
|---|---|---|
| `"tuning"` | `"standard"`, `"drop_d"` or `"half_step_down"` | Create uses `standard`. Update keeps the stored value. |
| `"tablature"` | A form string (editor-form.md § 1) or an equivalent map `%{"signature" => _, "measures" => _, "notes" => _}` | Create gives a blank 2 × 4/4 staff. Update keeps the stored tablature. |

Results:

- `{:ok, exercise, warnings}` means the stored tablature is normalized, with notes sorted by
  `(position, string)`, and `lock_version` has gone up.
- `{:error, changeset}` with `errors[:tablature] = {"tablature.error.invalid", _}` covers any
  invalid tablature value. `errors[:tuning] = {"tablature.error.tuning_invalid", _}` covers an
  unknown tuning. In both cases nothing at all is stored, including the other exercise fields.
- `{:error, :stale, latest}` is returned when another save, including a save that only changed
  the tablature, moved `lock_version`.
- `{:error, :not_found}` is returned for another user's exercise or a missing one. The message is
  the same as for any other exercise field (FR-017).
- `{:error, :template}` is returned when the id is a team template, as before.

## 2. `Exercises.get_exercise(scope, id)`

Unchanged signature. The struct now carries `tuning`, `tab_signature`, `tab_measures` and
`tab_notes`.

## 3. `Exercises.list_exercises/2` and `Exercises.list_library/2`

Each row also carries the virtual `has_tablature` boolean, computed in the same query as
`jsonb_array_length(tab_notes) > 0`.

## 4. `Exercises.Tablature`

The pure functions are listed in [../data-model.md](../data-model.md) § 3.

## 5. `Plans.day_blocks(scope, weekday)`

Every block map gains a `:tablature` key. The value is `nil` when the exercise has no notes,
otherwise the map in [practice-payload.md](./practice-payload.md). It is read in the existing
joined query, so there is no extra query. Only blocks of the scope's active plan are read, so the
existing owner check still covers this data.

## 6. `Plans.copy_ready_plan/4`, through `Gallery.fetch_for_copy/1`

- `fetch_for_copy/1` templates now also include `tuning`, `tab_signature`, `tab_measures` and
  `tab_notes`.
- Each copied exercise row gets those four values.

There are three cases to test:

- A template given notes and `drop_d` directly in the test produces a copy with the same four
  values. A later `update_exercise` on the copy leaves the template unchanged, and the reverse is
  also true.
- A template with default values produces a copy that has `standard`, `"4/4"`, `2` and `[]`.
- When the copy fails through the existing `FaultInjection` points, no exercise row is left
  behind, as before.

## 7. Logging

The tablature content never appears in logs. Exercise Repo calls already use `log: false`, and the
`"tablature"` param is added to `filter_parameters` in `config/config.exs`. The existing
exercise-logging sentinel test is extended with a tablature value.

# Contract: editor form values and LiveView events

This contract covers the protocol between the `TablatureEditor` hook, the `ExerciseEditor` hook
and `FretmonkWeb.ExerciseEditorLive`. Background is in research.md R-03, R-04 and R-05.

## 1. Hidden inputs (inside `#tablature-editor`, `phx-update="ignore"`)

| Input | `name` | Value |
|---|---|---|
| `#exercise_tuning` | `exercise[tuning]` | `standard`, `drop_d` or `half_step_down` |
| `#exercise_tablature` | `exercise[tablature]` | compact JSON, described below |

The compact JSON has this shape:

```json
{"signature":"4/4","measures":2,"notes":[[3,1,12,null],[1,17,7,"h"],[6,2,"x",null]]}
```

- Each note is `[string, staff_position, fret | "x", technique | null]`.
- `notes` holds the **visible** notes only, those with `position ≤ measures × per`, sorted by
  `(position, string)`.
- The hook writes these values on mount and after every change. It does not dispatch
  `input`/`change` events. It dispatches `fm:tablature-change` (bubbling) on `#tablature-editor`.

## 2. Initial value: `data-initial` on `#tablature-editor`

```json
{"tuning":"standard","signature":"4/4","measures":2,"notes":[...same compact notes...]}
```

- The value comes from the stored exercise, from the new-exercise default, or from a recovered
  draft.
- The hook reads it only in `mounted()`.

## 3. Baseline (unsaved changes)

The form's `data-baseline` JSON gains two keys:

- `"tuning"`, the stored tuning id;
- `"tablature"`, the stored tablature as the object `{signature, measures, notes}`, with notes in
  the compact form of § 1, sorted by `(position, string)`.

`isDirty()` parses the hidden input and compares `signature`, `measures` and the sorted notes
with the baseline by value, never as raw strings. JSON key order differs between Jason and
`JSON.stringify`, so comparing strings would give false differences. The tuning is compared too.
Any difference counts as an unsaved change. That
triggers the existing leave confirmation and clears the "Saved" indicator.

## 4. Server events

| Direction | Event | Payload | When |
|---|---|---|---|
| server → hook | `tablature:stored` | `{tuning, signature, measures, notes}`, as in § 2 | After a successful Save, Overwrite or Save-as-new, and after "Reload" in the stale dialog. The hook replaces its whole state, which drops hidden notes, and clears the selection only on Reload. |
| client → server | (none) | | Edits never send events. |

`handle_event("validate", …)` drops `"tablature"` and `"tuning"` before building its changeset.

`handle_event("recover", params, …)` decodes `params["exercise"]["tablature"]` leniently, with the
same rules as `Tablature.decode/1`, keeping the stored value on `:error`. It also reads `tuning`
and keeps the result as the `@tablature_draft` used for `data-initial`.

## 5. Save outcomes visible in the tablature section

| Outcome | Tablature section |
|---|---|
| `saved` | `tablature:stored` arrives and the summary row shows "Written" or "Blank". |
| `invalid` with a `:tablature`/`:tuning` error | `#tablature-error` (server-rendered, outside the ignored container) shows `tablature.error.invalid` with `aria-invalid="true"` on `#tablature-staff-anchor`. `exercise:focus_invalid` focuses it. The hook state, hidden notes included, is untouched. |
| `stale`, `failed`, `deleted_elsewhere` | Unchanged 003/004 behaviour. The hook state is untouched, so a retry or Overwrite resubmits it. |

## 6. Template and read-only views

`/exercises/:id` for a team template (`template_view`) renders no editor. Templates are blank and
this feature does not edit them.

# Contract: Exercise editor form and the `tablatures` value

This contract replaces § 1–4 of `specs/021-tablature/contracts/editor-form.md` for the tablature
value. The fields of 021 that are not listed here (`exercise[tuning]` and the dialog ids) are
unchanged.

## 1. Form fields (inside `#exercise-form`)

| Input | Name | Value |
|---|---|---|
| `#exercise_tuning` (hidden) | `exercise[tuning]` | `standard` / `drop_d` / `half_step_down` (unchanged) |
| `#exercise_tablatures` (hidden) | `exercise[tablatures]` | A compact JSON array (§ 2), written by the client on every change |

`exercise[tablature]` (singular) is no longer sent by the editor. The changeset ignores it. Only
the test-support endpoint still accepts it (§ 5).

## 2. Value

```json
[
  {"label": "Position 5", "signature": "4/4", "measures": 2, "tempo_hint": 90,
   "notes": [[1, 1, 5, null], [2, 3, "x", null], [3, 5, 7, "h"]]},
  {"label": "Legato", "signature": "3/4", "measures": 1, "tempo_hint": null, "notes": []}
]
```

- Each element has exactly the keys `label`, `signature`, `measures`, `tempo_hint` and `notes`.
- A `notes` element is the 021 `WireNote`: `[string, position, fret | "x", technique | null]`.
- `label` is `null` or a string. The client sends it as typed, and the server trims it.
- `tempo_hint` is `null` or an integer. The client never sends a decimal or a string. A field that
  is empty or not a whole number is held client-side as invalid, shown inline, and sent as typed
  so that the server refuses it too.

## 3. Server handling (`FretmonkWeb.ExerciseEditorLive`, `Fretmonk.Exercises.Exercise.changeset/2`)

- When `tablatures` is absent from the params, the stored value is left untouched (same as 021
  R-02).
- When it is present, `Tablature.decode_list/1` runs (data-model § 3). On success
  `put_embed(:tablatures, …)` stores the decoded value. On failure the changeset gets one error,
  `{:tablatures, {key, name: name}}`, and the error banner `#tablature-error` shows the translated
  message. The message names the tablature.
- Save is all or nothing: one invalid tablature refuses the whole Save, including every other
  field (US2-AS8).
- After a successful Save, or when the stale-tab dialog's "Overwrite" or "Reload" applies the
  latest stored row, the LiveView sends `push_event("tablature:stored", payload)`, where payload
  is § 4. The client replaces its whole state and keeps the selection index when it still exists;
  otherwise it selects the first tablature.
- **Draft recovery** (`recovered_tablature/2` → `recovered_tablatures/2`): a valid
  `params["tablatures"]` is re-encoded to the § 4 payload. An invalid value keeps the stored
  value, as in 021 § 4.

## 4. Payload (`Tablature.to_payload/1`, server → client)

```json
{"tuning": "drop_d",
 "tablatures": [
   {"label": null, "signature": "4/4", "measures": 2, "tempo_hint": null, "notes": [[6, 1, 0, null]]}
 ]}
```

The editor uses this payload as `data-initial` on `#tablature-editor` and in `tablature:stored`.
The read-only and practice payloads are the same shape (see `practice-payload.md`).

## 5. Test support (`FretmonkWeb.TestSupportController`, e2e only)

Seeded exercises accept either key:
- `"tablatures"`: the § 2 array as a JSON string or a list;
- `"tablature"`: the 021 compact single object, read as one unlabeled tablature.

`"tuning"` stays optional. This keeps the existing e2e helpers in `e2e/support/tablature.ts`
working unchanged.

## 6. Dirty and leave confirmation (`assets/js/exercise_editor.ts`)

`form.dataset.baseline` stores `{tuning, tablatures}`. `tablatureDirty` compares the tuning, then
`sameVariations(current, baseline.tablatures)`. Two lists are equal when they have the same
length and, at every index, the same label (as typed), the same tempo hint and the same
`sameTablature`. Any difference counts as unsaved: a label, the order, an added or removed
tablature, or a tempo hint. That triggers the leave confirmation and the other-tab check (FR-008).

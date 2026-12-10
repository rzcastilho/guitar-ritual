# Contract: exercise editor form ↔ `FretboardEditor` hook

## 1. Hidden input

Inside `#fretboard-editor` (`phx-update="ignore"`, `phx-hook="FretboardEditor"`):

```html
<input type="hidden" id="exercise_fretboard" name="exercise[fretboard]" value="…" />
```

- Value is `"blank"` or the compact JSON of the normalized configuration (data-model § 2), keys in
  the order of § 2, `extras`/`highlights` sorted.
- The hook writes it on every change and dispatches
  `new CustomEvent("fm:fretboard-change", {bubbles: true})` on the input so `ExerciseEditor`
  re-runs its dirty check. No `input` event is dispatched (no server `validate` per click).
- The container carries `data-initial` (same format as the value) and `data-tuning`.

## 2. LiveView (`ExerciseEditorLive`)

- `validate`: `"fretboard"` is dropped from params like `"tablature"`/`"tuning"`.
- `save`: params pass `"fretboard"` through to the context (exercises-context § 1).
- Errors: `form[:fretboard].errors` renders `#fretboard-error` (`role="alert"`) with
  `gettext("fretboard.error.invalid")`.
- Form recovery (`phx-auto-recover`): a valid recovered `"fretboard"` becomes the hook's
  `data-initial` (decoded with `Fretboard.decode/1`; invalid → stored value).
- After a successful save or Overwrite: `push_event("fretboard:stored", %{value: <serialized>})`;
  the hook adopts the normalized value without changing the user's view otherwise.

## 3. Baseline

`data-baseline` on `#exercise-form` gains `"fretboard": "blank" | <stored JSON>`. Dirty =
`#exercise_fretboard.value` differs from it after both are parsed and compared by value.

## 4. Tuning (shared with the tablature editor)

- The tuning control stays in the Tablature section. Before applying a new tuning the tablature
  editor calls `needsTuningConfirm(tabState, fretboardActive)` where
  `fretboardActive = form.querySelector("#exercise_fretboard")?.value !== "blank"` (missing input =
  false).
- Warning text key: `tablature.warning.tuning` (tablature only), `tablature.warning.tuning_fretboard`
  (fretboard only), `tablature.warning.tuning_both` (both).
- After the change is applied (confirmed or not needed), the tablature editor dispatches
  `new CustomEvent("fm:tuning-change", {bubbles: true, detail: {tuning}})` on `#exercise-form`;
  the fretboard hook listens on the form and calls `setTuning`. Cancel dispatches nothing.

## 5. Summary row

The editor summary card gains `#summary-fretboard` ("Fretboard": the diagram name, or "Blank"),
updated client side from `#exercise_fretboard`.

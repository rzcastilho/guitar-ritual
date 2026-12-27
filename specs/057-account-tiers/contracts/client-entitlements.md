# Contract: entitlements delivered to the device

FR-016: a tier-dependent limit the device enforces or displays comes from the server with the screen.
In this feature there is exactly one: the tablature editor's variation cut-off.

## Server → device

`ExerciseComponents` renders, on the existing hook element:

```heex
<div id="tablature-editor" phx-hook="TablatureEditor" phx-update="ignore"
     data-initial={@initial_json} data-max-tablatures={@max_tablatures}>
```

| Attribute | Type | Source |
|---|---|---|
| `data-max-tablatures` | decimal integer ≥ 1 | `Entitlements.limit(scope, :tablatures_per_exercise)` (8 today) |

`@max_tablatures` is an assign set by `ExerciseEditorLive` from `Entitlements.for_scope/1`.
`:unlimited` is not a valid value for this key in either tier; if a later tier makes it unlimited,
this contract changes (the attribute is omitted and the device has no cut-off).

## Device behavior (`assets/js/tablature/`)

- `TablatureEditor.mounted()` parses `data-max-tablatures` once (`Number.parseInt`, base 10) and
  passes it into the variations state: `VariationsState.max: number`.
- `canAdd(state)` → `state.items.length < state.max`. `MAX_TABLATURES` is removed from
  `variations.ts`; no other constant replaces it.
- A missing or invalid attribute is a defect; the device then allows adding (the server still
  refuses above the stored tier's value), because the device never refuses sooner than the server
  (FR-015). A Vitest test covers it.
- The limit message uses `tn("tablature.variations.limit", state.max)`; the catalog entry becomes
  plural with `{count}`:
  - en-US: one "You've reached the limit of {count} tablature." / other "You've reached the limit of
    {count} tablatures."
  - pt-BR: one "Você atingiu o limite de {count} tablatura." / other "Você atingiu o limite de
    {count} tablaturas."
  For 8 the rendered text is word for word today's (FR-010, SC-003).

## Device → server

Nothing new. The device never sends a tier or a limit; any such field in a form or event payload is
ignored because no server code reads it (FR-012).

## Safety values on the device (unchanged constants)

`MAX_MEASURES` (16), `MAX_BLOCKS_PER_DAY` (30), `MAX_TAKE_MS` (120 000) stay as constants; an ExUnit
test reads these files and asserts each equals `Entitlements.safety/1`.

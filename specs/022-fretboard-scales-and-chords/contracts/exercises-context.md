# Contract: `Fretmonk.Exercises` and `Fretmonk.Plans` (server)

Changes to existing public functions; signatures are unchanged. See [data-model.md](../data-model.md).

## 1. `Exercises.create_exercise(scope, attrs)` / `Exercises.update_exercise(scope, exercise, attrs, opts)`

| `attrs["fretboard"]` | Result |
|---|---|
| absent | stored value untouched (create: `NULL`) |
| `"blank"` | `fretboard` set to `NULL` (diagram removed) |
| valid JSON string or map (data-model § 3) | normalized map stored; `{:ok, exercise}` |
| anything else | `{:error, changeset}` with `fretboard: "fretboard.error.invalid"`; **nothing** of the exercise is saved |

- The owner check is unchanged: a foreign or missing exercise is not found.
- A diagram-only change bumps `lock_version`; an update with an old `lock_version` returns the
  existing stale result (Overwrite / Save as new apply unchanged).
- Normalization examples (all `mode: "scale", root: 9, scale: "minor_pentatonic"`):
  - `extras: [3]` → `extras: []` (♭3 is in the base).
  - `highlights: []` → `highlights: [0]`.
  - `highlights: [0, 4]` with `extras: []` → `[0]` (3 is not shown).
  - `extras: [11], highlights: [11]` → kept.

## 2. List queries (`Exercises.list_exercises/…`, library search)

Each row gains `has_fretboard: boolean` (`fretboard IS NOT NULL`). `material_text/3` uses it:

| clips | tablature | fretboard | Text (en) |
|---|---|---|---|
| 1 | yes | yes | "1 video · tablature · fretboard" |
| 0 | no | yes | "fretboard" |
| 2 | no | yes | "2 videos · fretboard" |
| 0 | no | no | unchanged ("instructions only") |

## 3. `Plans.day_blocks` (practice `load` reply)

Each block gains `fretboard: nil | map` (see [practice-payload.md](./practice-payload.md)), built
from the block's own exercise row, so no extra query.

## 4. `Plans.insert_copy/2` and `Gallery.locked_templates`

Select and write `fretboard` along with the tablature fields. The copy's map is a value copy.

## 5. `Plans` `set_tool` op (Plan screen sync)

`%{"op" => "set_tool", "block_id" => id, "tool" => "fretboard_scales", "on" => bool}` is now
accepted (`Tool.cast_settable/1`). `"tuner"` and `"recorder"` still return
`{:invalid, %{tool: "plan.error.tool_unavailable"}}`.

# Data Model: Chord Diagrams and Material/Tools Split

**Feature**: 041-add-chord-diagrams-and-move | **Date**: 2026-12-13

Decisions are in [research.md](research.md) (R-01, R-02, R-07, R-12, R-13).

## 1. `exercises` (existing, changed)

### 1.1 New column

| Column | Type | Null | Default | Constraint |
|---|---|---|---|---|
| `chords` | `jsonb` | NOT NULL | `'[]'::jsonb` | check `exercises_chords_valid`: `jsonb_typeof(chords) = 'array' AND jsonb_array_length(chords) <= 12` |

- The migration is `priv/repo/migrations/<ts>_add_chords_to_exercises.exs`, created with
  `mix ecto.gen.migration add_chords_to_exercises`. Its `up` adds the column with the default and
  the check, and its `down` removes both.
- Existing rows get `[]` from the default, so no data step is needed (FR-004).
- The Ecto mapping in `Fretmonk.Exercises.Exercise` is
  `field :chords, {:array, :map}, default: []` with
  `check_constraint(:chords, name: :exercises_chords_valid, message: "chords.error.limit")`.
- A new virtual field, `field :chord_count, :integer, virtual: true`, is filled in the list query
  with `fragment("jsonb_array_length(?)", e.chords)`. It sits next to the existing virtual
  `has_tablature`/`has_fretboard` fields.
- Chords live on the exercise row for user exercises and team template exercises
  (`user_id IS NULL`, `team_key` set) alike. They are **never** stored in `exercise_template_texts`
  (C-16), so every language shows the same chords and names.

### 1.2 Chord (element of `chords`)

| Key | Type | Rule |
|---|---|---|
| `name` | string | trimmed; 1–30 codepoints; plain text (C-6) |
| `starting_fret` | integer | 1–15 (C-4) |
| `strings` | array of 6 String objects | index 0 = 6th string … index 5 = 1st string |
| `barre` | `null` or Barre object | see 1.4 |

The chord must also have **at least one** string with `state = "fretted"` **or** a non-null
`barre` (FR-002).

The exact key set is required: unknown keys are rejected, and missing keys are rejected except
`barre`, which `decode` defaults to `null`.

### 1.3 String object

| `state` | Other keys | Rule |
|---|---|---|
| `"muted"` | none | |
| `"open"` | none | |
| `"fretted"` | `row` (required), `finger` (optional) | `row` 1–5 (relative; real fret = `starting_fret + row − 1`); `finger` 1–4 |

A `row` or `finger` key on a muted or open string is rejected (C-3). This is one state per string:
the shape allows nothing else.

### 1.4 Barre object

| Key | Type | Rule |
|---|---|---|
| `row` | integer | 1–5 (relative, like a string row) |
| `from` | integer | real string number 6–2; the barre runs from this string to the 1st |

There is no other barre rule. A barre may coexist with fretted notes on any row, including its own
(C-5).

### 1.5 List rules

- Order is significant. Position equals array index, and it is preserved by save, reload, copy,
  publication and export (SC-002).
- There are 0–12 chords per exercise (C-8). This is enforced by the changeset (`chords.error.limit`)
  and by the database check.
- Whole-list replacement: the Save writes the full list. A request without the `chords` param
  leaves it unchanged.
- The server returns no per-chord error. Any invalid element refuses the whole list with
  `chords.error.invalid` (R-03).

### 1.6 Example

```json
[
  {"name": "F", "starting_fret": 1,
   "strings": [{"state":"fretted","row":1,"finger":1},{"state":"fretted","row":3,"finger":3},
               {"state":"fretted","row":3,"finger":4},{"state":"fretted","row":2,"finger":2},
               {"state":"fretted","row":1,"finger":1},{"state":"fretted","row":1,"finger":1}],
   "barre": {"row": 1, "from": 6}},
  {"name": "Bm", "starting_fret": 2,
   "strings": [{"state":"muted"},{"state":"fretted","row":1,"finger":1},
               {"state":"fretted","row":3,"finger":3},{"state":"fretted","row":3,"finger":4},
               {"state":"fretted","row":2,"finger":2},{"state":"fretted","row":1,"finger":1}],
   "barre": {"row": 1, "from": 5}}
]
```

## 2. Client draft (not stored)

This is the in-memory state of the `ChordEditor` hook (`assets/js/chords/model.ts`). It is never
serialized to the form (C-9).

| Field | Type | Notes |
|---|---|---|
| `name` | string | raw input, trimmed at validation |
| `startingFret` | 1–15 | stepper clamps (C-4) |
| `strings` | 6 × `{state, row?, finger?}` | blank = six `muted` (C-1) |
| `barre` | `{row, from}` or `null` | toggled on gives `{row: 1, from: 6}` (C-5) |
| `selected` | string index or `null` | the ringed note; enables finger chips |
| `editing` | list index or `null` | edit mode (heading `editor.chords.editing` "Editing {name}", buttons `editor.chords.save`/`editor.chords.cancelEdit`) |
| `touched` | boolean | any draft change since the last `chords:stored` or blank reset; makes the exercise dirty (R-05) |
| `error` | `"name"`, `"empty"` or `null` | cleared on the next draft change (C-7) |

### State transitions (C-2, C-4, C-5, C-10, C-11)

| Action | Effect |
|---|---|
| press marker, string open | becomes muted; finger cleared |
| press marker, string muted | becomes open |
| press marker, string fretted | becomes open; finger cleared; if selected, selection cleared |
| press empty cell (string, row) | string fretted on row; finger cleared; selected = string |
| press the fretted cell | string open; finger cleared; selection cleared |
| finger chip | sets or clears the finger of `selected` (enabled only when `selected` is fretted) |
| starting fret −/+ | value clamped to 1–15; rows and barre row unchanged |
| barre toggle on/off | `{row: 1, from: 6}` / `null` |
| preset | replaces name, starting fret, strings, fingers, barre; keeps `editing` |
| Add (not editing) | validate → append to list (refused at 12) → draft blank |
| Save chord (editing) | validate → replace list[editing] → draft blank, `editing = null` |
| Clear / Cancel editing | draft blank, `editing = null`; list unchanged |
| Edit card i | draft = copy of list[i]; `editing = i` |
| move earlier / later, Remove | list reordered or shortened; `editing = null`; draft content kept |
| server `chords:stored` | list = stored; draft blank; `editing = null`; `touched = false` |

## 3. `plan_blocks.tools` (existing, unchanged storage)

| Set | Values | Where |
|---|---|---|
| Storable (`Tool.values/0`, Ecto.Enum, DB check `plan_blocks_tools_valid`) | metronome, tuner, fretboard_scales, recorder | unchanged; legacy rows keep `fretboard_scales` (C-17) |
| Settable (`Tool.settable/0`, `set_tool` op) | metronome, tuner, recorder | changed: `fretboard_scales` removed |
| Readable (`Tool.readable/0,1`, new) | metronome, tuner, recorder, in this order | every read path (research R-07 table) |
| Offered as chips (client `PLAN_TOOL_CHIPS`) | metronome | C-19; wave 007 adds tuner and recorder |

No migration touches `plan_blocks`.

## 4. Publication snapshot document (existing jsonb, additive)

- The exercise object gains an optional `"chords"` key in the 1.2 shape. It is emitted only when
  non-empty, and readers default it to `[]` (R-12).
- The block object `"tools"` is built from `Tool.readable/1`. Old documents that still contain
  `"fretboard_scales"` are read through `Snapshot.tools/1` and `Snapshot.readable/1`, which drop it.
- The snapshot version `"v"` is unchanged.
- `Snapshot.detail_exercise/1` → `material` gains `chords: non_neg_integer()`.

## 5. Data export document (existing, additive)

- Each exercise object gains `"chords"`: an array in the 1.2 shape, always present and possibly
  empty.
- Each block object `"tools"` passes through `Tool.readable/1`.
- `format_version` stays `1` (C-16, R-13).

## 6. Team content input (existing, additive)

- `Templates.Input` `@item_fields` gains `chords`, and the embedded schema gains
  `field :chords, {:array, :map}, default: []`.
- `Templates.MaterialInput.validate/1` validates through `Chords.decode/1` and
  `Chords.normalize/1`, with problem `%{field: "chords", code: "chords_invalid"}` or
  `"chords_limit"`.
- `Templates.Material` includes chords in `from_exercise/1`, `from_input/1` and `build/7`, so an
  unchanged team push is a no-op and a changed list is rewritten.

## 7. Validation summary

| Rule | Client (editor) | Server |
|---|---|---|
| name trimmed non-empty | `editor.chords.error.name` (shown first) | `chords.error.invalid` |
| name ≤ 30 codepoints | `maxlength=30` | `chords.error.invalid` |
| something fretted or barre | `editor.chords.error.empty` | `chords.error.invalid` |
| starting fret 1–15 | stepper disables at bounds | `chords.error.invalid` |
| row 1–5, finger 1–4 on fretted only, barre row 1–5 / from 6–2 | impossible to produce in the UI | `chords.error.invalid` |
| ≤ 12 chords | Add disabled + `editor.chords.limit` | `chords.error.limit` + DB check |
| `fretboard_scales` tool set | no chip | `plan.error.tool_unavailable` |

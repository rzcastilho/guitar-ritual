# Contract: Server contexts and payloads

**Feature**: 041-add-chord-diagrams-and-move

These are the module interfaces that tasks and tests build against. The chord shape is defined in
[../data-model.md](../data-model.md) § 1.2–1.4 and is not repeated here.

## 1. `Fretmonk.Exercises.Chords` (new, `lib/fretmonk/exercises/chords.ex`)

These are pure functions with no Repo access.

```elixir
@type chord :: %{required(String.t()) => term()}

@spec max_chords() :: 12
@spec max_name() :: 30

# JSON string (form param) or list of maps (content input, snapshot) → validated, normalized list.
@spec decode(String.t() | [map()] | nil) :: {:ok, [chord]} | {:error, :invalid | :limit}

# Trims names, drops absent optional keys (`finger`), fills `barre: nil`; idempotent.
@spec normalize([chord]) :: [chord]

@spec valid_chord?(map()) :: boolean()

# Changeset helper used by Exercise.changeset/2 (`put_chords/1`) and template_changeset/2.
@spec put_change(Ecto.Changeset.t(), term()) :: Ecto.Changeset.t()
#   ok         -> put_change(:chords, normalized)
#   :invalid   -> add_error(:chords, "chords.error.invalid")
#   :limit     -> add_error(:chords, "chords.error.limit")

@spec real_fret(chord, 1..5) :: 1..19      # starting_fret + row - 1
```

`decode(nil)` and `decode("")` return `{:ok, []}`. More than 12 elements returns
`{:error, :limit}` before any element is validated.

## 2. `Fretmonk.Exercises` (changed)

| Function | Change |
|---|---|
| `create_exercise/3`, `update_exercise/4` | accept `"chords"` in attrs (JSON string or list); a missing key keeps the stored list on update and gives `[]` on create; the optimistic lock (`lock_version`) and the stale result are unchanged |
| list query (`exercises.ex:60,98`) | selects virtual `chord_count` |
| `material_payloads/1` | returns `%{tablature:, chords: [chord] , fretboard:}`; `chords` is `[]` when none |

## 3. `Fretmonk.Plans.Tool` (changed)

```elixir
@spec values()   :: [:metronome | :tuner | :fretboard_scales | :recorder]   # storable, unchanged
@spec settable() :: [:metronome | :tuner | :recorder]                        # changed
@spec readable() :: [:metronome | :tuner | :recorder]                        # new
@spec readable([atom() | String.t()] | nil) :: [:metronome | :tuner | :recorder]  # new; ordered, deduped, unknown dropped
@spec cast_settable(term()) :: {:ok, atom()} | :error                         # unchanged signature
```

## 4. `Fretmonk.Plans` (changed)

| Function | Contract |
|---|---|
| `day_blocks/2` (practice payload) | each block has `tools: Tool.readable(...)` and `chords: [chord]` beside `fretboard` and `tab_*` |
| `block_view` | `tools: Tool.readable(...)` |
| `duplicate_plan` → `copy_blocks/2` | the SQL copies `array_remove(tools, 'fretboard_scales')` |
| block duplicate | `Tool.readable/1` |
| `insert_copy/3` | exercise rows carry `chords` (an independent jsonb value); block rows carry `Tool.readable/1` |
| `run_op("set_tool", ...)` | `"fretboard_scales"` → `{:error, "plan.error.tool_unavailable"}`; `"metronome"`, `"tuner"`, `"recorder"` → accepted |

The practice JSON for one block (sent through the `load`/`load_day` replies) gains a key:

```json
{"id": "…", "tools": ["metronome"], "fretboard": null, "tablature": {…}, "chords": [ /* data-model § 1.2 */ ], "…": "…"}
```

## 5. `Fretmonk.Gallery` (changed)

| Function | Contract |
|---|---|
| `locked_blocks` | `tools: Tool.readable(strings)` (no `String.to_existing_atom` mapping) |
| `locked_templates/2` | carries `chords` |
| `plan_exercises`, `fetch_plan_template` | material map gains `chords: count` |

## 6. `Fretmonk.Publications.Snapshot` (changed)

| Function | Contract |
|---|---|
| `build/2` → `exercise/2` | adds `"chords" => list` **only when the list is non-empty** |
| `build/2` → `block/2` | `"tools" => Tool.readable(block.tools) as strings` |
| `template/1` | `chords: exercise["chords"] \|\| []` |
| `detail/1` → `tools/1` | filters by `Tool.readable()` |
| `detail_exercise/1` | `material.chords = length(exercise["chords"] \|\| [])` |
| `readable/1` (new) | `document → document` with every block's `"tools"` passed through `Tool.readable/1` (as strings) |

`Publications` compares `Snapshot.normalize(fresh) == Snapshot.readable(publication.content)` at
`publications.ex:291` and `:487`.

## 7. `Fretmonk.DataExport` (changed)

- `exercise/2` adds `{"chords", e.chords}` after `"fretboard"`, always present.
- `block/2` writes `"tools"` from `Tool.readable/1`.
- `@format_version` stays `1`.

## 8. `Fretmonk.Templates` and team content (changed)

| Module | Contract |
|---|---|
| `Templates.Input` | `@item_fields` gains `"chords"`; the field is `{:array, :map}`, default `[]` |
| `Templates.MaterialInput.validate/1` | `chords/1` → `{normalized, []}`, `{[], [problem("chords", "chords_invalid", "chord diagrams are not valid")]}` or the `chords_limit` problem |
| `Templates.Material.from_exercise/1`, `from_input/1`, `build/7` | include `chords` |
| `Templates.display_attrs/2` | includes `chords` |
| `Templates.localize/3` | unchanged; never touches chords |
| `test_support_controller.ex` seeding (`:450`, `:517`, `:832-847`) | accepts `chords` on exercises and templates; still accepts `"fretboard_scales"` in block tools to seed legacy rows |

The JSON content files (`priv/content/*.json`) may carry an optional `"chords"` array per template
item. It is not required, and no existing file needs a change.

## 9. `FretmonkWeb.ExerciseEditorLive` (changed)

| Element | Contract |
|---|---|
| params | `exercise[chords]`: the compact JSON array string (the list only) |
| `"validate"` | `without_hook_fields/1` drops `"chords"` |
| `"save"` success | `push_event("chords:stored", %{value: json})` next to `fretboard:stored` |
| `"recover"` / `"overwrite"` / `"save_as_new"` | carry the recovered `chords` exactly like `fretboard` (`recovered_chords/1`) |
| `baseline_json/1` | includes `"chords"` |
| `template_values/1` | includes `chords` (customize from template) |
| assigns | `chords_draft: :stored` (initial list for `data-initial`), like `fretboard_draft` |

## 10. `FretmonkWeb.ExerciseComponents` (changed)

| Function | Contract |
|---|---|
| `material_text/1` | accepts `chords: non_neg_integer()`; order videos, audio, tablature, **chords**, fretboard; `ngettext("exercise.material.part.chords.one", "exercise.material.part.chords.other", n, count: n)` |
| `chord_section/1` (new) | see [ui.md](ui.md) § 1 |
| `summary_panel/1` | adds the `#summary-chords` row |
| `material_view/1` | adds the `#template-material-chords` part (`phx-hook="MaterialView"`, `data-chords`) when the list is non-empty |
| `fretboard_section/1` | intro text from `fretboard.hint` (reworded) |

# Contract: server write rules for Pro material and Note Reader

Internal Elixir API (contexts). Every rule applies whatever route the request took (LiveView event,
hand-made request, stale form). The tier is the stored one at the time of the write.

## `Fretmonk.Entitlements.locked_tools/1`

```elixir
@spec locked_tools(subject()) :: [String.t()]
```

- Pro (or unknown tier, which maps to Pro): `[]`.
- Free: `["add_backing_audio", "audio_speed", "clip_speed", "edit_caged", "edit_drawings",
  "edit_fretboard_regions", "note_reader", "speed_trainer"]` (sorted; derived from the capability
  sets, never written out elsewhere).

## `Fretmonk.Exercises.ProMaterial`

```elixir
@spec project(Exercise.t() | nil) :: %{audio: [tuple()], region: term(), marks: MapSet.t()}
@spec validate(Ecto.Changeset.t(), baseline :: map(), Entitlements.t()) :: Ecto.Changeset.t()
```

| Entitlements lack | Accepted when | Error on refusal |
|---|---|---|
| `:add_backing_audio` | new audio projection is an order-preserving subsequence of the baseline | `audio_items: "pro.error.audio_changed"` |
| `:edit_fretboard_regions` | new region is `whole`, or equals baseline when its kind is `frets`/`nps` | `fretboard: "pro.error.region_changed"` |
| `:edit_caged` | new region is `whole`, or equals baseline when its kind is `caged` | `fretboard: "pro.error.caged_changed"` |
| `:edit_drawings` | new marks set ⊆ baseline marks set | `fretboard: "pro.error.drawing_changed"` |

A diagram set to blank (`nil`) passes every check. Absent `audio_items` / `fretboard` params leave
the stored value untouched and pass.

## `Fretmonk.Exercises.create_exercise/3` and `update_exercise/4`

Return shapes unchanged:

- `{:ok, exercise, warnings}` — stored.
- `{:error, %Ecto.Changeset{}}` — nothing stored; Pro errors appear as above alongside any other
  validation errors.
- `{:read_only, :exercise, %{limit: n}}`, `{:limit, :exercises, _}`, `{:error, :stale, latest}` —
  unchanged (068 and optimistic lock).

## `Fretmonk.Plans` op `set_tool`

Change `%{"op" => "set_tool", "block_id" => id, "tool" => "note_reader", "on" => true}`:

- Stored tier with `:note_reader`: unchanged behaviour (`{:ok, %{}}`).
- Stored tier without it, tool not already on: `{:invalid, %{tool: "pro.error.note_reader"}}`,
  nothing written.
- Tool already on, `"on" => true`: `{:ok, %{}}` (idempotent; nothing added).
- `"on" => false`: always allowed.
- Other tools: unchanged on every tier.

## Copies (no new rule)

`Plans.duplicate_plan/3`, `Plans.copy_ready_plan/4`, `Plans.copy_publication/4` and template
import carry `exercise_audio_items`, `fretboard` (region and marks) and `blocks.tools` unchanged,
on every tier (tested). Publishing (`Fretmonk.Publications`) is unchanged.

## Tier-naming input

No param, cookie, header or form value named `tier`, `capabilities` or `locked_tools` is read by
any of the functions above; a request carrying one gets the stored tier's result.

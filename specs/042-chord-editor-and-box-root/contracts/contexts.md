# Contract: Server contexts and payloads

**Feature**: 042-chord-editor-and-box-root. Extends
`specs/041-add-chord-diagrams-and-move/contracts/contexts.md`; everything not listed is unchanged.
Data shapes are in [../data-model.md](../data-model.md).

## 1. `Fretmonk.Exercises.Chords` (changed, `lib/fretmonk/exercises/chords.ex`)

```elixir
@roots ~w(C C# D D# E F F# G G# A A# B)
@variations ~w(maj m 7 maj7 m7 sus2 sus4 6 m6 add9 9 dim m7b5 dim7 aug 5)

@spec roots() :: [String.t()]
@spec variations() :: [String.t()]

# valid_chord?/1 now also accepts:
#   - "root" and "variation" together (both from the lists above), or neither, or both nil;
#   - a fretted string's "finger" in 1..4 or "T".
# Rejects: one of root/variation without the other, unknown values, finger 0, 5, "t", "1".
@spec valid_chord?(term()) :: boolean()

# normalize/1 keeps "root"/"variation" when present, drops them when both are nil.
@spec normalize([chord]) :: [chord]
```

`decode/1` and `put_change/2` keep their results: any violation is `{:error, :invalid}` →
`chords.error.invalid` (FR-028); nothing is stored.

## 2. `Fretmonk.Exercises.ChordLabelMode` (new, `lib/fretmonk/exercises/chord_label_mode.ex`)

```elixir
use Ecto.Type
@type t :: :notes | :intervals

def type, do: :string
@spec cast(term()) :: {:ok, t} | :error      # "notes" | "intervals" | :notes | :intervals
@spec load(term()) :: {:ok, t}                # "intervals" -> :intervals; anything else -> :notes
@spec dump(t) :: {:ok, String.t()} | :error

@doc "Reads a jsonb/document value: \"intervals\" when it is \"intervals\", else \"notes\"."
@spec read(term()) :: String.t()
```

## 3. `Fretmonk.Exercises.Exercise` (changed)

- `field :chord_label_mode, Fretmonk.Exercises.ChordLabelMode, default: :notes`.
- `changeset/2` and the template changeset cast `:chord_label_mode` with
  `message: fn _, _ -> "chords.error.label_mode" end`; absent param leaves the stored value.
- `check_constraint(:chord_label_mode, name: :exercises_chord_label_mode_valid,
  message: "chords.error.label_mode")`.

## 4. `Fretmonk.Exercises` (changed)

- `material_payloads/1` adds `chord_label_mode` (string) beside `chords`.
- `create_exercise/2`, `update_exercise/3`: unchanged signatures; scope, ownership and
  `lock_version` checks unchanged (Principle II).

## 5. `Fretmonk.Plans` (changed)

- `day_blocks` select adds `chord_label_mode: e.chord_label_mode`; the practice payload emits it as
  `"notes"` / `"intervals"`.
- `insert_copy` (plan copy from own/gallery/team, `plans.ex:663`) copies
  `chord_label_mode: template.chord_label_mode`.

## 6. `Fretmonk.Gallery` (changed)

- Locked templates and publication detail selects (`gallery.ex:522`, `:658`) add
  `chord_label_mode`; the published plan view passes it to `material_view`.

## 7. `Fretmonk.Publications.Snapshot` (changed)

- Writing: `"chord_label_mode" => "intervals"` is put on the exercise document **only** when the
  mode is `intervals`. Nothing is written for `notes`, so documents of existing publications are
  byte-identical and the "unpublished changes" comparison stays "unchanged".
- Reading (`template/1`, `detail_exercise/1`, copy paths): `ChordLabelMode.read(doc["chord_label_mode"])`.
- Chords inside the snapshot carry `root`, `variation` and `"T"` unchanged.

## 8. `Fretmonk.DataExport` (changed)

- Each exercise gains `"chord_label_mode": "notes" | "intervals"`; chords carry the new keys.
  Format version stays 1 (additive).

## 9. `Fretmonk.Templates` and team content (changed)

- `Templates.Input` `@item_fields` adds `chord_label_mode`; `Input` schema field
  `:chord_label_mode, :string, default: "notes"`.
- `Templates.MaterialInput`: value must be `"notes"` or `"intervals"` when present, else problem
  `%{field: "chord_label_mode", code: "chord_label_mode_invalid"}`.
- `Templates.Material` comparison includes the mode.
- `Templates.display_attrs/1` and customization prefill carry `chord_label_mode`.

## 10. `FretmonkWeb.ExerciseEditorLive` (changed)

- Params: `exercise[chord_label_mode]` passes through `Exercises.update_exercise/3`.
- Baseline, recover (`recovered_*`) and `template_values` include `chord_label_mode`.
- After a successful save, the existing `chords:stored` push event payload gains
  `label_mode`: `%{value: json, label_mode: "notes" | "intervals"}`.

## 11. `FretmonkWeb.ExerciseComponents` / `GalleryComponents` (changed)

- `chord_section/1` gains `attr :label_mode, :string`; renders `data-label-mode` on
  `#chord-editor` and the hidden `#exercise_chord_label_mode` input (name
  `exercise[chord_label_mode]`).
- `material_view/1` gains `attr :chord_label_mode, :string, default: "notes"` and renders
  `data-chord-label-mode` on `#template-chords` (FR-030).

## 12. Gettext

- `errors.po`: add `chords.error.label_mode` (en: "Choose notes or intervals.", pt-BR:
  "Escolha notas ou intervalos.").
- `default.po`: reword `editor.chords.intro` to the design text (strings files line 403).

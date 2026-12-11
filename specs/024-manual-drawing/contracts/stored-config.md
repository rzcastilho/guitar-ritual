# Contract: stored fretboard configuration (form value, database, practice payload)

Extends [023 stored-config](../../023-fretboard-regions/contracts/stored-config.md). The same JSON
object travels through three interfaces; this contract fixes it for all three.

## 1. Form value `exercise[fretboard]`

Hidden input `#exercise_fretboard`, written only by the `FretboardEditor` hook and submitted by the
existing explicit Save (`phx-submit="save"` of `#exercise-form`).

- `"blank"` — no diagram (unchanged).
- Otherwise compact JSON with exactly these keys, in this order:
  `mode, root, scale, chord, chord_root, extras, highlights, strings, label, mirrored, region, marks, name`.
- `mode ∈ {"scale","chord","both","manual"}`.
- `marks`: array of `{"string": 1..6, "fret": 0..17, "type": "note"|"root"|"third"|"fifth"|"seventh"|"highlight"}`,
  keys in that order, sorted by `string` then `fret`, unique by position.
- `name`: string, already trimmed by the client, ≤ 60 grapheme clusters.

Server response (unchanged mechanism): success → stored, `fretboard:stored` pushed with the stored
value; any rule broken → the whole diagram is refused with the single field error
`fretboard.error.invalid` shown in `#fretboard-error`, nothing else of the diagram is stored, the
client keeps its state (retry possible).

### Acceptance table (server)

| Input | Result |
|---|---|
| 022/023 diagram without `marks` and `name` | accepted; stored with `"marks":[]`, `"name":""` |
| `mode:"manual"`, two valid marks given unsorted | accepted; stored sorted |
| `name:"  Lick 1 — Am  "` | accepted; stored `"Lick 1 — Am"` |
| `name` of 60 emoji (60 graphemes) | accepted |
| `name` of 61 graphemes after trim | refused |
| `name` only blanks | accepted; stored `""` (identified as "Manual drawing") |
| mark `type:"ninth"` | refused |
| mark `string:0` / `string:7` / `fret:-1` / `fret:18` / `fret:"3"` | refused |
| two marks at `{string:2, fret:5}` (same or different type) | refused |
| `marks:{}` or `marks:"x"` | refused |
| mark with an extra key (`"color"`) or a missing key | refused |
| `mode:"manual"` with `scale:"blues"`, `region.kind:"nps"` | refused (023 rule still applies to the stored scale) |
| `mode:"manual"` with `scale:"major"`, `region.kind:"nps"`, `position:3` | accepted (region kept as given, not applied) |
| `mode:"scale"` with non-empty `marks` | accepted; marks kept as given (not drawn) |
| `mode:"manual"` with `extras:[1]` not normalized | accepted; extras stored as given |

## 2. Database

`exercises.fretboard jsonb NULL`, same object as § 1 (see [data-model.md](../data-model.md) § 1–2).
`fretboard` is already in `:filter_parameters`, so the name is never logged.

## 3. Practice payload

`Fretmonk.Plans` session load (unchanged code path): each block's `fretboard` is
`Fretboard.to_payload(stored, tuning)` = the stored object plus `"tuning"`. A manual drawing
therefore reaches the device with `marks` and `name`; the client computes positions, crop, legend
and caption from it with no further request (Principle I). Blocks with `fretboard: null` (Blank)
and manual drawings whose count on enabled strings is 0 both show the no-diagram notice
`#practice-fretboard-empty`.

## 4. Plan copies

`Plans` copy paths copy the `fretboard` map as a value: the copy carries `marks` and `name` and is
independent of the original (editing one never changes the other). The exercise list's material
text for a manual drawing (with or without marks) is the existing "fretboard" wording, because
`has_fretboard` is `fretboard IS NOT NULL`.

# Data Model: Manual fretboard drawing

Phase 1 of [plan.md](./plan.md). Decisions are in [research.md](./research.md) (R-01 – R-13).
This slice extends the 022 and 023 models
([022 data-model](../022-fretboard-scales-and-chords/data-model.md),
[023 data-model](../023-fretboard-regions/data-model.md)); only the differences are described here.

## 1. Storage

No new column or table. The existing `exercises.fretboard jsonb NULL` object gains the mode value
`"manual"` and two keys, `marks` and `name`. `NULL` is still Blank; Blank has no marks or name.

### Migration `add_marks_to_exercise_fretboards` (R-02)

Generated with `mix ecto.gen.migration add_marks_to_exercise_fretboards`.

| Direction | Effect |
|---|---|
| `up` | For every row with `fretboard IS NOT NULL AND NOT (fretboard ? 'marks')`: `fretboard := fretboard \|\| '{"marks":[],"name":""}'` (and, for rows that have `marks` but lack `name`, `\|\| '{"name":""}'`) |
| `down` | For every row with `fretboard ? 'marks' OR fretboard ? 'name'`: `fretboard := fretboard - 'marks' - 'name'` |

`lock_version` is not touched. The `exercises_fretboard_shape` check constraint is unchanged. No index.
Rolling back after manual drawings were saved leaves `mode = "manual"` rows that the previous release
would refuse on the next Save; the rollback is meant for an immediate revert, as in 023.

## 2. Fretboard diagram (`exercises.fretboard`)

Keys after this feature (order used by the client serializer):
`mode, root, scale, chord, chord_root, extras, highlights, strings, label, mirrored, region, marks, name`.

| Key | Change | Rule |
|---|---|---|
| `mode` | gains `"manual"` | `"scale"`, `"chord"`, `"both"`, `"manual"` |
| `root` | meaning extended | in Manual, the drawing's root: Interval text is measured from it (0–11) |
| `marks` | **new** | list of Mark (§ 3); unique by `{string, fret}`; stored sorted by `string`, then `fret`; `[]` when absent |
| `name` | **new** | string; stored trimmed; ≤ 60 grapheme clusters after trimming; `""` when absent |
| `scale`, `chord`, `chord_root`, `extras`, `highlights`, `region` | unchanged rules | in Manual: validated as before and stored as given (not normalized) so switching back restores them; not applied to the drawing |
| `strings`, `label`, `mirrored` | unchanged | shared: apply in Manual too |

In automatic modes `marks` and `name` are kept as given (validated, sorted, trimmed) and not drawn.

### Example (manual drawing "Lick 1 — Am", root A, a previous A minor pentatonic kept)

```json
{"mode":"manual","root":9,"scale":"minor_pentatonic","chord":"major","chord_root":9,
 "extras":[],"highlights":[0],"strings":[true,true,true,true,true,true],
 "label":"interval","mirrored":false,
 "region":{"kind":"whole","from":0,"to":17,"shape":"E","position":1},
 "marks":[{"string":3,"fret":7,"type":"highlight"},{"string":6,"fret":5,"type":"root"}],
 "name":"Lick 1 — Am"}
```

## 3. Mark

| Field | Type | Rule |
|---|---|---|
| `string` | integer | 1–6 (1 = highest string, drawn on top) |
| `fret` | integer | 0–17 |
| `type` | string | `"note"`, `"root"`, `"third"`, `"fifth"`, `"seventh"`, `"highlight"` |

Exactly these three keys. At most one mark per position. A mark's text is derived, never stored
(§ 6).

## 4. Server rules (`Fretmonk.Exercises.Fretboard`)

| Function | Change |
|---|---|
| `modes/0` | `["scale", "chord", "both", "manual"]` |
| `mark_types/0` (new) | `["note", "root", "third", "fifth", "seventh", "highlight"]` |
| `decode/1` | after string-keying: `put_new("region", default)`, `put_new("marks", [])`, `put_new("name", "")`; keys must be exactly the 13 keys of § 2; then validate |
| `valid?/1` (private) | adds `marks?/1` and `name?/1` (§ 3 and § 2 rules); the Notes-per-string cross-field rule checks `mode = "scale"` only when the mode is automatic, and in Manual still checks `scale ≠ "blues"` and the pentatonic limit (R-03) |
| `normalize/1` | marks sorted by `{string, fret}`, name trimmed; extras/highlights normalization only when the mode is automatic |
| `base/1` | unchanged; never called for Manual |
| `has_diagram?/1`, `to_payload/2` | unchanged (a manual drawing with no marks is a diagram, FR-015) |

Refusals (each a separate ExUnit case, all → `{:fretboard, "fretboard.error.invalid"}`): unknown
mark `type`; `string` outside 1–6 or not an integer; `fret` outside 0–17 or not an integer; two
marks on one position; a mark that is not a map or has a missing/extra key; `marks` not a list;
`name` not a string; `name` longer than 60 grapheme clusters after trimming; `mode` unknown.

## 5. Client model (`assets/js/fretboard/model.ts`)

```text
type Mode = "scale" | "chord" | "both" | "manual"
type AutoMode = "scale" | "chord" | "both"
type MarkType = "note" | "root" | "third" | "fifth" | "seventh" | "highlight"
type Mark = {string: number; fret: number; type: MarkType}
FretboardConfig += {marks: Mark[]; name: string}
FretboardState  += {
  mark: MarkType            // current brush; editor-only, not serialized; "note" on entering Manual
  autoSource: AutoMode | null // automatic mode most recently shown since the editor opened; editor-only
}
```

- `KEYS` gains `"marks"`, `"name"`; `serializeConfig` writes marks sorted by `string`, then `fret`,
  each with keys in the order `string, fret, type`, and `name.trim()`.
- `normalize` skips extras/highlights for `mode = "manual"`.
- `fromPayload` defaults `marks: []`, `name: ""`; sets `autoSource := mode` when the stored mode is
  automatic, else `null`; `mark := "note"`.
- `sameFretboard` compares serialized values, so place-then-remove is not a change and Start/Clear are.

### State transitions

| Transition | Effect |
|---|---|
| `setMode(s, "manual")` | `mode := "manual"`; if the previous mode was `both`: `root := chord_root`; `mark := "note"`; marks, name and every other field kept; `autoSource` unchanged |
| `setMode(s, m ∈ AutoMode)` | 022/023 rules (from Manual: `both` takes `chord_root := root`); then `autoSource := m` |
| `setMode(s, "blank")` | as 022 (`lastConfig` keeps the manual drawing too) |
| `setMarkType(s, type)` | `mark := type` (no config change, no unsaved change) |
| `toggleMark(s, string, fret)` | Manual only, string on: no mark → add `{string, fret, mark}`; same type → remove; other type → replace. Returns the new state and an outcome `added \| removed \| replaced(from) \| string_off \| ignored` for the announcement |
| `clearMarks(s)` | `marks := []`; name, root, strings, label, mirrored kept; no-op when already empty |
| `setName(s, text)` | `name := text` (already cut to 60 graphemes by the view); trimmed only when serialized |
| `canStart(s)` | `mode = "manual" && autoSource !== null` |
| `startFromAuto(s, tuning, t)` | when `canStart`: `source := setMode(s, autoSource).config`; `marks := positions(source, tuning).map(toMark)` (§ 6 mapping); `root := referenceRoot(source)`; `name := name.trim() \|\| diagramName(source, t)`; mode stays `manual` |
| `setRoot`, `toggleString`, `setLabel`, `toggleMirror`, `setTuning` (022) | apply in Manual; marks never move (FR-008, FR-012) |
| `moveFocus` (022) | unchanged (mirrored reverses Left/Right) |

Derived helpers: `markCount(c)` = marks on strings that are on; `affectsTuning(value: string)` =
`false` for `"blank"`/unreadable, `markCount > 0` for Manual, `true` otherwise (R-12).

### Start mapping (`toMark`, R-06)

| Source position (from `positions(source, tuning)`) | Mark type |
|---|---|
| `interval = 0` | `root` |
| highlighted, `family(label) = "third"` (♭3, 3) | `third` |
| highlighted, `family(label) = "fifth"` (♭5, 5, ♯5) | `fifth` |
| highlighted, `family(label) = "seventh"` (♭♭7, ♭7, 7) | `seventh` |
| highlighted, any other label (2, 4, 6, ♭6, ♯4, 9, …) | `highlight` |
| not highlighted (chord note, scale or layer note, extra) | `note` |

## 6. Derived values (`assets/js/music/theory.ts`)

| Name | Definition in Manual |
|---|---|
| `Position.mark` (new, optional) | the mark type; absent in automatic modes |
| `positions(c, t)` | one Position per mark on an enabled string: `pitch = (open + fret) mod 12`, `interval = (pitch − root) mod 12`, `label = manualLabel(type, interval)`, `family` = type's family (`highlight` → `other`, `note` → `other`), `highlighted = type ≠ "note"`, `kind = "chord"` |
| `manualLabel(type, i)` | `"♯5"` when `type = "fifth" && i = 8`; `"♭♭7"` when `type = "seventh" && i = 9`; else `formulas.labels[i]` (R-04) |
| `inRegion`, `regionFrets` | whole neck (0–17) whatever the stored region |
| `crop(ps)` (022) | unchanged: lowest–highest marked fret, at least five frets within 0–17 |
| `diagramName(c, t)` | `c.name.trim()` or `t("fretboard.manual.default_name")` |

## 7. Display text

| Where | Text |
|---|---|
| Status line, marks | "In the session it shows as: {name} · {count} notes" (`fretboard.preview`, pluralized) |
| Status line, count 0 | "In the session it shows as: no notes marked" (`fretboard.preview_empty`) |
| Position name | "String {string}, fret {fret}, {note}, {mark}" / "String {string}, fret {fret}, empty" |
| Start disabled hint | "Choose a scale or chord first" |
| Start confirmation | "Replace the {count} marks with the notes of {source}?" (pluralized) |
| Session caption (all modes) | "{name} · {count} notes" and "Frets {from}–{to}" |
| Exercise summary | `diagramName` (name or "Manual drawing") |
| Exercise list | unchanged "fretboard" material text |

# Data Model: Fretboard regions

Phase 1 of [plan.md](./plan.md). Decisions are in [research.md](./research.md) (R-01 – R-08).
This slice extends the 022 model ([022 data-model](../022-fretboard-scales-and-chords/data-model.md));
only the differences are described here.

## 1. Storage

No new column or table. The existing `exercises.fretboard jsonb NULL` object gains one key,
`region`. `NULL` is still Blank; a Blank exercise has no region.

### Migration `add_region_to_exercise_fretboards` (R-02)

Generated with `mix ecto.gen.migration add_region_to_exercise_fretboards`.

| Direction | Effect |
|---|---|
| `up` | For every row with `fretboard IS NOT NULL AND NOT (fretboard ? 'region')`: `fretboard := fretboard \|\| '{"region":{"kind":"whole","from":0,"to":17,"shape":"E","position":1}}'` |
| `down` | For every row with `fretboard ? 'region'`: `fretboard := fretboard - 'region'` |

`lock_version` is not touched by the backfill (the diagram's meaning is unchanged, FR-011, so an
open tab must not see a stale warning). The existing `exercises_fretboard_shape` check stays as it
is. No index.

## 2. Region object (`fretboard.region`)

Every sub-key is always present, whatever the kind (values not used by the kind are kept so
switching back restores them). Unknown sub-keys are refused.

| Sub-key | Type | Rule | Used by |
|---|---|---|---|
| `kind` | string | `"whole"`, `"frets"`, `"caged"`, `"nps"` | all |
| `from` | integer | 0–17, `from ≤ to` | `frets` (first fret) |
| `to` | integer | 0–17 | `frets` (last fret) |
| `shape` | string | `"C"`, `"A"`, `"G"`, `"E"`, `"D"` | `caged` |
| `position` | integer | 1–7; when `kind = "nps"`, 1–5 for `minor_pentatonic`/`major_pentatonic` | `nps` |

Cross-field rule (only when `kind = "nps"`): `mode = "scale"` and `scale ≠ "blues"`.

### Default region

`{"kind":"whole","from":0,"to":17,"shape":"E","position":1}` — for new diagrams
(`defaultConfig`), for the backfill, and when `region` is absent on decode.

### Example (G major, CAGED shape E, a previous fret range kept)

```json
{"mode":"scale","root":7,"scale":"major","chord":"major","chord_root":7,
 "extras":[],"highlights":[0],"strings":[true,true,true,true,true,true],
 "label":"interval","mirrored":false,
 "region":{"kind":"caged","from":5,"to":8,"shape":"E","position":1}}
```

## 3. Server rules (`Fretmonk.Exercises.Fretboard`)

| Function | Change |
|---|---|
| `decode/1` | After string-keying: if `"region"` is absent, put the default region (R-02); then validate. Keys must be exactly the ten 022 keys plus `region`. |
| `valid?/1` (private) | Adds `region?(map["region"], map)` with the rules of § 2. |
| `regions/0`, `shapes/0` (new) | `["whole","frets","caged","nps"]`, `["C","A","G","E","D"]` |
| `default_region/0` (new) | The default region map |
| `normalize/1` | Unchanged; `region` passes through. |
| `to_payload/2` | Unchanged (the map already contains `region`). |

Refusals (each a separate ExUnit case, all → `{:fretboard, "fretboard.error.invalid"}`): unknown
`kind`; `from`/`to` outside 0–17 or not an integer; `from > to`; `shape` not in the five; `position`
outside 1–7 or not an integer; missing or extra sub-key; `region` not a map; `kind = "nps"` with
`mode ≠ "scale"`, with `scale = "blues"`, or with `position > 5` on a pentatonic.

## 4. Client model (`assets/js/fretboard/model.ts`)

```text
type RegionKind = "whole" | "frets" | "caged" | "nps"
type Shape = "C" | "A" | "G" | "E" | "D"
type Region = {kind: RegionKind; from: number; to: number; shape: Shape; position: number}
FretboardConfig += {region: Region}
FretboardState  += {notice: RegionNotice | null}     // not stored, not serialized
type RegionNotice = "blues" | "chord" | "both"
```

- `KEYS` gains `"region"`; `serializeConfig` writes region sub-keys in the order
  `kind, from, to, shape, position`.
- `fromPayload` fills the default region when absent and drops the payload's `tuning` as before.
- `sameFretboard` compares by serialized value, so any region change (including a fallback) is an
  unsaved change.

### State transitions

| Transition | Effect |
|---|---|
| `setRegionKind(s, k)` | `kind := k`; when `k = "nps"`: refused (no-op) if `!npsAvailable`; `position := 1` if it exceeds `npsPositionCount`. Clears `notice`. |
| `setFretFrom(s, v)` | `v := clamp(v, 0, 17)`; `from := v`; if `from > to` then `to := from`. Clears `notice`. |
| `setFretTo(s, v)` | `v := clamp(v, 0, 17)`; `to := v`; if `to < from` then `from := to`. Clears `notice`. |
| `setShape(s, shape)` | `shape := shape`. Clears `notice`. |
| `setPosition(s, n)` / `stepPosition(s, ±1)` | `position := clamp(n, 1, npsPositionCount)`. Clears `notice`. |
| `setMode`, `setScale` (022) | then `reconcileRegion`: if `kind = "nps"` and not available → `kind := "whole"`, `notice := "chord" \| "both" \| "blues"`; else if `kind = "nps"` and `position > count` → `position := 1`. |
| `setRoot`, `setChordRoot`, `setChord`, `setTuning`, toggles (022) | region unchanged; notes recomputed on render (FR-015). |
| `setMode("blank")` | as 022; `notice := null`. |

Fallback notice reasons map to catalog keys `fretboard.region.notice.{blues,chord,both}`.

## 5. Derived values (`assets/js/music/theory.ts`)

| Name | Definition |
|---|---|
| `OPEN_MIDI[t]` | strings 6 → 1: Standard `40 45 50 55 59 64`; Drop D `38 45 50 55 59 64`; Half-step down `39 44 49 54 58 63` |
| `tuningOffset(t)` | 1 for `half_step_down`, else 0 |
| `cagedShift(c, t)` | `mod12(referenceRoot(c) − SHAPE_PITCH[shape] + tuningOffset(t))`, `SHAPE_PITCH = {C:0, A:9, G:7, E:4, D:2}` |
| `npsAvailable(c)` | `c.mode = "scale" && c.scale ≠ "blues"` |
| `npsPositionCount(c)` | number of scale intervals (7 or 5) |
| `npsPerString(c)` | 3 for 7-note scales, 2 for pentatonics |
| `npsPattern(c, t)` | the six-string pattern (R-06): list of `{string, fret}`, k per string, all within 0–17, start at `f` or `f + 12` |
| `regionFrets(c, t)` | `whole` → 0–17; `frets` → `from`–`to`; `caged` → `shift`–`shift+4`; `nps` → min–max fret of `npsPattern` |
| `inRegion(c, t)` | predicate `(string, fret) → boolean`: fret within `regionFrets` (whole/frets/caged), membership in `npsPattern` (nps) |
| `positions(c, t)` (022) | unchanged per-position rules, then kept only if `inRegion` |
| `crop(ps)` (022) | unchanged; applied to region-filtered positions it yields the FR-012 window |

## 6. Display text

| Where | Whole neck | Other region |
|---|---|---|
| Status line, notes | "In the session it shows as: {name} · {count} notes" | … " · Frets {from}–{to}" (region frets) |
| Status line, none | "In the session it shows as: no notes marked" | "… no notes marked · Frets {from}–{to}" |
| Region hint | "Shows the notes on every fret, 0 to 17." | "Frets {from}–{to}" (+ "Position {n} of {count}" for nps) |
| Session caption | "Frets {from}–{to}" of the cropped window (022, unchanged) | same |

Turning strings off changes the count, never the stated region frets.

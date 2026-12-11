# Data Model: Fretboard scales, chords and degrees

Phase 1 of [plan.md](./plan.md). The decisions behind it are in [research.md](./research.md)
(R-01 – R-04, R-06, R-07, R-11 – R-13).

## 1. `exercises`: new column

A migration created with `mix ecto.gen.migration add_fretboard_to_exercises` adds:

| Column | Type | Null | Default | Check constraint (name) |
|---|---|---|---|---|
| `fretboard` | `jsonb` | yes | `NULL` | `exercises_fretboard_shape`: `fretboard IS NULL OR jsonb_typeof(fretboard) = 'object'` |

- `NULL` = Blank (no diagram). Every existing exercise and team template becomes Blank, so no data
  migration is needed.
- No index: nothing filters or sorts by the diagram; the list only computes `fretboard IS NOT NULL`
  on a column already in the row.
- `down` drops the column. `lock_version` is unchanged; every save (including a diagram-only
  change) already increments it, so the stale-tab warning covers the diagram.

### Schema (`Fretmonk.Exercises.Exercise`)

```text
field :fretboard, :map                              # nil | normalized config (§ 2), string keys
field :has_fretboard, :boolean, virtual: true       # filled by list queries (R-13)
```

`"fretboard"` (or `:fretboard`) in attrs is handed to `Fretboard.put_change/2` (§ 3); when absent,
the stored value is untouched (same rule as `tablature` and `clips`). `template_changeset/2` does
not cast it (templates stay Blank). The column is added to the `select_merge`/`select` lists of
`Plans.day_blocks`, `Plans.insert_copy/2` and `Gallery.locked_templates`.

## 2. Fretboard configuration (stored object)

Every key is always present (R-02). Unknown keys are refused.

| Key | Type | Rule | Meaning |
|---|---|---|---|
| `mode` | string | `"scale"`, `"chord"`, `"both"` | What to show; `"both"` is "Scale + chord" (layers). Blank is not stored (column `NULL`). |
| `root` | integer | 0–11 (C = 0 … B = 11) | Root in scale and chord modes; **scale root** in `both`. |
| `scale` | string | one of the 12 scale ids (R-02) | Used in `scale` and `both`; kept as given in `chord`. |
| `chord` | string | one of the 16 chord ids (R-02) | Used in `chord` and `both`; kept as given in `scale`. |
| `chord_root` | integer | 0–11 | Chord root in `both`; kept as given otherwise. |
| `extras` | integer[] | each 0–11, unique, sorted, ⊄ base after normalization | Added intervals ("extra"). |
| `highlights` | integer[] | each 0–11, unique, sorted, ⊆ base ∪ extras, contains 0 | Highlighted intervals. |
| `strings` | boolean[] | exactly 6, string 1 (highest) first | String on/off. |
| `label` | string | `"interval"`, `"note"` | Note text. No "none" option (constitution V). |
| `mirrored` | boolean | — | Left-handed mirror. |

Intervals are semitones from the **reference root**: `root` in `scale`/`chord`, `chord_root` in
`both`.

### Example (stored, A minor 7th over C major, layers)

```json
{"mode":"both","root":0,"scale":"major","chord":"min7","chord_root":9,
 "extras":[],"highlights":[0,3],"strings":[true,true,true,true,true,false],
 "label":"note","mirrored":true}
```

### Default configuration (client, first non-Blank pick)

`{mode: <picked>, root: 0, scale: "major", chord: "major", chord_root: 0, extras: [], highlights: [0],
strings: [true × 6], label: "interval", mirrored: false}`.

## 3. Formulas and `Fretmonk.Exercises.Fretboard` (pure, no Repo)

### `assets/js/music/formulas.json` (single source, R-03)

```text
{
  "labels":  ["1","♭2","2","♭3","3","4","♭5","5","♭6","6","♭7","7"],
  "scales":  {"<id>": {"intervals": [..], "spelling": {"<semitone>": "<label>"}}, ...},
  "chords":  {"<id>": {"intervals": [..], "spelling": {...}}, ...},
  "families": {"third": ["♭3","3"], "fifth": ["♭5","5","♯5"], "seventh": ["♭♭7","♭7","7"]}
}
```

| Scale id | Intervals | Spelling overrides |
|---|---|---|
| `major` | 0 2 4 5 7 9 11 | — |
| `dorian` | 0 2 3 5 7 9 10 | — |
| `phrygian` | 0 1 3 5 7 8 10 | — |
| `lydian` | 0 2 4 6 7 9 11 | 6 → ♯4 |
| `mixolydian` | 0 2 4 5 7 9 10 | — |
| `minor` | 0 2 3 5 7 8 10 | — |
| `locrian` | 0 1 3 5 6 8 10 | — |
| `harmonic_minor` | 0 2 3 5 7 8 11 | — |
| `melodic_minor` | 0 2 3 5 7 9 11 | — |
| `minor_pentatonic` | 0 3 5 7 10 | — |
| `major_pentatonic` | 0 2 4 7 9 | — |
| `blues` | 0 3 5 6 7 10 | — |

| Chord id | Intervals | Spelling overrides |
|---|---|---|
| `major` | 0 4 7 | — |
| `minor` | 0 3 7 | — |
| `diminished` | 0 3 6 | — |
| `augmented` | 0 4 8 | 8 → ♯5 |
| `sus2` | 0 2 7 | — |
| `sus4` | 0 5 7 | — |
| `maj7` | 0 4 7 11 | — |
| `dom7` | 0 4 7 10 | — |
| `min7` | 0 3 7 10 | — |
| `half_dim` | 0 3 6 10 | — |
| `dim7` | 0 3 6 9 | 9 → ♭♭7 |
| `min_maj7` | 0 3 7 11 | — |
| `maj6` | 0 4 7 9 | — |
| `min6` | 0 3 7 9 | — |
| `add9` | 0 2 4 7 | 2 → 9 |
| `dom9` | 0 2 4 7 10 | 2 → 9 |

### Server functions

| Function | Contract |
|---|---|
| `modes/0`, `scales/0`, `chords/0`, `labels/0` | id lists (compile-time from `formulas.json`) |
| `base/1` | config → `MapSet` of base intervals: scale (`scale` mode), chord (`chord`), chord ∪ (scale shifted by `root − chord_root` mod 12) (`both`) |
| `decode/1` | `"blank"` → `{:ok, nil}`; JSON string or map → `{:ok, config}` or `:error` |
| `normalize/1` | extras := sort(uniq(extras) − base); highlights := sort(uniq(highlights ∩ (base ∪ extras)) ∪ {0}) |
| `put_change/2` | `(changeset, raw)`: decode + validate + normalize → `put_change(:fretboard, map_or_nil)`, or `add_error(:fretboard, "fretboard.error.invalid")` |
| `has_diagram?/1` | exercise → `fretboard != nil` |
| `to_payload/2` | `(fretboard, tuning)` → `nil` or config map plus `tuning` (practice-payload contract) |

Validation (any failure refuses the whole save; spec "What does the server accept?"):

1. Top level is exactly the ten keys of § 2; any other key (`region`, `frets`, `caged`, `manual`,
   `notes_per_string`, …) is refused.
2. `mode ∈ modes()`, `scale ∈ scales()`, `chord ∈ chords()`, `label ∈ ["interval","note"]`.
3. `root`, `chord_root` integers 0–11.
4. `extras`, `highlights` lists of integers 0–11 (length ≤ 12 each).
5. `strings` list of exactly 6 booleans; `mirrored` boolean.

## 4. Derived values (client `music/theory.ts`)

- **Reference root** `r` = `root` (`scale`, `chord`) or `chord_root` (`both`).
- **Open pitch** of strings 1→6: Standard `4 11 7 2 9 4`; Drop D `4 11 7 2 9 2`; Half-step down
  `3 10 6 1 8 3`.
- **Pitch** at (string s, fret f) = `(open[s] + f) mod 12`; **interval** = `(pitch − r) mod 12`.
- **Kind** of a shown interval: `chord` (chord mode / chord part of `both`), `scale` (scale mode or
  scale-only in `both`), `extra`.
- **Label**: overrides of the active formula (chord's in `both`) else `labels[interval]`.
- **Family**: `root` (interval 0), `third`, `fifth`, `seventh` (by label), else `other`.
- **Mark** of a position: `highlighted-<family>` (filled), `note` (hollow), `layer` (scale-only in
  `both`, not highlighted).
- **Positions**: frets 0–17 × enabled strings, where interval ∈ base ∪ extras.
- **Count** = number of positions (FR-015). **Has notes** = count > 0.
- **Crop** (session): lo/hi = min/max fret of positions; if `hi − lo + 1 < 5` then `hi = lo + 4`;
  if `hi > 17` then `hi = 17, lo = 13`.
- **Name**: `scale` → "{root} {scale}"; `chord` → "{root} {chord}"; `both` → "{chord_root} {chord}
  over {root} {scale}"; note names with sharps.
- **Seventh present**: some shown label in the seventh family. **Add seventh** target: 10 (♭7) if
  3 (♭3) is shown, else 11 (7).

## 5. Client state (`assets/js/fretboard/model.ts`)

```text
FretboardState = {
  config: FretboardConfig | null     // null = Blank
  lastConfig: FretboardConfig | null // restored when leaving Blank before saving
  tuning: Tuning
  focus: {string: 1..6, fret: 0..17}
}
```

| Transition | Effect |
|---|---|
| `setMode(m)` | `"blank"` → config null, lastConfig kept; first non-blank → default config; `scale/chord → both`: `chord_root := root` (chord kept, `major` if never chosen); `both → scale/chord`: `root := chord_root` |
| `setRoot`, `setChordRoot`, `setScale`, `setChord` | change one field, then `normalize` |
| `toggleExtra(i)` | i ∉ base: add/remove; removing also drops its highlight |
| `toggleHighlight(i)` | i shown and i ≠ 0: toggle |
| `highlightFamily(f)` | add every shown interval of family f (no-op if none) |
| `highlightAll()` | highlights := base ∪ extras |
| `clearExtras()` | extras := [], highlights := [0] |
| `addSeventh()` | only when no seventh shown: add & highlight 10 if 3 shown else 11 |
| `toggleString(s)`, `setLabel(l)`, `toggleMirror()` | change one field |
| `setTuning(t)` | recompute only (config unchanged) |
| `moveFocus(dir)` | arrows with edge stops; Left/Right swapped when mirrored |
| `serialize()` | `"blank"` or the JSON of the normalized config |
| `fromPayload(p)` | state from the server value; lastConfig = config |

Baseline (unsaved changes): `ExerciseEditor` compares `#exercise_fretboard` with the `fretboard`
entry of `data-baseline` (`"blank"` or the stored JSON), by value.

## 6. Block tools

`Fretmonk.Plans.Tool`: `@settable` becomes `[:metronome, :fretboard_scales]`. `blocks.tools` is
unchanged (the value already exists in `Ecto.Enum`).

## 7. Practice block (load reply addition)

`PracticeBlock.fretboard: null | FretboardConfig & {tuning}` — `null` when the exercise has no
diagram (contracts/practice-payload.md).

## 8. Copy

`Plans.insert_copy/2` writes the source's `fretboard` into the new exercise row (`jsonb` value copy,
no reference kept), so later edits of either never affect the other.

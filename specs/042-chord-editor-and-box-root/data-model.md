# Data Model: Chord Editor and Box Root (042)

Phase 1 of [plan.md](plan.md). Extends `specs/041-add-chord-diagrams-and-move/data-model.md`;
sections not repeated here are unchanged.

## 1. Stored data (PostgreSQL)

### 1.1 `exercises.chords` (existing jsonb, unchanged column)

Each element gains two optional keys and a wider finger domain. No migration rewrites rows.

```json
{
  "name": "Am7",
  "starting_fret": 5,
  "strings": [
    {"state": "fretted", "row": 1, "finger": 1},
    {"state": "fretted", "row": 3, "finger": 3},
    {"state": "fretted", "row": 1, "finger": 1},
    {"state": "fretted", "row": 1, "finger": 1},
    {"state": "fretted", "row": 1, "finger": 1},
    {"state": "fretted", "row": 1, "finger": 1}
  ],
  "barre": {"row": 1, "from": 6},
  "root": "A",
  "variation": "m7"
}
```

| Key | Type | Rule |
|---|---|---|
| `name` | string | 1–30 code points after trim (041) |
| `starting_fret` | integer | 1–15 (041) |
| `strings` | 6 objects, 6th first | `muted` / `open` / `fretted` with `row` 1–5 (041) |
| `strings[].finger` | integer or string | **1, 2, 3, 4 or `"T"`** (thumb); only on fretted strings; optional |
| `barre` | object or null | `row` 1–5, `from` 2–6 (real string number) (041) |
| `root` | string, optional | one of `C C# D D# E F F# G G# A A# B` |
| `variation` | string, optional | one of `maj m 7 maj7 m7 sus2 sus4 6 m6 add9 9 dim m7b5 dim7 aug 5` |

Validation (`Fretmonk.Exercises.Chords.valid_chord?/1`):
- Allowed key sets: `{name, starting_fret, strings}` ∪ optional `barre` ∪ optional pair
  `{root, variation}`. A chord with exactly one of `root`/`variation` (or one of them `nil` and the
  other set) is invalid.
- Unknown root, unknown variation, or a finger outside `1..4 ∪ {"T"}` is invalid.
- Any invalid element → `{:error, :invalid}` → changeset error `chords.error.invalid` on
  `:chords`; the whole save fails (FR-028).

Normalization (`Chords.normalize/1`, idempotent): keeps `root`/`variation` when both are present;
drops both when both are `nil`; trims the name; drops absent fingers.

### 1.2 `exercises.chord_label_mode` (new column)

| Column | Type | Default | Constraint |
|---|---|---|---|
| `chord_label_mode` | `text NOT NULL` | `'notes'` | `exercises_chord_label_mode_valid`: `chord_label_mode IN ('notes','intervals')` |

Migration `add_chord_label_mode_to_exercises` (created with `mix ecto.gen.migration
add_chord_label_mode_to_exercises`): `up` adds the column and the check; `down` drops both.
Existing rows take the default `notes`.

Schema: `field :chord_label_mode, Fretmonk.Exercises.ChordLabelMode, default: :notes`.

| Function | Input | Result |
|---|---|---|
| `ChordLabelMode.cast/1` | `"notes"`, `"intervals"`, `:notes`, `:intervals` | `{:ok, atom}` |
| `ChordLabelMode.cast/1` | anything else | `:error` → changeset error `chords.error.label_mode` |
| `ChordLabelMode.load/1` | `"intervals"` | `{:ok, :intervals}` |
| `ChordLabelMode.load/1` | any other value (`"notes"`, `"fingers"`, `nil`, …) | `{:ok, :notes}` |
| `ChordLabelMode.read/1` | any term from a jsonb document | `"intervals"` or `"notes"` (string) |

Absent `chord_label_mode` in the editor params leaves the stored value untouched (same rule as
`chords`, 041 data-model § 1.5).

### 1.3 Documents carrying the mode

| Document | Key | Written | Read |
|---|---|---|---|
| Publication snapshot exercise | `"chord_label_mode"` | only when `"intervals"` | `ChordLabelMode.read/1` (absent → notes) |
| Data export exercise | `"chord_label_mode"` | always (`"notes"` / `"intervals"`) | export only |
| Team content input item | `"chord_label_mode"` | optional | `notes` or `intervals`; other value → problem `chord_label_mode_invalid` |
| Session payload block | `chord_label_mode` | always | client: absent/unknown → `"notes"` |

## 2. Chord theory (client, not stored)

`assets/js/music/chords.ts`.

### 2.1 Pitch classes and names

`NOTE_NAMES = ["C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B"]` (display);
`ROOT_IDS = ["C","C#",…,"B"]` (storage). `rootIndex(id)`, `rootId(pc)`, `noteName(pc)`.
Standard tuning open pitch classes, 6th → 1st: `[4, 9, 2, 7, 11, 4]`.

`pitchClass(chord, i)` = `null` when muted; `open[i]` when open;
`(open[i] + starting_fret + row − 1) mod 12` when fretted.

### 2.2 Variation

| id | symbol | semitones | omittable | name key |
|---|---|---|---|---|
| `maj` | (none) | 0 4 7 | — | `fretboard.chord.major` |
| `m` | m | 0 3 7 | — | `fretboard.chord.minor` |
| `7` | 7 | 0 4 7 10 | 7 | `fretboard.chord.dom7` |
| `maj7` | maj7 | 0 4 7 11 | 7 | `fretboard.chord.maj7` |
| `m7` | m7 | 0 3 7 10 | 7 | `fretboard.chord.min7` |
| `sus2` | sus2 | 0 2 7 | — | `fretboard.chord.sus2` |
| `sus4` | sus4 | 0 5 7 | — | `fretboard.chord.sus4` |
| `6` | 6 | 0 4 7 9 | 7 | `fretboard.chord.maj6` |
| `m6` | m6 | 0 3 7 9 | 7 | `fretboard.chord.min6` |
| `add9` | add9 | 0 4 7 2 | — | `fretboard.chord.add9` |
| `9` | 9 | 0 4 7 10 2 | 7 | `fretboard.chord.dom9` |
| `dim` | dim | 0 3 6 | — | `fretboard.chord.diminished` |
| `m7b5` | m7♭5 | 0 3 6 10 | — | `fretboard.chord.half_dim` |
| `dim7` | dim7 | 0 3 6 9 | — | `fretboard.chord.dim7` |
| `aug` | + | 0 4 8 | — | `fretboard.chord.augmented` |
| `5` | 5 | 0 7 | — | `fretboard.chord.power` (new) |

`autoName(root, variation)` = `noteName(root) + symbol` ("Am7", "C", "F♯dim").

### 2.3 Interval label (FR-029)

`INTERVALS = ["1","♭2","2","♭3","3","4","♭5","5","♯5","6","♭7","7"]`;
`intervalLabel(pc, root, variation)` = `"9"` when `(pc − root) mod 12 = 2` and the variation is
`add9` or `9`, else `INTERVALS[(pc − root) mod 12]`.

### 2.4 Suggested shape (computed)

```ts
type SuggestedShape = {
  starting_fret: number
  strings: StringState[]   // with fingers
  barre: Barre | null      // from = real string number
  caption: {kind: "open"} | {kind: "fret"; fret: number} | {kind: "barre"; fret: number}
}
```

`suggestShapes(root, variation): SuggestedShape[]` — at most six; rules and ranking in
research.md R-06. Memoized per pair.

### 2.5 Recognition

`recognize(chord): {root: number; variation: VariationId; name: string} | null` — research.md R-07.
`heardNotes(chord): string[]` — distinct note names of sounding strings in string order.

## 3. Editor state (client)

`assets/js/chords/model.ts`, extending 041 data-model § 2.

| Field | Type | Initial | Notes |
|---|---|---|---|
| `chords` | `Chord[]` | stored list | `Chord` gains `root?`, `variation?`, `finger: 1-4 \| "T"` |
| `labelMode` | `"notes" \| "intervals"` | stored mode | mirrored into `#exercise_chord_label_mode` |
| `root` | `RootId` | `"C"` | draft |
| `variation` | `VariationId` | `"maj"` | draft |
| `name` | string | `"C"` | draft |
| `nameAuto` | boolean | `true` | draft |
| `startingFret`, `strings`, `barre`, `selected`, `editing`, `touched`, `error` | as 041 | | |

Derived (never stored): `autoName`, `shapes = suggestShapes(root, variation)`,
`pressedShape = index of shapes where sameShape`, `guess = recognize(draft)`,
`canAdopt = guess ≠ null ∧ (guess.root ≠ root ∨ guess.variation ≠ variation ∨ guess.name ≠ name)`,
`customName = ¬nameAuto ∧ name ≠ autoName`.

### 3.1 Transitions

| Transition | Changes | Keeps | Marks draft touched |
|---|---|---|---|
| `setRoot(r)` / `setVariation(v)` | root/variation; name if `nameAuto` | strings, fingers, barre, starting fret | yes |
| `setName(text)` | name; `nameAuto = false` | everything else | yes |
| `restoreAutoName()` | name = autoName; `nameAuto = true` | | yes |
| `applyShape(s)` | starting fret, strings (with fingers), barre; `selected = null` | name, root, variation | yes |
| `adoptRecognized(g)` | root, variation, name; `nameAuto = (g.name === autoName(g))` | shape | yes |
| `pressCell` / `pressMarker` | as 041, and clears that string's finger | | yes |
| `setFinger(f)` | `f ∈ {null,1,2,3,4,"T"}` on the ringed fretted string | | yes |
| `setLabelMode(m)` | `labelMode` | draft | no (exercise dirtiness comes from the hidden input) |
| `submit()` | adds/saves `toStored(draft)` (always with root and variation) → blank draft | root, variation | resets |
| `reset()` (Clear / Cancel editing) | blank draft | root, variation | resets |
| `edit(i)` | loads chord; root/variation from chord or `C`/`maj`; `nameAuto` iff chord has root ∧ name = auto | | no |

Blank draft: all strings muted, starting fret 1, no barre, no fingers, `name = autoName`,
`nameAuto = true`, `selected = null`, `editing = null`, `error = null`.

## 4. Session view state (client, not persisted)

`Material` instance field `chordLabelMode`, set to `block.chordLabelMode` each time a block's
material is shown; changed only by the session control; never written to IndexedDB,
`localStorage` or the server.

## 5. State transitions of the label mode

```text
stored (column) ──load──▶ editor hidden input ──toggle──▶ unsaved ──Save──▶ stored
       │
       └──payload──▶ session Material.chordLabelMode ──toggle──▶ (view only; reset on next show)
```

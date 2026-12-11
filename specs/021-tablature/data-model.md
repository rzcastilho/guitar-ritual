# Data Model: Tablature

Phase 1 of [plan.md](./plan.md). The decisions behind it are in [research.md](./research.md)
(R-01, R-02, R-05, R-06, R-07).

## 1. `exercises`: new columns

A migration created with `mix ecto.gen.migration add_tablature_to_exercises` adds the columns
below. Their defaults give every existing exercise and template a blank tablature, so no data
migration is needed.

| Column | Type | Null | Default | Check constraint (name) |
|---|---|---|---|---|
| `tuning` | `text` | no | `'standard'` | `exercises_tuning_valid`: `tuning IN ('standard','drop_d','half_step_down')` |
| `tab_signature` | `text` | no | `'4/4'` | `exercises_tab_signature_valid`: `tab_signature IN ('4/4','3/4','6/8')` |
| `tab_measures` | `integer` | no | `2` | `exercises_tab_measures_range`: `tab_measures BETWEEN 1 AND 16` |
| `tab_notes` | `jsonb` | no | `'[]'::jsonb` | `exercises_tab_notes_shape`: `jsonb_typeof(tab_notes) = 'array' AND jsonb_array_length(tab_notes) <= 1536` |

- There are no new indexes, because nothing filters or sorts by these columns.
- The `down` migration drops the four columns.
- `lock_version` is unchanged, and every save, including one that only changes the tablature,
  already increments it.

### Schema (`Fretmonk.Exercises.Exercise`)

```text
field :tuning, Ecto.Enum, values: [:standard, :drop_d, :half_step_down], default: :standard
field :tab_signature, :string, default: "4/4"
field :tab_measures, :integer, default: 2
embeds_many :tab_notes, Fretmonk.Exercises.TabNote, on_replace: :delete
field :has_tablature, :boolean, virtual: true      # filled by list queries (R-10)
```

`tuning` is cast by `Exercise.changeset/2`; an unknown value adds `{:tuning, "tablature.error.tuning_invalid"}`.
`"tablature"` in attrs is handed to `Tablature.put_changes/2` (§ 3); when absent, the four stored
values are untouched. `template_changeset/2` does not cast them (templates stay blank).

## 2. `TabNote` (embedded, no primary key)

Stored form, one JSON object per note in `tab_notes`, kept sorted by `(position, string)` so equal
tablatures are byte-equal:

| Field | Type | Rule |
|---|---|---|
| `string` | integer | 1–6; 1 is the highest string, drawn at the top |
| `position` | integer | staff position, 1 … `tab_measures × per_measure(tab_signature)` |
| `fret` | integer or null | 0–24 when not muted; null when muted |
| `muted` | boolean | true ⇒ `fret` null and `technique` null |
| `technique` | string or null | one of `"h"`, `"p"`, `"/"`, `"b"`, `"~"`; only on a fretted (not muted) note |

At most one note per `(string, position)` (DM-5). An empty position is the absence of a note.

## 3. `Fretmonk.Exercises.Tablature` (pure, no Repo)

| Function | Contract |
|---|---|
| `signatures/0` | `["4/4", "3/4", "6/8"]` |
| `per_measure/1` | `"4/4" → 16`, `"3/4" → 12`, `"6/8" → 12` |
| `max_measures/0`, `min_measures/0` | `16`, `1` |
| `default/0` | `%{signature: "4/4", measures: 2, notes: []}` |
| `beats/1` | `"4/4" → [{1,1},{5,2},{9,3},{13,4}]`, `"3/4" → [{1,1},{5,2},{9,3}]`, `"6/8" → [{1,1},{3,2},{5,3},{7,4},{9,5},{11,6}]` (`{position_in_measure, label}`) |
| `decode/1` | form string (JSON, contracts/editor-form.md § 1) or map → `{:ok, %{signature, measures, notes}}` or `:error` |
| `put_changes/2` | `(changeset, raw)`: decode + validate → `put_change` of `tab_signature`, `tab_measures`, `tab_notes` (sorted), or `add_error(:tablature, "tablature.error.invalid")` |
| `has_notes?/1` | exercise → `tab_notes != []` |
| `to_payload/1` | exercise → compact map for the client (contracts/editor-form.md § 2, practice-payload.md) |
| `locate/2` | `(position, signature)` → `{measure, position_in_measure}` |

Validation (every rule refuses the whole tablature; FR-016, SC-002):

1. Top level is exactly `signature`, `measures`, `notes`; no other keys.
2. `signature ∈ signatures()`; `measures` integer in 1–16.
3. `notes` is a list of length ≤ `measures × per_measure` × 6 (and ≤ 1536).
4. Each note is `[string, position, fret_or_x, technique_or_null]`: `string` integer 1–6;
   `position` integer `1 … measures × per`; `fret_or_x` integer 0–24 or the string `"x"`;
   `technique_or_null` null or one of the five marks; `"x"` with a technique is refused.
5. No two notes share `(string, position)`.

## 4. Derived values

- **per** = `per_measure(signature)`; **capacity** = `measures × per`.
- **measure** of a note = `div(position − 1, per) + 1`; **position in measure** = `rem(position − 1, per) + 1`.
- **Visible** note: `position ≤ capacity`. **Hidden** note (client only): `position > capacity`.
- **Has tablature**: at least one stored note. Drives the library material line, the editor
  summary ("Written"/"Blank"), and whether practice shows the staff.
- **String names** come from the tuning (client `music/theory.ts`):

| Tuning id | Display (EN / PT) | Strings 1 → 6 (top → bottom) |
|---|---|---|
| `standard` | Standard / Padrão | e B G D A E |
| `drop_d` | Drop D / Drop D | e B G D A D |
| `half_step_down` | Half-step down / Meio tom abaixo | e♭ B♭ G♭ D♭ A♭ E♭ |

## 5. Client state (`assets/js/tablature/model.ts`)

```text
TabState = {
  signature: "4/4" | "3/4" | "6/8"
  measures: 1..16
  tuning: "standard" | "drop_d" | "half_step_down"
  notes: Map<"s:p", {string, position, fret: number | null, muted: boolean, technique: Mark | null}>
  selection: {string: 1..6, position: number} | null
  sequence: {string, position, first: number} | null     // two-digit entry in progress
}
```

Transitions (each returns a new state; contracts/tablature-model.md gives the table):

| Transition | Effect |
|---|---|
| `select(s, p)` | selection = (s, p); ends sequence |
| `move(dir)` | arrows with edge stops; ends sequence |
| `digit(d)` | two-digit rule (research R-14); needs selection; never moves selection |
| `erase()` | deletes the note at selection; ends sequence |
| `toggleTechnique(m)` | on fretted note: set / replace / remove; else no-op |
| `toggleMuted()` | empty or fretted → muted; muted → erased |
| `addMeasure()` | measures + 1 up to 16 (hidden notes that now fit reappear) |
| `removeMeasure()` | measures − 1 down to 1; deletes notes with position > new capacity (visible in the removed measure and every hidden note); selection clamp |
| `clear()` | deletes all notes, visible and hidden |
| `hiddenAfter(sig)` | count of notes with position > `measures × per(sig)` (for the warning) |
| `setSignature(sig)` | changes signature only; notes kept; selection clamp |
| `setTuning(t)` | changes tuning only |
| `serialize()` | form value of the visible notes (contracts/editor-form.md § 1) |
| `fromPayload(p)` | state from server payload; selection null |

Baseline (unsaved-changes): the `ExerciseEditor` hook compares `serialize()` and `tuning` with the
`tablature` and `tuning` entries of the form's `data-baseline` (contracts/editor-form.md § 3).

## 6. Practice block (load reply addition)

`PracticeBlock.tablature: null | {tuning, signature, measures, notes: [string, position, fret | "x", technique | null][]}`,
`null` whenever the exercise has no stored notes (contracts/practice-payload.md).

## 7. Copy (plan copy from the gallery)

`Plans.insert_copy/2` writes `tuning`, `tab_signature`, `tab_measures`, `tab_notes` of the source
template into the user's new exercise row. No reference to the source is kept, so later edits of
either row never affect the other.

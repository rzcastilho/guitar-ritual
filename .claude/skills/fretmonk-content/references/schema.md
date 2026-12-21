# Content schema and limits

Source of truth (read the module when a rule here seems to disagree with an error):
`lib/fretmonk/templates/input.ex`, `lib/fretmonk/templates/material_input.ex`,
`lib/fretmonk/gallery/plan_input.ex`, `lib/fretmonk/exercises/{tablature,fretboard,chords}.ex`.
Unknown keys are refused at every level. Numbers must be JSON integers (`90`, not `"90"`).

`examples.json` (beside this file) is a valid content file with one template per material shape:
`example-tab-variations` (three labelled tablatures, `both` diagram with extras, `frets` region),
`example-drop-d-riff` (tuning, 6/8, simultaneous and muted notes, slide, `manual` diagram with
marks), `example-3nps-major` (`nps` region), `example-barre-chords` (barre, starting fret, thumb,
`chord_label_mode`), `example-media` (clips and audio, minimal and full). It is a shape reference
only: never push it, and never reuse its keys or links.

Contents: Request · Template · Tablature · Fretboard diagram · Chords · Clips and audio · Plan · Blocks

## Request

`{ "templates": [...], "plans": [...] }` — at least one non-empty; ≤ 200 templates, ≤ 100 plans,
body ≤ 1,000,000 bytes. Keys are unique within each list. Templates are applied before plans.
A resend is a **full replacement** per key: anything not sent (a language, a clip, the tablature)
is removed.

## Template

| Field | Rule |
|---|---|
| `key` | `^[a-z0-9][a-z0-9-]{0,63}$`; permanent identity, choose it to last |
| `category` | `warm_up` `technique` `theory` `repertoire` `improvisation` `ear_training` |
| `default_duration_minutes` | 5, 10, … 120 |
| `default_start_bpm`, `default_target_bpm` | integer 40–240 (both required) |
| `texts` | `{ "pt": {name, instructions}, "en": {…} }`; name 1–100 chars, instructions ≤ 10,000 (optional) |
| `tuning` | `standard` (default) `drop_d` `half_step_down` |
| `tablature` **or** `tablatures` | one tablature, or a list of 1–8 labelled ones; not both |
| `fretboard` | diagram object, see below |
| `chords`, `chord_label_mode` | ≤ 12 chords; mode `notes` (default) or `intervals` |
| `clips`, `audio_items` | ≤ 20 each |

## Tablature

`{ "signature": "4/4" | "3/4" | "6/8", "measures": 1–16, "notes": [[string, position, fret, technique], …] }`

- `string`: 1 (high e) to 6 (low E).
- `position`: 1-based slot on the staff, counted across measures. A measure has **16 slots in
  4/4** (sixteenth notes: beats at 1, 5, 9, 13; eighths at 1, 3, 5, …) and **12 slots in 3/4 and
  6/8** (3/4: beats at 1, 5, 9; 6/8: eighths at 1, 3, 5, 7, 9, 11). Measure 2 of 4/4 starts at 17.
  `position ≤ measures × slots`.
- `fret`: 0–24, or `"x"` for a muted note (then technique must be `null`).
- `technique`: `null`, `"h"` hammer-on, `"p"` pull-off, `"/"` slide, `"b"` bend, `"~"` vibrato.
  The mark sits on the note that carries it; see `assets/js/tablature/` if the drawing matters.
- One note per (string, position). Notes on the same position sound together (a chord).
- All four elements are required in every note: `[6, 1, 5, null]`.

`tablatures` (variations, e.g. "Ascending" / "Descending"): each element has **exactly**
`signature`, `measures`, `notes`, `label`, `tempo_hint`. `label` 1–40 chars, required and unique
(case-insensitive) when there are two or more; `tempo_hint` `null` or 40–240.

Sanity-check a tab before validating: the validator cannot tell a wrong note from a right one.
Count the slots (four sixteenths per beat), and confirm each fret against the scale you mean.

## Fretboard diagram

All of these keys are required (`region`, `marks`, `name` may be omitted and default):

```json
{ "mode": "scale", "root": 9, "scale": "minor_pentatonic", "chord": "minor", "chord_root": 9,
  "extras": [], "highlights": [0], "strings": [true, true, true, true, true, true],
  "label": "interval", "mirrored": false,
  "region": { "kind": "caged", "from": 0, "to": 17, "shape": "E", "position": 1 } }
```

- `mode`: `scale` | `chord` | `both` | `manual`. `scale` and `chord` ids must be valid in every
  mode, even when unused.
- `root`, `chord_root`: pitch class 0–11 (C=0, C#=1, D=2, D#=3, E=4, F=5, F#=6, G=7, G#=8, A=9,
  A#=10, B=11).
- `scale`: `major` `minor` `minor_pentatonic` `major_pentatonic` `blues` `dorian` `phrygian`
  `lydian` `mixolydian` `locrian` `harmonic_minor` `melodic_minor`.
- `chord`: `major` `minor` `dom7` `maj7` `min7` `min_maj7` `maj6` `min6` `sus2` `sus4` `add9`
  `dom9` `diminished` `dim7` `half_dim` `augmented`.
- `extras`, `highlights`: lists of intervals 0–11 in semitones from the reference root — `root`
  in `scale`/`chord` mode, `chord_root` in `both` mode (extra tones to
  show; tones to emphasize — the root 0 is always highlighted).
- `strings`: six booleans, which strings are shown, **1st (high e) first** — the opposite order of
  a chord's `strings`.
- `label`: `interval` | `note`. `mirrored`: boolean (left-handed view).
- `region`: all five keys. `kind` `whole` | `frets` | `caged` | `nps`; `from` ≤ `to`, both 0–17;
  `shape` `C` `A` `G` `E` `D`; `position` 1–7. `nps` only in `scale`/`manual` mode, never with
  `blues`, and `position` ≤ 5 for the pentatonics.
- `marks` (manual drawing): `[{ "string": 1–6, "fret": 0–17, "type": "note" | "root" | "third" |
  "fifth" | "seventh" | "highlight" }]`, one per (string, fret). `name`: ≤ 60 chars.

## Chords

```json
{ "name": "C", "starting_fret": 1, "barre": null, "root": "C", "variation": "maj",
  "strings": [ {"state": "muted"}, {"state": "fretted", "row": 3, "finger": 3},
               {"state": "fretted", "row": 2, "finger": 2}, {"state": "open"},
               {"state": "fretted", "row": 1, "finger": 1}, {"state": "open"} ] }
```

- `strings`: exactly six, **6th string first**. `muted` and `open` carry only `state`; `fretted`
  needs `row` 1–5 (relative: real fret = `starting_fret + row − 1`) and may carry `finger`
  1–4 or `"T"`.
- `starting_fret` 1–15. `name` 1–30 chars. At least one fretted string or a barre.
- `barre`: `null` or `{ "row": 1–5, "from": 2–6 }`; `from` is the string number where the barre
  starts (6 = full barre), running to the 1st string. The barre only draws the bar: each string
  it sounds must also be `fretted` on that row, or the chord is read as missing those notes.
- `root` + `variation` are optional but go together: root `C C# D D# E F F# G G# A A# B`;
  variation `maj m 7 maj7 m7 sus2 sus4 6 m6 add9 9 dim m7b5 dim7 aug 5`.

## Clips and audio

- `clips`: `{ url, start_seconds, end_seconds, name, loop }` — `url` a YouTube link (required);
  times integers 0–43,200 with end > start; `name` ≤ 100; `loop` boolean. Only `url` is
  required; a missing start counts as 0 and a missing end plays to the end.
- `audio_items`: same plus `kind` `backing` (default) | `reference`; `url` a complete `https`
  link ≤ 2,048 chars.

## Plan

| Field | Rule |
|---|---|
| `key` | same format as a template key; separate namespace |
| `level` | `beginner` `intermediate` `advanced` |
| `topics` | ≥ 1, no repeats: `technique` `scales` `chords` `rhythm` `improvisation` `music-theory` `ear-training` `repertoire` |
| `texts` | `{ "pt": {title, description}, "en": {…} }`; title 1–100, description ≤ 10,000. No `pt` → hidden from the gallery |
| `blocks` | ≥ 1 |

## Blocks

`{ "template", "day", "position", "duration_minutes", "start_bpm", "target_bpm", "tools" }`

- `template`: key of a template with a `pt` name, in this request or already loaded.
- `day` 1–7 (1 = Monday); a day with no block is a rest day.
- `position` 1–30, unique within the day; the order of the session.
- `duration_minutes` 5, 10, … 120. `start_bpm`, `target_bpm` 40–240, both required.
- `tools`: `[]` or `["metronome"]` (the only tool a ready-made plan may carry).

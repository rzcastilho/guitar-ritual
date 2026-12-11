# Contract: music-theory and fretboard model functions

Extends [023 theory-and-model](../../023-fretboard-regions/contracts/theory-and-model.md). These
are the TypeScript module boundaries shared by the editor hook, the exercise summary, the tablature
editor and the practice engine. All functions are pure; Vitest covers each row.

## 1. `assets/js/music/theory.ts`

| Export | Signature | Contract |
|---|---|---|
| `MARK_TYPES` | `readonly MarkType[]` | `["note","root","third","fifth","seventh","highlight"]` (button order) |
| `manualLabel` | `(type: MarkType, interval: number) => string` | `"♯5"` for fifth@8, `"♭♭7"` for seventh@9, else `formulas.labels[interval mod 12]` |
| `positions` | `(c, t) => Position[]` | Manual: one Position per mark whose string is on, string 1 first then fret ascending, `mark` set, `interval` from `c.root`, `label = manualLabel`; region ignored. Automatic: unchanged |
| `regionFrets` | `(c, t) => {from, to}` | Manual: `{0, 17}` |
| `inRegion` | `(c, t) => predicate` | Manual: always true |
| `crop` | unchanged | `[{fret 5}, {fret 7}]` → 5–9; `[{fret 16}]` → 13–17; `[]` → `null` |
| `diagramName` | `(c, t) => string` | Manual: trimmed name, or `t("fretboard.manual.default_name")` when empty |

Examples (standard tuning, root A = 9, label interval):

| Mark | Text | Note name |
|---|---|---|
| string 6, fret 5, root | `1` | A |
| string 5, fret 4, third | `3` (C♯ is 4 semitones above A) | C♯ |
| string 3, fret 7, highlight | `4` (D) | D |
| string 2, fret 13, third | `♭3` (C) | C |
| string 4, fret 6, fifth, with root C = 0 | `♯5` (G♯ is 8 semitones above C) | G♯ |
| string 6, fret 5, note, tuning half-step down | `7` (G♯ is 11 semitones above A) | G♯ |

## 2. `assets/js/fretboard/model.ts`

| Export | Contract |
|---|---|
| `Mode`, `MarkType`, `Mark`, `AutoMode` | types of data-model.md § 5 |
| `defaultConfig(mode)` | adds `marks: []`, `name: ""` |
| `serializeConfig`, `serialize` | 13 keys in stored order; marks sorted; name trimmed |
| `fromPayload(payload, tuning)` | defaults `marks`, `name`; `autoSource` = stored mode if automatic else `null`; `mark = "note"` |
| `setMode` | data-model.md § 5 table (Manual is a single-root mode; `autoSource` updated on automatic modes; `mark := "note"` on entering Manual) |
| `setMarkType(s, type)` | changes only `s.mark` |
| `toggleMark(s, string, fret)` | `{state, outcome}`; outcome ∈ `added`, `removed`, `replaced` (with previous type), `string_off`, `ignored` (not Manual) |
| `clearMarks(s)` | `marks := []`; same state when already empty |
| `setName(s, text)` | stores raw text |
| `markCount(c)` | marks on strings that are on |
| `canStart(s)` | `config.mode = "manual" && autoSource !== null` |
| `startFromAuto(s, tuning, t)` | data-model.md § 5; same state when `!canStart` |
| `affectsTuning(value: string)` | `"blank"`/unparsable → false; manual → `markCount > 0`; automatic → true |

### Required test tables

- Toggle: empty → add; same type → remove; other type → replace; string off → `string_off`, no
  change; automatic mode → `ignored`; place then remove → `sameFretboard(before, after)` is true.
- Mode round trip: Scale (A minor pentatonic) → Manual (marks drawn) → Scale shows A minor
  pentatonic → Manual shows the same marks; `both → manual` root = chord root.
- `autoSource`: new exercise Blank → Manual is `null`; saved manual reopened is `null`; → Scale →
  Manual is `"scale"`; Scale → Chord → Manual is `"chord"`.
- Start: A minor pentatonic (A highlighted), whole neck, standard tuning → one mark per position
  of `positions(source)`; every A as `root`, every other position `note`; name "A Minor pentatonic"; root 9. Diminished chord with
  ♭5 highlighted → `fifth`; blues ♭5 highlighted → `fifth`; augmented ♯5 highlighted → `fifth` with
  text `♯5`; dim7 ♭♭7 highlighted → `seventh` with text `♭♭7`; major 6 highlighted → `highlight`.
  Strings off and a Fret range region in the source → only those positions.
- SC-004 sweep: for every scale and chord id × 12 roots × 3 tunings, the set of `{string, fret}`
  after Start equals `positions(source)` and the type equals the mapping; the Interval text of every
  root/third/fifth/seventh mark equals the source label.
- `affectsTuning`: blank false; scale true; manual with 0 marks false; manual with marks only on
  strings off false; manual with one mark on a string on true.

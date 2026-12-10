# Contract: `music/theory.ts` and `fretboard/model.ts` (client, pure)

Every function is pure and covered by Vitest tables. Data rules: [data-model.md](../data-model.md) § 3–5.

## 1. `assets/js/music/theory.ts` additions

```ts
export type ScaleId = keyof typeof formulas.scales
export type ChordId = keyof typeof formulas.chords
export type Family = "root" | "third" | "fifth" | "seventh" | "other"
export type Kind = "chord" | "scale" | "extra"

export const SCALES: readonly ScaleId[]          // catalog order of FR-003
export const CHORDS: readonly ChordId[]          // catalog order of FR-004
export function openPitches(t: Tuning): readonly number[]       // strings 1 → 6
export function noteKey(pc: number): string                     // "fretboard.note.cs" …
export function base(c: FretboardConfig): Map<number, Kind>     // interval → chord | scale
export function intervalLabel(c: FretboardConfig, i: number): string
export function family(label: string): Family
export function positions(c: FretboardConfig, t: Tuning): Position[]
export function crop(ps: Position[]): {from: number, to: number} | null
export function diagramName(c: FretboardConfig, t: (k: string) => string): string
export function hasSeventh(c: FretboardConfig): boolean
export function seventhToAdd(c: FretboardConfig): 10 | 11

type Position = {string: 1..6, fret: 0..17, pitch: number, interval: number,
                 kind: Kind, label: string, family: Family, highlighted: boolean}
```

Acceptance tables (Vitest):

| Case | Expected |
|---|---|
| every root × scale, every root × chord, every tuning | pitch set of positions = formula transposed; every enabled string, frets 0–17; no other pitch (SC-001) |
| A `minor_pentatonic`, Standard, all strings | labels {1, ♭3, 4, 5, ♭7}; every C has label ♭3, family third |
| C `lydian` | F♯ labelled ♯4, family other |
| C `augmented` | G♯ labelled ♯5, family fifth |
| C `dim7` | A labelled ♭♭7, family seventh; `hasSeventh` true |
| C `add9` / `dom9` | D labelled 9, family other |
| `both`: C major over A `min7` | intervals from A; C (♭3) kind chord; D (4) kind scale; B (9 → label "2") kind scale |
| crop frets 5–8 | 5–9 |
| crop 15–16 | 13–17 |
| crop 0–0 | 0–4 |
| no positions | `null` |
| `diagramName` | "A Minor pentatonic", "E Dominant 7th", "A Minor 7th over C Major (Ionian)" |
| `seventhToAdd` | diminished → 10; augmented → 11; maj6 → 11; min6 → 10; sus4 → 11 |

## 2. `assets/js/fretboard/model.ts`

State and transitions as in data-model § 5. Acceptance tables:

| Given | Action | Then |
|---|---|---|
| Blank, never configured | `setMode("scale")` | default config; highlights [0] |
| scale config with extras | `setMode("blank")` then `setMode("scale")` | same config restored |
| scale root 9 | `setMode("both")` | `chord_root` 9, `root` 9, chord `major` |
| both, chord_root 4 | `setMode("chord")` | `root` 4 |
| A minor pentatonic, extras [2] highlighted | `setScale("minor")` | extras [] (2 now in base), highlight 2 kept |
| A minor pentatonic, extra 11 highlighted | `toggleExtra(11)` | extra and highlight removed |
| any | `toggleHighlight(0)` | unchanged (root stays) |
| sus2 | `highlightFamily("third")` | unchanged; shortcut disabled |
| minor pentatonic | `highlightFamily("third")` | highlights include 3 |
| any | `highlightAll()` | highlights = base ∪ extras |
| extras + highlights | `clearExtras()` | extras [], highlights [0] |
| diminished / augmented | `addSeventh()` | 10 / 11 added and highlighted |
| dim7 | `addSeventh()` | not available (has ♭♭7) |
| all strings on | `toggleString(1)` ×6 | count 0, status "no notes marked" |
| mirrored | `moveFocus("left")` | fret + 1 |
| any | `serialize()` → server `normalize` | identical value (idempotence parity) |

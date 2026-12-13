# Contract: Chord theory module (client)

**Feature**: 042-chord-editor-and-box-root. File `assets/js/music/chords.ts`, re-exported from
`assets/js/music/theory.ts`. Pure functions, no DOM, no catalog lookups except returning keys.
Rules: [../research.md](../research.md) R-05 – R-07; tables: [../data-model.md](../data-model.md) § 2.

```ts
export type RootId = "C" | "C#" | "D" | "D#" | "E" | "F" | "F#" | "G" | "G#" | "A" | "A#" | "B"
export type VariationId =
  | "maj" | "m" | "7" | "maj7" | "m7" | "sus2" | "sus4" | "6" | "m6"
  | "add9" | "9" | "dim" | "m7b5" | "dim7" | "aug" | "5"
export type LabelMode = "notes" | "intervals"

export const ROOT_IDS: readonly RootId[]                 // C … B
export const VARIATIONS: readonly Variation[]            // §28.7 order
export type Variation = {id: VariationId; symbol: string; semitones: readonly number[]; omittable: readonly number[]; nameKey: string}

export const STANDARD_OPEN: readonly number[]            // [4, 9, 2, 7, 11, 4], 6th → 1st

export function rootPc(id: RootId): number
export function rootIdOf(pc: number): RootId
export function noteName(pc: number): string             // sharps only, with "♯"
export function variation(id: VariationId): Variation   // unknown id → maj
export function autoName(root: RootId, v: VariationId): string        // "Am7", "C", "F♯dim"

/** Pitch class per string (null when muted), standard tuning. */
export function pitchClasses(chord: {starting_fret: number; strings: StringState[]}): (number | null)[]

/** FR-029: fixed list by semitones; 2 semitones read "9" in add9 and 9. */
export function intervalLabel(pc: number, root: RootId, v: VariationId): string

/** Notes mode when the chord has no root, whatever was asked (FR-009). */
export function effectiveMode(chord: {root?: RootId}, mode: LabelMode): LabelMode

/** The text of string i in the effective mode, or "" when muted. */
export function stringLabel(chord: Chord, i: number, mode: LabelMode): string

export type SuggestedShape = {
  starting_fret: number
  strings: StringState[]
  barre: Barre | null
  caption: {kind: "open"} | {kind: "fret"; fret: number} | {kind: "barre"; fret: number}
}
/** Up to six shapes, ported from the reference `chordVoicings`; memoized. */
export function suggestShapes(root: RootId, v: VariationId): SuggestedShape[]

/** Equal starting fret and six string states; fingers and barre are not compared. */
export function sameShape(a: {starting_fret: number; strings: StringState[]}, b: {starting_fret: number; strings: StringState[]}): boolean

/** Distinct note names of sounding strings, from the 6th string. */
export function heardNotes(chord: Chord): string[]

/** Ported `chordGuess`; null with fewer than two sounding strings or no match. */
export function recognize(chord: Chord): {root: RootId; variation: VariationId; name: string} | null
```

## Acceptance table (Vitest, `assets/test/music_chords.test.ts`)

Shapes are written 6th → 1st, `x` muted, digits real frets.

| Call | Expected |
|---|---|
| `suggestShapes("C","maj")[0]` | `x32010`, starting fret 1, caption open |
| `suggestShapes("G","maj")[0]` | `320003` |
| `suggestShapes("D","maj")[0]` | `xx0232` |
| `suggestShapes("A","m")[0]` | `x02210` |
| `suggestShapes("E","m")[0]` | `022000` |
| `suggestShapes("F","maj")[0]` | `133211`, barre `{row: 1, from: 6}`, caption barre fret 1 |
| `suggestShapes("A","m7")[0]` | `x02010` |
| `suggestShapes("E","7")[0]` | `020100` |
| `suggestShapes("C","maj7")[0]` | `x32000` |
| any pair | ≤ 6 results; bass string is 6th/5th/4th and plays the root; every sounding pc ∈ tones; required tones present; fingers ≤ 4 |
| `recognize(x02210)` | `{root: "A", variation: "m", name: "Am"}` |
| `recognize(332010)` | `{root: "C", variation: "maj", name: "C/G"}` |
| `recognize(xx0212)` | `{root: "D", variation: "7", name: "D7"}` |
| `recognize(xxxxx0)` | `null` |
| `intervalLabel(D, "C", "add9")` | `"9"`; with `"sus2"` → `"2"` |
| `intervalLabel(G#, "C", "aug")` | `"♯5"` |

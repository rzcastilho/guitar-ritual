# Contract: region theory and model functions (client)

Extends [022 theory-and-model](../../022-fretboard-scales-and-chords/contracts/theory-and-model.md).
Definitions: [data-model.md](../data-model.md) § 4–5. Every table row below is a Vitest case.

## 1. `assets/js/music/theory.ts` (new exports)

```ts
export type RegionKind = "whole" | "frets" | "caged" | "nps"
export type Shape = "C" | "A" | "G" | "E" | "D"
export const SHAPES: readonly Shape[]            // ["C","A","G","E","D"] (display order)
export function openMidi(t: Tuning): readonly number[]          // strings 6 → 1
export function cagedShift(c: FretboardConfig, t: Tuning): number          // 0–11
export function npsAvailable(c: FretboardConfig): boolean
export function npsPositionCount(c: FretboardConfig): 5 | 7
export function npsPerString(c: FretboardConfig): 2 | 3
export function npsPattern(c: FretboardConfig, t: Tuning): {string: number; fret: number}[]
export function regionFrets(c: FretboardConfig, t: Tuning): {from: number; to: number}
export function inRegion(c: FretboardConfig, t: Tuning): (string: number, fret: number) => boolean
```

`positions(c, t)` keeps its signature and filters by `inRegion`.

### Fixed cases

| Input | Expected |
|---|---|
| G (7) major, CAGED E, Standard | `regionFrets` 3–7; root positions at fret 3 (string 6, string 1) |
| A (9) minor, CAGED A, Standard | 0–4 |
| D (2) major, CAGED C, Standard | 2–6 |
| B (11) major, CAGED A, Standard | 2–6 |
| G major, CAGED E, Half-step down / Drop D | 4–8 / 3–7 |
| Layers, chord root A, scale root C, CAGED A | 0–4 (chord root used) |
| F (5) melodic minor, NPS 7, Standard | pattern starts string 6 fret 12; 3 notes on each string; `regionFrets` 11–17 |
| A minor, NPS 1, Standard | string 6 frets 5, 7, 8; 3 notes on every string |
| A minor pentatonic, NPS 1 | 2 notes per string; `npsPositionCount` 5 |
| Frets 5–8, C major | every position has fret 5–8 |
| Frets 5–5 (single fret) | positions only at fret 5 |
| Any region, string 3 off | count drops, `regionFrets` unchanged |
| `npsAvailable` | false for chord, both, blues; true for the other 11 scales |
| `crop` of region-filtered positions | 5–8 → 5–9; 15–16 → 13–17; 0–0 → 0–4 (022 rule) |

### Sweeps (SC-001)

- CAGED: 12 roots × 5 shapes × 3 tunings → `regionFrets.to − from = 4`, `to ≤ 15`, `from = cagedShift`,
  and every position has a fret in the window and every in-window scale note is present.
- NPS: 11 scales × 12 roots × every position × 3 tunings → each of the 6 strings has exactly
  `npsPerString` pattern notes, all frets in 0–17, pitches strictly rising string 6 → 1, and the
  first note on string 6 is the position's scale degree.

## 2. `assets/js/fretboard/model.ts`

| Function | Contract |
|---|---|
| `defaultConfig(mode)` | includes `region: DEFAULT_REGION` (`whole`, 0, 17, `"E"`, 1) |
| `fromPayload(p)` | fills `DEFAULT_REGION` when `p.region` is absent; `notice: null` |
| `serializeConfig(c)` | 11 keys in order, `region` sub-keys `kind, from, to, shape, position` |
| `setRegionKind(s, k)` | see data-model § 4; NPS refused when unavailable; position reset to 1 if beyond count |
| `setFretFrom(s, v)` / `setFretTo(s, v)` | clamp 0–17, then move the other bound; e.g. from 10, set to 7 → from 7, to 7 |
| `setShape(s, shape)` | sets shape |
| `setPosition(s, n)` / `stepPosition(s, d)` | clamp to 1…count |
| `setMode(s, m)` / `setScale(s, id)` | 022 behavior, then `reconcileRegion` |

### Fallback table

| Before | Action | After |
|---|---|---|
| scale minor_pentatonic, NPS 4 | `setScale("blues")` | `whole`, notice `blues`, position kept as 4 |
| scale major, NPS 3 | `setMode("chord")` | `whole`, notice `chord` |
| scale major, NPS 3 | `setMode("both")` | `whole`, notice `both` |
| scale major, NPS 7 | `setScale("minor_pentatonic")` | NPS, position 1, no notice |
| scale major, NPS 4 | `setScale("minor_pentatonic")` | NPS, position 4 |
| scale major, frets 5–8 | `setMode("chord")` | unchanged (frets valid everywhere) |
| fallback shown | any region transition | notice cleared |
| frets, position 7 stored, scale pentatonic | `setRegionKind("nps")` | NPS, position 1 |
| chord mode | `setRegionKind("nps")` | unchanged state |

`sameFretboard(before, after)` is false after every fallback (unsaved change).

## 3. `assets/js/fretboard/view.ts`

| Function | Contract |
|---|---|
| `statusText(c, t)` | Whole: 022 text; other kinds: suffix " · Frets {from}–{to}" via `fretboard.preview_frets` / `preview_empty_frets` |
| `renderBoard(c, t, focus)` | sets `data-outside="true"` on cells outside `regionFrets` and uses `fretboard.position_outside` names for them |
| `renderRegion(state)` (new) | builds § 1 of [ui-region.md](./ui-region.md) for the current state |
| `renderSession(c, t)` | unchanged signature; uses filtered positions |

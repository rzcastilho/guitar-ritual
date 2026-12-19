# Contract: Practice and read-only tablature payloads, switcher and tempo

This contract replaces the tablature part of `specs/021-tablature/contracts/practice-payload.md`.

## 1. Practice block payload (`Fretmonk.Plans` day session → `#practice-engine` data)

Each block carries:

| Key | Type | Rule |
|---|---|---|
| `tuning` | string | The exercise tuning (unchanged). |
| `tablatures` | array \| null | `null` when **no** tablature of the exercise has a note (no tablature shown, as today). Otherwise the full ordered list `[{label, signature, measures, tempo_hint, notes}]`, which keeps blank variations (FR-014). |

**Client compatibility** (`assets/js/practice/session.ts` `toPracticeBlock`): a block that has the
legacy key `tablature` (an object) and no `tablatures` is read as
`[{label: null, tempo_hint: null, ...tablature}]`. This covers payloads that were cached on the
device before the deploy.

## 2. Read-only material payload (`Fretmonk.Exercises.material_payloads/1`, gallery detail)

`tablature` becomes `tablatures`, with the same shape and `nil` rule as § 1. The host
`#template-tablature` (`phx-hook="MaterialView"`, `phx-update="ignore"`) reads
`data-tablatures` and `data-tuning`.

## 3. Rendering rule (practice `Material`, `material_view.ts`)

| List length | DOM |
|---|---|
| 1 | Exactly the 021 rendering: `#practice-tablature` (or the template host) with the staff in session density, and no switcher, no label and no live region. This holds even when the single tablature has a label (no label noise). |
| ≥ 2 | Above the staff, the switcher `#practice-tablature-switcher` (or `#template-tablature-switcher`) appears: `role="tablist"`, with the accessible name "Variations" / "Variações". Each tab is `#practice-tablature-tab-<index>` (`role="tab"`, `aria-selected`, `aria-controls` = staff host id) and shows its label as plain text. A polite live region `#practice-tablature-announce` (`#template-tablature-announce`) reads "{label}, {position} of {total}". The staff host keeps its id and is redrawn in place. |

**Keyboard**: Arrow Left/Right move focus with wrap-around, Home and End go to the ends, and
Enter or Space selects. Pointer and touch select on click. Selecting the current tab does nothing.
Rendering needs no server call, so it works offline once loaded (FR-013, US1-AS6).

## 4. Block opening and memory (`assets/js/practice/variation_memory.ts`)

```ts
remembered(planId: string, day: string, blockId: string, labels: (string | null)[]): number // index, 0 when nothing stored, the label is gone, or storage fails
remember(planId: string, day: string, blockId: string, label: string): void
forgetSession(planId: string, day: string): void // called when the session summary is reached
```

- The key is `fretmonk:variation:<planId>:<day>:<blockId>`, and the value is
  `label.trim().toLowerCase()`.
- Every call is wrapped in try/catch, and any failure behaves as "nothing stored".
- The editor and the read-only views never call this module and always open on index 0.

## 5. Tempo (`assets/js/practice/engine.ts`, `tempo_log.ts`)

```ts
type Opening = { bpm: number; origin: "last" | "start" | "variation"; date?: string; target: number }
```

The engine sets the tempo when the block gains focus and whenever the player selects a variation:

| Condition | Metronome tempo | Origin text |
|---|---|---|
| `hasMetronome(block)` is false | No metronome. Hints are ignored. | — |
| The selected tablature has `tempo_hint` | `tempo_hint` | `practice.metronome.origin_variation`: "Variation tempo" / "Tempo da variação" |
| The selected tablature has no hint | `openingTempo(block, log)`, unchanged | The existing `origin_start` / `origin_last` |

- A running metronome keeps running. The tempo goes through `metronome.setBpm`, so the look-ahead
  scheduler uses the new interval from the next scheduled beat. A switch never restarts or stops
  the metronome.
- A switch never writes the tempo log. The tempo practiced that the player logs stays per block.
- After a switch, a manual tempo change (step, tap, field) works as today until the next switch or
  focus change.
- Principle III: the click interval stays within 5 ms of the set tempo, and drift stays under one
  click over 10 minutes, including across a switch. An engine Vitest on a fake audio clock checks
  this, and so does a case in `e2e/tests/practice-metronome-timing.spec.ts`.

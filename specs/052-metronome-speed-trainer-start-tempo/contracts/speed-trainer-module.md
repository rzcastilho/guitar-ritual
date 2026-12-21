# Contract: client modules (speed trainer, metronome bar program)

TypeScript under `assets/js/practice/`, bundled into `app.js`, used only by the `PracticeEngine`
hook. No module touches the network. Extends
`specs/008-metronome-and-clean-tempo/contracts/metronome-module.md`; everything not named here is
unchanged.

## 1. `speed_trainer.ts` (new, pure)

```ts
import {MIN_BPM, MAX_BPM} from "./tempo"

export const MAX_INCREMENT = 200        // MAX_BPM - MIN_BPM
export const MAX_BARS_PER_STEP = 64
export const DEFAULT_START = 60
export const DEFAULT_TARGET = 100
export const DEFAULT_INCREMENT = 5
export const DEFAULT_BARS = 4

export type TrainerMode = "fixed" | "trainer"
export type AtTarget = "hold" | "stop"
export type TrainerField = "start" | "target" | "increment" | "bars"
export type TrainerError = "whole" | "bpm_range" | "target_above_start" | "increment_range" | "bars_range"

export type TrainerDraft = {
  start: string; target: string; increment: string; bars: string
  atTarget: AtTarget
  errors: Partial<Record<TrainerField, TrainerError>>
}
export type TrainerSettings = {
  startBpm: number; targetBpm: number; increment: number; barsPerStep: number; atTarget: AtTarget
}
export type BarStep =
  | {kind: "step"; index: number; bpm: number; last: boolean}
  | {kind: "hold"; index: number; bpm: number}
  | {kind: "end"}

/** Block range clamped to 40–240; 60/100 when target is not above start after clamping. */
export function prefillTrainer(startBpm: number | null, targetBpm: number | null): TrainerDraft
/** Strict: never corrects a value. Every invalid field gets its own error. */
export function validateTrainer(draft: TrainerDraft):
  | {ok: true; settings: TrainerSettings}
  | {ok: false; errors: Partial<Record<TrainerField, TrainerError>>}
export function stepCount(s: TrainerSettings): number          // 1 + ceil((target-start)/increment)
export function stepBpm(s: TrainerSettings, index: number): number  // min(start + i·inc, target)
export function stepAtBar(s: TrainerSettings, bar: number): BarStep
/** Adapter for Metronome.setProgram: BPM of the bar, or null to end playback at that bar. */
export function programFor(s: TrainerSettings): (bar: number) => number | null
```

### Guarantees (each a Vitest case in `assets/test/practice_speed_trainer.test.ts`)

1. 60→80, +5, 2 bars: bars 0–1 → 60, 2–3 → 65, 4–5 → 70, 6–7 → 75, 8–9 → 80 (`last`), bar 10+
   → `hold` 80 (SC-001, US1-1).
2. 60→83, +5: steps 60, 65, 70, 75, 80, 83; no step above 83 (US1-4, FR-007).
3. Counts: 40→41 +1 → 2; 40→240 +1 → 201; 60→62 +5 → 2 (60, 62); 92→120 +2 → 15 (edge cases,
   FR-008).
4. `atTarget = "stop"`: the bar after the last step returns `end`; every bar of the last step
   returns `step` (US3-2).
5. Validation (SC-004): target = start and target < start → `target_above_start`; 39 and 241 →
   `bpm_range`; `""`, `" "`, `"-5"`, `"5.5"`, `"1e2"`, `"abc"` → `whole`; increment 0 and 201 →
   `increment_range`; bars 0 and 65 → `bars_range`; 200 and 64 accepted; several invalid fields → several errors; the draft strings
   are never modified.
6. Prefill: (80, 120) → 80/120; (20, 300) → 40/240; (120, 120) → 60/100; (200, 100) → 60/100;
   (null, null) → 60/100; other defaults 5, 4, `hold` (FR-004).
7. `programFor` returns the step BPM per bar and `null` at the end bar only in `stop` mode.

## 2. `metronome.ts` (changed)

```ts
export type Beat = {
  time: number; index: number; beat: number; beats: number; heardAt?: number
  /** 0-based bar since the run began (counts measures of any signature). */
  bar: number
  /** Tempo the beat was scheduled at. */
  bpm: number
}

export class Metronome {
  // ...existing API unchanged...

  /**
   * Bar program: consulted when the scheduler (audio or blocked visual clock) reaches beat 0 of a
   * measure. A BPM different from the current one re-bases the grid on that downbeat:
   * anchor ← anchor + n·60/bpm_old, n ← 0. `null` ends playback before that bar (no click is
   * scheduled at or after it) and fires `onEnd` once that time is reached on the presentation clock.
   * `null` clears the program; scheduled clicks are kept (call setBpm to re-anchor). Cleared by stop().
   */
  setProgram(program: ((bar: number) => number | null) | null): void

  /** Fired once when a program-ended run has played its last click. The engine then calls stop(). */
  onEnd(cb: () => void): () => void
}
```

### Guarantees (new Vitest cases in `assets/test/practice_metronome.test.ts`)

1. **Downbeat only**: with a program that changes every bar, every BPM change occurs at a click
   with `beat === 0`; the change's click time equals the previous grid's
   `anchor + n·60/bpm_old` exactly (no gap, no extra click).
2. **Counts per step**: for 4/4, 3/4, 6/8, 2/4 and 2 bars per step, the number of clicks at each
   step's BPM is `2 × BEATS[sig]` (US1-3).
3. **Accuracy**: 600 s runs (40→240 +1/1 bar; 60→240 +20/2 bars) with jittered driver ticks and a
   hidden period of 60 s driver gaps: every interval within 5 ms of its step's tempo, total drift
   < 1 click vs. the ideal piecewise grid (FR-009, SC-002).
4. **Hidden horizon**: with 75 s scheduled ahead, changes still land on the right downbeats.
5. **End**: a program returning `null` at bar k schedules no click at or after bar k's downbeat
   and fires `onEnd` exactly once (US3-2).
6. **Clearing**: `setProgram(null)` + `setBpm(x)` mid-run cancels every click after the next one,
   emits `onCancelled` for them, rewinds `bar`, and the next clicks follow `x` (FR-012, FR-013).
7. **Signature change mid-run**: applies at the next measure, the bar counter keeps counting, the
   step's length is counted in bars of whichever signature each bar has (Edge cases).
8. **Blocked clock**: with `unlock()` false, the visual clock follows the program's BPM per bar;
   when audio becomes `running`, the bar counter and BPM continue (FR-018, US5-2).
9. **Mute**: muted runs schedule the same click times as unmuted ones (US5-1).
10. **No program**: every existing metronome test passes unchanged (SC-007).

## 3. `i18n/format.ts` (changed)

```ts
/** "92→120 bpm" (04 §5.3 Tempo range); client twin of the server's `exercise.tempo_range`. */
export function formatTempoRange(start: number, target: number): string
```

Backed by catalog key `format.tempo_range` (`"{start}→{target} bpm"` in both locales).

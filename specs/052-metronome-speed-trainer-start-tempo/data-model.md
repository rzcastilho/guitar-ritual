# Data Model: Metronome Speed Trainer

Every entity here is **client-side, in memory only**, held by `PracticeEngine` for the life of the
page (FR-019, FR-021). Nothing is stored on the server, in IndexedDB or in `localStorage`, nothing
is queued in the outbox, and no database table or migration is added.

Types live in `assets/js/practice/speed_trainer.ts` unless stated otherwise.

## 1. TrainerMode

`"fixed" | "trainer"`. Default `"fixed"` on every page load. Held in `PracticeEngine.trainerMode`.

| Transition | Effect |
|---|---|
| fixed → trainer | Shows the trainer form; the metronome keeps playing at its tempo if on (no run starts until the player starts the metronome). |
| trainer → fixed | Hides the form; a run in progress ends (`setProgram(null)` + `setBpm(heard BPM)`), FR-013. |

## 2. TrainerDraft (form state)

What the player typed, as strings, so a redraw never loses or rewrites input (FR-005).

| Field | Type | Default |
|---|---|---|
| `start` | string | block start BPM clamped to 40–240, else `"60"` |
| `target` | string | block target BPM clamped to 40–240, else `"100"` |
| `increment` | string | `"5"` |
| `bars` | string | `"4"` |
| `atTarget` | `"hold" \| "stop"` | `"hold"` |
| `errors` | `Partial<Record<"start" \| "target" \| "increment" \| "bars", TrainerError>>` | `{}` |

Fallback rule (FR-004): when `clampBpm(target) <= clampBpm(start)` both fall back to 60 and 100.
Replaced on every change of focused block and after a variation change ends a run (FR-025).
Editing during a run never changes the run (FR-021).

## 3. TrainerSettings (validated)

The immutable snapshot a run uses; produced only by `validateTrainer(draft)`.

| Field | Type | Rule |
|---|---|---|
| `startBpm` | integer | 40 ≤ x ≤ 240 |
| `targetBpm` | integer | 40 ≤ x ≤ 240 and `targetBpm > startBpm` |
| `increment` | integer | 1 ≤ x ≤ 200 |
| `barsPerStep` | integer | 1 ≤ x ≤ 64 |
| `atTarget` | `"hold" \| "stop"` | — |

### TrainerError codes

| Code | When | Field(s) |
|---|---|---|
| `whole` | Empty, or not `/^\d+$/` after trim (sign, decimal, letters) | any numeric field |
| `bpm_range` | Parsed but outside 40–240 | `start`, `target` |
| `target_above_start` | Both BPMs valid and `target <= start` | `target` |
| `increment_range` | Parsed but outside 1–200 | `increment` |
| `bars_range` | Parsed but outside 1–64 | `bars` |

Values are never corrected (FR-005): an invalid draft yields errors, never a settings object.

## 4. Step (derived)

One tempo level. Never stored; computed by pure functions.

- `stepCount(s) = 1 + ceil((targetBpm − startBpm) / increment)` (FR-008).
  - 60→80 +5 → 5; 60→83 +5 → 6; 40→41 +1 → 2; 40→240 +1 → 201; 60→62 +5 → 2.
- `stepBpm(s, i) = min(startBpm + i·increment, targetBpm)` for `0 ≤ i < stepCount` (FR-007);
  the last step is always `targetBpm`.
- Step `i` covers bars `[i·barsPerStep, (i+1)·barsPerStep)` of the run (FR-006).

## 5. Bar position → program value

`stepAtBar(s, bar)` with `bar` the 0-based count of bars since the run began:

| Condition | Result |
|---|---|
| `floor(bar / barsPerStep) < stepCount` | `{kind: "step", index, bpm: stepBpm(s, index), last: index === stepCount − 1}` |
| beyond the last step, `atTarget = "hold"` | `{kind: "hold", index: stepCount − 1, bpm: targetBpm}` |
| beyond the last step, `atTarget = "stop"` | `{kind: "end"}` |

`programFor(s)` adapts it for the metronome: `bar => r.kind === "end" ? null : r.bpm`.

## 6. TrainerRun (engine state)

Exists only while the metronome plays in trainer mode.

| Field | Type | Meaning |
|---|---|---|
| `settings` | TrainerSettings | Snapshot taken at start |
| `shownIndex` | integer | Step index last shown and announced (from heard beats) |
| `phase` | `"climbing" \| "holding" \| "finished"` | Derived from the last heard bar |

### State machine

```text
            start (valid draft)            heard bar enters next step
  [none] ───────────────────────▶ climbing ──────────────────────────▶ climbing
                                     │  heard bar enters last step
                                     ▼
                                  holding ──(atTarget=stop, onEnd)──▶ finished → [none]
   ▲                                 │
   └──── stop / pause / manual tempo change / switch to Fixed /
         focus or variation change / leave panel (from climbing or holding)
```

Every exit leaves `metroBpm` at the tempo heard last, or at the tempo the player's action chose
(FR-012, FR-024), and the next start begins at step 0 (FR-011).

## 7. TrainerView (render state)

Passed to `renderMetronomePanel` as `state.trainer` (see
[contracts/ui-speed-trainer.md](./contracts/ui-speed-trainer.md)).

| Field | Type |
|---|---|
| `mode` | TrainerMode |
| `draft` | TrainerDraft |
| `run` | `{bpm, target, step: n, steps: m, reached: boolean} \| null` |

## 8. Metronome additions (`assets/js/practice/metronome.ts`)

| Element | Change |
|---|---|
| `Beat` | gains `bar: number` (0-based bar since start) and `bpm: number` (tempo of that beat) |
| Scheduled slot | gains `bar`, `bpm`, `anchor` snapshot so `truncateAfter` rewinds them |
| Private state | `program: ((bar: number) => number \| null) \| null`, `bar: number`, `endTime: number \| null` |

No change to `Signature`, `BEATS`, `SoundState`, the click sound or the horizons.

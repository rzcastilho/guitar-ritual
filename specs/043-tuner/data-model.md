# Data Model: Tuner (043)

No database table, column, migration or Ecto schema changes. Nothing the tuner produces is stored on
the server or sent to it (FR-016, Principle IV). The entities below are client-side, except the two
existing server fields the session reads.

## 1. Existing server data read by the tuner (unchanged)

| Entity | Field | Type | Notes |
|---|---|---|---|
| Block (`plan_blocks`) | `tools` | `text[]` ⊆ `metronome, tuner, fretboard_scales, recorder` | The tuner well shows when it contains `tuner` (`Fretmonk.Plans.Tool.readable/1` already passes it). |
| Exercise (`exercises`) | `tuning` | enum `standard \| drop_d \| half_step_down`, default `standard` | Now also sent as a top-level block key in the practice `load` reply ([contracts/practice-payload.md](contracts/practice-payload.md)). |

## 2. `PracticeBlock.tuning` (client, `assets/js/practice/session.ts`)

- Type `Tuning` from `assets/js/music/theory.ts`.
- Mapped from `ServerBlock.tuning`; absent or unknown → `"standard"` (FR-007, US3-6).

## 3. String target (derived, `assets/js/music/theory.ts`)

| Field | Rule |
|---|---|
| `string` | 1…6; chips are shown 6 → 1 |
| `midi` | `openMidi(tuning)[6 − string]` |
| `frequency` | `440 · 2^((midi − 69) / 12)` Hz |
| `pitchClass` | `midi mod 12` |
| `name` | catalog note name, flats when `tuning = half_step_down`, sharps otherwise |

Target table (A4 = 440 Hz), strings 6 → 1:

| Tuning | 6 | 5 | 4 | 3 | 2 | 1 |
|---|---|---|---|---|---|---|
| Standard | E2 82.41 | A2 110.00 | D3 146.83 | G3 196.00 | B3 246.94 | E4 329.63 |
| Drop D | D2 73.42 | A2 110.00 | D3 146.83 | G3 196.00 | B3 246.94 | E4 329.63 |
| Half-step down | E♭2 77.78 | A♭2 103.83 | D♭3 138.59 | G♭3 185.00 | B♭3 233.08 | E♭4 311.13 |

## 4. Pitch frame (transient, `assets/js/practice/pitch.ts`)

| Field | Type | Rule |
|---|---|---|
| `frequency` | number (Hz) | MPM estimate; meaningful only when pitched |
| `clarity` | 0…1 | NSDF peak height |
| `rms` | ≥ 0 | window level |
| pitched? | boolean | `rms ≥ SILENCE_RMS (0.0056)` ∧ `clarity ≥ MIN_CLARITY (0.90)` ∧ `70 ≤ frequency ≤ 1000` |

Window 2,048 samples, hop 512 samples, at the context's sample rate (44.1 or 48 kHz).

## 5. Tuner reading (transient, `assets/js/practice/tuner_model.ts`)

| Field | Type | Rule |
|---|---|---|
| `frequency` | number | median of the last ≤ 3 pitched frames |
| `note` | pitch class + spelling | nearest equal-tempered note of `frequency` |
| `reference` | number (Hz) | nearest note's frequency (chromatic) or chosen string's target |
| `cents` | number | `1200 · log2(frequency / reference)` |
| `rounded` | integer | `Math.round(cents)`, `-0` → `0` |
| `status` | `in_tune \| flat \| sharp` | `|rounded| ≤ 5` → in tune; `< −5` flat; `> 5` sharp |
| `amount` | integer ≥ 0 | `|rounded|` (full amount, never clamped) |
| `needle` | −1…1 | `clamp(cents, −50, 50) / 50` |
| `at` | ms (clock) | time of the newest pitched frame |

Never persisted, never sent. Cleared when `now − at ≥ 1000 ms` (FR-012).

## 6. Tuner state (transient, per engine)

```text
phase:    "explain" | "start" | "starting" | "listening" | "error"
error:    null | "denied" | "missing" | "in_use" | "unsupported"
notice:   null | "disconnected"         // shown with the start state
string:   null | 1..6                   // null = chromatic; reset to null on every open of the tuner
reading:  null | TunerReading           // listening only
ambient:  boolean                       // metronome on ∨ clip/audio playing
```

Initial phase: `explain` when the "explanation seen" flag is absent, else `start`.

### Transitions

| From | Event | To | Side effects |
|---|---|---|---|
| `explain` | press "Allow microphone" | `starting` | write flag; create/resume AudioContext; `getUserMedia` |
| `start` | press "Start tuner" | `starting` | create/resume AudioContext; `getUserMedia`; `notice := null` |
| `error` | press "Try again" | `starting` | as above |
| `starting` | microphone + worklet ready | `listening` | `reading := null`; status "Play one string at a time" |
| `starting` | failure (R-04) | `error` | release anything opened |
| `listening` | pitched frame | `listening` | update `reading` |
| `listening` | no pitched frame for ≥ 1 s | `listening` | `reading := null` |
| `listening` | press string chip *n* | `listening` | `string := (string = n ? null : n)`; next reading uses it |
| `listening` | press "Stop tuner" / focus change / summary / pagehide / destroy | `start` | stop tracks, close context |
| `listening` | track `ended` (disconnection) | `start` | release; `notice := "disconnected"`; no automatic restart |
| any | focus change | `start` (or `explain` if flag absent) | `string := null` |

String chips are visible and selectable in `start`, `starting` and `listening` (the choice carries
into listening); they are hidden in `explain` and `error`.

## 7. "Explanation seen" flag (device)

| Key | Value | Scope | Written |
|---|---|---|---|
| `localStorage["fretmonk:tuner:explained"]` | `"1"` | device-wide | on the "Allow microphone" press, before the microphone request |

Read failures read as "not seen"; write failures keep an in-memory `true` for the engine's life.
See [contracts/client-storage.md](contracts/client-storage.md).

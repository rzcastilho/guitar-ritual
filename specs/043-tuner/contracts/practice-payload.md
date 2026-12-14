# Contract: practice `load` reply — block `tuning`

Extends `specs/022-fretboard-scales-and-chords/contracts/practice-payload.md` § 1 and
`specs/021-tablature/contracts/practice-payload.md`. Additive only.

## 1. Block payload addition

```text
ServerBlock.tuning?: "standard" | "drop_d" | "half_step_down"
```

- Always present in replies built after this feature: the exercise's stored `tuning` (default
  `standard`), whether or not the exercise has tablature notes or a fretboard.
- `ServerBlock.tablature.tuning` and `ServerBlock.fretboard.tuning` keep carrying the same value; they
  are unchanged.
- Server: `Fretmonk.Plans` keeps `:tuning` on the row in `with_tablature/1` instead of splitting it
  off (it still feeds `Tablature.to_payload/1`).

## 2. Client mapping (`assets/js/practice/session.ts`)

```text
PracticeBlock.tuning: Tuning = TUNINGS.includes(block.tuning) ? block.tuning : "standard"
```

- Absent (older cached replies) or unknown → `"standard"` (US3-6).

## 3. Tool wells

- `BUILT_TOOLS = ["metronome", "tuner"]`; `toolWells(block)` returns `"tuner"` whenever
  `block.tools` includes it, in the fixed order `metronome, tuner, recorder` (FR-001, US5).
- `render.ts`: `BuiltTool = "metronome" | "tuner"`; the well is `#practice-tool-tuner`, heading
  `#practice-tool-tuner-heading` from `practice.tool.tuner`.
- No other field of the reply changes. Nothing is sent back to the server by the tuner.

## 4. Tests

- ExUnit (`test/fretmonk/plans_test.exs` or the practice payload test): a block whose exercise is
  `drop_d` with no tablature notes and no fretboard has `tuning: :drop_d` in the reply.
- Vitest (`practice_session.test.ts`): mapping, default and unknown value; `toolWells` order with
  `["recorder", "tuner", "metronome"]` → `["metronome", "tuner"]`.

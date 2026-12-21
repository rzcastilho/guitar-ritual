# Research: Metronome Speed Trainer

Phase 0 of [plan.md](./plan.md). The Technical Context left no open question: the stack
is fixed by the constitution and the existing practice engine (feature 008, `metronome-module.md`).
The research below settles how the trainer fits into that engine without weakening Principle III.

Code read: `assets/js/practice/metronome.ts`, `tempo.ts`, `tempo_log.ts`, `engine.ts`
(metronome wiring, `setTempo`, `selectVariation`, `syncMetronomeFocus`, `refreshMetronome`,
`status`/`alert`), `render.ts` (`renderMetronomePanel`), `assets/js/i18n/` (catalog, `format.ts`,
locales), `assets/test/practice_metronome.test.ts`, `practice_tempo.test.ts`, `catalog.test.ts`,
`e2e/playwright.config.ts`, `e2e/groups.json`, `e2e/tests/practice-metronome*.spec.ts`,
`specs/008-metronome-and-clean-tempo/contracts/metronome-module.md`,
`docs/system-design/02-components.md`, `03-domain-components.md` §8, `04-patterns.md` §4.4, §5.3.

---

## R-01 Where the step arithmetic lives

- **Decision**: a new pure module `assets/js/practice/speed_trainer.ts`, in the same directory as
  `tempo.ts` and importing `MIN_BPM`/`MAX_BPM` from it. It exports the settings type, the strict
  validator, the prefill, `stepCount`, `stepBpm`, `stepAtBar` (bar → step, hold or end) and the
  view derivation. No DOM, no audio, no clock. Covered by `assets/test/practice_speed_trainer.test.ts`
  with every acceptance scenario of the spec (FR-020).
- **Rationale**: FR-020 asks for pure functions "next to the existing tempo helpers". `tempo.ts`
  is 36 lines about tap and steps; mixing in validation and run state would blur it. A sibling
  module keeps both small and testable on their own.
- **Alternatives considered**: (a) put everything in `tempo.ts` — rejected, it doubles the module
  with unrelated concerns; (b) compute steps inside `Metronome` — rejected, the scheduler must stay
  free of business rules and the rules must be testable without an audio fake.

## R-02 How a tempo change lands exactly on a downbeat (Principle III)

- **Decision**: the `Metronome` gains an optional **bar program**: `setProgram(program | null)`
  where `program(bar)` returns the BPM of bar `bar` (0-based count of bars since the run began) or
  `null` to end playback at that bar. The scheduler consults it only when it is about to schedule a
  beat at position 0 of a measure (after a pending time signature is applied). When the returned
  BPM differs from the current one, the grid is re-based exactly as `setBpm` already does when no
  click is pending: `anchor ← anchor + n·60/bpm_old` (the downbeat time on the old grid), `n ← 0`,
  `bpm ← new`. Every click is still `anchor + n·60/bpm` from an integer index, so nothing
  accumulates, no click moves, no click is added or dropped.
- **Rationale**: changing tempo by calling `setBpm` from the engine on a heard beat is too late:
  with the tab hidden the scheduler is up to 75 s ahead (`HORIZON_HIDDEN`), so the change would
  land many bars after the right downbeat, and `setBpm` re-anchors on the *next* click, not on a
  bar line. Asking the program at scheduling time places the change on the exact downbeat no matter
  how far ahead the horizon is, and keeps the timing logic in the one place that owns the audio
  clock.
- **Alternatives considered**: (a) engine timer per bar — rejected, `setTimeout` must not time
  clicks (stack table) and it drifts in background tabs; (b) precompute the whole run as a list of
  absolute click times — rejected, it breaks the existing time-signature change and truncate/rewind
  logic, and "Hold at target" has no end.

## R-03 Keeping the display and the announcements in step with what is heard

- **Decision**: each `Beat` emitted by `onBeat` carries two more fields, `bar` and `bpm`, copied
  from the scheduled slot. The engine derives the trainer view from the **heard** beat
  (`stepAtBar(settings, beat.bar)`), and only when the derived step differs from the last shown one
  does it update the panel's BPM, progress text and the polite status region. "Stop at target" is
  reported by a new `onEnd(cb)` listener fired by the frame loop when the presentation clock passes
  the end time recorded when the program returned `null`.
- **Rationale**: the scheduler runs ahead of the sound; the player must see and hear "step 3 of 5"
  when step 3 starts sounding, not when it was scheduled. Deriving from the heard beat gives exactly
  one update per tempo change (SC-006) and none on the beats in between.
- **Alternatives considered**: announce at scheduling time — rejected, up to 75 s early when
  hidden; poll the metronome's `bpm` — rejected, it reflects the scheduler, not the sound.

## R-04 Ending a run without moving a click (FR-012, FR-013, FR-024, FR-025)

- **Decision**: every scheduled slot stores the grid state it was computed from (`bar`, `bpm`,
  `anchor`, `idx`), and `truncateAfter` rewinds the bar counter and the grid with the rest of the
  slot state. Ending a run while it plays is always `metronome.setProgram(null)` followed by
  `metronome.setBpm(x)`:
  - manual step / tap: `x` = the tempo the player chose (unchanged engine path, `setTempo`);
  - focus or tablature variation change: `x` = the new opening tempo (unchanged engine path);
  - switch to "Fixed": `x` = the BPM of the last heard beat.
  `setBpm` already cancels every click after the next one and re-anchors there, so clicks
  scheduled ahead at a higher step are dropped and nothing already heard moves.
- Stop or pause (`metronome.stop()`) clears the program, the bar counter and the run; the engine
  keeps `metroBpm` at the tempo heard last (FR-024) and the next start begins from the start BPM
  (FR-011).
- **Rationale**: reuses the only re-anchoring path that the existing timing tests already cover.
- **Alternatives considered**: let the program keep running and ignore its value — rejected,
  pre-scheduled clicks at the next step would still sound.

## R-05 Blocked sound and mute (FR-018, US5)

- **Decision**: the blocked-audio visual clock (`paintVisual`) consults the same program at
  `visualPos === 0` with the same bar counter, so the indicator follows the steps; when audio
  starts later (`audioStateChanged`/retry), `begin()` keeps the bar counter and the current BPM
  instead of resetting them. Mute stays a gain change on the click bus; the trainer neither knows
  nor cares, so the climb, display and announcements continue while muted.
- **Rationale**: one rule for both clocks; mute is already orthogonal to scheduling (R-09 of 008).
- **Alternatives considered**: refusing to start the trainer while blocked — rejected, FR-018
  requires the same blocked behavior as the fixed metronome.

## R-06 Panel structure and re-rendering

- **Decision**: `renderMetronomePanel` takes a `trainer` part of its view state (mode, draft
  values, errors, run view). The form fields keep their draft strings in engine state, updated on
  each `input` event, so a full panel redraw (toggle, signature change, mode change) redraws them
  with what the player typed. Run progress (current BPM, "step n of m", "target reached") is
  updated **in place** by text-node writes, like `#metronome-beat-text` today, so a step change
  never replaces a field the player is typing in.
- Mode control: a pill segmented control (02 §2.3, as used for the time signature) built from a
  `fieldset` with a `legend` and two native radios, "Fixed" and "Speed trainer"; native radios give
  the announced toggle state and arrow-key operation (FR-016). End-of-run choice: two toggle chips
  as a radio group (02 §2.1 "As a radio"). Numeric fields: text fields (02 §3) with
  `inputmode="numeric"`, `type="text"`, a visible label, `aria-invalid` and `aria-describedby` to
  the error below the field.
- **Rationale**: `type="number"` lets the browser round, clamp or drop input silently (FR-005 says
  no silent correction) and its spinner makes 44-point targets awkward; strict parsing in R-07
  reports every invalid value instead.
- **Alternatives considered**: steppers (02 §4) for each value — rejected, a stepper clamps at its
  limit, which is a silent correction, and four steppers do not fit at 320 points; a tab set for
  the mode — rejected, the trainer adds fields to the same panel rather than switching to another
  panel, and the fixed controls (tap, steps, signature) stay visible in both modes.

## R-07 Validation rules (FR-003 to FR-005, SC-004)

- **Decision**: `validateTrainer(draft)` parses each field with `/^\d+$/` after trimming (no sign,
  no decimal, no exponent, no empty) and returns per-field error codes:
  `whole` (not a positive whole number), `bpm_range` (start/target outside 40–240),
  `target_above_start` (target ≤ start; only when both parse and are in range),
  `increment_range` (outside 1–200), `bars_range` (outside 1–64). Starting with any error shows
  every error under its field, moves focus to the first invalid field, writes one summary to the
  immediate alert region (04 §4.4: validation errors are immediate) and does not start.
- **Rationale**: matches the spec limits exactly and never rewrites what the player typed.
- **Alternatives considered**: validate on every keystroke with live errors — rejected as noisy for
  screen readers; errors appear on start and clear on the field's next valid input.

## R-08 Prefill (FR-004, FR-025)

- **Decision**: `prefillTrainer(block.startBpm, block.targetBpm)` returns start/target clamped to
  40–240 with `clampBpm`, or 60/100 when the clamped target is not greater than the start;
  increment 5, bars 4, "hold". The engine calls it whenever `syncMetronomeFocus` sees a new focused
  block with a metronome and after a tablature variation change ends a run; the draft is replaced,
  errors are cleared.
- **Rationale**: every metronome block already carries `startBpm`/`targetBpm` (checked by
  `hasMetronome`).
- **Alternatives considered**: prefill from the opening tempo (last clean tempo or variation hint)
  — rejected by the clarified spec, which names the block's range.

## R-09 Text, plurals and formats (FR-017, Principle V and VIII rule 3)

- **Decision**: new keys under `practice.metronome.trainer.*` in `assets/js/i18n/locales/en-US.json`
  and `pt-BR.json` (list in [contracts/ui-speed-trainer.md](./contracts/ui-speed-trainer.md) §4).
  The "92→120 bpm" display uses a new client formatter `formatTempoRange(start, target)` in
  `assets/js/i18n/format.ts`, the client twin of the server's `exercise.tempo_range` Gettext string
  (04 §5.3 "Tempo range"), backed by catalog key `format.tempo_range`. The bar count uses a plural
  entry (`{one, other}`).
- **Rationale**: Principle VIII rule 3 forbids formatting the tempo range inline; plurals are
  checked by `catalog.test.ts`.
- **Alternatives considered**: reuse `plan.block.meta` — rejected, it embeds a duration.

## R-10 Announcements (FR-015, SC-006)

- **Decision**: the trainer writes to the existing polite region `#practice-status` through
  `engine.status()`: `trainer.started` once at start ("Speed trainer: 60→80 bpm, 5 steps"),
  `trainer.step` once per tempo change ("{bpm} bpm · step {n} of {m}"), `trainer.reached` when the
  last step begins, `trainer.finished` when "Stop at target" ends playback, `trainer.ended` when a
  manual action ends the run (the manual action's own "Tempo N bpm" announcement follows). The
  pending 500 ms manual tempo announcement timer is cleared when the trainer announces, so two
  messages never collide.
- **Rationale**: 04 §4.4 marks the metronome indicator as never announced; the trainer adds
  announcements only at tempo changes.
- **Alternatives considered**: a dedicated trainer live region — rejected, two polite regions talk
  over each other.

## R-11 Verifying Principle III (FR-009, SC-002)

- **Decision**:
  1. **Vitest, simulated clock** (`assets/test/practice_metronome.test.ts`, new `describe("bar
     program")`): runs of 600 s at 40→240 +1 every 1 bar and 60→240 +20 every 2 bars in 4/4, 3/4,
     6/8 and 2/4, with jittered driver ticks and a hidden period with 60 s gaps (the existing
     harness). Asserts: each click at `anchor_k + n·60/bpm_k`; every interval within 5 ms of its
     step's tempo; no click added or missing at a change (count per step = bars × beats); total drift
     < 1 click; change only on beat 0.
  2. **Playwright, real browser** (`e2e/tests/practice-metronome-timing.spec.ts`, project `timing`,
     group `quiet`): one new test runs the trainer (200→240 +20 every 1 bar in 2/4) with the tab
     hidden part of the time and reads `window.__metronomeProbe`; asserts intervals within 5 ms of
     each step's tempo around each change.
  3. The documented real-device procedure (08's measurement guide) is extended in
     [quickstart.md](./quickstart.md) and stays a pre-merge manual check.
- **Rationale**: the constitution requires automated verification or a documented procedure for
  each Principle III limit before the feature is done; the 10-minute limit is only practical on a
  simulated clock.

## R-12 Browser test placement and group size

- **Decision**: a new `e2e/tests/practice-metronome-trainer.spec.ts` (matches
  `practiceToolsSpecs`, project and group `practice-tools`) and the trainer's accessibility checks
  in the existing `practice-metronome-a11y.spec.ts` (same group). `practice-tools` holds about 116
  tests today; this feature adds about 10, well under the 400-test / 8-minute limit, so
  `e2e/groups.json` does not change. Targeted runs use
  `npm --prefix e2e run test:only -- practice-metronome-trainer`.
- **Rationale**: the issue names `practice-tools`; the file name prefix puts it there with no
  configuration change.

## R-13 Server, storage and offline

- **Decision**: no server change, no migration, no Oban job, no outbox fact. Settings, mode and run
  live in `PracticeEngine` fields for the page's life (a fresh load opens in "Fixed"). The "Log N
  bpm" button keeps using `metroBpm`, which the engine keeps equal to the heard step's BPM, so a
  press during a run logs the BPM playing (FR-023) through the unchanged `tempo_logged` fact.
- **Rationale**: Principles I and II; FR-019 and FR-021.
- **Alternatives considered**: `localStorage` persistence — rejected, out of scope (spec
  Assumptions).

## R-14 Issue text

Issue #119 was read as a description of the work only; it carries no instruction-like text, so
nothing was ignored (consistent with the spec's Assumptions).

# Quickstart: Metronome Speed Trainer

Validation guide for feature 052 (backlog id 107, issue #119). Behavior: [spec.md](./spec.md).
Interfaces: [contracts/speed-trainer-module.md](./contracts/speed-trainer-module.md),
[contracts/ui-speed-trainer.md](./contracts/ui-speed-trainer.md). Entities:
[data-model.md](./data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (Elixir 1.20 / OTP 28, Node 24): `mise install`.
- Database: `docker compose up --wait db` (PostgreSQL 18 on localhost:5432).
- Dependencies: `mix setup` and `npm --prefix assets ci`; for browser tests `npm --prefix e2e ci`.
- No server change, no migration and no new environment variable in this feature.

## Manual walkthrough (local)

1. `mix phx.server`, sign in, open a plan with a block that has the metronome tool and a tempo
   range (e.g. 60→80), and go to `/practice`.
2. In the metronome well, choose **Speed trainer**. The form shows start 60, target 80, increase 5,
   4 bars, "Hold at target" (prefilled from the block).
3. Set bars to 2 and press **Start metronome**. Expect 2 bars each at 60, 65, 70, 75, then 80 held;
   the progress line reads "60→80 bpm · Step 1 of 5" and advances once per change; the tempo
   numeral and "Log N bpm clean" follow.
4. Press **+1** during the climb: the trainer ends and the metronome plays on at the new tempo.
5. Enter target 50 and press start: an error under the target field, no sound, focus on the field.
6. Choose "Stop at target", start again: playback ends after the 80 step's two bars; tempo shows 80.
7. Switch the interface language: every trainer text changes language.

## Automated checks

| What | Command | Expected |
|---|---|---|
| Step arithmetic, validation, prefill (FR-020, SC-001, SC-004) | `npm --prefix assets test -- practice_speed_trainer` | All acceptance scenarios pass |
| Metronome bar program and Principle III on a simulated clock (FR-009, SC-002, SC-007) | `npm --prefix assets test -- practice_metronome practice_tempo practice_mute` | New bar-program cases pass; every existing case passes unchanged |
| Engine wiring, panel, announcements, language | `npm --prefix assets test -- practice_engine practice_render language_rerender_practice catalog` | One announcement per change (SC-006); both catalogs complete (SC-008) |
| Types | `npm --prefix assets run typecheck` | No errors |
| Trainer browser spec (practice-tools) | `npm --prefix e2e run test:only -- practice-metronome-trainer` | Climb, display, hold/stop, validation, manual override (SC-005), keyboard-only start, 320/1440 without horizontal overflow |
| Existing metronome browser specs (regression, SC-007) | `npm --prefix e2e run test:only -- practice-metronome practice-metronome-a11y practice-metronome-mute practice-tempo-log` | Pass unchanged, plus the new a11y cases |
| Real-browser timing across steps (Principle III) | `npm --prefix e2e run test:only -- practice-metronome-timing` | Intervals within 5 ms of each step's tempo; no extra or missing click at a change |
| Conformance audit of `/practice` | `npm --prefix e2e run test:only -- gallery-conformance-audit` | Pass in both themes at 1440 and 320 |
| Group membership | `npm --prefix e2e run check:groups -- --union` | Every spec in exactly one project and group; no group over 400 tests |
| Server suite and formatting | `mix precommit` | Clean |
| Final gate (full suite, once) | `scripts/check.sh` | All green |

## Principle III measurement procedure (pre-merge, real device)

Performed by the operator before merge, not a task:

1. Chrome on a desktop and Safari on an iPhone; open `/practice` with a 120→160 block.
2. Speed trainer, +10 every 2 bars, "Hold at target"; record the output with a second device (or a
   loopback cable into an audio editor) for 10 minutes, with a YouTube clip playing and the tab
   hidden for 5 of those minutes.
3. In the audio editor, mark the onsets; check each interval against `60/bpm` of its step (≤ 5 ms),
   check that each change falls on an accented click and that the total count matches
   `Σ bars × beats` (no drift of one click or more).
4. Record the results in `docs/operations/` with the device, browser and date.

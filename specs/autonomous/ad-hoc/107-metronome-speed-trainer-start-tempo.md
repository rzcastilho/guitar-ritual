# 107 — Metronome Speed Trainer Start Tempo

Source: https://github.com/rzcastilho/guitar-ritual/issues/119

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #119

```markdown
Title: Metronome: speed trainer (start tempo → target tempo in steps)
Labels: enhancement

## Problem

The practice metronome (`assets/js/practice/metronome.ts`, tempo helpers in `assets/js/practice/tempo.ts`) plays one fixed tempo. To build speed on a passage, the player has to stop, raise the BPM by hand and start again, which breaks the flow of the exercise.

## Goal

Add a **speed trainer** mode to the metronome: it starts at a **start tempo** and raises the tempo step by step until it reaches a **target tempo**.

## Proposed behavior

- Settings (all within `MIN_BPM`–`MAX_BPM`, 40–240):
  - **Start BPM**
  - **Target BPM** (must be greater than the start BPM)
  - **Increment** in BPM per step (e.g. 1, 2, 5)
  - **Step length**: every *N bars* (bars follow the current time signature `2/4`, `3/4`, `4/4`, `6/8`); optionally every *N seconds*
- While running, the trainer shows the current BPM, the target and the progress (e.g. `92 → 120 BPM`, step 4 of 15).
- The tempo change lands exactly on a bar boundary, with no gap or drift: the scheduler keeps computing beats from the anchor (`anchor + n × 60/bpm`) as `setBpm` does today.
- On reaching the target BPM, the trainer either **holds** the target until stopped (default) or **stops**; a choice in the settings.
- Pause/stop and restart: restarting begins again from the start BPM.
- Manual tempo changes (steps, tap tempo) during a trainer run end the trainer and keep the metronome at the chosen tempo.
- Works with the mute preference and the "blocked" sound state as the plain metronome does.

## Plans and templates

- Consider letting a practice plan / exercise template set the trainer values for the metronome tool (`lib/fretmonk/plans/tool.ex`, `assets/js/plan/model.ts`), so a plan step can say "60 → 100 BPM, +4 every 4 bars". Can be a follow-up if it grows the scope.

## UI / i18n

- Toggle between "Fixed" and "Speed trainer" in the metronome panel.
- Labels in both locales (`en-US.json`, `pt-BR.json`).
- Keyboard and screen-reader accessible; announce tempo changes politely (no announcement on every beat).

## Acceptance criteria

- [ ] With start 60, target 80, +5 every 2 bars in 4/4, the metronome plays 2 bars at 60, 65, 70, 75, then holds 80.
- [ ] Tempo changes happen on the downbeat of a bar, with no audible gap or extra click.
- [ ] Target ≤ start, or values outside 40–240, are rejected in the form.
- [ ] "Stop at target" ends playback on reaching the target.
- [ ] A manual tempo change during the run ends the trainer.
- [ ] Unit tests for the pure trainer logic (next tempo, step boundaries) next to `tempo.ts`.
- [ ] E2E spec for the trainer in the `practice-tools` group.
```

## Prerequisites

None

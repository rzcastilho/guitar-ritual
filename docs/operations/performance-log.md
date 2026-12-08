# Performance log (SC-009)

Sign-in and each placeholder screen must be usable in under 2000 ms against the production build.
The Playwright spec `e2e/tests/performance.spec.ts` writes `e2e/results/performance.json`; append one row
per recorded run (date UTC, build = git short sha, per-screen time-to-usable in ms, outcome vs. 2000 ms).

| Date (UTC) | Build | `/` | `/plan` | `/practice` | `/exercises` | Outcome |
|------------|-------|-----|---------|-------------|--------------|---------|
| 2026-12-07 | dfed424 | 190 | 213 | 208 | 162 | pass |

## Metronome timing (008, SC-001, SC-003)

Procedure: `specs/008-metronome-and-clean-tempo/quickstart.md` § 6. Record the device audio (120 bpm for 10 min:
0–3 visible, 3–8 hidden tab, 8–10 clip playing; 40 and 240 bpm for 2 min each), then run
`node e2e/support/onsets.ts <recording.wav> --bpm <bpm>`. Pass: max deviation ≤ 5 ms, drift < 500 ms,
indicator ≤ 20 ms (240 fps screen recording). Append one row per run.

| Date (UTC) | Build | Browser / OS | bpm | Max deviation (ms) | Drift (ms) | Indicator check |
|------------|-------|--------------|-----|--------------------|------------|-----------------|

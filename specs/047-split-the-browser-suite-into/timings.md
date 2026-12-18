# Timings: Split the browser suite into parallel CI jobs

## Baseline

Before the split, one job ran the whole browser suite as one chain of 35 projects.

- Run: 50026031676
- Wall-clock: 38 min
- Tests not run: 164, in 35 projects (the chain stopped early)
- Tests listed by `playwright test --list`: 1,525 in 189 files

## Local final run

The feature's single final run (T041): `scripts/check.sh fast` (passed, 3m21s), then
`scripts/check.sh browser <group>…` for the six groups in `e2e/groups.json` order, on one worker each
(split into three calls only to stay inside the session's command time limit; each group is the same
command a CI job runs). Log: `/tmp/check-final.log`.

| Group | Result | Duration | Tests |
|-------|--------|----------|-------|
| bulk | passed | 19m7s | 1,285 passed, 3 skipped |
| templates | passed | 1m16s | 28 |
| gallery | passed | 3m54s | 60 |
| community | passed | 2m28s | 26 |
| audits | passed | 8m28s | 160 |
| quiet | passed | 2m2s | 9 |
| **Total (sequential)** | all passed | **37m15s** | 1,568 passed, 3 skipped |

The CI wall-clock is bounded by the longest group (`bulk`, 19m7s) plus job set-up, not by the total.

### SC-006: title audit durations

48 `title of … in …` tests ran (24 routes × 2 locales), all passed; none took more than 15 s. Longest three:

1. `title of /plan/:id in pt-BR`: 5.6 s
2. `title of /plan/:id in en-US`: 5.5 s
3. `title of /exercises/:id in pt-BR`: 3.2 s

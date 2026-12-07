# Performance log (SC-009)

Sign-in and each placeholder screen must be usable in under 2000 ms against the production build.
The Playwright spec `e2e/tests/performance.spec.ts` writes `e2e/results/performance.json`; append one row
per recorded run (date UTC, build = git short sha, per-screen time-to-usable in ms, outcome vs. 2000 ms).

| Date (UTC) | Build | `/` | `/plan` | `/practice` | `/exercises` | Outcome |
|------------|-------|-----|---------|-------------|--------------|---------|
| 2026-12-07 | dfed424 | 190 | 213 | 208 | 162 | pass |

# Bug Verification: `bulk` browser group is the ~30 min long pole of CI (timed split)

- **Slug**: 051-speed-up-the-bulk-browser-2
- **Tested**: 2026-12-19
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: partial

## Summary

`bulk` is gone. The nine replacement groups hold exactly the counts the assessment predicted (largest 236 tests, all ≤ 400), every spec runs in exactly one group, and the suite total is unchanged (1,613). Each new project ran green on the real stack, and two whole groups (`practice-tools`, `plans`) ran green in about 3 min each. The ≤ 10 min per-leg goal is not proven here: this session ran with 4 workers (CI uses 1), only 2 of 9 groups were run whole, and the issue's acceptance is CI on `main` over several runs. Result is `partial` for that reason, not because of any failure.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Reproduction (post-fix) | `npm --prefix e2e run check:groups -- --union`; `E2E_GROUP=<p> npx playwright test --list --project=<p>` for each new project; `scripts/check.sh browser practice-tools plans` | pass | Original symptom was one group with 1,328 tests on one runner. Now 9 groups, counts shell 227, a11y 133, account 236, practice 106, practice-tools 152, exercises 119, diagrams 119, media 99, plans 137 (= 1,328). `practice-tools` 152 passed (2m54s), `plans` 137 passed (2m56s). Wall time on a 1-worker CI runner not measured (see Residual Risks) |
| New / updated tests | `npm --prefix e2e run test:only -- plans-list practice-tuner-layout clips-summary chords-a11y` (18 passed, 55.9 s); `… -- health not-found exercises-delete frame practice-tempo tests/a11y.spec` (161 passed, 3.0 min) | pass | No new spec was added; the only code change with logic is the `--union` size check in `check-groups.ts`. Together these runs hit all nine new projects (`shell`, `a11y`, `account`, `practice`, `practice-tools`, `exercises`, `diagrams`, `media`, `plans`) on the real release build + Postgres. Negative case of the size check was run by the fix step (limit 200 → exit 1), not repeated here |
| Regression suite | `scripts/check.sh fast` (mix format/compile/gettext/`mix test`, `check:groups`), then `npm --prefix assets run typecheck` and `npm --prefix assets test` | pass | `mix test`: 2563 passed, 1 skipped. `check:groups`: 14 groups, 18 projects, 190 specs, all assigned once. Typecheck clean. Vitest: 85 files, 1954 passed. `tsc` was missing at first because `assets/node_modules` was absent in the fresh worktree; `npm --prefix assets ci` fixed it (no tracked file changed). The full 14-group browser suite (~45 min here) was not run; the remaining groups are untouched by this change |
| Lint / type-check | `mix format --check-formatted`, `mix compile --warnings-as-errors` (inside `check.sh fast`), `npm --prefix assets run typecheck` | pass | e2e TypeScript is exercised by Playwright loading `playwright.config.ts` and `check-groups.ts` without error |

## Output Excerpts

```
total: 1613 tests (whole suite: 1613)
browser groups: 14 groups, 18 projects, 190 specs, all assigned once

18 passed (55.9s)          # plans-list practice-tuner-layout clips-summary chords-a11y
161 passed (3.0m)          # health not-found exercises-delete frame practice-tempo tests/a11y.spec
152 passed (2.9m)          # practice-tools group
137 passed (2.9m)          # plans group
browser group practice-tools: passed (2m54s)
browser group plans: passed (2m56s)
Result: 2563 passed (1 doctest, 2562 tests), 1 skipped
Test Files  85 passed (85)   Tests  1954 passed (1954)
```

Note: plain `playwright test --list --project=<p>` without `E2E_GROUP` lists the chained (cumulative) set, e.g. `plans` showed 1,328; with `E2E_GROUP=<p>` it shows the per-group counts above. This is the documented chained mode, not a wiring fault.

## Residual Risks

- **Duration unproven.** Per-leg time ≤ 10 min rests on the assessment's per-file timings (largest group ≈ 378 s here, ≈ 4.2 min in CI by the 1.5× ratio). This session ran 4 workers, so the ~3 min figures are not comparable to CI's 1 worker. Seven groups (`shell`, `a11y`, `account`, `practice`, `exercises`, `diagrams`, `media`) were not run whole. Proof is two or more `Tests` runs on `main`.
- **CI cache-save leg** (`matrix.group == needs.browser-groups.outputs.first`, `jq` over `groups.json`) cannot run locally; only a real workflow run confirms it saves the cache.
- **Pre-existing failure.** `theme-preference` US5-1 (`.tablature-tab` border) is not caused by this change; it lands in `account` and will fail that leg until fixed separately. Not run whole here, so not re-observed.
- **Catch-all regrowth.** `shell` (≈ 297 s) takes new specs; the 400-test check does not bound time.
- A first, over-broad targeted run (pattern `a11y.spec` matched every `*a11y*` spec, 368 tests) had its output filtered away and is not counted; the narrower rerun above (161 passed) is the evidence.

## Recommendation

Hold for CI confirmation, then close. The split, wiring, counts and non-browser regressions are verified. Merge, run `Tests` on `main` at least twice, and confirm every browser leg ≤ 10 min, the cache is still saved by the first group, and no new flaky tests. If one leg exceeds the budget, split it further by feature area in `e2e/groups.json` (`practice-tools`, `exercises` and `plans` have the least headroom).

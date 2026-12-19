# Bug Verification: `bulk` browser group split into feature-area groups

- **Slug**: 051-speed-up-the-bulk-browser
- **Tested**: 2026-12-19
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: partial

## Summary

The structural symptom is gone. No browser group owns more than 360 tests (was 1,328 in `bulk`), and every spec
runs in exactly one group (`check:groups -- --union`). The runtime goal (each CI leg ≤ 10 min) was not
exercised: no browser group ran, because this session has no PostgreSQL and no `deps/`. That needs GitHub
Actions, so the result is `partial`, not `verified`.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Reproduction (post-fix) | `npm --prefix e2e run check:groups -- --union`; `npx playwright test --list --project=<p>` for each new project | pass | Reproduction in the assessment was the group size from `--list`. Now: shell 360, account 236, practice 258, exercises 337, plans 137 (largest 360 ≤ 400). Chained `--list` counts are cumulative and consistent (360 → 596 → 854 → 1191 → 1328). The ~30 min CI wall time was **not** re-measured (needs GitHub Actions). |
| New / updated tests | `npm --prefix e2e run check:groups -- --union` (the fix adds no spec; it adds the 400-test size check to this script) | pass | Exit 0: "10 groups, 14 projects, 190 specs, all assigned once"; total 1613 = whole suite 1613. The negative case (limit lowered to 300) was done by the fix step and not repeated here, because this step must not edit source. |
| Regression suite | `npm --prefix e2e run check:groups`; `bash -n scripts/check.sh`; `scripts/check.sh browser nosuch`; grep for `bulk` | pass | Scope: static/structural checks only. Plain `check:groups` passes. `check.sh` has valid syntax, and an unknown group is rejected with the new valid list (`shell account practice exercises plans templates gallery community audits quiet`). No `bulk` left in `tests.yml`, `AGENTS.md`, `fly-deploy.md`, `groups.json`, `playwright.config.ts` or `check.sh`. **Not run**: `mix test`, `scripts/check.sh browser <group>` (any group), the full Playwright suite. All need PostgreSQL and a release build; no `deps/`, `psql` or `pg_isready` here. |
| Lint / type-check | `scripts/check.sh fast` | skipped | `mix format` needs `deps/`, which is absent. The change touches no Elixir or `assets/` code. |

## Output Excerpts

```
  shell: 360 tests
  account: 236 tests
  practice: 258 tests
  exercises: 337 tests
  plans: 137 tests
  templates: 29 tests / gallery: 60 / community: 26 / audits: 160 / quiet: 10
  total: 1613 tests (whole suite: 1613)
browser groups: 10 groups, 14 projects, 190 specs, all assigned once
```

`tests.yml` (read, not executed): `browser-groups` now outputs `cache-writer` (`jq -r '.groups[0].name' e2e/groups.json`
= `shell`), and the cache-save step uses `matrix.group == needs.browser-groups.outputs.cache-writer`.
The YAML was not parsed (no PyYAML here) and `jq` is not installed here, so the step was not run.

## Residual Risks

- The runtime goal (every leg ≤ 10 min, no new flaky tests) is unverified. `shell` (360 tests, with `a11y` 133 and
  `layout` 107, probably heavier per test) is the likeliest to exceed 10 min.
- No browser spec ran under the new projects (`shell`, `account`, `practice`, `exercises`, `plans`). Wiring is proven
  by `--list` only. A spec that depended on data written by another spec (the old shared `chromium` database) would
  show up only in CI.
- The `tests.yml` edit was not parsed or run. A mistake in it (for example the cache-writer output) would show
  up on the first CI run. Its worst case is no cache save, not a failed run.
- Chained-mode order (new groups before `templates`) was checked by reading `groups.json`, not by a chained run.

## Recommendation

Hold for merge-time confirmation, not reopen. The structural fix holds and nothing regressed in what could be run.
Run `scripts/check.sh browser shell account practice exercises plans` where PostgreSQL is available, or let the `Tests`
workflow do it. Then check two or more runs on `main` for every browser group leg at ≤ 10 min and no new flaky tests.
If `shell` is over 10 min, split it again by area.

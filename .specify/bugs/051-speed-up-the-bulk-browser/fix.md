# Bug Fix: split the `bulk` browser group into feature-area groups

- **Slug**: 051-speed-up-the-bulk-browser
- **Fixed**: 2026-12-19
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

The `bulk` group (project `chromium`, 1,328 tests, ~30 min on one runner) is replaced by five
feature-area groups of at most 360 tests each (`shell`, `account`, `practice`, `exercises`,
`plans`), so CI runs them on five parallel runners. The cache-save step no longer hard-codes
`bulk`, a 400-test size limit is enforced by `check:groups -- --union`, and the constitution,
`AGENTS.md` and `fly-deploy.md` are updated.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `e2e/playwright.config.ts` | modified | New projects `account`, `practice` (ignores the timing spec), `exercises`, `plans`. Catch-all project renamed `chromium` → `shell`; its `testIgnore` (`otherSpecs`) now also lists the four new regexes. Comment tells authors to name specs after their feature area. |
| `e2e/groups.json` | modified | `bulk` replaced by `shell`, `account`, `practice`, `exercises`, `plans`, placed before `templates` (chained-mode order; their specs expect an empty template library). No `workers` key. |
| `.github/workflows/tests.yml` | modified | `browser-groups` job outputs `cache-writer` (first group of `groups.json`); the cache-save `if` uses it instead of `matrix.group == 'bulk'`. `groups.json` stays the only list. |
| `e2e/support/check-groups.ts` | modified | `MAX_GROUP_TESTS = 400`; `--union` fails with `group X owns N tests (max 400): split it by feature area`. Pure size check. |
| `AGENTS.md` | modified | Ten groups, names, size limit, catch-all note. |
| `docs/operations/fly-deploy.md` | modified | One job per group; removed the stale "a failed project stops every project after it" sentence. |
| `.specify/memory/constitution.md` | modified | New Quality Gates bullet (no group > ~400 tests; split by feature area, no sharding, no more workers); new Sync Impact Report, 1.6.0 kept as "Previous"; version 1.6.0 → 1.7.0, Last Amended 2026-12-19. |

## Diff Highlights

```ts
const practiceSpecs = /\/practice-.*\.spec\.ts$/;
const exercisesSpecs = /\/((exercises|fretboard|chords|tablature|audio|clips)-.*|clip-player-real)\.spec\.ts$/;
const plansSpecs = /\/(plans?-.*|progress(-.*)?)\.spec\.ts$/;
```

```yaml
if: ${{ matrix.group == needs.browser-groups.outputs.cache-writer && !cancelled() && steps.cache.outputs.cache-hit != 'true' }}
```

## Tests Added or Updated

- No new spec. `e2e/support/check-groups.ts` gains the size check; it is exercised by the commands below.

## Local Verification

- `npm --prefix e2e run check:groups -- --union` → pass. Counts: shell 360, account 236, practice 258,
  exercises 337, plans 137, templates 29, gallery 60, community 26, audits 160, quiet 10; total 1613 =
  whole suite 1613; "10 groups, 14 projects, 190 specs, all assigned once". These match the assessment table.
- Negative case: with `MAX_GROUP_TESTS` temporarily 300 → `group shell owns 360 tests (max 300)` and
  `group exercises owns 337 tests (max 300)`, exit 1. Limit restored to 400.
- `scripts/check.sh fast` → not run to completion: the worktree has no `deps/`, so `mix format` fails
  (`Unknown dependency :ecto_sql`); the `check:groups` part was run directly above.
- Not run: a targeted spec or `scripts/check.sh browser <group>`. They need PostgreSQL and a built release;
  this session has no `pg_isready`/`psql` and no `deps/`. Project wiring is proven by `--list` through
  `check:groups --union` (every spec runs once, in the expected project).
- `tests.yml` YAML not parsed (no PyYAML here); the edit is a one-line `if` and an added step output.

## Deviations from Assessment

None. Optional step 7 (size check) was done, and the cache writer is derived from `groups.json`, as the
review suggested. The catch-all project was renamed to `shell` (the assessment's cleaner option).

## Follow-ups

- After merge, check two or more `Tests` runs on `main`: every browser group leg should take ≤ 10 min,
  and the summary reporter should show no new flaky tests. `shell` (360 tests, with `a11y` and `layout`)
  is the likeliest to exceed 10 min; if so, split it again by area.
- Run `scripts/check.sh browser shell account practice exercises plans` where PostgreSQL is available
  (the final gate for this change).
- The first run after merge has a cold cache for the new cache-writer logic only if `mix.lock`/`mise.toml`
  changed; otherwise the existing key still hits.

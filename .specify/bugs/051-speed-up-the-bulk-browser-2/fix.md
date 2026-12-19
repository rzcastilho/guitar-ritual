# Bug Fix: split the `bulk` browser group into nine timed feature-area groups

- **Slug**: 051-speed-up-the-bulk-browser-2
- **Fixed**: 2026-12-19
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

`bulk` (catch-all project `chromium`, 1,328 tests, ~30 min) is replaced by nine groups sized from the
measured per-file seconds in the assessment (largest ≈ 378 s here). The cache-save step no longer names
`bulk`, `check:groups -- --union` rejects a group over 400 tests, and the rule is in the constitution
(v1.7.0).

## Changes

| File | Change | Notes |
|------|--------|-------|
| `e2e/playwright.config.ts` | modified | Eight new projects (`a11y`, `account`, `practice`, `practice-tools`, `exercises`, `diagrams`, `media`, `plans`) with file-name-anchored regexes; `chromium` renamed `shell` (catch-all, `testIgnore: otherSpecs`); all new regexes added to `otherSpecs`; `practice` ignores the timing and tool specs, `practice-tools` ignores the timing spec |
| `e2e/groups.json` | modified | `bulk` replaced by nine groups at the top, before `templates` (chained order), no `workers` key |
| `.github/workflows/tests.yml` | modified | `browser-groups` also outputs `first` (`jq -r '.groups[0].name'`); the cache-save leg is `matrix.group == needs.browser-groups.outputs.first`, so `groups.json` stays the only list |
| `e2e/support/check-groups.ts` | modified | `--union` fails a group over `MAX_GROUP_TESTS = 400` tests |
| `e2e/tests/templates-chords-legacy.spec.ts` | modified | Comment only: `chromium` → `shell` |
| `AGENTS.md` | modified | Fourteen groups listed, size rule, catch-all note |
| `docs/operations/fly-deploy.md` | modified | One job per group of `groups.json`; stale "a failed project stops every project after it" sentence replaced |
| `.specify/memory/constitution.md` | modified | New Development Workflow bullet (≤ ~400 tests or ~8 min per group, split by feature area, no shards, no more workers); 1.6.0 → 1.7.0, new Sync Impact Report (1.6.0 kept as previous), Last Amended 2026-12-19 |

## Diff Highlights

```ts
// playwright.config.ts: anchored on the file name, so /clips- skips practice-clips-* and /audio- skips audit-*
const mediaSpecs = /\/(clips-.*|clip-player-real|audio-.*)\.spec\.ts$/;
const practiceToolsSpecs = /\/practice-(tuner|metronome|recorder|note-reader)(-.*)?\.spec\.ts$/;
{ name: "practice", testMatch: practiceSpecs, testIgnore: [timingSpec, practiceToolsSpecs], use: desktop },
```

```yaml
if: ${{ matrix.group == needs.browser-groups.outputs.first && !cancelled() && steps.cache.outputs.cache-hit != 'true' }}
```

## Tests Added or Updated

- No new spec. `check-groups.ts` gains the size check (pure count; it cannot check time, the constitution says so).

## Local Verification

- `npm --prefix e2e run check:groups -- --union` → pass: 14 groups, 18 projects, 190 specs, all assigned once;
  counts shell 227, a11y 133, account 236, practice 106, practice-tools 152, exercises 119, diagrams 119,
  media 99, plans 137 (identical to the assessment table, total 1,328 for the nine), whole suite 1,613 = sum.
- Negative case: limit lowered to 200 temporarily → `group too big: shell …` and `account …` reported,
  exit 1; limit restored to 400.
- `npm --prefix e2e run test:only -- plans-list practice-tuner-layout clips-summary chords-a11y` → 18 passed
  (1.0 m), run in projects `plans`, `practice-tools`, `media`, `diagrams` on the real stack.
- `scripts/check.sh fast` → **not completed**: `check_old_name` ok, then `mix` stops with "Unchecked
  dependencies for environment dev: phoenix_live_reload" (the fresh worktree's `deps` is not fully built for
  `dev`). Environment issue unrelated to this change; `check:groups` (the part of `fast` that this change
  touches) was run directly and passes.
- Whole groups were **not** timed, as the assessment directs; runtime proof is CI on `main`.

## Deviations from Assessment

None.

## Follow-ups

- Run `Tests` on `main` two or more times and confirm every browser leg ≤ 10 min with no new flaky tests;
  re-split by feature area if one exceeds it (`practice-tools` ≈ 378 s here, `exercises` ≈ 353 s, `plans` ≈ 348 s
  have the least headroom).
- `theme-preference` US5-1 (`.tablature-tab` uses `border.default`, test wants `border.control`) is a
  pre-existing failure from 049; it will fail the `account` leg as it failed `bulk`. Fix separately.
- Repo-wide `mix` checks in `scripts/check.sh fast` need `mix deps.get`/compile for `dev` in this worktree.

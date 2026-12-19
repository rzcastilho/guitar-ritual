# 106 — Speed Up The Bulk Browser

Source: https://github.com/rzcastilho/guitar-ritual/issues/111

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #111

````markdown
Title: Speed up the bulk browser group in CI (~30 min on one worker)
Labels: none

## Problem

The `bulk` browser group (Playwright project `chromium`) is the long pole of the `Tests` workflow on `main`. Even after #103 split the suite into parallel CI jobs, it alone takes about 30 minutes, while every other group finishes in 3–7 minutes:

| Run | `bulk` job |
|---|---|
| 50373619147 | 35m25s |
| 50379722403 | 29m08s (`1285 passed (28.5m)`) |
| 50389638772 | still running after the other six groups had finished |

So the whole workflow, and any deploy gated on it, waits ~30 min for one job.

## Finding

The job log shows the project runs serially:

```
Running 1288 tests using 1 worker
```

`bulk` takes every spec no other project selects (`otherSpecs` in `e2e/playwright.config.ts`): about 136 spec files, 1288 tests. `groups.json` sets no `workers` for `bulk` and the config sets `fullyParallel: true`, yet Playwright still resolves to 1 worker. That needs an explanation (worker default on the runner, a spec forcing serial mode, or shared state the specs rely on).

## Goal

The `bulk` job finishes in about 10 minutes or less, in line with the other groups, with no new flakiness.

## Options to evaluate

1. **More workers in the job**: find out why it runs on 1 worker, then set an explicit count (e.g. `"workers": 4` in `groups.json`) if the specs are isolated enough (each test signs in its own user, so data does not collide).
2. **Shard `bulk` across matrix legs**: Playwright `--shard=i/n`, e.g. `bulk-1`…`bulk-3`, each on its own runner, server and database. `groups.json` stays the single list of groups.
3. ✅ **Split `bulk` into smaller named groups** by feature area (practice, plans, settings, system-states, ...) so no group owns more than ~400 tests. **← Chosen: implement this option.**
4. **Trim per-test cost**: reuse signed-in storage state instead of signing in through the UI, and look at the slowest specs (`--reporter` durations) for fixed waits.

## Decision

Go with **option 3**: split `bulk` into smaller named groups by feature area. Options 1, 2 and 4 are out of scope for this issue.

The rule behind it must also be recorded in the project constitution (`.specify/memory/constitution.md`), next to the existing E2E rules: no browser group may own more than ~400 tests; when a group outgrows that limit, it is split into named groups by feature area in `e2e/groups.json` (not sharded, not given more workers).

## Acceptance

- `bulk` (or what replaces it) finishes in ≤ 10 min on `main` over several runs.
- `npm --prefix e2e run check:groups -- --union` still passes: every spec runs in exactly one project and group.
- No increase in flaky tests reported by the summary reporter.
- `AGENTS.md` and `docs/operations/fly-deploy.md` updated if the group list or the commands change.
- Project constitution (`.specify/memory/constitution.md`) amended with the group-size rule (max ~400 tests per group, split by feature area), with version bump and sync impact report.
````

## Prerequisites

None

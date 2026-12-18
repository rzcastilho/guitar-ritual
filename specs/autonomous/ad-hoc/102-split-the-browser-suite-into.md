# 102 — Split The Browser Suite Into

Source: https://github.com/rzcastilho/guitar-ritual/issues/103

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #103

```markdown
Title: Split the browser suite into parallel CI jobs
Labels: none

## Problem

The `Browser suite` job in `.github/workflows/tests.yml` runs the whole Playwright suite on one runner, against one server and one database. Run 50026031676 took 38 minutes and still left 164 tests in 35 projects unrun because an earlier project failed. A full green run will take longer, close to the job's 120-minute timeout as the suite grows, and every fix needs another 40-minute run to check.

Most of the time goes to the serial chain in `e2e/playwright.config.ts`:

`chromium → templates → gallery → gallery:* (24 files, one project each) → i18n-pseudo → audit-045 → load-faults → timing`

The gallery, moderation, publication and publish specs reset and reload global state: the shared starter plans and the starter templates every user sees. That is why each file is its own project, chained after the previous one, and why one failure stops everything after it.

Long single tests also run close to the 30 s test timeout under load. In the full `gallery-conformance-audit.spec.ts` run, `every VISITS path has a real title in en-US` timed out once at 30.7 s, while it takes about 15.5 s alone.

## Proposal

1. **Split the job into a matrix of independent jobs.** Each job gets its own runner, server and database, so global state is no longer shared between them. A starting split could be:
   - `chromium` (the bulk of the specs, already `fullyParallel`);
   - `templates` + the gallery chain + `i18n-pseudo` + `audit-045`;
   - `load-faults` + `timing` (these need a quiet host, so they stay alone and on one worker).

   Each job runs its projects with `--project ... --no-deps`. Check what each project really needs from the projects before it, and seed that state explicitly instead of relying on the chain order.
2. **Break up the gallery chain where possible.** Find which gallery specs really depend on global state and which only read it. Specs that only read it can share a project and run in parallel. Specs that write it can be grouped in more than one job, each with its own database.
3. **Split long tests.** For example, `gallery-conformance-audit.spec.ts` "titles in both languages" visits every route in one test. One test per route, or per group of routes, would be faster in parallel and would stay well under the timeout.
4. Evaluate Playwright `--shard` for the `chromium` project, checking how it interacts with project dependencies.

## Done when

- The browser suite on `main` (nightly and manual) finishes in a fraction of today's 38+ minutes. Target: under 15 minutes.
- A failure in one job no longer stops the projects in the other jobs from running.
- Every job uploads `e2e/results/` on failure and writes its project summary to the step summary, as the current job does.
- No test is dropped by the split: the union of the jobs runs exactly the tests that `scripts/check.sh browser` runs today.
- `scripts/check.sh browser` still runs the whole suite locally in one command.

Related: #100.
```

## Prerequisites

None

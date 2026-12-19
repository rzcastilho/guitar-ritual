# Bug Assessment: `bulk` browser group is the ~30 min long pole of CI

- **Slug**: 051-speed-up-the-bulk-browser
- **Created**: 2026-12-19
- **Source**: https://github.com/rzcastilho/guitar-ritual/issues/111 (via the seed file `specs/autonomous/ad-hoc/106-speed-up-the-bulk-browser.md`)
- **Verdict**: valid
- **Severity**: medium

## Report (verbatim or summarized)

URL handling: the URL `https://github.com/rzcastilho/guitar-ritual/issues/111` (host `github.com`)
is on the allowlist, but it was **not fetched**: the issue text was already copied into the seed file
at start, and this session has no GitHub credential and must not contact the issue. Policy branch:
`allowlisted` (fetch not needed; seed file used).

Summary of issue #111 ("Speed up the bulk browser group in CI (~30 min on one worker)"):

- The `bulk` browser group (Playwright project `chromium`) is the long pole of the `Tests` workflow
  on `main`: 35m25s, 29m08s (`1285 passed (28.5m)`), and one run still going after the other groups
  had finished. Every other group takes 3–7 min.
- The job log says `Running 1288 tests using 1 worker`. `bulk` takes every spec that no other
  project selects (`otherSpecs` in `e2e/playwright.config.ts`).
- Four options were listed. The issue's **Decision** picks option 3: split `bulk` into smaller named
  groups by feature area so that no group owns more than ~400 tests. Options 1 (more workers),
  2 (sharding) and 4 (trimming per-test cost) are out of scope.
- The rule must also go into `.specify/memory/constitution.md` next to the existing E2E rules: no
  browser group may own more than ~400 tests; a group that outgrows the limit is split into named
  groups by feature area in `e2e/groups.json` (not sharded, not given more workers). The amendment
  needs a version bump and a sync impact report.
- Acceptance: the replacement groups each finish in ≤ 10 min on `main` over several runs;
  `npm --prefix e2e run check:groups -- --union` passes; no more flaky tests; `AGENTS.md` and
  `docs/operations/fly-deploy.md` updated if the group list or commands change; constitution amended.

Unverified: the issue contains no instruction-like text aimed at the agent. Its "Decision" and
"Acceptance" sections are the maintainer's scope for the work and are treated as requirements.

## Symptom

The `bulk` CI job runs 1,288 tests (1,328 today) serially and takes ~30 min. It gates the whole
`Tests` workflow and any deploy that waits for it. The expected behavior is that no browser group
takes much longer than the others: each job finishes in ≤ ~10 min.

## Reproduction

1. Run the `Tests` workflow on `main` (push, nightly schedule or `workflow_dispatch`).
2. Open the `Browser group: bulk` job. The log shows `Running 1288 tests using 1 worker`, and the
   job takes ~29–35 min, while `templates`, `gallery`, `community`, `audits` and `quiet` take 3–7 min.
3. Locally, see the size of the group without a server:
   `cd e2e && E2E_GROUP=bulk npx playwright test --list --project=chromium --reporter=json`.
   On this branch's base (`db681eb`) that lists **1,328 tests in 137 spec files**. It has grown
   since the issue (1,288) because 049/050 added tablature specs.

The CI timings were not reproduced here: they need GitHub Actions. The test counts above were
measured in this session.

## Suspected Code Paths

- `e2e/playwright.config.ts:37-58` — the `chromium` project is the catch-all:
  `testIgnore: otherSpecs`. Every spec whose name does not match a prefix that another project owns
  lands here, so the group grows with each feature.
- `e2e/groups.json:3` — `{ "name": "bulk", "projects": ["chromium"] }`. One group, so one CI job,
  one runner and one server for 137 files.
- `.github/workflows/tests.yml:86-125` — one matrix leg per group name from `groups.json`. More
  groups mean more parallel legs with no workflow edit.
- `.github/workflows/tests.yml:127-130` — the "Save deps and builds" step is hard-wired to
  `matrix.group == 'bulk'`. If `bulk` is renamed or removed, the cache is never saved again.
- `e2e/support/check-groups.ts` — the coverage check (`--union`). It already checks that the
  new groups add up to the whole suite. It does not enforce a group-size limit.
- `e2e/support/reset-templates.ts` — `globalSetup` empties plans and templates once per invocation.
  The `chromium` specs expect an empty template library. In chained mode (plain
  `npm --prefix e2e test`) a group depends only on the group before it, so the new groups must come
  before `templates` in `groups.json`.
- `AGENTS.md:10` — lists the six groups by name (`bulk`, …).
- `.specify/memory/constitution.md:214-262` (Development Workflow and Quality Gates) and the Sync
  Impact Report at the top: this is where the group-size rule goes. Current version 1.6.0.
- `docs/operations/fly-deploy.md:117-119` — browser-suite paragraph. It names no group, but it still
  says "a failed project stops every project after it", which has been out of date since 047.

Per-area test counts measured from `--list` (current `chromium` project, 1,328 tests):

| Candidate group | Spec files (by name prefix) | Tests |
|---|---|---|
| `practice` | `practice-*` (except `practice-metronome-timing`, already in `timing`) | 258 |
| `exercises` | `exercises-*`, `fretboard-*`, `chords-*`, `tablature-*`, `audio-*`, `clips-*`, `clip-player-real` | 337 |
| `plans` | `plan-*`, `plans-*`, `progress*` | 137 |
| `account` | `sign-in*`, `google-sign-in`, `account-*`, `restricted`, `session-expiry`, `data-export`, `landing*`, `logo-animation`, `i18n-detection`, `i18n-switch`, `not-found`, `health`, `brand`, `fonts`, `theme*` | 236 |
| `shell` (remaining catch-all) | `a11y` (133), `layout` (107), `design-conformance-layout`, `audit-052-layout`, `audit-fixes`, `audit-label-inset`, `frame`, `keyboard`, `motion`, `offline`, `performance`, `shell`, `states`, `system-states-offline`, `system-states-save`, `transport` | 360 |

## Root Cause Hypothesis

This is a scaling problem in the suite layout, not a code defect. Feature 047 split the suite into
CI groups, but it kept one catch-all project (`chromium`) for every spec without a dedicated prefix,
in one group (`bulk`). Every feature since then has added its specs there, so one group now owns
~87% of the browser tests (1,328 of ~1,610) and runs on one runner. 047's research expected that
job to run "with two workers on a 4-vCPU runner". The CI log shows `1 worker`. Playwright's default is
half of the logical CPUs, so the most likely cause is that the `ubuntu-24.04` runner gives the job
2 vCPUs (the standard size for private repositories), which resolves to 1 worker. No
`groups.json` `workers` key, project `workers` or CLI flag applies to `chromium`. The
`mode: "serial"` files are all in other projects, except `exercises-delete` and part of
`theme-preference`, and serial mode only orders tests inside one file; it does not lower the worker
count. The worker cause is not verified because the runner's CPU count cannot be read from here,
but it does not change the chosen fix. Option 3 adds runners, not workers, so it works whatever
the per-runner worker count is. At the observed ~1.33 s per test (28.5 min / 1,285), groups of
≤ ~360 tests run in ≤ ~8 min of test time, plus job set-up. Confidence: **high** that the group size
causes the slowness; **medium** on why the job got 1 worker.

## Proposed Remediation

**Preferred**: split the `bulk` group into five feature-area groups (option 3, as the issue
decides), with at most ~360 tests each:

1. `e2e/playwright.config.ts`: add four projects with `testMatch` regexes anchored on the file
   name, in the existing `specFile`/regex style: `practice` (`/\/practice-.*\.spec\.ts$/` with
   `testIgnore: timingSpec`), `exercises`, `plans` and `account` (explicit names or prefixes as in
   the table above). Add each regex to `otherSpecs` so the `chromium` catch-all no longer runs
   those files. Keep one catch-all project so new spec files still land somewhere, and
   update its comment. Two choices for the catch-all: keep the project name `chromium` in a group
   called `shell`, or rename the project to `shell`. Renaming is cleaner, but the per-project
   summary in old CI logs will no longer match the new name. All new projects use `desktop` and the
   default parallelism, like `chromium` today.
2. `e2e/groups.json`: replace `{ "name": "bulk", … }` with five groups (for example `shell`,
   `account`, `practice`, `exercises`, `plans`) **at the top of the list, before `templates`**. In
   chained mode they then run before the template-loading specs. No `workers` key.
3. `.github/workflows/tests.yml:127-130`: the cache-save condition `matrix.group == 'bulk'` must
   name a group that still exists (for example the first group, or the catch-all group). Otherwise
   deps and `_build` are never saved after a cache miss, and every leg rebuilds from scratch. A
   better option is to read the writer group from `groups.json` (for example the first entry via
   the `browser-groups` job output), so that `groups.json` stays the only list.
4. `AGENTS.md:10`: update the group count and names ("six groups" becomes ten).
5. `docs/operations/fly-deploy.md:117-119`: say that the browser suite runs as one job per group of
   `e2e/groups.json`, and replace the stale "a failed project stops every project after it"
   sentence. Each group has its own job, and a failing group does not stop the others.
6. `.specify/memory/constitution.md`: add a Development Workflow and Quality Gates bullet next to
   the browser-test bullets. No browser group in `e2e/groups.json` may own more than ~400 tests.
   When a group outgrows that, it is split into named groups by feature area, not sharded and
   not given more workers. MINOR bump 1.6.0 → 1.7.0 (materially expanded guidance). Add a new Sync
   Impact Report at the top that keeps the 1.6.0 entry as "Previous", and update
   `Last Amended`.
7. Optional but cheap, and in the spirit of the rule: have `e2e/support/check-groups.ts --union`
   fail when a group lists more than 400 tests, so that the catch-all cannot grow back silently. It
   already prints per-group counts. This changes no scope decision. Leave it out if the fix should
   stay minimal.

**Alternatives** (optional):
- Four groups instead of five (for example merge `plans` 137 into `practice` 258, giving 395).
  This is one fewer runner, but `practice` sits right at the limit and the next feature pushes it
  over.
- Split by alphabetical ranges or by test count instead of by feature area. This is rejected by
  the issue's decision: it is not stable as specs are added, and it is not readable.
- Options 1, 2 and 4 of the issue are out of scope by the issue's own decision.

**Files likely to change**:
- `e2e/playwright.config.ts`
- `e2e/groups.json`
- `.github/workflows/tests.yml`
- `AGENTS.md`
- `docs/operations/fly-deploy.md`
- `.specify/memory/constitution.md`
- `e2e/support/check-groups.ts` (only if the size check of step 7 is added)

**Tests to add or update**:
- `npm --prefix e2e run check:groups -- --union` must pass. It must show every new group with ≤ 400
  tests and a total equal to the whole suite, which proves that each spec runs exactly once.
- `scripts/check.sh fast` (runs `check:groups`).
- One targeted spec per new project, to confirm that the project selects it, for example
  `npm --prefix e2e run test:only -- plans-list` (fast; no full run needed to check the wiring).
- `scripts/check.sh browser shell account practice exercises plans`: each new group alone in split
  mode, the same command each CI job runs. This is the final gate. It replaces the old `bulk` run,
  and the other groups are unchanged.
- If step 7 is done: a negative case for the size check, for example a temporary group of >400
  tests that makes the check report `group … owns N tests (max 400)`. A manual check is enough;
  no new spec is needed.
- Post-merge (cannot be done in the session): two or more `Tests` runs on `main` show every browser
  group leg at ≤ 10 min, and the summary reporter shows no new flaky tests.

## Risks & Considerations

- **Cache writer**: the most likely regression. If `tests.yml` still says `matrix.group == 'bulk'`,
  no leg ever saves the deps and build cache. Every leg then rebuilds the release (several minutes
  each), and that could erase the gain.
- **Chained-mode ordering**: the new groups must come before `templates` in `groups.json`. Their
  specs expect an empty template library, and `globalSetup` clears it only once per invocation.
- **Hidden cross-spec coupling**: today the `chromium` specs share one database on one worker. On
  separate runners each group gets its own database, so they are better isolated than before. A
  spec that silently relied on data written by another `chromium` spec would fail, but none is
  known, and the specs already run multi-worker locally. Watch the first CI runs for new failures.
- **Test count is a proxy for duration**: `a11y` (133 tests) and `layout` (107) are probably heavier
  per test. The catch-all `shell` group (360) is the one most likely to exceed 10 min. If it does,
  split it again by area (for example, move the audit and layout specs to their own group).
- **CI cost**: four extra matrix legs, each with checkout, toolchain, `npm ci`, the Playwright
  install and a release build or cache restore. This means more runner minutes for a shorter
  wall-clock time. The issue accepts that trade-off.
- **Catch-all regrowth**: new specs keep landing in the catch-all. The constitution rule, plus the
  optional size check in `check:groups`, keeps this from happening again.
- Per-project names show in the summary reporter and the CI logs, so renaming `chromium` changes
  how past runs compare with new ones. This is cosmetic.
- The worker-count explanation (likely a 2-vCPU runner) is unverified. It is recorded as an
  explanation only and does not change the fix.

## Open Questions

- The exact group names and boundaries are a design choice for the fix step. The table above is a
  workable split by feature area with every group ≤ 360 tests. It is not a requirement, and no
  clarification is needed.
- Whether the CI runner has 2 or 4 vCPUs (and so why the job got 1 worker) cannot be checked
  without GitHub access. This does not affect the chosen fix.

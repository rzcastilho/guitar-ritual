# Implementation Plan: Split the browser suite into parallel CI jobs

**Branch**: `feature/047-split-the-browser-suite-into` (feature 102, GitHub issue #103) | **Date**: 2026-12-18 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/047-split-the-browser-suite-into/spec.md`

## Summary

The Playwright suite (1,525 tests, 189 spec files) runs today as one CI job whose projects form one
dependency chain (`chromium → templates → 38 gallery-chain projects → i18n-pseudo → audit-045 →
load-faults → timing`); one failure skips everything after it, and a run takes 38+ minutes.

Approach (research.md):

1. **One groups file, six groups.** `e2e/groups.json` is the only list of groups and their projects
   (C-03): `bulk` (`chromium`), `templates`, `gallery`, `community`, `audits` (conformance audit,
   pseudo-language audit, 045 layout audit; one worker), `quiet` (load faults, timing; one worker).
   It is read by the Playwright config, `scripts/check.sh` and the workflow (R-03, R-04).
2. **No cross-group dependencies.** Research R-01 shows no project needs state left by an earlier
   one: `globalSetup` resets plans and templates at the start of each Playwright invocation (each
   group), and every gallery writer resets and loads what it needs in its own `beforeEach`. With
   `E2E_GROUP` set, the config emits only in-group dependencies (none planned); without it, groups
   are chained in file order so plain `npm --prefix e2e test` stays valid.
3. **Gallery chain broken up.** 35 of the 38 chain specs write shared state and 3 only read it
   (R-02, one reason per spec). Readers share `gallery-read` (parallel); writers go into two
   one-worker projects in separate jobs (`gallery-write`, `community-write`) instead of 38 chained
   projects, so a failing file no longer skips the later ones.
4. **CI matrix.** A `browser-groups` job emits the group names from `groups.json`; a
   `browser-group` matrix (`fail-fast: false`, 60 min each) runs `scripts/check.sh browser <group>`
   on its own runner, server and database, uploads `playwright-results-<group>` on failure and writes
   `### Browser suite: <group>`; a `Browser suite` job keeps the single pass/fail signal (R-08).
5. **Local parity.** `scripts/check.sh browser` runs every group one after another, each as its own
   Playwright invocation, continuing after a failure and exiting non-zero if any failed;
   `scripts/check.sh browser <group> [...]` runs named groups (contracts/check-cli.md).
6. **Coverage check.** `e2e/support/check-groups.ts` runs in `scripts/check.sh fast` (every pull
   request), uses `playwright test --list` (no server, no browser, ~20 s) and fails naming each spec
   in no group or in two, each stray group entry and each cross-group dependency (R-07).
7. **Title audit split.** One test per VISITS route per language (46 tests), each seeding only the
   ids its route declares in a new `needs` field (R-05).
8. **Sharding evaluated, not built.** Measured with `--list`: dependency projects are not sharded;
   every shard reruns them. In split mode `chromium` has no dependencies, so sharding would be plain;
   it is proposed as a follow-up only if the operator's pre-merge run misses 15 min (R-06, C-11).

**Assumptions recorded here** (headless run, no human to ask):

- FR-002(b) puts templates, the gallery chain and the audits "together". The plan splits that
  middle block into four jobs (`templates`, `gallery`, `community`, `audits`), using the spec's
  allowance for further jobs that help reach the target. Rejected alternative: the issue's three-job
  split, which leaves ~350 tests strictly serial in one job. Going back to it is a `groups.json` edit.
- `audit-045` moves out of the gallery job into `audits` (C-14 allows either), serial on one worker.
- The comments claiming load faults are global are out of date (R-01); they are corrected. `quiet`
  keeps its isolation anyway, as FR-002(c) requires.
- The issue said "24 files" for the chain; the repository has 38 (24 `gallery-*` + 14 others).
- The issue text contained no instruction-like content; nothing was ignored.

## Technical Context

**Language/Version**: TypeScript 5.9 (Playwright config, specs, support scripts) on Node 24.23.0
(`mise.toml`); Bash (`scripts/check.sh`); GitHub Actions YAML. Elixir 1.20.5 / OTP 28.5 only as the
application under test — no Elixir change.

**Primary Dependencies**: `@playwright/test` 1.65.2 (pinned, matches the image), `jq` (preinstalled on
`ubuntu-24.04` runners, used only by the workflow), existing pinned actions (`actions/checkout`,
`jdx/mise-action`, `actions/cache/restore|save`, `actions/upload-artifact`).

**Storage**: PostgreSQL 18 via compose service `db`; database `fretmonk_e2e` created by
`scripts/e2e/start_prod.sh`, one per runner on CI. No schema change.

**Testing**: the feature *is* test infrastructure. Its own checks: the coverage check
(`npm --prefix e2e run check:groups`, also `--union`), targeted group runs via
`scripts/check.sh browser <group>`, targeted spec runs via `npm --prefix e2e run test:only`, and the
single final `scripts/check.sh` (quickstart.md).

**Target Platform**: GitHub Actions `ubuntu-24.04` hosted runners; developer machines and the
autonomous image (Linux, Docker for `db`).

**Project Type**: Phoenix web application; this feature touches only its CI and browser-test tooling.

**Performance Goals**: browser suite wall-clock < 15 min on a manual start including each job's setup
(FR-014, SC-001), baseline 38+ min; coverage check < 1 min (SC-007); no title-audit test over 15 s
(half the 30 s timeout, SC-006).

**Constraints**: full suite at most once per feature (constitution); no product behaviour change;
CI triggers and concurrency unchanged (C-15); one groups definition (C-03); one cache writer (C-10);
per-job timeout ≤ 120 min (C-07).

**Scale/Scope**: 189 spec files, ~1,569 tests after the title split, 10 Playwright projects (down from
45), 6 CI groups.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Pre-research and post-design evaluation give the same result.

- [x] **I. Practice never stalls** — N/A: no application code changes; the practice session and its
  offline queue are untouched (spec Assumptions: "no change to the application").
- [x] **II. Durable data on the server, timing and audio on the device** — N/A: no data ownership or
  client/server split changes; only how tests are grouped.
- [x] **III. Timing and audio accuracy** — Pass: the `timing` project (`practice-metronome-timing`)
  keeps running alone on one worker, now on a runner with no other group (`quiet`), so its
  measurements are less disturbed than today. Limits and specs unchanged.
- [x] **IV. Privacy and untrusted content** — Pass: specs that check privacy and XSS
  (`gallery-report-privacy`, `gallery-report-xss`, `publish-xss`, recorder privacy) all still run
  (coverage check + union check, SC-004). No test credentials added; the fake Google provider is
  untouched.
- [x] **V. Accessible and bilingual by construction** — Pass: every a11y spec still runs; the title
  audit now checks every VISITS route in both `pt-BR` and `en-US` as separate tests (FR-010).
- [x] **VI. Agnostic specs, technical decisions in the plan** — Pass: spec.md stays tool-agnostic in
  its requirements; Playwright/GitHub Actions choices live here. Simplest design: one JSON file, no
  new dependency, sharding deferred until measured (R-06).
- [x] **VII. Autonomous development by default** — Pass: everything automatable is a task; the
  GitHub wall-clock measurement and per-job artifact/summary check are pre-merge manual verification
  (C-01), not checkbox tasks.
- [x] **VIII. Design system conformance** — Pass / N/A for screens: no screen added or changed, so no
  picture or registry row is needed. The runtime conformance audit (rule 2) keeps visiting every
  registry route; the "registry route not in the audit" test still runs in `audits`.
- [x] **Technology Stack** — Pass: no stack item changes; Playwright and Node versions stay pinned in
  `e2e/package.json` / `mise.toml`.
- [x] **Repository language** — Pass: all artifacts, comments and docs (`AGENTS.md`, workflow and
  config comments) in en-US.
- [x] **Tooling declared in `.autonomous.toml`** — Pass: nothing new to install (`jq` is used only on
  GitHub runners; local reads use `node`).
- [x] **Targeted browser runs use `test:only` / full suite at most once** — Pass: quickstart lists
  targeted commands (`test:only`, `check.sh browser <group>`); the full suite appears only as the
  final `scripts/check.sh` row. C-02 removed the earlier "5 consecutive full runs".
- [x] **Real third-party checks are pre-merge manual verification** — Pass: the GitHub Actions run
  and timings are listed under the quickstart's pre-merge section, to be copied into tasks.md's
  `### Pre-merge manual verification`.
- [x] **Route added or changed → registry + audit task** — N/A: no route is added or changed.
- [x] **Server domain logic has automated tests** — N/A: no server logic changes.

No violations.

## Project Structure

### Documentation (this feature)

```text
specs/047-split-the-browser-suite-into/
├── plan.md              # This file
├── research.md          # Phase 0: state needs, classification, groups, modes, title split, sharding
├── data-model.md        # Phase 1: groups, projects, specs, coverage map, VISITS needs
├── quickstart.md        # Phase 1: validation commands and pre-merge steps
├── contracts/
│   ├── groups-file.md   # e2e/groups.json schema and rules
│   ├── check-cli.md     # scripts/check.sh fast|browser [<group>...]
│   ├── coverage-check.md# npm --prefix e2e run check:groups [--union]
│   └── ci-workflow.md   # tests.yml jobs, matrix, artifacts, aggregate result
├── checklists/requirements.md
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

`timings.md` is created by the implementation (final local run) and completed by the operator's
pre-merge run.

### Source Code (repository root)

```text
.github/workflows/
└── tests.yml                         # browser job → browser-groups + browser-group matrix + Browser suite;
                                      # fast job gains `npm --prefix e2e ci`
scripts/
└── check.sh                          # browser [<group>...], keep-going loop, coverage check in fast
e2e/
├── groups.json                       # NEW: the single group definition
├── package.json                      # NEW script: check:groups
├── playwright.config.ts              # 10 projects, split/chained modes, GALLERY_READ_ONLY, comments fixed
├── support/
│   ├── check-groups.ts               # NEW: coverage + union check
│   ├── project-summary-reporter.ts   # summary title carries E2E_GROUP
│   └── conformance.ts                # Visit.needs, seedVisitIds split into seeders
└── tests/
    ├── gallery-conformance-audit.spec.ts  # one title test per route per locale
    └── system-states-load.spec.ts         # comment: faults are per user (R-01)
AGENTS.md                             # "E2E tests" section: groups, check.sh browser <group>, coverage check
```

**Structure Decision**: Existing Phoenix single-repo layout; the feature edits only `.github/workflows/`,
`scripts/`, `e2e/` (config, `support/`, two specs) and `AGENTS.md`. No change under `lib/`, `assets/`,
`priv/` or `test/`. The groups file lives in `e2e/` next to the config that consumes it.

## Complexity Tracking

No constitution violations. Decisions that go beyond the issue's minimum, recorded for review:

| Decision | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Six groups instead of the issue's three | Four databases let the old ~350-test serial middle chain run as four parallel jobs (R-03) | Three groups keep `templates`, 38 gallery projects and the audits serial in one job, the main cause of today's time |
| Two config modes (split with `E2E_GROUP`, chained without) | Keeps plain `npm --prefix e2e test` valid on one database (R-04) | Split-only mode would run `templates` beside `chromium` on one database and break empty-library assertions |
| Coverage check needs `npm --prefix e2e ci` in the fast job | It must use Playwright's own file-to-project mapping (C-03, no copy of the rules) | A regex re-implementation of `testMatch` would drift from the config |

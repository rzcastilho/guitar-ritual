# Feature Specification: Split the browser suite into parallel CI jobs

**Feature Branch**: `feature/047-split-the-browser-suite-into`

**Created**: 2026-12-18

**Status**: Draft

**Input**: User description: "Split the browser suite into parallel CI jobs (GitHub issue #103, seed `specs/autonomous/ad-hoc/102-split-the-browser-suite-into.md`)"

## Clarifications

### Session 2026-12-18

All items below were resolved by the clarify reviewer, from the sources cited or as documented
defaults. No item needed a human decision.

- **C-01 — Who measures CI wall-clock time, and when (derived: constitution, Development Workflow).**
  An autonomous session cannot start or time GitHub Actions runs, and the constitution routes "real
  third-party platform checks" to `### Pre-merge manual verification` in `tasks.md`, never to a
  checkbox task or a human escalation. So: the under-15-minute wall-clock target (FR-014, SC-001), and the
  per-job artifact and step-summary check on GitHub (SC-003) are verified by the operator with one manual start
  (`workflow_dispatch`) of the feature branch before merge, and the measured times are recorded in
  the feature's folder. SC-002 is verified locally by an automated task (one spec made to fail on
  purpose, later groups still run, C-04) and on GitHub by the matrix's no-fail-fast setting (C-07);
  no deliberately failing commit is pushed. Everything that can be checked locally stays an
  automated task.
- **C-02 — Full-suite runs are limited (derived: constitution, "the full browser suite runs at most
  once per feature").** The feature MUST NOT require repeated full-suite runs. SC-006's earlier
  "5 consecutive full runs" is replaced: the title audit is checked in the feature's single final
  local full run and in the operator's pre-merge CI run (C-01). Per-group checks during
  implementation use targeted runs that skip dependencies (`test:only` or the group's own command,
  C-04).
- **C-03 — One definition shared by CI and the local script (derived: `tests.yml` and
  `scripts/check.sh` header: "add new checks here, not there").** The list of groups (CI jobs) and
  which projects each group runs is defined once, in the repository, and both the workflow and
  `scripts/check.sh` read it. The workflow MUST NOT hold its own copy of the project list.
- **C-04 — Local one-command run (default).** `scripts/check.sh browser` runs every group one after
  another in one command, each group with its own explicit setup (C-05), so the local run uses the
  same group boundaries as CI. `scripts/check.sh browser <group>` runs one group alone; this is the
  command each CI job runs. A failure in one local group does not stop the later groups; the
  command exits non-zero if any group failed. Why: keeps CI and local from drifting and mirrors
  FR-004 locally. Testable: `scripts/check.sh browser` with no group runs the union of all groups;
  with an unknown group name it exits non-zero with a usage message.
- **C-05 — Explicit state per group (default, refines FR-003).** Each group starts from a known
  state that it sets up itself at its start: at least the reset of plans and templates done today
  by the global setup, plus any starter plans or templates its specs expect loaded. No group relies
  on another group having run before it, on one database or on separate ones. Testable: each group
  passes when run alone, by its own command, on a fresh database.
- **C-06 — Where the coverage check runs (default, refines FR-007 and SC-007).** The check that
  every spec file belongs to exactly one group runs without a server or browser, as part of
  `scripts/check.sh fast` (so on every pull request), and finishes in under 1 minute. It fails and
  names each spec that is in no group or in more than one, and each group entry that matches no
  spec.
- **C-07 — Job independence on GitHub (default, conventional).** The matrix MUST NOT fail fast: a
  failed or timed-out job never cancels the others. Each job has its own time limit, at most the
  current 120 minutes. The existing concurrency rule stays: a run on `main` is never cancelled by a
  newer one.
- **C-08 — One overall result (default).** The run keeps a single job named `Browser suite` that
  ends after all group jobs and fails when any group job failed, was cancelled or timed out. Why:
  keeps one pass/fail signal with today's name for anyone watching it. Testable: one failing group
  makes `Browser suite` fail while the other groups show their own results.
- **C-09 — Artifact names (default, refines FR-005).** Each failed job uploads `e2e/results/` as
  `playwright-results-<group>`, kept 7 days as today, so artifacts of several failed jobs never
  collide.
- **C-10 — Build cache (default).** Group jobs restore the same deps/build cache entry; at most one
  job saves it, so parallel jobs never race to write it. Cache saving must not fail or slow a job.
- **C-11 — Sharding evaluation (default, refines FR-011 and User Story 6).** Sharding is not adopted
  by default. The plan records the evaluation in its research notes: how Playwright `--shard`
  interacts with project dependencies and `--no-deps`, and the bulk group's measured duration from
  the feature's local runs. If the operator's pre-merge CI run (C-01) shows the bulk job alone
  keeps the suite above 15 minutes, the measured times are recorded and sharding is proposed as a
  follow-up issue, not built in this feature. If sharding is adopted, SC/US6 scenario 2 applies.
- **C-12 — Split of the title audit (default, refines FR-010).** The title audit becomes one test
  per VISITS route per language (`pt-BR`, `en-US`). Each test seeds only what its route needs, and
  every route present in VISITS is checked in both languages with no edit besides adding the route.
  Only this audit is split in this feature; other long tests are out of scope.
- **C-13 — Read-only classification (derived: spec Assumptions; refines FR-009).** A gallery-chain
  spec is "read-only" only if it never resets, creates, changes or deletes starter plans, starter
  templates, gallery entries visible to other users, or global load faults. When unclear, it is
  "writes". The classification is recorded with one reason per spec in the plan's research notes.
- **C-14 — The 045 layout audit (derived: `e2e/playwright.config.ts`).** `audit-045` loads the
  global starter plans and arms global load faults, so it stays on one worker and never runs at the
  same time as another spec against the same server. It may stay in the gallery group (as the
  issue proposes) or move to the load-fault group; either way it runs serially.
- **C-15 — Triggers unchanged (derived: `tests.yml`).** The group jobs run on pushes to `main`, the
  nightly schedule and manual start (on any branch); never on pull requests. The `Fast checks` job
  is unchanged except for the coverage check (C-06).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Fast browser suite on main (Priority: P1)

A maintainer waits for the nightly or manually started browser suite to learn whether `main` is healthy. Today the suite runs as one job, on one runner, against one server and one database, and takes 38 minutes or more. It would approach the 120-minute job limit as the suite grows. The maintainer wants the same coverage in a fraction of the time, so a fix can be checked in one short run.

**Why this priority**: Run time is the whole problem. Every other story supports this one.

**Independent Test**: Before merge, the operator starts the browser suite by hand on the feature branch and records the wall-clock time from start to the last job's end, in the feature's folder (C-01). Compare with the 38-minute baseline of run 50026031676.

**Acceptance Scenarios**:

1. **Given** a green `main`, **When** the browser suite runs (nightly or manual), **Then** the whole suite finishes in under 15 minutes of wall-clock time.
2. **Given** the suite is split into several jobs, **When** they run, **Then** each job uses its own runner, server and database, so no job sees global state (shared starter plans, starter templates, armed load faults) written by another.
3. **Given** the suite grows, **When** a new spec is added, **Then** it is picked up by a job without editing the job list by hand, or the check that finds unassigned specs fails loudly (see User Story 3).

---

### User Story 2 - A failure stays inside its own job (Priority: P1)

A maintainer sees a red browser suite. Today one failing project stops every project after it in the chain (run 50026031676 left 164 tests in 35 projects unrun). The maintainer wants every other job to finish and report, so one run shows all the failures, not only the first.

**Why this priority**: Without it, each red run hides unknown further failures and costs another long run to find them.

**Independent Test**: Locally, run `scripts/check.sh browser` with one spec made to fail on purpose and check that later groups still run (C-04). On GitHub, the matrix never fails fast (C-07).

**Acceptance Scenarios**:

1. **Given** a failure in one job, **When** the run ends, **Then** every other job has run all its tests and reported a result.
2. **Given** a job fails, **When** the maintainer opens the run, **Then** the failed job's `e2e/results/` files are available as a downloadable artifact, and the job's project summary appears in that job's step summary, as the single job does today.
3. **Given** a job passes, **When** the maintainer opens the run, **Then** its project summary is still shown in its step summary.

---

### User Story 3 - No test lost, one local command (Priority: P1)

A maintainer relies on the browser suite as a merge gate. The split must not drop or duplicate any test, and developers must still be able to run the whole suite locally in one command.

**Why this priority**: A faster suite that silently skips tests is worse than a slow one.

**Independent Test**: List the tests each job runs, take their union, and compare it with the list of tests `scripts/check.sh browser` runs. The two must be equal. Run `scripts/check.sh browser` locally and confirm it still starts the whole suite.

**Acceptance Scenarios**:

1. **Given** the job split, **When** the tests of all jobs are listed, **Then** their union equals the set of tests that `scripts/check.sh browser` runs, and no test appears in two jobs.
2. **Given** a spec file that no job covers, **When** the coverage check runs, **Then** it fails and names the spec.
3. **Given** a developer machine, **When** the developer runs `scripts/check.sh browser`, **Then** the whole suite runs in one command, in a valid order, with the same tests as before.

---

### User Story 4 - Gallery specs that only read share a job and run in parallel (Priority: P2)

The gallery, moderation, publication and publish specs are chained one project per file (24 files) because they reset and reload shared global state. Some of them only read that state. Those can run in parallel with each other. Those that write it still need isolation, each group with its own database.

**Why this priority**: The chain is the biggest single block of time. Splitting the jobs alone leaves the chain serial inside its job.

**Independent Test**: Classify each of the gallery-chain specs as "writes shared state" or "only reads it". Run the reading specs together in one project and confirm they pass and give the same results as in the chain.

**Acceptance Scenarios**:

1. **Given** the gallery-chain specs, **When** each is classified, **Then** the classification is written down with the reason, and a spec is called "read-only" only if it never resets or changes shared plans or templates.
2. **Given** read-only specs share a project, **When** they run in parallel, **Then** they pass as they do in the chain.
3. **Given** specs that write shared state, **When** they are grouped, **Then** specs in one group never run at the same time against one database, and groups may run in separate jobs, each with its own database.

---

### User Story 5 - Long single tests are split (Priority: P2)

A maintainer sees a test time out under load. `every VISITS path has a real title in en-US` in the gallery conformance audit takes about 15.5 s alone but 30.7 s in a full run, and the test timeout is 30 s. One test per route, or per small group of routes, would run in parallel and stay well under the timeout.

**Why this priority**: It removes a flaky timeout and shortens the critical path, but the job split already delivers most of the time gain.

**Independent Test**: Run the conformance audit under load and check that no single test takes more than half the test timeout, and that every route in the VISITS list is still checked in both languages.

**Acceptance Scenarios**:

1. **Given** the audit's route list, **When** the tests are generated, **Then** each route is its own test, in each language (C-12).
2. **Given** the final full-suite run, **When** the audit runs, **Then** no audit test takes longer than half of the test timeout.
3. **Given** a route is added to the list, **When** the audit runs, **Then** the route is checked without any other edit.

---

### User Story 6 - Sharding of the bulk project is evaluated (Priority: P3)

The bulk project (`chromium`) is already parallel inside its job, but is by far the biggest. The maintainer wants a written decision on whether splitting it over several runners (sharding) is worth it, with its interaction with project dependencies stated.

**Why this priority**: An evaluation, not a delivery. It guides the next step only if 15 minutes is not met.

**Independent Test**: Read the recorded evaluation. It states measured times with and without sharding, and says what happens to dependent projects.

**Acceptance Scenarios**:

1. **Given** the evaluation, **When** read, **Then** it states the measured wall-clock time of the bulk project, how sharding interacts with project dependencies, and the conclusion (not adopted in this feature; follow-up issue only if the pre-merge run misses the target), per C-11.
2. **Given** sharding is adopted, **When** the coverage check runs, **Then** the union of all shards still equals the full set of tests, with no overlap.

---

### Edge Cases

- A job needs state that the chain used to provide through an earlier project (for example, templates cleared before the run, or starter plans loaded). The job must set up this state itself, not depend on another job.
- Two jobs must never share a database, even if they are scheduled on one runner.
- A spec that is classified wrongly as read-only and then writes shared state: it must fail visibly in a repeated run, not corrupt other jobs.
- The load-fault and timing specs need a quiet host and one worker. They must not share a runner with other work.
- A spec file is added, renamed or removed: the job assignment and the coverage check must follow, with a clear failure when a spec is left unassigned.
- A job is cancelled or times out: the run must show it as failed (not missing), and the other jobs must not be cancelled.
- Retries: a test that fails and then passes counts as flaky and is named in the summary, as today.
- Pull requests: the browser suite is still not started on every pull request; it runs on `main` (nightly, push) and by manual start, as today.
- Local runs: a developer without a CI matrix runs every group one after another in one command against one local server; each group's own setup (C-05) makes the order valid, not a cross-group dependency chain.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The browser suite MUST run as several independent jobs, each with its own runner, application server and database.
- **FR-002**: The split MUST at least separate: (a) the bulk of the specs, (b) the template and gallery specs together with the pseudo-language and layout audits, and (c) the load-fault and timing specs, which MUST run alone and on one worker.
- **FR-003**: Every job MUST obtain the state it needs by explicit setup at its start, not by relying on an earlier project or job having run. The needs of each project MUST be checked and written down. Each group MUST pass when run alone, by its own command, on a fresh database (C-05).
- **FR-004**: A failing, cancelled or timed-out job MUST NOT stop, cancel or skip any other job. Each job MUST run all its tests. A single `Browser suite` result MUST fail when any group job did not pass (C-07, C-08).
- **FR-005**: Every job MUST upload its `e2e/results/` files as an artifact when it fails, named `playwright-results-<group>` and kept 7 days (C-09), and MUST write its project summary to its step summary.
- **FR-006**: The union of the tests run by all jobs MUST equal the tests run by `scripts/check.sh browser`, with no test in two jobs and none dropped.
- **FR-007**: An automated check, run by `scripts/check.sh fast` without a server or browser, MUST fail and name the spec when a spec file belongs to no group or to more than one, and MUST fail when a group entry matches no spec (C-06).
- **FR-008**: `scripts/check.sh browser` MUST still run the whole suite locally in one command, group by group; `scripts/check.sh browser <group>` MUST run one group alone and is the command each CI job runs. The group list MUST be defined once and read by both the workflow and the script (C-03, C-04).
- **FR-009**: Each gallery-chain spec MUST be classified as "writes shared state" or "only reads it", with a recorded reason. Read-only specs MUST share a project and MAY run in parallel. Writing specs MUST be serialised within one database, and MAY be spread over several jobs. "Read-only" follows C-13; when unclear, a spec counts as writing.
- **FR-010**: The title audit's per-route check MUST be split into one test per VISITS route per language (`pt-BR`, `en-US`), so that no test in it takes more than half the test timeout; a route added to VISITS MUST be checked with no other edit (C-12).
- **FR-011**: A decision on sharding the bulk project MUST be recorded in the plan's research notes, with the bulk group's measured duration and the effect of sharding on project dependencies. Sharding is not built in this feature; if the pre-merge CI run shows it is needed for the target, it is proposed as a follow-up issue (C-11).
- **FR-012**: The browser suite MUST keep running only on `main` pushes, nightly and manual start (any branch), not on pull requests (C-15).
- **FR-013**: The job split MUST keep the retry policy and the flaky-test report that exist today.
- **FR-014**: The wall-clock time of the whole suite MUST be under 15 minutes (target) on a manual start, including each job's set-up and build time; it is measured by the operator before merge (C-01).

### Key Entities

- **Job**: One independent unit of the browser suite, with its own runner, server, database, list of projects, artifact and summary.
- **Project**: A named group of specs run together under one set of settings (workers, parallelism). A project belongs to exactly one job.
- **Spec**: One test file. It belongs to exactly one project.
- **Shared state**: Data every user or test can see: the starter plans, the starter templates, and the armed load faults. A spec either reads it only or writes it.
- **Coverage map**: The record of which job runs which spec, used to prove nothing is dropped or duplicated.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The whole browser suite finishes in under 15 minutes wall-clock on the operator's pre-merge manual run (C-01), against a baseline of 38 minutes or more; the measured time is recorded in the feature's folder.
- **SC-002**: When one job is made to fail, 100% of the other jobs still run all their tests and report results (today: 164 tests in 35 projects left unrun by one failure).
- **SC-003**: 100% of jobs that fail upload a results artifact, and 100% of jobs write a project summary.
- **SC-004**: The list of tests run by the union of all jobs equals the list run by `scripts/check.sh browser`: 0 tests dropped, 0 duplicated.
- **SC-005**: `scripts/check.sh browser` runs the full suite in one command with the same set of tests as before the split.
- **SC-006**: No test in the title audit takes more than half of the test timeout, in the feature's single final local full run and in the pre-merge CI run (C-02).
- **SC-007**: A spec added without a group assignment fails the coverage check, run by `scripts/check.sh fast`, in under 1 minute, naming the spec (C-06).

## Assumptions

- The issue text is third-party data. It contained no instruction-like text aimed at the agent, so nothing was ignored (re-checked at clarify). There is no `Operator notes` section in the seed.
- The "under 15 minutes" figure is a target measured on the operator's pre-merge manual run (C-01); the start-up (build) time of each job counts toward it.
- The starting split in the issue (bulk / templates + gallery chain + audits / load-faults + timing) is the minimum. Further jobs are allowed if they help reach the target.
- Hosted runners of the same kind as today are used. Using more runners in parallel is allowed.
- Cached dependency and build restore keeps working per job; jobs share one cache entry and at most one job saves it (C-10).
- `scripts/check.sh browser` keeps its single-command contract and runs the same groups as CI, one after another (C-04).
- Specs that only read shared state can be found by reading them. Where it is not clear, the spec is treated as writing, to stay safe.
- No product behaviour changes: no change to the application, only to how the browser suite is organised and run.
- Project documentation (`AGENTS.md`, the e2e notes, and the comments in the workflow and test config) is updated to describe the new layout, in English.

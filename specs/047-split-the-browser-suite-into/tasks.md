---

description: "Task list for splitting the browser suite into parallel CI jobs"
---

# Tasks: Split the browser suite into parallel CI jobs

**Input**: Design documents from `specs/047-split-the-browser-suite-into/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (groups-file, check-cli, coverage-check, ci-workflow), quickstart.md

**Tests**: The feature *is* test infrastructure. No separate test-first tasks were requested. Each story ends
with an automated validation task taken from `quickstart.md` (targeted runs only). The full suite runs once,
in the final gate (T041), as the constitution requires.

**Organization**: Tasks are grouped by user story. Because `e2e/groups.json`, `e2e/playwright.config.ts`
and `scripts/check.sh` are each one file shared by every story, the project layout (including the gallery
split) lives in Phase 2; the stories add the group runner, the CI jobs, the coverage check, the evidence for
the gallery classification, the title split and the sharding record.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: US1 to US6, from spec.md
- Field citations point at `data-model.md` and its exact `Entity.field`; constraints are not restated.

## Path Conventions

Repository root. This feature edits only `.github/workflows/tests.yml`, `scripts/check.sh`, `e2e/`
(config, `groups.json`, `package.json`, `support/`, two specs), `AGENTS.md` and files under
`specs/047-split-the-browser-suite-into/`. Nothing under `lib/`, `assets/`, `priv/` or `test/` changes.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: The single group definition, the npm entry point and the pre-change baseline.

- [X] T001 [P] Create `e2e/groups.json` with the six planned groups (`bulk`, `templates`, `gallery`, `community`, `audits`, `quiet`) and their projects in the order given in `contracts/groups-file.md` ("Planned content"). Fields follow `data-model.md` `Group.name`, `Group.projects` and `Group.workers` (set `workers: 1` on `audits` and `quiet` only). Group order is the local run order and the chained-mode order.
- [X] T002 [P] Add the script `"check:groups": "node support/check-groups.ts"` to `e2e/package.json` (the script file is written in T021).
- [X] T003 Capture the pre-change baseline before any config edit: from `e2e/`, run `npx playwright test --list --reporter=json` on the untouched config and save the sorted test IDs (`file › title path`, project-independent) to `/tmp/baseline-tests.txt`, and the total (expected 1,525 tests in 189 files). It feeds T026 (SC-004, SC-005). Create `specs/047-split-the-browser-suite-into/timings.md` with a "Baseline" section: run 50026031676, 38 min, 164 tests in 35 projects unrun, 1,525 tests. Do not add "pending" rows for the operator's run.

**Checkpoint**: group file exists, baseline captured.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: One Playwright config that reads `groups.json`, defines the 10 projects and has no
cross-group dependencies in split mode. Every story needs it.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 In `e2e/playwright.config.ts`, add the groups loader: read `groups.json` with `readFileSync`; derive `E2E_GROUP` mode. In **split mode** (`E2E_GROUP` set) emit no cross-group `dependencies`; in **chained mode** (unset) give every project of group *n* `dependencies` on all projects of group *n − 1*, in file order (research.md R-04). At load, throw naming the project when a defined project is named by no group or by two (`Group.projects`), and throw when `E2E_GROUP` names no `Group.name`.
- [X] T005 In `e2e/playwright.config.ts`, replace the `galleryFiles`/`galleryProjects` chain and the hand-written `dependencies` of `i18n-pseudo`, `audit-045`, `load-faults` and `timing` with the 10 projects of `data-model.md` "Project": `chromium`, `templates`, `gallery-read`, `gallery-write`, `community-write`, `conformance-audit`, `i18n-pseudo`, `audit-045`, `load-faults`, `timing`. Keep `i18n-pseudo`, `audit-045`, `load-faults` and `timing` settings as they are (`fullyParallel: false`, `workers: 1` where set). `chromium`'s `testIgnore` is built from the union of the other projects' selections so a new file falls into `chromium` unless it matches a named prefix (US1 scenario 3).
- [X] T006 In `e2e/playwright.config.ts`, add the `GALLERY_READ_ONLY` constant (`gallery-entry`, `publish-a11y`, `publish-empty-plan`; `data-model.md` `Spec.shared-state class`: read-only only per C-13, unclear means writes) with a comment pointing to `research.md` R-02. `gallery-read` runs it with `fullyParallel: true`; `gallery-write` (`gallery-*` minus `gallery-conformance-audit` and `GALLERY_READ_ONLY`) and `community-write` (`moderation-*`, `publication-*`, `publish-*` minus `GALLERY_READ_ONLY`) use `fullyParallel: false` and `workers: 1`.
- [X] T007 In `e2e/playwright.config.ts`, rewrite the stale comments: the chain comment (now groups), the `load-faults` comment ("global to the server" is wrong when a session user exists, research.md R-01 "Correction found on the way") and the `timing` comment ("run last"). Say that `quiet` still runs alone on one worker as FR-002(c) requires.
- [X] T008 [P] Fix the header comment of `e2e/tests/system-states-load.spec.ts` (line 4): load faults are keyed by user id when a session exists; global only when armed without a session, which no spec does (research.md R-01).
- [X] T009 Verify the config in both modes from `e2e/`: `npx playwright test --list` (chained) and `E2E_GROUP=gallery npx playwright test --list --project gallery-read --project gallery-write` (split). Expected: no load error; chained total equals the T003 baseline count; split mode lists only the selected projects with no `--no-deps`. Also check that adding `"nope"` to a group makes the config throw (revert after).

**Checkpoint**: config loads in both modes; stories can start.

---

## Phase 3: User Story 1 - Fast browser suite on main (Priority: P1) 🎯 MVP

**Goal**: The suite runs as independent jobs, each on its own runner, server and database, started by the same
command locally and on GitHub. Wall-clock under 15 minutes is measured by the operator before merge (C-01).

**Independent Test**: Each small group passes alone, by its own command, on a fresh database (T014); a CI run
of the matrix is the operator's pre-merge step.

- [X] T010 [US1] In `scripts/check.sh`, add `browser <group>`: validate the name against `e2e/groups.json` read with `node`, then run `E2E_GROUP=<group> npm --prefix e2e test -- --project <p1> [--project <p2> …] [--workers=<n>]` (`Group.name`, `Group.projects`, `Group.workers`; never `--no-deps`), as in `contracts/check-cli.md`. Keep `fast`, `all` and the existing function-call style (no `fast && browser`).
- [X] T011 [US1] In `.github/workflows/tests.yml`, add the `browser-groups` job (`name: Browser groups`, `if: github.event_name != 'pull_request'`, checkout only, no toolchain) with output `groups` = `jq -c '[.groups[].name]' e2e/groups.json` (`Group.name`), per `contracts/ci-workflow.md`.
- [X] T012 [US1] In `.github/workflows/tests.yml`, replace the `browser` job body with the `browser-group` matrix job (`name: Browser group: ${{ matrix.group }}`, `needs: browser-groups`, `matrix.group: ${{ fromJSON(needs.browser-groups.outputs.groups) }}`, `timeout-minutes: 60`). Steps as today: checkout (same pinned SHA, `persist-credentials: false`), `jdx/mise-action`, cache restore with the same `browser-…` key for every group, install (`mix local.hex/rebar`, `npm --prefix e2e ci`, `playwright install --with-deps chromium`), then `scripts/check.sh browser ${{ matrix.group }}`. Save the cache only when `matrix.group == 'bulk' && !cancelled() && steps.cache.outputs.cache-hit != 'true'`, with `continue-on-error: true` (C-10). Keep the triggers, permissions and `concurrency` block unchanged (C-15). Update the file's header comment to describe the groups.
- [X] T013 [US1] Check the workflow offline: parse `.github/workflows/tests.yml` as YAML (`node` or `ruby -ryaml`), run `actionlint` if it is on PATH, and run `jq -c '[.groups[].name]' e2e/groups.json` to confirm the matrix input is `["bulk","templates","gallery","community","audits","quiet"]`.
- [X] T014 [US1] Validate that small groups pass alone on a fresh database (quickstart rows 7 and 8, FR-003, C-05): for each of `quiet`, `templates`, `community`, `gallery`, `audits`, run `docker compose exec -T db dropdb -U postgres --if-exists fretmonk_e2e` then `scripts/check.sh browser <group>`. Each must exit 0 with its summary titled by the group. `bulk` is not run alone here (full suite runs once, T041); a failure in any group points to missing setup: fix it in the spec's own `beforeAll`/`beforeEach`, and record it in `research.md` R-01.

**Checkpoint**: US1 delivers independent group jobs. MVP.

---

## Phase 4: User Story 2 - A failure stays inside its own job (Priority: P1)

**Goal**: One failing, cancelled or timed-out group never stops another, and each failed job leaves its own
artifact and each job its own summary.

**Independent Test**: Make one spec fail on purpose and check later groups still run locally (T019); on
GitHub the matrix never fails fast (T016).

- [X] T015 [US2] In `scripts/check.sh`, extend `browser` to `browser [<group>...]`: validate every name first (unknown name: print `unknown browser group: <name>`, the usage with valid names, exit 64, run nothing); with no names run every group in file order; run each group in a subshell and record its `$?` and duration (never in a condition, per `set -e`); continue after a failure; print `browser group <name>: passed (<m>m<s>s)` or `browser group <name>: failed (exit <code>, <m>m<s>s)` per group; exit 1 if any failed. Update the usage line to `usage: scripts/check.sh [fast|browser [<group>...]]` and the header comment (`contracts/check-cli.md`).
- [X] T016 [US2] In `.github/workflows/tests.yml`, set `strategy.fail-fast: false` and no `max-parallel` on `browser-group` (C-07), and add the failure upload step `if: failure()`: `actions/upload-artifact` (same pinned SHA) of `e2e/results/`, `name: playwright-results-${{ matrix.group }}`, `if-no-files-found: ignore`, `retention-days: 7` (C-09). Remove the old `playwright-results` upload.
- [X] T017 [US2] In `.github/workflows/tests.yml`, add the aggregate job `browser` (`name: Browser suite`, `needs: [browser-groups, browser-group]`, `if: ${{ always() && github.event_name != 'pull_request' }}`) whose single step prints each result and exits 1 unless `needs.browser-groups.result == 'success' && needs.browser-group.result == 'success'` (a failed, cancelled or timed-out leg fails it; C-08).
- [X] T018 [P] [US2] In `e2e/support/project-summary-reporter.ts`, title the step-summary table `### Browser suite: <group>` when `process.env.E2E_GROUP` is set, else keep `### Browser suite`. Update the class comment: projects are no longer chained, so "did not run" now means a setup error or a cancelled job.
- [X] T019 [US2] Validate failure isolation locally (quickstart rows 6 and 10, SC-002): (a) `scripts/check.sh browser nope; echo $?` prints `unknown browser group: nope`, the usage and `64`; (b) put `expect(1).toBe(2)` at the top of one test in `e2e/tests/templates-library.spec.ts`, run `scripts/check.sh browser templates quiet; echo $?`: expect `browser group templates: failed (exit 1, …)`, then `quiet` still runs all its tests and prints `passed`, final exit `1`; (c) revert the edit and confirm `git diff` shows no change in that spec.
- [X] T020 [US2] Re-run the offline workflow check of T013 on the final `tests.yml`, and confirm by reading it that no `browser-group` step copies the group or project list (C-03) and that the upload step's name carries the group.

**Checkpoint**: US1 and US2 work independently; one signal (`Browser suite`) remains.

---

## Phase 5: User Story 3 - No test lost, one local command (Priority: P1)

**Goal**: The coverage check fails loudly for any spec not in exactly one group, and the union of the groups
equals the whole suite; `scripts/check.sh browser` still runs everything.

**Independent Test**: Quickstart rows 1 to 5 (T024 and T025), baseline diff (T026).

- [X] T021 [US3] Create `e2e/support/check-groups.ts` (run by `node`, types stripped natively) per `contracts/coverage-check.md`: validate the shape of `groups.json` against `data-model.md` `Group.name`, `Group.projects`, `Group.workers`; run `playwright test --list --reporter=json` once with `E2E_GROUP` set to the first group (split mode); read each project's `dependencies` from the JSON, or import `playwright.config.ts` if absent; list `e2e/tests/**/*.spec.ts` on disk. Collect every violation, print each line exactly as in the contract's table (`spec in no group: <file>`, `spec in more than one group: …`, `spec in more than one project: …`, `project in no group: …`, `project in more than one group: …`, `group entry matches no project: …`, `group entry matches no spec: …`, `cross-group dependency: …`, `read-only list names a missing spec: <file>`), exit 1 on any, else print `browser groups: <n> groups, <p> projects, <s> specs, all assigned once` and exit 0. Export `GALLERY_READ_ONLY` from the config (or read it from the config module) so the last check has no second copy.
- [X] T022 [US3] In `e2e/support/check-groups.ts`, add `--union`: list the tests of each group (`--list --project …` in split mode, once per group), print the per-group counts, and assert that the concatenation equals one `--list` of the whole suite with no test ID twice (SC-004, FR-006).
- [X] T023 [US3] In `scripts/check.sh fast`, run `npm --prefix e2e run check:groups` after the existing fast checks and before `npm --prefix assets test`, so every pull request runs it with no server and no browser (C-06). In `.github/workflows/tests.yml`, add `npm --prefix e2e ci` to the `fast` job's "Install dependencies" step (no browser download).
- [X] T024 [US3] Validate the coverage check (quickstart rows 1 to 3 and 5): (1) `npm --prefix e2e run check:groups` exits 0 with the success line and finishes in under 1 minute (SC-007); (2) make `chromium` ignore `health.spec.ts` temporarily: exit 1 with `spec in no group: health.spec.ts`, then revert; (3) add `"nope"` to a group's `projects`: exit 1 with `group entry matches no project: … → nope`, then revert; (4) run `scripts/check.sh fast` only far enough to see the coverage line, or the whole fast stage if the toolchain is available.
- [X] T025 [US3] Validate the union (quickstart row 4): `npm --prefix e2e run check:groups -- --union` prints per-group counts and a total equal to the whole-suite `--list` total, with no ID twice. Expected total after T032 to T034 is the baseline minus the two old title tests plus 48; before then it equals the T003 baseline.
- [X] T026 [US3] Compare with the pre-change baseline (SC-005): sort the test IDs of the whole-suite `--list` and diff them against `/tmp/baseline-tests.txt`. The only differences must be the two removed `every VISITS path has a real title in …` tests and the 48 added per-route tests (after Phase 7); any other difference is a dropped or duplicated test and must be fixed in the project selections of T005 and T006.

**Checkpoint**: nothing can be lost silently; `scripts/check.sh browser` and `scripts/check.sh fast` are consistent.

---

## Phase 6: User Story 4 - Gallery specs that only read share a job and run in parallel (Priority: P2)

**Goal**: The classification of the 38 chain specs is verified and recorded with a reason per spec, read-only
specs share a parallel project, and writers are serialised within one database.

**Independent Test**: The read-only specs pass together in `gallery-read`; a wrongly classified one fails
visibly in a repeated run.

- [X] T027 [US4] Verify the R-02 classification against the specs themselves (`data-model.md` `Spec.shared-state class`, rule C-13): for each of `gallery-entry`, `publish-a11y` and `publish-empty-plan`, read the spec and its helpers and confirm none calls a reset, load, publish, withdraw, report or fault helper (`deleteAllPlans`, `loadStarterPlans`, `loadVisitFixtures`, `seedManyPlans`, `pushPlans`, `publishPlan`, `teamWithdraw`, report-channel toggles, `failNextLoad`). Also grep the other 35 specs for the helper that makes each a writer. If any reader writes, or any writer proves read-only, update `GALLERY_READ_ONLY` in `e2e/playwright.config.ts` and the table in `research.md` R-02 (one reason per spec).
- [X] T028 [US4] Validate that read-only specs pass together and fail visibly if misclassified: `npm --prefix e2e run test:only -- gallery-entry publish-a11y publish-empty-plan --repeat-each=3` passes with the `gallery-read` parallel settings; then make one reader's test call `deleteAllPlans` temporarily, run the same command beside `gallery-write` in one invocation, and confirm the failure is reported by name (edge case "wrongly classified"); revert the edit.
- [X] T029 [US4] Validate writers: `scripts/check.sh browser gallery` and `scripts/check.sh browser community` (already run once in T014; rerun only if T027 changed a project selection). Confirm `gallery-write` and `community-write` list their files in alphabetical order on one worker and that a failing file does not skip the later ones (they are one project, not a chain).

**Checkpoint**: classification evidence recorded; US4 independent of US5 and US6.

---

## Phase 7: User Story 5 - Long single tests are split (Priority: P2)

**Goal**: One title test per VISITS route per language, each seeding only what its route needs, none over half
of the 30 s timeout.

**Independent Test**: `npm --prefix e2e run test:only -- gallery-conformance-audit -g "title"` lists 48 tests (24 routes × 2),
each well under 15 s.

- [X] T030 [US5] In `e2e/support/conformance.ts`, add the optional field `needs?: (keyof Ids)[]` to `Visit` (`data-model.md` `Visit.needs`; absent means seed nothing) and split `seedVisitIds` into small seeders keyed by the `Ids` fields: `planId`; `exerciseId`; `templateKey` with `templateId`; `publishPlanId`; `publishedPlanId` with `publicationId` and `publicationRef`; `teamWithdrawnPlanId` with `teamChangedPlanId` (research.md R-05). Add `seedVisitIdsFor(page, needs, templateName?)` that runs only the seeders its fields need and returns the `Ids` with empty strings elsewhere. `seedVisitIds` stays and keeps calling every seeder in the same order, so the other conformance tests are unchanged.
- [X] T031 [US5] In `e2e/support/conformance.ts`, add `needs` to each of the 24 `VISITS` entries by reading its `open`, `also` and `prepare` for the `Ids` fields they use. Signed-out routes and routes that read none stay without `needs`.
- [X] T032 [US5] In `e2e/tests/gallery-conformance-audit.spec.ts`, replace the `for (const locale …)` block (line ~126) with a loop over `Object.entries(VISITS)` and the two locales, generating `title of <route> in <locale>` tests. Each test signs in with `signInFresh`, seeds with `seedVisitIdsFor(page, visit.needs, locale === "en-US" ? "Chromatic 1-2-3-4" : "Cromático 1-2-3-4")`, visits the route's paths and calls `expectTitle`, like the old body. Keep `test.use({ locale })`, the dark scheme and the 1440×900 viewport. A route added to `VISITS` is picked up with no other edit.
- [X] T033 [US5] Validate the split (quickstart row 9, SC-006 prerequisite): `npm --prefix e2e run test:only -- gallery-conformance-audit -g "title"` runs 48 tests (24 routes × 2 locales), all passing; the list reporter's duration of each is under 15 s. Then remove `needs` from one entry that needs ids, run its title tests, confirm they fail (an empty id in the path is caught by the empty-segment assertion), and revert (spec Edge Cases, research.md R-05 "fails loudly").
- [X] T034 [US5] Re-run the whole audit file once to confirm the other conformance tests still pass with the refactored seeders: `npm --prefix e2e run test:only -- gallery-conformance-audit`.

**Checkpoint**: title audit split; US5 independent of US6.

---

## Phase 8: User Story 6 - Sharding of the bulk project is evaluated (Priority: P3)

**Goal**: A recorded decision on sharding, with measured numbers and the effect on project dependencies. No
sharding is built (C-11).

**Independent Test**: Read `research.md` R-06.

- [X] T035 [US6] Re-measure R-06 on the final config and write the result into `research.md` R-06 under "Verified on the final config": `E2E_GROUP=bulk npx playwright test --list --project chromium` against the same with `--shard=1/2` (test and file counts), and one `--list --shard=1/2` of a project that still has a dependency in chained mode, showing that dependency projects are not sharded. Add the sentence that in split mode `chromium` has no dependencies, so a later shard matrix is plain.
- [X] T036 [US6] After the final gate (T041), copy the measured `bulk` duration and the other groups' durations from `timings.md` into `research.md` R-06 and state the conclusion: not adopted; a follow-up issue is proposed only if the operator's pre-merge run shows `bulk` alone keeps the suite above 15 minutes. Do not write results for the GitHub run.

**Checkpoint**: evaluation recorded; scenario 2 (union of shards) is already covered by `--union` in T022, whose rule applies if shards are added.

---

## Phase 9: Polish & Cross-Cutting Concerns

**Purpose**: Documentation, the single final gate and the pre-merge list.

- [X] T037 [P] Update the "E2E tests (Playwright)" section of `AGENTS.md`: replace the dependency-chain sentence with the six groups and `e2e/groups.json` as the only list; document `scripts/check.sh browser [<group>...]`, `npm --prefix e2e run check:groups [-- --union]`, the chained mode of plain `npm --prefix e2e test`, and that `test:only` is unchanged. Keep the rule against plain `npm --prefix e2e test` for targeted runs and the "full suite once, last" rule. English only.
- [X] T038 [P] Confirm no second copy of the group list exists (C-03): grep `scripts/`, `.github/workflows/` and `e2e/` (outside `e2e/groups.json`, `node_modules` and the project definitions in `e2e/playwright.config.ts`) for the group names and project names; the workflow and `scripts/check.sh` must read `e2e/groups.json` only. Fix any copy found.
- [X] T039 Run `npm --prefix e2e run check:groups -- --union` and, from `e2e/`, `npx tsc --noEmit` if the package has a `tsconfig.json` (otherwise `npx playwright test --list` is the type-load check) to catch errors in `check-groups.ts`, `conformance.ts` and the config before the long run.
- [X] T040 Run `mix precommit` and fix any pending issue (no Elixir file changed, so this confirms nothing else moved).
- [X] T041 **Final gate, once per feature**: `scripts/check.sh 2>&1 | tee /tmp/check-final.log`. Expect every group `passed`. Fix failures with targeted runs (`test:only`, `scripts/check.sh browser <group>`), then rerun only the failed group, not the whole gate.
- [X] T042 From `/tmp/check-final.log`, record in `specs/047-split-the-browser-suite-into/timings.md` a "Local final run" section: each group's duration from the `browser group <name>: passed (…)` lines, and the total. Confirm from the list-reporter lines that no `title of … in …` test took more than 15 s (SC-006) and list the longest three durations.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependencies. T003 must run before T004 starts (it needs the untouched config).
- **Foundational (Phase 2)**: needs T001 and T003; blocks all stories. T004 → T005 → T006 → T007 are the same file, so sequential; T008 is parallel with them; T009 closes the phase.
- **US1 (Phase 3)**: needs Phase 2. T010 → T012 → T013 → T014; T011 comes before T012 (same file).
- **US2 (Phase 4)**: needs US1's `check.sh` runner (T010) and `tests.yml` jobs (T011, T012). T015 follows T010 (same file); T016 → T017 follow T012 (same file); T018 is independent.
- **US3 (Phase 5)**: needs Phase 2; T023 follows T015 (same file `check.sh`) and T012 (same file `tests.yml`).
- **US4 (Phase 6)**: needs Phase 2 (the gallery projects live there); evidence runs need T010.
- **US5 (Phase 7)**: independent of US1 to US4 for T030 to T032; T033 and T034 only need `test:only`.
- **US6 (Phase 8)**: T035 needs Phase 2; T036 needs T041.
- **Polish (Phase 9)**: T041 needs every story done; T042 and T036 follow it.

### User Story Dependencies

- **US1** has no story dependency. It is the MVP.
- **US2** builds on the US1 runner and workflow. **US3** can start once Phase 2 is done.
- **US4**, **US5** and **US6** do not depend on US1 to US3, except that T028 and T029 use the group command from T010.

### Parallel Opportunities

- T001 and T002 (different files).
- T008 beside T004 to T007.
- T018 beside T010 to T017; US5 (T030 to T032) beside US1 to US3 if a second implementer works on `e2e/support/conformance.ts` and the audit spec while another works on `scripts/check.sh` and the workflow.
- T037 and T038 (different files).

#### Parallel example: after Phase 2

```text
Stream A: T010 → T011 → T012 → T013 → T014 → T015 → T016 → T017 → T019 → T020
Stream B: T018, T021 → T022 → T024 → T025          (files: reporter, check-groups.ts)
Stream C: T030 → T031 → T032 → T033 → T034          (files: conformance.ts, audit spec)
Join:     T023 (after A's check.sh and tests.yml edits and B's check-groups.ts), then T026, T027 to T029, T035, Phase 9
```

---

## Implementation Strategy

### MVP first (User Story 1)

1. Phase 1 and Phase 2 (groups file, config in both modes).
2. Phase 3: group runner and CI matrix. Stop and validate: each small group passes alone on a fresh
   database (T014).

### Incremental delivery

1. US2: independent failures, artifacts, one `Browser suite` signal.
2. US3: coverage check in `scripts/check.sh fast`, union against the baseline.
3. US4 and US5: classification evidence and the title split (either order).
4. US6: record the sharding decision.
5. Polish: docs, `mix precommit`, the single full run, timings.

If the six-group layout proves wrong, the three-group layout of the issue is a `groups.json` edit and no code
change (plan.md, Assumptions).

---

## Notes

- The full suite runs once (T041). Per-group checks use `scripts/check.sh browser <group>` or `test:only`.
- Commit after each task or logical group; the final commit message and PR text follow the repository's rules.
- Every automated check above leaves `git status` clean except for intended edits: revert each deliberate
  breakage (T009, T019, T024, T028, T033) before moving on.

### Pre-merge manual verification

Done by the operator before merging the PR (constitution, Development Workflow); not checkbox tasks. Results
are recorded in `specs/047-split-the-browser-suite-into/timings.md`.

- Start the `Tests` workflow by hand (`workflow_dispatch`) on the feature branch.
- Record the wall-clock time from run start to the end of the `Browser suite` job, and the duration of each
  `Browser group: <group>` job. Compare with the 38-minute baseline of run 50026031676. Target: under 15
  minutes (FR-014, SC-001).
- Check that the run shows six `Browser group` legs plus `Browser suite`, and that each leg wrote
  `### Browser suite: <group>` in its step summary (SC-003, FR-005).
- If a leg fails, check that it uploaded `playwright-results-<group>` and that the other legs still finished
  (SC-002).
- If the `bulk` leg alone keeps the run above 15 minutes, open a follow-up issue to shard it, with the
  recorded times (research.md R-06, C-11).
- In the same run, check that no `title of … in …` test took more than 15 s (SC-006).

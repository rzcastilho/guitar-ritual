# Research: Split the browser suite into parallel CI jobs

Feature 102 (`047-split-the-browser-suite-into`), GitHub issue #103. Facts below were read from the
repository on 2026-12-18; test counts come from `npx playwright test --list` run in `e2e/` on that
date (`--list` starts no server and no browser).

## Baseline

- One job, `Browser suite`, `timeout-minutes: 120`; run 50026031676 took 38 min and left 164 tests
  in 35 projects unrun after one failure (issue #103).
- `--list` of the whole suite: **1,525 tests in 189 spec files**.
- Per project: `chromium` 1,288 tests / 136 files; `audit-045` 60; `gallery:conformance-audit` 29;
  `templates` 28 (templates-* + i18n-content); `i18n-pseudo` 25; `load-faults` 8; `timing` 1; the
  other 37 gallery-chain projects 1 to 8 tests each.
- The gallery chain covers **38 files** (`gallery-*` 24 — the issue's "24 files" counted only these —
  `moderation-*` 5, `publication-*` 4, `publish-*` 5) as 38 projects, each depending on the previous.
- `globalSetup` (`e2e/support/reset-templates.ts`) sends `DELETE /__test__/team/plans` (all gallery
  ReadyPlans and publications; reports cascade) then `DELETE /__test__/team/templates` (ReadyPlans
  again and every template, i.e. `Exercise` with nil `user_id`). It runs once per Playwright
  invocation, before any project.
- Every helper reaches the server over HTTP: `/__test__/*` routes (compiled only when
  `config :fretmonk, :test_routes` is true, `config/e2e.exs`), the real team API with a Bearer token
  minted by `POST /__test__/team/identities`, or the browser UI. Nothing uses `mix` at test time.

## R-01 — What each project needs from the chain (FR-003, C-05)

**Decision**: no project needs state left by an earlier project. The state each needs is set up by
`globalSetup` (empty plans and templates at the start of every Playwright invocation, so at the
start of every group) or by the spec itself (`beforeAll`/`beforeEach`). No extra setup project is
added; the plan's tasks assert it by running each group alone on a fresh database (quickstart.md).

| Project (today) | Needs at start | Provided by | Leaves |
|---|---|---|---|
| `chromium` | Empty template library (exercises-list:18,22,27,84,104,122,136; exercises-a11y:29,130; exercises-delete:26–92; exercises-performance:17,21; plan-library:59; plan-a11y:34). No gallery state. | `globalSetup` | Own users' data; one public publication (design-conformance-layout.spec.ts:74 publishes). |
| `templates` (templates-*, i18n-content) | Nothing global: each spec loads uniquely keyed templates and filters by its own id. | itself | Team templates; ReadyPlans via `PUT /team/content` (templates-chords-copy ~78, i18n-content:28). |
| 35 gallery-chain writers | Starter plans (most) or nothing | each spec's `beforeEach`: `deleteAllPlans` + `loadStarterPlans` (or `loadVisitFixtures`, `seedManyPlans`, `pushPlans`) | Publications, reports, moderation records, ReadyPlans. |
| 3 gallery-chain read-only | Nothing global | own user, own plan | Own user data only. |
| `i18n-pseudo` | Starter plans + `chromatic-1-2-3-4` template | its `beforeAll` (`loadVisitFixtures`); pseudo-locale is per session | Starter plans/templates, publications. |
| `audit-045` | Starter plans for the gallery describes | its own `deleteAllPlans` + `loadStarterPlans` (l.96–97, 299–300, 618–619) | Starter plans, publications. |
| `load-faults` | Nothing global; checks only `data-origin=own` rows | own user | Own user data. |
| `timing` | Nothing global | own user (`signInFresh` + `seedPlan`) | Nothing global. |

**Rationale**: the chain exists to stop concurrent writers from wiping each other's state and to keep
templates away from the `chromium` empty-library assertions, not to hand state forward. Separate
databases per job remove the first reason across groups; ordering inside a group handles the rest.

**Alternatives considered**: a `*.setup.ts` project per group that loads starter content — rejected:
every spec that needs starter content already loads it, so a setup project would duplicate it and
add a project the coverage check has to special-case.

### Correction found on the way: load faults are per user

`system-states-load.spec.ts:4` and the config comment say load faults are global. They are not when a
session user exists: `TestSupportController` `arm`/`arm_delay` (test_support_controller.ex:131–143)
key the fault by user id, and the LiveViews check `maybe_fail!({:load, screen}, scope.user.id)`
(plan_live.ex:167, exercises_live.ex:157, practice_live.ex:39, progress_live.ex:131). A fault is
global (`:persistent_term`, fault_injection.ex:28, 41–47) only when armed without a session; no spec
does that (`failNextLoad`/`delayNextLoad`, states.ts:11/19, go through `page.request` after sign-in).
The comments are corrected. `load-faults` still runs alone on one worker as FR-002(c) requires; the
correction only means the isolation is cautious, not load-bearing.

## R-02 — Read-only classification of the gallery chain (FR-009, C-13)

Rule (C-13): read-only only if the spec never resets, creates, changes or deletes starter plans,
starter templates, gallery entries visible to other users, the report channel, or global faults.
Unclear → writes.

| Spec | Class | Reason |
|---|---|---|
| gallery-a11y | writes | `beforeEach` resets and reloads starter plans, then publishes |
| gallery-account-delete | writes | reset/reload starter plans; copies, then deletes the account |
| gallery-browse | writes | reset/reload starter plans |
| gallery-community-account-delete | writes | publishes; account deletion erases the publication |
| gallery-community-browse | writes | reset/reload and publish |
| gallery-community-copy | writes | reset/reload and publish |
| gallery-conformance-audit | writes | `loadVisitFixtures` resets plans, loads starter plans, overwrites starter template `chromatic-1-2-3-4`; `seedVisitIds` publishes and team-withdraws; reports |
| gallery-copy-a11y | writes | reset/reload starter plans |
| gallery-copy-again | writes | reset/reload starter plans |
| gallery-copy-clash | writes | reset/reload starter plans |
| gallery-copy-flow | writes | reset/reload starter plans |
| gallery-copy-resilience | writes | reset/reload starter plans (its copy faults are per user) |
| gallery-entry | **read-only** | fresh user opens `/gallery#gallery-team` (always rendered) and creates its own plan |
| gallery-performance | writes | resets plans, bulk-inserts 5,000 ReadyPlans, resets again |
| gallery-plan | writes | reset/reload starter plans |
| gallery-report-a11y | writes | reset/reload and publish |
| gallery-report-delivery | writes | publish, report, and toggles the global report channel (in-memory Agent) |
| gallery-report-flow | writes | reset/reload and publish |
| gallery-report-limits | writes | publish, report, ages its reports |
| gallery-report-privacy | writes | publish, report |
| gallery-report-unavailable | writes | publish, withdraw |
| gallery-report-xss | writes | publish, report, clears the global report channel |
| gallery-search | writes | reset/reload starter plans |
| gallery-team | writes | resets plans, pushes team templates and plans, revokes a token |
| moderation-a11y | writes | reset/reload, publish, team withdraw |
| moderation-author | writes | reset/reload, publish, team withdraw |
| moderation-refusals | writes | as above, plus a token revoke |
| moderation-restore | writes | publish, report, withdraw, restore |
| moderation-withdraw | writes | publish, team withdraw |
| publication-delete-plan | writes | publish, then deletes the published plan |
| publication-manage-a11y | writes | publishes (no reset) |
| publication-update | writes | reset/reload, publish, update |
| publication-withdraw | writes | reset/reload, publish, withdraw |
| publish-a11y | **read-only** | own plan; opens the publish form and preview, never confirms |
| publish-empty-plan | **read-only** | own empty plan; asserts publishing is refused |
| publish-flow | writes | reset/reload; publishes through the UI (`#publish-confirm`) |
| publish-rate-limit | writes | reset/reload and publish |
| publish-xss | writes | reset/reload; publishes through the UI |

**Totals**: 35 writes, 3 read-only. Copying touches no shared counter (no copy count exists in
`lib/`); copy specs are writers only because of their reset/reload.

**Verified (T027)**: none of the 3 read-only specs calls a reset, load, publish, withdraw, report or
fault helper; their helpers (`signInFresh`/`signIn`, `seedPlan`, `openPlan`, `expectTargetsLargeEnough`)
only create a fresh user and that user's own plan. `deleteAllPlans` and the starter-plan/template reload
touch only `ReadyPlan`, `Publication`, the global templates and exercises with no user, never a user's
own plan, so a writer running beside `gallery-read` cannot remove what a reader needs. In the other 35
specs a grep finds a writer helper in each (`deleteAllPlans`, `loadStarterPlans`, `loadTemplates`,
`seedManyPlans`, `pushPlans`, `publishPlan`, `teamWithdraw`, report/revoke calls, or `#publish-confirm`),
so no writer proves read-only and `GALLERY_READ_ONLY` stays as it is.

**Checked by running (T028, T029)**: the 3 read-only specs pass together under `gallery-read` (15 of 15
with `--repeat-each=3`). With one reader changed to call `deleteAllPlans` in a loop and run in the same
invocation beside `gallery-browse`, `gallery-search` and `gallery-plan`, the writers `gallery-browse` and
`gallery-plan` failed by name (no starter cards, no `#gallery-q`), so a misclassification shows. `gallery-write` lists its 22
files and `community-write` its 12 in alphabetical order. With the first test of `gallery-browse` broken on
purpose, `gallery-plan` and `gallery-search` still ran and passed; only the remaining tests of the broken
file did not run, since a project is not a chain.

**Decision**: the 3 read-only specs form one project, `gallery-read`, `fullyParallel: true`, listed
by name in a `GALLERY_READ_ONLY` constant in `playwright.config.ts` with a comment pointing to this
table. Writers are serialised by being in a project with `fullyParallel: false` and project
`workers: 1` (one file at a time, files in alphabetical order), instead of one project per file.

**Rationale**: the writers reset state themselves in `beforeEach`, so they need mutual exclusion, not
an order. A one-worker project gives exclusion without dependencies, so one failing file no longer
skips the files after it (today's chain does). Read-only specs touch nothing a writer resets, so
`gallery-read` may run beside `gallery-write`.

**Alternatives considered**: keep one project per file chained — rejected: a failure still hides every
later file. Move the read-only specs into `chromium` — rejected: FR-009 asks for a shared read-only
project, and their names match the gallery prefixes the reader expects to find together.

## R-03 — Group layout (FR-001, FR-002)

**Decision**: six groups, defined once in `e2e/groups.json` (contracts/groups-file.md):

| Group | Projects | Files / tests | Concurrency | Why separate |
|---|---|---|---|---|
| `bulk` | `chromium` | 136 / 1,288 | Playwright default | FR-002(a); needs an empty template library, which `templates` would break. |
| `templates` | `templates` | 9 / 28 | default | Loads team templates and ReadyPlans; must not share a database with `bulk`. |
| `gallery` | `gallery-read`, `gallery-write` (22 writers: gallery-* except conformance-audit and gallery-entry) + the 3 read-only | 25 / ~70 | `gallery-write`: 1 worker; `gallery-read`: parallel | Writers reset global plans. |
| `community` | `community-write` (moderation-*, publication-*, publish-flow/-rate-limit/-xss) | 12 / ~24 | 1 worker | Same, as a second independent database so both halves of the old chain run at once. `publish-a11y` and `publish-empty-plan` go to `gallery-read`. |
| `audits` | `conformance-audit`, `i18n-pseudo`, `audit-045` | 3 / 29+48 (after R-05) +25+60 | group `--workers=1` | Each loads starter plans and publishes; the three must not overlap. FR-002(b) groups these audits with the gallery work; a separate job keeps the gallery groups short. C-14: `audit-045` stays serial. |
| `quiet` | `load-faults`, `timing` | 2 / 9 | group `--workers=1` | FR-002(c): alone and on one worker; `timing` measures real clocks and must not share the host. |

FR-002(b) says templates/gallery specs go "together with the pseudo-language and layout audits".
Reading: the minimum split keeps them out of `bulk` and `quiet`; the spec's Assumptions allow further
jobs "if they help reach the target". Splitting the old middle chain into four jobs (`templates`,
`gallery`, `community`, `audits`) is that allowance; recorded in plan.md Complexity Tracking.

**Rationale**: the old middle chain is ~350 tests run strictly one project at a time; four databases
let four writers run at once. `bulk` is already parallel, so its time is set by its runner.

**Alternatives considered**: exactly three groups as in the issue — rejected as the default because
the whole middle chain would stay serial in one job; it remains possible by editing `groups.json`
only. Splitting `bulk` — see R-06.

## R-04 — One config, two modes (C-03, C-04, FR-006, FR-008)

**Decision**: `playwright.config.ts` reads `e2e/groups.json`.

- **Split mode** (`E2E_GROUP` set, as `scripts/check.sh browser <group>` does): projects have only
  in-group dependencies (none in the planned layout), so `--project` of one group runs exactly that
  group with no `--no-deps`.
- **Chained mode** (`E2E_GROUP` unset, e.g. plain `npm --prefix e2e test`): each project of group
  *n* depends on every project of group *n − 1*, so one invocation against one server still runs the
  whole suite in a valid order, like today. This keeps `npm --prefix e2e test` meaningful and keeps
  `test:only` (`--no-deps`) unchanged.
- At load the config throws if a project is named by no group or by two (cheap guard; the full check
  is R-07).

`scripts/check.sh browser` (no group) runs the groups in split mode one after another, each its own
Playwright invocation, so each gets `globalSetup` (fresh plans/templates) — the local mirror of
separate CI databases (C-04, C-05). Locally, `reuseExistingServer` stays true: the first group starts
`scripts/e2e/start_prod.sh` and Playwright stops it at the end of that invocation, so later groups
start it again; the release rebuild is incremental (no source change between groups), so the cost is
the release start (~seconds), not a full build. A developer can keep one server running to avoid it.

**Rationale**: one file (`groups.json`) is the only list; the workflow reads it with `jq`, the script
with `node`, the config with `readFileSync`. `E2E_GROUP` also names the group in the step summary.

**Alternatives considered**: per-project `metadata.group` inside the config — rejected: the workflow
would need `npm ci` before it can even build the matrix. Always split mode — rejected: plain
`npm --prefix e2e test` would run `templates` concurrently with `bulk` on one database and break the
empty-library assertions.

## R-05 — Title audit split (FR-010, C-12, SC-006)

Today `every VISITS path has a real title in <locale>` (gallery-conformance-audit.spec.ts:130) signs
in, runs `seedVisitIds` (two plans, an exercise with a chord, three publications, two team
withdrawals, one plan edit) and then visits all 23 VISITS routes plus their `also` paths in one
test: ~15.5 s alone, 30.7 s once under load against the 30 s timeout.

**Decision**: generate one test per `[route, locale]` from `Object.entries(VISITS)` (24 × 2 = 48
tests; the plan counted 23 routes, `VISITS` has 24). Each test seeds only what its route reads: the `Visit` type gains an optional
`needs: (keyof Ids)[]`, and `seedVisitIds` is split into small seeders keyed by those fields
(`planId`; `exerciseId`; `templateKey`/`templateId`; `publishPlanId`; `publishedPlanId`/
`publicationId`/`publicationRef`; `teamWithdrawnPlanId`/`teamChangedPlanId`). Signed-out routes and
routes with no `needs` seed nothing beyond the sign-in. The existing conformance tests keep calling
the full `seedVisitIds` (unchanged behavior). The file keeps `mode: "default"` (one worker, in
order) because `loadVisitFixtures` in `beforeAll` resets global plans; running the audit's tests on
several workers would let one worker's reset delete another's publications.

A route added to VISITS is picked up by the loop with no other edit; its own `needs` is part of
adding the entry. A missing `needs` produces an empty id in the path. The 404 page has a real title and some paths
fall back to a list page, so the title check alone would pass; the test therefore asserts that no
path has an empty segment (`//` or a trailing `/`), and a route without its `needs` fails by name.
Measured: the 48 tests take 1.5 to 6.3 s each (`/plan/:id`, the longest, seeds four plans).

**Rationale**: the longest per-route test then costs one sign-in, at most the seeding of one
publication chain (the `/plan/:id` route needs all four plan ids), and two to four page loads —
well under 15 s. The total grows (more sign-ins) but runs in the `audits` job, off the critical
path of `bulk`.

**Alternatives considered**: per group of routes — rejected: C-12 fixed one test per route per
language. Seed once per locale in `beforeAll` and share the ids — rejected: C-12 asks each test to
seed only what its route needs, and a shared seed ties tests to one another's state.

## R-06 — Sharding of `chromium` (FR-011, C-11, US6)

Measured on 2026-12-18 with Playwright 1.65.2 (`--list`):

- `--project chromium --no-deps` → 1,288 tests in 136 files; with `--shard=1/2` → 646 tests in
  56 files. Sharding a project with no dependencies splits its tests as expected.
- `--project templates --shard=1/2` (templates depends on chromium today) → 1,288 `[chromium]` +
  14 `[templates]`; without `--shard` → 1,288 + 28. So **dependency projects are not sharded: every
  shard runs all the tests of every project the selected one depends on**, and only the selected
  project is split. Sharding a project with dependencies multiplies the dependency's work.
- In split mode `chromium` has no dependencies, so sharding `bulk` would be plain: `bulk-1/n …` as
  extra matrix legs with `--shard=i/n`, each with its own server and database. The coverage check
  would then have to treat shards as one group (union of shards = group) — US6 scenario 2.

### Verified on the final config

Measured on 2026-12-18 with Playwright 1.65.2 (`npx playwright test --list`, run from `e2e/`):

| Command | Tests | Files |
|---|---|---|
| `E2E_GROUP=bulk … --project chromium` | 1,288 | 136 |
| `E2E_GROUP=bulk … --project chromium --shard=1/2` | 646 | 56 |
| `E2E_GROUP=bulk … --project chromium --shard=2/2` | 642 | 81 |

- The two shards add up to 1,288 tests, the whole group, with no overlap. The file counts add up to
  137, one more than 136: Playwright shards by test group, so one file has tests on both shards.
  Shards are balanced by tests (646 / 642), not by files.
- Chained mode (plain `npm --prefix e2e test`, `E2E_GROUP` unset), project `templates`, which still
  depends on `chromium`: without `--shard` → 1,288 `[chromium]` + 28 `[templates]` (147 files); with
  `--shard=1/2` → 1,288 `[chromium]` + 14 `[templates]` (142 files). The dependency project is
  listed in full on the shard; only the selected project is split. Dependency projects are not
  sharded.
- Split mode, `E2E_GROUP=templates … --project templates --shard=1/2` → 14 `[templates]` tests in
  6 files and no `[chromium]` test, because the group's projects have no dependencies.

In split mode `chromium` has no dependencies, so a later shard matrix is plain: each `bulk` shard
runs only its share of `chromium`, and nothing is rerun.

**Decision**: not adopted (C-11). The bulk group's wall-clock time is measured in the feature's
single final local run (`scripts/check.sh browser` prints each group's duration — a task records it
in `specs/047-split-the-browser-suite-into/timings.md`) and on GitHub by the operator's pre-merge
`workflow_dispatch` run (C-01). If that run shows `bulk` alone keeps the suite above 15 minutes, the
measured times are recorded and sharding is proposed as a follow-up issue.

**Measured in the local final run** (T041, one worker per group, from `timings.md`):

| Group | Duration |
|---|---|
| bulk | 19m7s |
| templates | 1m16s |
| gallery | 3m54s |
| community | 2m28s |
| audits | 8m28s |
| quiet | 2m2s |
| Total (sequential) | 37m15s |

`bulk` is the longest group by 10m39s over `audits` (19m7s against 8m28s), so it bounds the wall-clock
of the split suite. The local run uses one worker; a CI job runs `bulk` with two workers on a 4-vCPU
runner, so these durations are not a prediction for CI.

**Conclusion**: sharding of `chromium` is not adopted. A follow-up issue proposing `--shard=i/n` legs
for `bulk` is opened only if the operator's pre-merge `workflow_dispatch` run shows that `bulk` alone
keeps the suite above 15 minutes. No result of the GitHub run is written here.

**Rationale**: the six-group split removes the serial chain, the cause named by the issue; `bulk`
was already parallel. Sharding adds a build per shard (the release build is a fixed cost per job) and
a second matrix dimension; it is worth it only if the measurement says so.

## R-07 — Coverage check (FR-007, C-06, SC-007)

**Decision**: `e2e/support/check-groups.ts`, run with `node` (Node 24 strips TypeScript types
natively), exposed as `npm --prefix e2e run check:groups`, called from `scripts/check.sh fast`. It
runs `playwright test --list --reporter=json` once with `E2E_GROUP` set (split mode), maps files to
projects and projects to groups, and checks membership, uniqueness, non-empty entries and dependency
closure (contracts/coverage-check.md). If the JSON report's `config.projects` lacks `dependencies`,
the script reads them by importing `playwright.config.ts` itself (it is a plain module that exports
the config).

`--list` over the whole suite took ~20 s locally; the check stays under 1 minute. The fast CI job
gains `npm --prefix e2e ci` (no browser download).

**Alternatives considered**: a regex-only check over file names — rejected: it would duplicate the
config's `testMatch` rules, the drift C-03 forbids. A Playwright test that checks coverage —
rejected: it would need the browser stage, not `fast`.

## R-08 — CI workflow shape (FR-001, FR-004, FR-005, FR-012, FR-013, C-07 – C-10, C-15)

**Decision** (contracts/ci-workflow.md):

- `browser-groups` job (no toolchain) outputs `jq -c '[.groups[].name]' e2e/groups.json`.
- `browser-group` matrix job, `fail-fast: false`, `timeout-minutes: 60` per job, runs
  `scripts/check.sh browser ${{ matrix.group }}`; uploads `e2e/results/` as
  `playwright-results-<group>` on failure (7 days); the summary reporter writes
  `### Browser suite: <group>`.
- `Browser suite` job `needs: browser-group`, runs `if: always()` when the browser stage is not
  skipped, and fails unless `needs.browser-group.result == 'success'` (a cancelled or timed-out leg
  makes the matrix result non-success).
- Cache: every leg restores `browser-<os>-<hash>`; only the `bulk` leg saves, with
  `continue-on-error: true` (C-10).
- Triggers, `concurrency`, retries (`CI` → 2) and the flaky report unchanged.

**Rationale**: dynamic matrix from the single groups file (C-03); a fixed aggregate job name keeps
the one signal people watch (C-08).

**Alternatives considered**: a static `matrix.group` list in YAML — rejected by C-03. Reusable
workflow per group — rejected: more files for the same result.

## R-09 — Time budget estimate (FR-014)

Not measurable in this session (C-01). Estimate per job: setup with a warm cache (mise, deps, browser
install, release build) ~4–6 min, as today's single job pays once; then the group's tests. `quiet`
(9 tests), `templates` (28) and `community` (~24, serial) are short. The critical path is `bulk`
(1,288 tests, 2 workers on a 4-vCPU runner) or `audits` (~160 tests on one worker). Both are
recorded by the operator's pre-merge run; R-06 says what happens if `bulk` misses the target.

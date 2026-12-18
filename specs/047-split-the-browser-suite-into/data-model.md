# Data model: Split the browser suite into parallel CI jobs

No database table, schema or migration changes. The "entities" are test-infrastructure
configuration: one JSON file, the Playwright project list, and the CI matrix derived from them.
Spec entity names (Job, Project, Spec, Shared state, Coverage map) map as below.

## Group (spec: "Job")

Source: `e2e/groups.json` (contracts/groups-file.md). One group = one CI matrix leg = one runner,
one server (`scripts/e2e/start_prod.sh`), one database (`fretmonk_e2e` in that runner's compose `db`).

| Field | Type | Rules |
|---|---|---|
| `name` | string | `^[a-z][a-z0-9-]*$`, unique; CLI argument, `E2E_GROUP`, matrix value, artifact suffix |
| `projects` | string[] | exact Playwright project names; each project in exactly one group |
| `workers` | integer? | `--workers=<n>` for the group's run; absent → Playwright default |

Derived per group at run time: exit code, duration (printed by `scripts/check.sh browser`), step
summary table, artifact `playwright-results-<name>` on failure.

Planned groups (research.md R-03): `bulk`, `templates`, `gallery`, `community`, `audits`, `quiet`.

## Project

Source: `projects` in `e2e/playwright.config.ts`.

| Project | Group | Spec selection | Settings |
|---|---|---|---|
| `chromium` | bulk | every spec not matched below | `fullyParallel` (global) |
| `templates` | templates | `templates-*.spec.ts`, `i18n-content.spec.ts` | default |
| `gallery-read` | gallery | `GALLERY_READ_ONLY` = gallery-entry, publish-a11y, publish-empty-plan | `fullyParallel: true` |
| `gallery-write` | gallery | `gallery-*.spec.ts` minus conformance-audit and `GALLERY_READ_ONLY` | `fullyParallel: false`, `workers: 1` |
| `community-write` | community | `moderation-*`, `publication-*`, `publish-*` minus `GALLERY_READ_ONLY` | `fullyParallel: false`, `workers: 1` |
| `conformance-audit` | audits | `gallery-conformance-audit.spec.ts` | file keeps `mode: "default"` |
| `i18n-pseudo` | audits | `i18n-pseudo-layout.spec.ts` | unchanged |
| `audit-045` | audits | `audit-045-layout.spec.ts` | `fullyParallel: false`, `workers: 1` (unchanged) |
| `load-faults` | quiet | `system-states-load.spec.ts` | `fullyParallel: false`, `workers: 1` (unchanged) |
| `timing` | quiet | `practice-metronome-timing.spec.ts` | `fullyParallel: false`, `workers: 1` (unchanged) |

`chromium`'s `testIgnore` is built from the union of the other projects' selections so a new file
falls into `chromium` unless it matches a named prefix (US1 scenario 3).

### Dependencies (state transitions of the run order)

- **Split mode** (`E2E_GROUP` set): no `dependencies` at all in the planned layout. Any in-group
  dependency added later must stay inside the group (closure).
- **Chained mode** (`E2E_GROUP` unset): every project of group *n* gets `dependencies` = all projects
  of group *n − 1* (groups in file order). Replaces today's hand-written chain.

## Spec

A file `e2e/tests/*.spec.ts` (189 today). Belongs to exactly one project, hence one group. Gallery-
chain specs carry a classification (research.md R-02):

| Attribute | Values | Rule |
|---|---|---|
| shared-state class | `writes` / `read-only` | read-only only per C-13; unclear → writes. Recorded in research.md R-02 and encoded as membership of `GALLERY_READ_ONLY`. |

## Shared state

Server-global data a spec can reset or change: gallery ReadyPlans (starter plans), team templates,
publications and reports, the in-memory report channel, and load faults armed without a session.
Lives in each runner's own database/server; across groups it is never shared (separate jobs), and
locally each group's Playwright invocation starts with `globalSetup` resetting plans and templates.

## Coverage map

Not stored: computed by `e2e/support/check-groups.ts` from `groups.json` + `playwright test --list`
(contracts/coverage-check.md). Invariants:

- every spec → exactly one project → exactly one group;
- every group entry → an existing project with ≥ 1 spec;
- (union mode) ⋃ tests(group) = tests(whole suite), with no test ID in two groups.

## VISITS entry (title audit, research.md R-05)

`Visit` in `e2e/support/conformance.ts` gains:

| Field | Type | Rule |
|---|---|---|
| `needs` | `(keyof Ids)[]`? | ids the route's `open`/`also`/`prepare` read; drives which seeders the per-route title test runs. Absent → seed nothing. |

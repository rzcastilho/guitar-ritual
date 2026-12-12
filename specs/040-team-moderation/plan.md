# Implementation Plan: Team Moderation of the Gallery

**Branch**: `feature/040-team-moderation` | **Date**: 2026-12-12 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/040-team-moderation/spec.md` (backlog
`specs/autonomous/breakdown/006-community-gallery/004-team-moderation.md`, id 004)

## Summary

The team moderates the community gallery through the restricted bearer-token JSON API of 009, with
no screen. Four endpoints are added under `/team`: read a publication's reports, withdraw it,
restore it, and read the moderation records. A new `Fretmonk.Moderation` context performs each
operation in one transaction that locks only the publication row and inserts exactly one row in a
new permanent `moderation_records` table (identity label, UTC time, action, outcome, prior and
resulting state, optional ≤ 500-character reason). Immutability is enforced by database triggers
(no delete; the only allowed update clears `reason`, which account deletion needs). Withdrawal
moves the publication to the already-reserved `withdrawn_by_team` status and remembers the prior
status in a new `publications.team_prior_status` column; the gallery's existing
`status = 'published'` filters make it disappear at once from list, search, filters, detail and
copy. Restoration returns it to `published` untouched (same id, content, card values and date), or
to `withdrawn_by_author` when the author had withdrawn it first or has since deleted the plan.

`FretmonkWeb.TeamAuth` gains an opt-in `on_refused` callback and `Templates.identify/1` classifies
refusals (`missing_credential`, `invalid_credential`, `revoked_credential`), so every refused
moderation call is recorded while the 401 body stays identical and the 009 routes keep recording
nothing.

For the author, the Plan screen shows a neutral notice "Publication withdrawn by the team" and My
plans shows a "Withdrawn by the team" tag. Publishing stays refused until the plan's freshly built
snapshot differs from the withdrawn one — the same comparison 038 uses for "Unpublished changes" —
checked again under lock at confirm, after which the normal prefilled publish flow republishes the
same publication. Account deletion clears reasons on the author's records before erasing the
publication and its reports.

Assumptions taken where the spec leaves a choice (rejected alternatives in research.md):

- Operations are four resource-style HTTP routes, not Mix tasks or a single action endpoint (R-02).
- A non-UUID target is refused as `publication_not_found` and stored as `NULL`, never as raw text
  (R-04).
- A malformed JSON body is answered `400` by the endpoint parser before authentication and is not
  recorded; nothing changes (R-12).
- Refused attempts are not rate limited or coalesced; the spec requires one record each (R-13).
- A successful read of the records is not recorded (spec clarify); a refused one is, as
  `read_records`.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5 (`mise.toml`); Node 24.23 (`mise.toml`) for
the asset build and Playwright. No TypeScript change (the practice engine and hooks are untouched).

**Primary Dependencies**: Phoenix 1.8 + Phoenix LiveView (versions in `mix.lock`), Ecto/Postgrex,
Jason, Gettext. Oban and Req are present but not used by this feature (no notification, no job).
No new dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, `localhost:5432`,
`pg_isready` healthcheck, `docker compose up --wait db`); `psql`/`pg_dump`/`pg_restore` through
`docker compose exec db`. One migration `add_team_moderation` (generated with
`mix ecto.gen.migration add_team_moderation`): `publications.team_prior_status` + two check
constraints, new table `moderation_records` with check constraints, two indexes and two immutability
triggers (data-model.md).

**Testing**: ExUnit (`Fretmonk.DataCase`, `FretmonkWeb.ConnCase`, `Phoenix.LiveViewTest`,
`LazyHTML`, `Ecto.Adapters.SQL.Sandbox.allow/3` for concurrency tests with `Process.monitor/1`);
Playwright 1.65.2 (`e2e/`, `@playwright/test` pinned to `1.65.2`) calling the real `/team` routes
with tokens from the existing `/__test__/team/identities` route; `mix precommit` as the final gate.

**Target Platform**: one Linux application node + managed PostgreSQL; evergreen browsers
320–1920 points wide.

**Project Type**: Phoenix web application (single Mix project: `lib/`, `assets/`, `priv/`,
`config/`, `test/`, `e2e/`).

**Performance Goals**: withdrawal visible to every user when the response is sent (SC-001; one
short transaction, gallery reads filter on status); a team member can read reports and withdraw in
under 2 minutes with two `curl` calls (SC-002); records page of 100 served from the primary key or
the `(publication_id, id DESC)` index.

**Constraints**: team action and author action serialized on the publication row lock (FR-018);
exactly one record per operation or refused attempt (SC-003); records never updated except
reason-clearing, never deleted (trigger-enforced); no credential, body, email or user content on
any record; 401 body identical for every refusal kind; 009 team routes' behaviour unchanged; all
author-facing strings in PT and EN; no report, reason or identity reachable by authors or users.

**Scale/Scope**: ≤ 1,000 users, ≤ 100 concurrent; a handful of team identities; 4 new team routes,
0 new user routes; 1 new table, 1 new column; 2 changed screens (Plan, My plans), 1 changed entry
rule (Publish plan).

All Technical Context items are resolved; research.md R-01 … R-19 records each decision; no
open question remains.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.5.0. Result before Phase 0: **PASS**. Result after Phase 1: **PASS** (no change).

- [x] **I. Practice never stalls** — N/A: the feature touches publications, a new team API and two
  plan screens' header/tags; `/practice`, the practice engine, the offline queue and copies are
  untouched (FR-016 keeps copies unchanged).
- [x] **II. Durable data on the server; owner checks** — publication state and records live only in
  PostgreSQL; team operations authorize by team identity (never by session), author paths keep
  their scope/ownership checks, and the republish rule is enforced server-side under lock, not only
  by hiding the button (FR-013, FR-014).
- [x] **III. Timing and audio accuracy** — N/A: no metronome, timer, tuner, clip or recorder code
  changes.
- [x] **IV. Privacy and untrusted content** — records hold no credential, body, email or user
  content (check constraints + explicit inserts); report reads select explicit columns and never
  email; reason and comments are stored and returned as plain JSON strings, Repo calls `log:
  false`, routes `log: false`; reason cleared on account deletion; no author-facing query reads
  records, reasons, reports or identities (R-16, tested); reporter identity never reaches the
  author.
- [x] **V. Accessible and bilingual** — the notice is the documented neutral notice with
  `role="status"`, a weight-600 title and text explanation (not color); the tag is text; the
  publish action keeps 44-point targets and focus; four new gettext keys with PT and EN texts
  (contracts/ui.md § 6). The team API is machine-facing English, like 009.
- [x] **VI. Agnostic specs; simplest solution** — technical choices only here and in research.md;
  one column, one table, one context, row lock instead of new locking machinery, reuse of the 038
  snapshot comparison; no service, cache, job or dependency added.
- [x] **VII. Autonomous development** — plan, contracts and quickstart are self-sufficient for
  `tasks`/`implement`; every scenario is automatable (ExUnit + Playwright against the real team
  routes); the 1440-point picture comparison and the production check are routed to "Pre-merge
  manual verification".
- [x] **VIII. Design system conformance** — built from documented components only (neutral notice
  02 §8, tag, existing secondary publish action); `--fm-*` tokens only, no new CSS beyond spacing
  with tokens if needed; no new component or variant; no new route, so no new registry row, but
  the `/plan/:id` and `/plans` registry rows gain the team-withdrawn states in `06-screens.md` and
  their conformance-audit entries in `e2e/support/conformance.ts` visit those states (both
  themes, 1440/320); no formatted data values are introduced.
- [x] **Technology Stack** — Elixir + Phoenix with a `Moderation` context for the moderation
  component, LiveView for the Plan and My plans screens, PostgreSQL, Gettext PT/EN; no deviation.
- [x] **Repository language** — all artifacts in en-US; Portuguese only in
  `priv/gettext/pt_BR` and `docs/system-design/strings.pt-BR.json`.
- [x] **Workflow gates** — tooling already declared (`.autonomous.toml`, `mise.toml`,
  `compose.yaml`); server domain logic covered by ExUnit; touched routes' registry rows and audit
  entries updated by a task; owners and response time are an operations decision recorded in
  `docs/operations/team-moderation.md`; this feature completes the "reporting and team moderation
  ready" condition for wave 006 going public.

### Screens touched (Principle VIII, workflow rule)

| Screen | Route | Picture | Builds from |
|---|---|---|---|
| Plan (changed: team-withdrawn notice, conditional publish action) | `/plan/:id` | `docs/system-design/screens/plan.png` | 03 §1–4 (plan week/blocks, unchanged), §24 (publish panel entry); 02 §8 (neutral notice), §1.1 (secondary button), tag; 04 patterns for status announcements |
| My plans (changed: "Withdrawn by the team" tag) | `/plans` | `docs/system-design/screens/my-plans.png` | 03 §23 (plan list row), 02 tag |
| Publish plan (entry rule only: reachable after a counted change, prefilled) | `/plan/:id/publish` | none (composition in `06-screens.md` § 8) | unchanged: 03 §24, §21; 02 §2.1, §3, §5, §8 |

`06-screens.md` updates: the Plan row gains states "withdrawn by the team (change required)" and
"withdrawn by the team (can publish again)"; the My plans row gains the "Withdrawn by the team"
tag; the Publish plan row gains "form prefilled after a team withdrawal".

## Project Structure

### Documentation (this feature)

```text
specs/040-team-moderation/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-19
├── data-model.md        # Phase 1: publications change, moderation_records, transitions, validation
├── quickstart.md        # Phase 1: run and validation guide
├── contracts/
│   ├── team-moderation-api.md   # the four /team endpoints, auth, refusals, bodies
│   ├── contexts.md              # Moderation, Templates, Publications, Reports, Accounts, web modules
│   └── ui.md                    # Plan / My plans / Publish entry: DOM ids, states, catalog keys
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── moderation.ex                        # NEW: withdraw/3, restore/3, read_reports/2, list_records/2,
│                                        #      record_refused/3, clear_reasons_for_user!/1
├── moderation/                          # NEW directory
│   └── record.ex                        # schema moderation_records, create_changeset/1
├── publications.ex                      # CHANGED: changed? for withdrawn_by_team; publish target rule
├── publications/publication.ex          # CHANGED: team_prior_status, team_withdraw/restore changesets
├── reports.ex                           # CHANGED: for_team/1
├── templates.ex                         # CHANGED: identify/1 (authenticate/1 unchanged)
└── accounts.ex                          # CHANGED: clear_reasons_for_user!/1 in both deletion paths

lib/fretmonk_web/
├── plugs/team_auth.ex                   # CHANGED: optional on_refused callback
├── controllers/team_moderation_controller.ex   # NEW
├── controllers/team_moderation_json.ex         # NEW
├── router.ex                            # CHANGED: :team_moderation pipeline + 4 routes in /team
├── components/plan_components.ex        # CHANGED: team-withdrawn notice, publish action rule
├── live/plans_live.ex                   # CHANGED: "Withdrawn by the team" tag
└── live/publish_plan_live.ex            # CHANGED: mount accepts withdrawn_by_team + changed?

priv/repo/migrations/<ts>_add_team_moderation.exs      # NEW (mix ecto.gen.migration add_team_moderation)
priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}   # CHANGED
docs/system-design/{06-screens.md,strings.en-US.json,strings.pt-BR.json}           # CHANGED
docs/operations/team-moderation.md       # NEW: identities, curl recipes, takedown procedure, records

test/fretmonk/moderation_test.exs                                # NEW
test/fretmonk/{publications_test.exs,templates_test.exs,accounts_test.exs,reports_test.exs}   # CHANGED
test/fretmonk_web/controllers/team_moderation_controller_test.exs   # NEW
test/fretmonk_web/controllers/team_template_controller_test.exs     # CHANGED: 401 still unrecorded
test/fretmonk_web/live/plan_team_withdrawn_live_test.exs            # NEW
test/fretmonk_web/live/{plans_live_test.exs,publish_plan_live_test.exs}   # CHANGED
test/support/moderation_fixtures.ex                               # NEW
e2e/tests/moderation-{withdraw,author,restore,refusals,a11y}.spec.ts   # NEW
e2e/support/{conformance.ts,gallery.ts}                           # CHANGED: team-withdrawn states; team API helper
```

**Structure Decision**: single Phoenix project, as in every prior feature. Domain code goes in a
new `Fretmonk.Moderation` context (`lib/fretmonk/moderation.ex` and the new
`lib/fretmonk/moderation/` directory under the existing `lib/fretmonk/`); web code in the existing
`lib/fretmonk_web/controllers/`, `lib/fretmonk_web/plugs/`, `lib/fretmonk_web/components/` and
`lib/fretmonk_web/live/`; migration in `priv/repo/migrations/`; catalogs in `priv/gettext/`;
server tests in `test/fretmonk/`, `test/fretmonk_web/controllers/` and `test/fretmonk_web/live/`
with fixtures in `test/support/`; browser tests in `e2e/tests/` with helpers in `e2e/support/`;
design records in `docs/system-design/` and the operations note in `docs/operations/`. All parent
directories exist today; only `lib/fretmonk/moderation/` is new.

## Phase 0 and Phase 1 outputs

- [research.md](research.md) — R-01 context; R-02 operation channel; R-03 authentication and
  refused-attempt recording; R-04 target identifier; R-05 state machine and idempotency; R-06
  serialization; R-07 republish block; R-08 record table and immutability; R-09 account deletion;
  R-10 reading reports; R-11 reason text; R-12 malformed bodies; R-13 refused-attempt volume; R-14
  author UI; R-15 strings; R-16 privacy; R-17 tests; R-18 operations doc; R-19 out of scope.
- [data-model.md](data-model.md), [contracts/team-moderation-api.md](contracts/team-moderation-api.md),
  [contracts/contexts.md](contracts/contexts.md), [contracts/ui.md](contracts/ui.md),
  [quickstart.md](quickstart.md).

### Requirement traceability

| Requirement | Where |
|---|---|
| FR-001, FR-020 | R-02; contracts/team-moderation-api.md |
| FR-002, FR-003, FR-004 | R-03; `TeamAuth` `on_refused`; `Templates.identify/1` |
| FR-005, FR-023 | R-05, R-06; existing gallery `status = 'published'` filters (regression tests) |
| FR-006, FR-007 | R-05; data-model § 1 |
| FR-008, FR-009 | R-08; data-model § 2; records endpoint |
| FR-010 | R-10; `Reports.for_team/1` |
| FR-011 | R-11 |
| FR-012, FR-017 | R-14, R-16; contracts/ui.md |
| FR-013, FR-014, FR-015 | R-07; contracts/contexts.md § 4 |
| FR-016 | no code touches copies; regression test |
| FR-018 | R-06 |
| FR-019 | R-04 |
| FR-021 | R-09 |
| FR-022 | data-model § 1 (existing `withdraw_for_plan_deletion!/1` + FK `SET NULL`); test |

### Notes for `tasks`

- Order: migration + `Record` schema + `Publication` changesets → `Templates.identify/1` →
  `Moderation` withdraw/restore/read_reports/list_records with ExUnit (US1, US3) → `TeamAuth`
  callback + controller + JSON + routes with controller tests (US1, US3, US4) → publish-block
  changes in `Publications` + `PublishPlanLive` (US2) → Plan/My plans UI + strings (US2) → account
  deletion hook → Playwright → docs (`06-screens.md`, strings files, `docs/operations/team-moderation.md`).
- The `/plan/:id` and `/plans` registry rows (`06-screens.md` §2) and their conformance-audit
  entries (`e2e/support/conformance.ts`, both themes, 1440/320) get a task extending them to the
  team-withdrawn states.
- Concurrency tests use two processes with `Ecto.Adapters.SQL.Sandbox.allow/3` and
  `Process.monitor/1`, never `Process.sleep/1`.
- The migration's triggers must be dropped in `down` before the table.
- The 1440-point comparison of the Plan and My plans team-withdrawn states and a production run of
  the withdraw/restore recipe go under `### Pre-merge manual verification`.

## Complexity Tracking

No constitution violation; nothing to justify. Recorded design choices a reviewer could question:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Database triggers for record immutability | FR-008 "never changed or removed by any operation"; the only permitted change (reason cleared on account deletion, FR-021) is narrow | Application-only discipline can be broken silently by a future `update_all`/`delete_all` |
| `team_prior_status` column | Restore must return to `withdrawn_by_author` when the author had withdrawn first (spec clarify, FR-006) | Inferring the prior state from records couples publication state to an audit log and breaks if records are filtered |
| `on_refused` option on the shared `TeamAuth` plug | Moderation must record refused attempts while 009 routes must not (spec clarify) | Recording in every team route changes the 009 contract; a duplicate plug duplicates bearer parsing |
| Refused attempts recorded without throttling | Spec requires one record per attempt (FR-004, SC-004) | Throttling would drop required records; the volume risk is negligible at the target scale (R-13) |
| Malformed JSON not recorded | Parsing happens in the endpoint before routing and auth for every route | A custom parser error path would affect every JSON route of the app for one feature (R-12) |

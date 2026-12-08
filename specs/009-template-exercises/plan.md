# Implementation Plan: Team Template Exercises

**Branch**: `feature/009-template-exercises` (feature id `009-template-exercises`) | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/009-template-exercises/spec.md`

## Summary

Give every signed-in user a ready-to-use library of team-authored **template exercises** that they
can view read-only, place in plan blocks, practice, log clean tempos on, and **Customize** into
their own exercise — and give authorized team members an operation outside the product's screens to
load and update templates with a permanent record of who changed what.

**Storage (R-01, R-02)**: a template is a row of the existing `exercises` table with
`user_id IS NULL` and a unique, immutable `team_key`; a check constraint makes owner and team key
mutually exclusive. Per-language text (`pt`, `en`) lives in a new `exercise_template_texts` table;
the row's `name`/`name_key`/`instructions` hold the Portuguese **display copy** and a `listed` flag
is true only while Portuguese text exists. Because plan blocks and tempo entries already reference
`exercises(id)` and join name/category/instructions at read time, "a block references the template"
and "a tempo entry is linked to the template" need no schema change, and team updates reach blocks
and the tempo log automatically while block-owned values stay put.

**User side (R-07 – R-10)**: `Exercises` gains scope-based read functions (`list_library/2`,
`library_counts/1`, `get_library_item/2`, `get_visible_template/2`, `usable_exercise_ids/2`). The
Exercises list and the Plan library show own exercises and visible templates in one 003-ordered
stream with text badges "template"/"your exercise", count "N of M" with M = own + templates, and
an invitation instead of the empty state when the user has no own exercises. `/exercises/:id`
renders a read-only template view for templates, and a single guard clause refuses every mutating
LiveView event in that mode. Customize is `/exercises/new?template=<id>`, a pre-filled new-exercise
editor that saves through the unchanged `create_exercise/2`. `update_exercise/4` and
`delete_exercise/2` return `{:error, :template}` for templates. `Plans` add-block and `Practice`
tempo-log linking accept visible templates.

**Team side (R-03 – R-06, Q-1 resolved)**: a token-authenticated JSON API under `/team` on the
same endpoint — `PUT /team/templates` (one or more templates, validated in full before a single
transaction, all or nothing, each key reported `loaded`/`updated`/`unchanged`, full replacement of
languages) and `GET /team/templates/changes?key=` (read-only record). Each team member has a
personal identity (`team_identities`: label, SHA-256 token hash, expiry, revocation) granted and
revoked by release `eval`/Mix tasks — never a user account, never a session. Every load/update
inserts a row in an append-only `template_changes` table (trigger refuses UPDATE/DELETE). A
`mix templates.push` task (Req) sends the starter file `priv/content/templates.json` (five Portuguese
templates including "Cromático 1-2-3-4") (R-11).

**Headless assumptions** (no human to ask; each records the rejected alternative):
- *Q-1 tool form*: authenticated HTTP API on the product endpoint, not a release console command,
  admin screens or a separate service (R-03).
- *Expired identity*: identities carry an expiry (default 180 days, max 365) so the spec's
  "expired" refusal case is concrete; rejected: non-expiring tokens (R-04).
- *Template that loses its Portuguese text through an update*: hidden from every user path, but
  existing plan blocks keep rendering its last Portuguese values; rejected: deleting blocks or
  falling back to English (R-02).
- *Tempo log on a hidden template*: stored unlinked under the sender (same as 008 for unknown
  exercises), because FR-022 grants linking only to visible templates.
- *Unknown/hidden `template` id on Customize*: not-found handling, consistent with the read-only
  address rule; rejected: silently opening a blank editor.
- *Batch size*: 1–200 templates per request and a 1 MB body; rejected: unbounded batches.
- *Team API messages*: stable English codes/messages for the team, not catalog strings — the API
  is not a product screen (FR-020 covers the library UI elements, which all use the catalog).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild into `app.js`; Node 24.23.0 — all pinned in `mise.toml` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (streams, `push_patch`), Ecto SQL ~> 3.13 + Postgrex (partial indexes, `FOR UPDATE`, triggers via `execute/2`), Gettext ~> 1.0, Jason, Req ~> 0.5 (push task), Oban ~> 2.20 (no new job). Erlang `:crypto` for tokens and SHA-256. No new Hex or npm packages (R-15).

**Storage**: PostgreSQL 18 (compose service `db`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns once it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). One migration `add_template_exercises`: alters `exercises` (nullable `user_id`, `team_key`, `listed`, constraints, indexes) and creates `exercise_template_texts`, `team_identities`, `template_changes` ([data-model.md](./data-model.md)). Repository file `priv/content/templates.json` (starter content).

**Testing**: ExUnit (DataCase, ConnCase for `/team`, LiveViewTest with element ids from [ui-library.md](./contracts/ui-library.md), CaptureLog) against compose `db`; Vitest only if `assets/js/plan/library.ts` or `plan/board.ts` must render the origin badge client-side; Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` against the `MIX_ENV=e2e` build, with a test-only route to mint team tokens. Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–008 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 px. Team API callers: `curl` or `mix templates.push` over HTTPS.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root, client TypeScript in `assets/js/`, browser tests in `e2e/`.

**Performance Goals**: Library list, search and count with 500 own exercises + 100 templates within the same limits 003 set without templates (SC-007) — one query each, partial index on listed templates (R-13); team batch of 200 templates applied in one transaction well under 5 s; no new round trip on the practice path.

**Constraints**: Server is the source of truth for templates (Principle II); owner checks on every user call, templates read-only to users through every path including hand-built LiveView events (FR-007); team tokens never accepted outside `/team` and sessions never accepted on `/team` (FR-013); all-or-nothing batches and append-only records (FR-014/FR-015); template text rendered as escaped plain text and never logged (FR-019); every new UI string from the PT/EN catalog (FR-020); only Portuguese shown (FR-003).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent); tens to low hundreds of templates; a handful of team identities. This feature: 1 migration, 3 new schemas + 1 embedded schema, new `Templates` context, `Exercises`/`Plans`/`Practice`/`Release` deltas, 1 controller + 1 auth plug, 4 Mix tasks, `ExercisesLive`/`ExerciseEditorLive`/`PlanLive` + `ExerciseComponents`/`PlanComponents` changes, ~13 catalog keys per locale, 1 starter content file, 2 test-only routes.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations.

- [x] **I. Practice never stalls** — A template block runs through the unchanged 006–008 session engine and offline outbox; a resent tempo log for a template is accepted and linked (R-14), and no new failure path enters the session.
- [x] **II. Durable data on the server, timing on the device** — Templates, identities and records live in PostgreSQL; every user function takes `%Scope{}`, writes stay owner-only, templates are read-only to users (`{:error, :template}`, R-07/R-09); no timing or audio moves to the server.
- [x] **III. Timing and audio accuracy** — N/A: the feature adds no timer, metronome, tuner, recorder or clip behavior; template blocks use the existing 008 metronome unchanged, so no new limit needs measurement.
- [x] **IV. Privacy and untrusted content** — Template text is escaped plain text (no links, `pre-line` only), never logged or echoed in team errors (R-12); change records and team responses contain no user data; tempo entries on templates remain visible only to their owner.
- [x] **V. Accessible and bilingual by construction** — Origin is a text badge, not color; read-only view, Customize, invitation and refusal message are keyboard-operable links/headings with accessible names, ≥ 44 px targets and catalog strings in PT and EN, verified by axe/keyboard/320–1920 px Playwright and the catalog coverage test ([ui-library.md](./contracts/ui-library.md)).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — The spec stays technology-free; Q-1 is decided here (R-03); templates reuse the `exercises` table instead of a parallel model, the team tool runs on the same endpoint, no new service or dependency (R-01, R-15).
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline; spec, plan and the coming `tasks.md` are the audit trail; every rule here is verifiable from the artifacts and tests listed in [quickstart.md](./quickstart.md).
- [x] **Technology Stack** — Elixir + Phoenix contexts (`Exercises`, `Plans`, `Practice`, new `Templates`), PostgreSQL, LiveView for the Exercises/Plan screens, Gettext PT/EN; practice engine, Web Audio, IndexedDB outbox untouched; Oban not needed (synchronous team calls); no deviation, no amendment required.
- [x] **Repository language** — All artifacts of this feature are written in en-US; Portuguese appears only as catalog values and starter content data.
- [x] **Quality gates: automated tests** — Server domain logic (`Templates`, `Exercises`, `Plans`, `Practice` deltas) gets ExUnit tests including every acceptance scenario; the practice engine is unchanged, so its existing client suites continue to cover it.
- [x] **Quality gates: PR review of accessibility and data exposure** — New screens/states (read-only view, invitation, badges) and the new `/team` interface are listed in the contracts for reviewer checks.
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL via `compose.yaml`, Playwright 1.65.2 already declared.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` untouched by this feature.

## Project Structure

### Documentation (this feature)

```text
specs/009-template-exercises/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 – R-15
├── data-model.md        # Phase 1: exercises delta, template texts, team identities, change records
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── team-api.md      # /team HTTP API, identity administration, push task, starter file
│   ├── contexts-delta.md# Exercises / Templates / Plans / Practice / Release functions
│   └── ui-library.md    # list, read-only view, Customize, Plan library, catalog keys
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual/
├── exercises.ex                         # + list_library, library_counts, get_library_item, get_visible_template,
│                                        #   usable_exercise_ids; update/delete → {:error, :template}
├── exercises/exercise.ex                # + team_key, listed, has_many texts, origin/1, template_changeset/2
├── templates.ex                         # NEW context: apply_batch, list_changes, authenticate, grant/list/revoke
├── templates/input.ex                   # NEW embedded schema: team input validation (data-model § 6)
├── templates/template_text.ex           # NEW schema: exercise_template_texts
├── templates/team_identity.ex           # NEW schema: team_identities
├── templates/template_change.ex         # NEW schema: template_changes
├── plans.ex                             # fetch_exercise accepts visible templates; block view + origin
├── practice.ex                          # tempo_logged links via usable_exercise_ids
└── release.ex                           # + grant/list/revoke_team_identity

lib/guitar_ritual_web/
├── router.ex                            # + :team_api pipeline, /team routes (log: false), 2 test routes
├── plugs/team_auth.ex                   # NEW: Bearer token → conn.assigns.team_identity or 401
├── controllers/team_template_controller.ex   # NEW: update (PUT), changes (GET)
├── controllers/team_template_json.ex         # NEW: response rendering
├── controllers/test_support_controller.ex    # + mint team identity, apply starter content (test only)
├── components/exercise_components.ex    # + origin_badge, template_view, invitation
├── components/plan_components.ex        # origin badge in library items and blocks
└── live/
    ├── exercises_live.ex                # list_library, counts, invitation
    ├── exercise_editor_live.ex          # template mode (read-only + event guard), ?template= prefill
    └── plan_live.ex                     # list_library, counts, invitation

lib/mix/tasks/                           # NEW directory
├── templates.push.ex                    # Req client for PUT /team/templates
├── team.identity.grant.ex
├── team.identity.list.ex
└── team.identity.revoke.ex

priv/
├── content/templates.json               # NEW starter content (R-11)
├── gettext/{default.pot,en,pt_BR}/…     # new catalog keys
└── repo/migrations/<ts>_add_template_exercises.exs

assets/js/plan/library.ts, board.ts      # only if blocks/library items are rendered client-side (badge text from data attributes)

test/guitar_ritual/
├── templates_test.exs, templates/{identities,changes,starter_content}_test.exs   # NEW
├── exercises_test.exs, exercises_performance_test.exs, plans_test.exs,
│   practice/tempo_entries_test.exs                                              # extended
test/guitar_ritual_web/
├── controllers/team_template_controller_test.exs, templates_logging_test.exs     # NEW
└── live/{exercises_live,exercise_editor_live,plan_live}_test.exs               # extended
test/support/templates_fixtures.ex                                                # NEW

e2e/
├── support/templates.ts                 # NEW: mint token, push templates via API
└── tests/templates-{library,readonly,customize,plan,update,a11y}.spec.ts        # NEW
```

**Structure Decision**: Single Phoenix project at the repository root, as in 001–008. Server code
goes in the existing `lib/guitar_ritual/` (contexts) and `lib/guitar_ritual_web/` (router, plugs,
controllers, components, live) directories; the new `Templates` context sits beside `exercises/`,
`plans/` and `practice/`; Mix tasks go in a new `lib/mix/tasks/` directory; data in `priv/repo/migrations/`,
`priv/gettext/` and a new `priv/content/`; tests in the existing `test/guitar_ritual/`,
`test/guitar_ritual_web/`, `test/support/` and `e2e/tests/` + `e2e/support/`. Client changes, if
any, are limited to `assets/js/plan/`.

## Phase 0 — Research (complete)

[research.md](./research.md) resolves every open point: storage model (R-01), visibility and the
hidden-after-update case (R-02), team tool form Q-1 (R-03), identities (R-04), append-only records
(R-05), batch semantics (R-06), read-only address (R-07), Customize (R-08), context boundaries
(R-09), library UI (R-10), starter content (R-11), logging (R-12), performance (R-13), offline
(R-14), dependencies (R-15). No open clarification remains.

## Phase 1 — Design (complete)

- [data-model.md](./data-model.md) — `exercises` delta, `exercise_template_texts`,
  `team_identities`, `template_changes`, visibility state, validation table.
- [contracts/team-api.md](./contracts/team-api.md) — `/team` HTTP contract, identity
  administration, push task, starter file.
- [contracts/contexts-delta.md](./contracts/contexts-delta.md) — context function contracts.
- [contracts/ui-library.md](./contracts/ui-library.md) — screens, DOM ids, catalog keys.
- [quickstart.md](./quickstart.md) — validation guide and spec-to-test map.

Post-design Constitution Check: re-run against the artifacts above — all gates still pass.

## Implementation order (input for `/speckit-tasks`)

1. Migration + schemas + `Templates.Input` + `apply_batch/2` + identities + records (US4 core, unblocks everything).
2. `Exercises` library reads and template refusals; starter content file and its test.
3. `ExercisesLive` badges/count/invitation (US1); `ExerciseEditorLive` template mode (US2 view/guards) and Customize (US3).
4. `Plans` add-block + `PlanLive` library; `Practice` tempo linking (US2 plan/practice).
5. `/team` plug, controller, routes, Mix tasks, Release functions (US4 interface); update propagation tests (US5).
6. Catalog keys PT/EN, logging test, performance test, Playwright specs, `scripts/check.sh`, `mix precommit`.

## Complexity Tracking

No constitution violation requires justification. Recorded design trade-offs and headless
assumptions:

| Decision / assumption | Why needed | Simpler or alternative option rejected because |
|---|---|---|
| `exercises.user_id` becomes nullable (templates share the table) | Blocks and tempo entries already reference `exercises(id)`; one list query and no join rewrites (R-01) | Separate `templates` table needs XOR foreign keys on two tables and a `UNION` library query — more code everywhere |
| Display copy columns duplicated from `pt` text | Keeps 003 order/search/index and all existing joins unchanged | Joining `exercise_template_texts` in every list/plan/session query; computing language at read time |
| Append-only trigger on `template_changes` | FR-015 "never changed or removed" enforced below the application | Code-only convention (a future bug could alter records) |
| Q-1: HTTP API with personal bearer tokens | Per-person identity, revocation, testable refusals (R-03/R-04) | Release console (shell access, self-declared identity); admin screens (forbidden by FR-012); separate service (Principle VI) |
| Token expiry (default 180 days) | Gives the spec's "expired" case meaning | Non-expiring tokens |
| Hidden-after-update template keeps last `pt` text for existing blocks | Never shows English, never breaks a plan (R-02) | Delete blocks (user data loss); fall back to English (forbidden this wave) |
| Team API messages in English, not catalog | API is not a product screen; codes are stable for scripts | Localized API messages (no PT/EN negotiation need for a 3-person team tool) |

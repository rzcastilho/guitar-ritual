# Implementation Plan: Publish a Plan to the Gallery

**Branch**: `feature/037-publish-plan` | **Date**: 2026-12-12 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/037-publish-plan/spec.md` (backlog
`specs/autonomous/breakdown/006-community-gallery/001-publish-plan.md`)

## Summary

A plan owner opens "Publish to gallery" from the Plan screen, fills title, description, level and
topics, sees a preview of exactly what becomes public, and confirms. Confirmation stores a
self-contained snapshot (one JSONB document plus indexed card columns) in a new `publications`
table, written by a new `Fretmonk.Publications` context under the existing idempotency ledger
(action `"publish"`, shared request-id semantics, 5 per rolling 24 h counted on committed ledger
rows). A digest of the previewed snapshot is re-checked inside the locked transaction, so a plan
edited after the preview is refused and re-previewed. The read-only `Fretmonk.Gallery` merges
publications into the existing list with a `UNION ALL` (same full-text search, level and topic
filters, plus a `source` filter kept in the address), and the existing detail and exercise views
render publications at `/gallery/publications/:id`. Copying uses the existing copy rules via a new
`Plans.copy_publication/4`, recording origin `community` with the publication title and the
author's display name at copy time. Account deletion erases the author's publications in its
existing all-or-nothing transaction. All publication text is rendered through escaped HEEx
interpolation only; media addresses are re-validated with the exercise editor's rules.

Assumptions taken where the spec leaves a choice (rejected alternatives in research.md):

- The publish flow is its own page `/plan/:id/publish` (form → preview → confirm) rather than the
  panel below "My plans" drawn in 03 §24, because the spec puts the entry on the Plan screen and
  requires a full preview. Recorded as a deviation in `06-screens.md` (R-16).
- Publication addresses use `/gallery/publications/:id` instead of reusing `/gallery/plans/:key`,
  because a UUID is also a valid team key (R-10).
- Copying a publication shares the existing copy rate limit (ledger action `"copy"`) (R-11).
- Data export (035) is not extended to list publications in this feature (R-19).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5 (pinned in `mise.toml`); TypeScript only
where existing hooks are touched (no new hook); Node 24.23 (`mise.toml`) for asset build and
Playwright.

**Primary Dependencies**: Phoenix 1.8.17 + Phoenix LiveView 1.2.16 (CRUD screens; versions from
`mix.lock`), Ecto/Postgrex,
Gettext (PT/EN catalogs), existing Oban (not used by this feature; publishing is synchronous).
No new dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, `localhost:5432`,
`pg_isready` healthcheck, `docker compose up --wait db`); `psql`/`pg_dump`/`pg_restore` through
`docker compose exec db`. New table `publications` (JSONB snapshot, generated `tsvector`, GIN
indexes); widened check constraints on `plans`, `exercises`, `plan_changes` (data-model.md).

**Testing**: ExUnit (`Fretmonk.DataCase`, `FretmonkWeb.ConnCase`, `Phoenix.LiveViewTest`,
`LazyHTML`) for contexts and LiveViews; Playwright 1.65.2 (`e2e/`, `@playwright/test` pinned to
`1.65.2`) for journeys, XSS, layout at 320/1440, screen registry and runtime conformance audit;
`mix precommit` as the final gate.

**Target Platform**: One Linux application node + managed PostgreSQL; evergreen browsers 320–1920
points wide.

**Project Type**: Phoenix web application (single Mix project: `lib/`, `assets/`, `priv/`,
`test/`, `e2e/`).

**Performance Goals**: publication findable by another user within 5 s of confirmation (SC-003:
synchronous commit, no queue); gallery list and search stay within the budget of
`e2e/tests/gallery-performance.spec.ts`; publish flow completable in under 2 minutes (SC-001).

**Constraints**: snapshot independent of live rows (DR-4); never includes notes, tempo history,
sessions, recordings, email (Principle IV); all user text escaped; audio `https` only; at most 5
publications per user per rolling 24 h; one live publication per plan; idempotent per request id;
all strings from the catalog in PT and EN.

**Scale/Scope**: ≤ 1,000 users, ≤ 100 concurrent (constitution target); ≤ 5 publications per user
per day; snapshot bounded by 7 days × 30 blocks. 1 new screen, 3 changed screens, 3 new routes,
1 migration.

All Technical Context items are resolved; research.md R-01 … R-19 records each decision.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.5.0. Result before Phase 0: **PASS**. Result after Phase 1: **PASS** (no change).

- [x] **I. Practice never stalls** — N/A: the feature touches no practice-session code, offline
  queue or session facts; the practice engine and `/practice` are unchanged.
- [x] **II. Durable data on the server; owner checks** — publications live only in PostgreSQL; every
  `Publications` function scopes by `scope.user.id` and a foreign plan id is `:not_found` with
  nothing written (FR-017); other users' content is reachable only through gallery publications,
  exactly what the principle allows.
- [x] **III. Timing and audio accuracy** — N/A: no metronome, timer, tuner, clip or recorder code is
  changed; video and audio are only listed as links in read-only views.
- [x] **IV. Privacy and untrusted content** — snapshot built from an allow-list select that never
  reads `notes`, tempo entries, sessions or `email` (R-04, tested for SC-002); recordings never
  leave the device and are not referenced; author shown by display name only; all text via
  escaped HEEx, no `raw/1` (R-14, XSS test for SC-004); audio re-validated as `https` and video as
  YouTube at snapshot time (R-05); no metric carries content (R-19). Reporter identity: N/A here
  (reporting is 006/003).
- [x] **V. Accessible and bilingual** — every control has a label (`<.input>`, fieldsets with
  legends for chip groups), the disabled publish action is explained via `aria-describedby`,
  "Yours" and "Published" are text tags, refusals use `role="alert"`/`role="status"`; layout
  checked at 320 and 1440 with 44-point targets by Playwright; all new strings are gettext keys
  with PT and EN, plurals via `ngettext` (R-17); author text is never localized (FR-019).
- [x] **VI. Agnostic specs; simplest solution** — technical choices live here and in research.md;
  one table with a JSONB document and a `UNION ALL` read are the simplest fit for one node and
  ≤ 1,000 users; no queue, cache or search engine added.
- [x] **VII. Autonomous development** — the plan, contracts and quickstart are self-sufficient for
  `tasks`/`implement`; manual-only checks (1440 picture comparison) are routed to "Pre-merge manual
  verification", not to tasks.
- [x] **VIII. Design system conformance** — screens and sources named in the table below; only
  `--fm-*` tokens and documented components (segmented control, toggle chips, outline tag, wells,
  back link, page header); one accent fill per page ("Practice today" on Plan, "Publish to the
  gallery" on the preview, "Copy to my account" on the detail); new route row and deviations
  recorded in `06-screens.md`; registry and conformance-audit tasks per route; durations through
  the existing formatters (`FretmonkWeb.Duration` via `GalleryComponents.load/2`); "Yours" tag and
  the publish chips reuse existing component variants (no new variant).
- [x] **Technology Stack** — Elixir + Phoenix contexts, LiveView for Plan/Gallery screens,
  PostgreSQL native full-text search (`tsvector`/`to_tsquery('simple')`), Gettext PT/EN, Google
  identity unchanged; no deviation.
- [x] **Repository language** — all artifacts in en-US; PT strings only in `priv/gettext/pt_BR`.
- [x] **Workflow gates** — tooling already declared in `.autonomous.toml`/`mise.toml`/`compose.yaml`
  (Playwright 1.65.2, PostgreSQL 18); server domain logic covered by ExUnit; wave 006 public
  release stays gated on 006/003 and 006/004 (no feature flag, per spec).

### Screens touched (Principle VIII, workflow rule)

| Screen | Route | Picture | Builds from |
|---|---|---|---|
| Plan (changed) | `/plan/:id` | `docs/system-design/screens/plan.png` | 03 §1–4; 02 §1.1 (secondary button), §6.5 (text link), §11 (tag), §8 (notice) |
| Publish plan (new) | `/plan/:id/publish` | none — composition recorded in `06-screens.md` §8, derived from `Planos.dc.html` publish panel and `published-plan.png` | 03 §24 (publish panel), §21 and §1 (read-only week, exercises), §15 (read-only material rows); 02 §2.1 (toggle chips), §3 (text field), §5 (card and well), §6.4 (back link), §7 (page header), §8 (notices); 04 §5.3 (durations) |
| Gallery (changed) | `/gallery` | `docs/system-design/screens/gallery.png` | 03 §20; 02 §2.3 (segmented control), §2.1 (toggle chips), §11 (tag) |
| Published plan (changed) | `/gallery/publications/:id` (new route, same screen) | `docs/system-design/screens/published-plan.png` | 03 §21; 02 §1.1, §6.4, §11 |
| Gallery exercise (changed) | `/gallery/publications/:id/exercises/:ref` (new route, same screen) | none — existing composition in `06-screens.md` §8 | 03 §21, §15; 06 §8 "Material of templates" |

`06-screens.md` updates: new "Publish plan" row; Gallery deviations (source control built with a
third "All" option; "Publicar um plano" header button still not built — entry is on the Plan
screen); Published plan deviations ("by [author]" and "Yours" built; "Denunciar" still not built);
new routes added to the existing rows.

## Project Structure

### Documentation (this feature)

```text
specs/037-publish-plan/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-19
├── data-model.md        # Phase 1: publications table, snapshot document, widened constraints
├── quickstart.md        # Phase 1: run and validation guide
├── contracts/
│   ├── contexts.md      # Publications, Gallery, Plans, Accounts function contracts
│   └── ui.md            # routes, screens, DOM ids, events
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── publications.ex                      # NEW context: publish_state, change_form, preview, publish, erase_for_user!
├── publications/
│   ├── publication.ex                   # NEW schema (publications)
│   ├── publish_form.ex                  # NEW embedded schema for the form
│   └── snapshot.ex                      # NEW pure builder, digest, detail read model
├── gallery.ex                           # CHANGED: source filter, UNION list/count, get_publication*, fetch_publication_for_copy
├── plans.ex                             # CHANGED: copy_publication/4, community origin; ledger calls via Plans.Ledger
├── plans/
│   ├── ledger.ex                        # NEW: with_request/record_request extracted from plans.ex
│   └── plan.ex                          # CHANGED: origin :community, copy_changeset kind
├── exercises/exercise.ex                # unchanged schema; constraint widened by migration
└── accounts.ex                          # CHANGED: delete_own_account erases publications

lib/fretmonk_web/
├── router.ex                            # CHANGED: /plan/:id/publish (:plan), /gallery/publications/... (:frame)
├── live/publish_plan_live.ex            # NEW
├── live/plan_live.ex                    # CHANGED: publish_state, block_count refresh after change
├── live/gallery_live.ex                 # CHANGED: source filter, community card paths
├── live/gallery_plan_live.ex            # CHANGED: :publication and :publication_exercise actions, copy dispatch
├── components/plan_components.ex        # CHANGED: publish action / published mark, community origin author
├── components/gallery_components.ex     # CHANGED: source segmented control, author/"Yours" on card and header
└── components/publish_components.ex     # NEW: form step, consent wells, preview

priv/repo/migrations/<ts>_create_publications.exs   # NEW (mix ecto.gen.migration create_publications)
priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}   # CHANGED
assets/css/                              # CHANGED only if a layout rule is needed, tokens only
docs/system-design/06-screens.md         # CHANGED: registry row and deviations

test/fretmonk/publications_test.exs, test/fretmonk/publications/snapshot_test.exs   # NEW
test/fretmonk/{gallery_test.exs,plans_test.exs,accounts_test.exs}                  # CHANGED
test/fretmonk_web/live/publish_plan_live_test.exs                                  # NEW
test/fretmonk_web/live/{plan_live_test.exs,gallery_live_test.exs,gallery_plan_live_test.exs}   # CHANGED
e2e/tests/publish-*.spec.ts, e2e/tests/gallery-community-*.spec.ts                 # NEW
e2e/support/{screens.ts,conformance.ts,gallery.ts,plans.ts}                        # CHANGED
```

**Structure Decision**: single Phoenix project, as in every prior feature. Domain code goes in
`lib/fretmonk/` (new `publications/` context directory beside the existing `gallery/` and
`plans/`), web code in `lib/fretmonk_web/live/` and `lib/fretmonk_web/components/`, migration in
`priv/repo/migrations/`, catalogs in `priv/gettext/`, server tests in `test/fretmonk/` and
`test/fretmonk_web/`, browser tests in `e2e/tests/` with helpers in `e2e/support/`, design
records in `docs/system-design/`. All of these directories exist today.

## Phase 0 and Phase 1 outputs

- [research.md](research.md) — R-01 context boundary; R-02/R-03 snapshot storage and digest;
  R-04 privacy allow-list; R-05 media re-validation; R-06 ledger, idempotency and rate limit;
  R-07 one live publication; R-08/R-09 union list and source filter; R-10 detail routes; R-11 copy;
  R-12 account deletion; R-13 author and "Yours"; R-14 plain text; R-15/R-16 Plan entry and
  publish page; R-17 strings; R-18 tests; R-19 export and metrics out of scope.
- [data-model.md](data-model.md), [contracts/contexts.md](contracts/contexts.md),
  [contracts/ui.md](contracts/ui.md), [quickstart.md](quickstart.md).

### Notes for `tasks`

- Every new or changed route gets a task adding it to the screen registry
  (`e2e/support/screens.ts`, `06-screens.md` §2) and to the runtime conformance audit.
- The 1440-point comparison with `gallery.png`, `published-plan.png` and `plan.png`, and the
  check of the composed "Publish plan" page, go under `### Pre-merge manual verification`.
- Extracting `Plans.Ledger` is a pure refactor: run the existing `plans_test.exs` and copy e2e
  specs before adding the `"publish"` action.

## Complexity Tracking

No constitution violation; nothing to justify. Recorded design choices that a reviewer could
question:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Snapshot as one JSONB document | DR-4 independence from live rows and from `exercises` FKs; written once, read whole | Four relational snapshot tables add inserts and FKs for content never queried by column |
| `UNION ALL` of team plans and publications in the list | One list, newest first, shared filters and search (FR-007/FR-008) while `Gallery` stays read-only for users | Copying publications into `gallery_plans` would mix user writes into the team-owned table |
| Extracting `Plans.Ledger` | Publishing needs the same request-id idempotency and the user-row lock as plan actions | A second ledger table duplicates the mechanism and its pruning |

# Implementation Plan: Ready-made Plans Gallery

**Branch**: `feature/011-ready-made-plans-gallery` (feature id `011-ready-made-plans-gallery`; backlog item `002-ready-made-plans/002-ready-made-plans-gallery`) | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/011-ready-made-plans-gallery/spec.md`

## Summary

Give signed-in users a **Gallery** destination listing the team's ready-made weekly plans: search
as they type, filter by level and topic, read a plan's full week and each block's exercise
read-only. A user with no plan is offered "Pick a ready-made plan" next to "Create empty plan".
The team loads and updates plans through the **same** audited operation used for template
exercises (009). Copying a plan into an account is the next feature and is not offered here.

**Data (R-01, R-02, R-06, R-07)**: new `Gallery` context with `gallery_plans` (team key, level,
topics array, `listed` flag, Portuguese display copy, `search_text` + generated `tsvector`, stored
`study_days`/`weekly_minutes`, `content_digest`, `published_at`), `gallery_plan_texts` (`pt`/`en`),
`gallery_plan_blocks` (day, position 1–30, duration, tempos, tools ⊆ metronome; FK to template
`exercises` rows, `RESTRICT`) and the append-only `gallery_plan_changes`. No existing table changes,
so a load or update structurally cannot touch users' plans, blocks, exercises or active plan.

**Team operation (R-03, R-04, R-08)**: new `PUT /team/content` with `{"templates": [...], "plans":
[...]}` on the existing `:team_api` pipeline (Bearer identities, 401 for sessions/missing/revoked).
`TeamContent` validates templates (009 rules) and then plans against the template keys visible
after the request, reporting every problem by section, key and field; then one transaction applies
templates first and plans second (all or nothing), reports `loaded`/`updated`/`unchanged` per key
and writes one `load`/`update` record per change. `PUT /team/templates` keeps its 009 contract.
`GET /team/plans/changes?key=` reads records. `mix content.push` sends `priv/content/plans.json`
(6 starter plans, 2 per level, 5 topics, `pt`+`en`, only shipped templates).

**User side (R-09 – R-14)**: `GalleryLive` (`/gallery?q&level&topic`) streams cards 20 at a time
with "Show more", a polite live count, no-results with "Clear filters" and a distinct no-plans-yet
state. Search is PostgreSQL full-text (`'simple'` config over accent-free text, every typed word as
a `word:*` prefix term, one bound parameter), debounced 300 ms, kept in the address with the
filters. `GalleryPlanLive` shows `/gallery/plans/:key` (week Monday–Sunday, rest days, per-day and
weekly totals in the 005 format, days with study) and `/gallery/plans/:key/exercises/:template_key`
(read-only template content, "Instructions only", "Back to plan", no Customize). Unknown, unlisted
or unreferenced addresses show "no longer available" with a path back. The context has no user
write function, and unknown LiveView events are ignored (FR-011).

**Headless assumptions** (no human to ask; each records the rejected alternative):
- *Separate gallery tables* rather than team rows in `plans` (as 009 did for exercises): plans carry
  per-user invariants (active, limit, ledger, practice links) that would all need exclusions (R-01).
- *New combined endpoint `PUT /team/content`*, old `PUT /team/templates` preserved: rejected
  stuffing `plans` into `/team/templates` (misleading path, response cannot separate namespaces)
  and a separate `/team/plans` (cannot reference a template loaded in the same request atomically)
  (R-03).
- *Block position* is an integer 1–30 in team input (author-friendly), unique per day; gaps
  allowed; rejected the 0–29 internal range of user plans (R-08).
- *Topic/tool order is not "different data"*: topics and tools are sets, canonicalized before the
  digest; rejected order-sensitive comparison (R-06).
- *A plan that loses its `pt` text on update becomes unlisted immediately*; a referenced template
  that loses `pt` keeps its last Portuguese copy inside plans and does not hide the plan (R-02,
  R-05).
- *Exercise view addressed by template key*, not block id, because block rows are replaced on every
  update (R-11).
- *Search accent folding in Elixir* (`NameKey.normalize/1`) instead of the `unaccent` extension,
  which may need privileges a managed PostgreSQL does not grant (R-09).
- *Plans batch ≤ 100 per request* under the existing 1 MB body limit; larger content is split
  across requests (templates from earlier requests stay referenceable) (R-03).
- *Invalid `level`/`topic` in the address* fall back to "All" instead of an error page (R-11).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild into `app.js` (no new client module in this feature); Node 24.23.0 — all pinned in `mise.toml` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (streams with `reset`/`at: -1`, `handle_params`, `push_patch`, `phx-debounce`), Ecto SQL ~> 3.13 + Postgrex (generated `tsvector` column via `execute/2`, GIN indexes, text arrays, `FOR UPDATE`/`FOR SHARE`, append-only trigger), Gettext ~> 1.0 (plurals), Jason, Req ~> 0.5 (`mix content.push`), Oban ~> 2.20 (no new job: team calls are synchronous). Erlang `:crypto` for the SHA-256 content digest. No new Hex or npm package (R-18).

**Storage**: PostgreSQL 18 (compose service `db`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns once it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). One migration `create_gallery_plans` creating `gallery_plans`, `gallery_plan_texts`, `gallery_plan_blocks`, `gallery_plan_changes` ([data-model.md](./data-model.md)); no extension. Repository file `priv/content/plans.json` (starter content).

**Testing**: ExUnit against the compose `db` — DataCase (`Gallery.PlanInput`, `Gallery` reads incl. the spec's search examples, `TeamContent` all-or-nothing/records/user-data-untouched, starter file, 5,000-plan performance), ConnCase (`/team/content`, `/team/plans/changes`, 401 matrix, 009 routes unchanged), LiveViewTest by the DOM ids of [ui-gallery.md](./contracts/ui-gallery.md), CaptureLog logging test, catalog coverage test. Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` against the `MIX_ENV=e2e` build, gallery specs in a new `gallery` project after `templates`. Vitest unchanged (no client code change). Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–010 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 px. Team callers: `mix content.push` or `curl` over HTTPS.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root, client TypeScript in `assets/js/`, browser tests in `e2e/`.

**Performance Goals**: With 5,000 listed plans, first gallery render and every search/filter change visible in < 2 s (FR-021, SC-002): one page query (≤ 20 rows) + one count, served by a partial order index, a GIN `tsvector` index and a GIN `topics` index; card totals stored, no block aggregation (R-10). Server-side budget 200 ms per query in the ExUnit performance test. Team batch of 100 plans applied in one transaction well under 5 s.

**Constraints**: Server is the source of truth for gallery content (Principle II); signed-in only, signed-out sees nothing (FR-001); no user write path to gallery plans (FR-011); team operation all or nothing, identical data writes nothing, every change recorded append-only (FR-015, FR-018); loads never touch user data (FR-019); plan/template text escaped plain text, never logged (FR-020); only Portuguese plan text shown, catalog strings only (FR-013); WCAG AA, 320–1920 px (FR-024).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent); tens of plans at launch, 5,000 as a performance bound. This feature: 1 migration (4 tables), new `Gallery` context (+ `PlanInput`, `Level`, `Topic`, 4 schemas), new `TeamContent` module, `Templates` refactor (`apply_items/2`, `visible_keys/1`), 1 controller + JSON view, 3 `/team` routes, 1 Mix task, 2 LiveViews + `GalleryComponents`, `Navigation` and `PlanComponents.empty_state` deltas, `GuitarRitualWeb.Duration`, ~45 catalog keys per locale, 1 starter file, 3 test-only routes, ~6 Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.3.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations.

- [x] **I. Practice never stalls** — The practice session, engine and offline outbox are untouched; the gallery is a read-only browsing screen whose load failure shows a message with retry and whose connection loss uses the existing offline indicator (FR-023, R-11).
- [x] **II. Durable data on the server, timing and audio on the device** — Gallery plans, texts, blocks and records live in PostgreSQL; every `Gallery` read takes `%Scope{}`; users only read team content, never other users' data; no write function exists for users; no timing or audio moves to the server.
- [x] **III. Timing and audio accuracy** — N/A: the feature adds no timer, metronome, tuner, recorder or clip playback; a block's "metronome" tool is only displayed as text, so no limit needs measurement.
- [x] **IV. Privacy and untrusted content** — Plan and template text rendered as escaped plain text (`data-user-data`, no `raw`, no links), never logged (`log: false`, `q` filtered, logging test) nor echoed in team errors; records hold identity label, action, key and time only; no notes, sessions, recordings or email involved; usage measurement gets no plan content (R-16).
- [x] **V. Accessible and bilingual by construction** — Level/topics as text labels, live count region, keyboard-operable filters/cards/links with visible focus and accessible names, ≥ 44 px targets, reduced-motion respect, 320–1920 px layout; all ~45 strings from Gettext with plurals and interpolation, `pt_BR` and `en` entries so English needs only texts; verified by catalog coverage and axe/keyboard Playwright ([ui-gallery.md](./contracts/ui-gallery.md) § 7–8).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — spec.md stays technology-free; all choices are here and in research.md; four plain tables, no new service, dependency or extension; full-text search uses native PostgreSQL features as the stack requires (R-09).
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline in this worktree; spec, plan and the coming `tasks.md` are the audit trail; every rule maps to a test in [quickstart.md](./quickstart.md) § 8.
- [x] **Technology Stack** — Elixir + Phoenix contexts (`Gallery`, `TeamContent`, `Templates`), PostgreSQL with native full-text search for the gallery (stack row "gallery search"), LiveView for the Gallery screen (stack row "CRUD screens: … Gallery"), Gettext PT/EN; practice engine, Web Audio, IndexedDB untouched; Oban not needed (synchronous team calls); no deviation, no amendment.
- [x] **Repository language** — All artifacts of this feature are written in en-US; Portuguese appears only as catalog values and starter content data.
- [x] **Quality gates: automated tests** — `Gallery`, `PlanInput`, `TeamContent` and the `Templates` refactor get ExUnit tests covering every acceptance scenario; the practice engine and music-theory module are unchanged, so their client suites keep covering them; Playwright covers the user stories.
- [x] **Quality gates: Principle III demonstration before merge** — N/A: no timing or audio path is touched (see III).
- [x] **Quality gates: human-only verification outside task checkboxes** — Visual/legibility judgment of the new screens, if wanted, goes under `### Pre-merge manual verification` in `tasks.md` as plain bullets, never as checkbox tasks; everything else (axe, keyboard, widths, reduced motion, performance) is automated.
- [x] **Quality gates: PR review of accessibility and data exposure** — New screens (gallery list, plan view, exercise view, unavailable state, Plan empty-state paths) and the new `/team/content` interface are enumerated in [ui-gallery.md](./contracts/ui-gallery.md) and [team-api.md](./contracts/team-api.md) for reviewer checks.
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL 18 via `compose.yaml`, Playwright 1.65.2 already declared.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` is untouched by this feature.
- [x] **Wave rules** — The wave-006 public-gallery gate does not apply: this gallery shows only team content, with no user publications (spec scope boundary); builds on merged 009 and 010 within wave 002.

## Project Structure

### Documentation (this feature)

```text
specs/011-ready-made-plans-gallery/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 – R-18
├── data-model.md        # Phase 1: 4 tables, lifecycle, team input validation, read models
├── quickstart.md        # Phase 1: validation guide and spec-to-test map
├── contracts/
│   ├── team-api.md      # PUT /team/content, GET /team/plans/changes, mix content.push, starter file, test routes
│   ├── contexts.md      # Gallery / PlanInput / TeamContent / Templates delta / web helpers
│   └── ui-gallery.md    # routes, DOM ids, events, states, Plan empty state, catalog keys, a11y
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual/
├── gallery.ex                         # NEW context: parse_filters, list_plans, count_plans, any_plans?,
│                                      #   get_plan, get_plan_exercise, search_terms; apply_items, list_changes
├── gallery/ready_plan.ex              # NEW schema: gallery_plans
├── gallery/ready_plan_text.ex         # NEW schema: gallery_plan_texts
├── gallery/ready_block.ex             # NEW schema: gallery_plan_blocks
├── gallery/plan_change.ex             # NEW schema: gallery_plan_changes (append-only)
├── gallery/plan_input.ex              # NEW embedded schema: team plan validation (data-model § 6)
├── gallery/level.ex, gallery/topic.ex # NEW fixed vocabularies + catalog labels
├── team_content.ex                    # NEW: combined templates+plans operation, one transaction
├── templates.ex                       # apply_batch → TeamContent; + apply_items/2, visible_keys/1
└── plans.ex                           # unchanged; totals/1 reused

lib/guitar_ritual_web/
├── router.ex                          # /gallery routes in live_session :frame; PUT /team/content,
│                                      #   GET /team/plans/changes (log: false); 3 test-only routes
├── navigation.ex                      # + :gallery destination
├── duration.ex                        # NEW: format_minutes/1 ("Y min" / "X h Y min")
├── controllers/team_content_controller.ex, team_content_json.ex   # NEW
├── controllers/team_template_controller.ex                        # delegates through TeamContent (contract unchanged)
├── controllers/test_support_controller.ex                         # + starter plans, seed-many, reset plans
├── components/gallery_components.ex   # NEW: filters, card, week, exercise_view, unavailable
├── components/plan_components.ex      # empty_state: + "Pick a ready-made plan" link
└── live/
    ├── gallery_live.ex                # NEW: list, search, filters, show more
    └── gallery_plan_live.ex           # NEW: :show and :exercise

lib/mix/tasks/content.push.ex          # NEW: Req client for PUT /team/content

priv/
├── content/plans.json                 # NEW starter content (R-15)
├── gettext/{default.pot,en,pt_BR}/…   # new catalog keys
└── repo/migrations/<ts>_create_gallery_plans.exs

assets/css/app.css                     # gallery card/grid/week styles (Tailwind v4 classes + custom rules)

test/guitar_ritual/
├── gallery_test.exs                                   # NEW: reads, filters, search rule, order, hiding
├── gallery/{plan_input,starter_content,performance}_test.exs   # NEW
├── team_content_test.exs                              # NEW: all-or-nothing, records, user data untouched
└── templates_test.exs                                 # extended: apply_batch behavior unchanged
test/guitar_ritual_web/
├── controllers/team_content_controller_test.exs       # NEW
├── live/{gallery_live,gallery_plan_live}_test.exs     # NEW
├── live/plan_live_test.exs, navigation_test.exs, catalog_coverage_test.exs   # extended
└── gallery_logging_test.exs                           # NEW
test/support/gallery_fixtures.ex                       # NEW: plan input builder, load via TeamContent

e2e/
├── playwright.config.ts               # + "gallery" project after "templates"
├── support/gallery.ts                 # NEW: push plans, starter plans, seed-many
├── support/reset-templates.ts         # reset gallery plans before templates
└── tests/gallery-{browse,search,plan,entry,a11y,performance}.spec.ts   # NEW
```

**Structure Decision**: Single Phoenix project at the repository root, as in 001–010. Server code
goes in the existing `lib/guitar_ritual/` (new `gallery/` directory beside `exercises/`, `plans/`,
`templates/`) and `lib/guitar_ritual_web/` (`live/`, `components/`, `controllers/`); the Mix task in
the existing `lib/mix/tasks/`; data in `priv/repo/migrations/`, `priv/gettext/` and the existing
`priv/content/`; styles in `assets/css/app.css`; tests in the existing `test/guitar_ritual/`,
`test/guitar_ritual_web/`, `test/support/` and `e2e/tests/` + `e2e/support/`. No client TypeScript
change.

## Phase 0 — Research (complete)

[research.md](./research.md) resolves every open point: storage (R-01), visibility (R-02), team
operation form (R-03), transaction boundary (R-04), live template reference (R-05), identical-data
detection (R-06), records (R-07), plan input rules (R-08), full-text search (R-09), list query and
performance (R-10), screens (R-11), exercise view (R-12), totals formatting (R-13), empty Plan
screen (R-14), starter content (R-15), privacy/logging (R-16), test strategy and e2e isolation
(R-17), dependencies (R-18). Every open technical question is resolved.

## Phase 1 — Design (complete)

- [data-model.md](./data-model.md) — `gallery_plans`, `gallery_plan_texts`, `gallery_plan_blocks`,
  `gallery_plan_changes`, lifecycle, validation table, read models, vocabularies.
- [contracts/team-api.md](./contracts/team-api.md) — `/team/content`, `/team/plans/changes`,
  push task, starter file, test-only routes.
- [contracts/contexts.md](./contracts/contexts.md) — context function contracts.
- [contracts/ui-gallery.md](./contracts/ui-gallery.md) — screens, DOM ids, events, catalog keys,
  accessibility.
- [quickstart.md](./quickstart.md) — validation guide and spec-to-test map.

Post-design Constitution Check: re-run against the artifacts above — all gates still pass.

## Implementation order (input for `/speckit-tasks`)

1. Migration, schemas, `Level`/`Topic`, `Gallery.PlanInput` (US5 core; unblocks everything).
2. `Templates` refactor (`apply_items/2`, `visible_keys/1`) with 009 tests still green;
   `TeamContent.apply/2`; `Gallery.apply_items/2` and records; starter `plans.json` + its test.
3. `/team/content`, `/team/plans/changes`, controller/JSON, `mix content.push`, test-only routes (US5 interface).
4. `Gallery` reads (filters, full-text search, order, paging, count) + performance test.
5. `GalleryLive` (US1/US2), `GalleryPlanLive` + `GalleryComponents` + `Duration` (US3), `Navigation`.
6. Plan empty state two paths (US4).
7. Catalog keys PT/EN, CSS, logging test, Playwright project and specs, `scripts/check.sh`, `mix precommit`.

## Complexity Tracking

No constitution violation requires justification. Recorded design trade-offs and headless
assumptions:

| Decision / assumption | Why needed | Simpler or alternative option rejected because |
|---|---|---|
| Separate `gallery_*` tables instead of team rows in `plans` | Keeps per-user plan invariants and code paths untouched; FR-019 structural (R-01) | Nullable owner on `plans` needs exclusions in active/limit/ledger/practice code |
| New `PUT /team/content`, 009 route preserved | One all-or-nothing request with templates applied first (R-03) | Extending `/team/templates` (misleading, response shape); separate `/team/plans` (no atomic same-request reference) |
| Stored `study_days`/`weekly_minutes`/`search_text` | 5,000-plan budget without per-request aggregation (R-10) | `GROUP BY` over blocks on every list request |
| Content digest for "identical data" | Exact, cheap comparison of a whole week (R-06) | Field-by-field comparison of up to 210 joined blocks |
| New append-only `gallery_plan_changes` | Separate key namespace, no change to the 009 table (R-07) | Discriminator column on `template_changes` (column name and query change on an append-only table) |
| Accent folding in Elixir, `'simple'` tsvector | Word-prefix, accent-insensitive search with no extension (R-09) | `unaccent` extension (privileges on managed PG); `ILIKE` substring (wrong rule, not full-text) |
| Exercise view by template key | Block rows are replaced on update; template keys are stable (R-11) | Block-id addresses would go stale on every team update |
| Plans batch ≤ 100 | Stays under the 1 MB body limit | Raising the global parser limit for one machine route |

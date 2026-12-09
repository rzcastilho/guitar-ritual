# Implementation Plan: Copy Plan to My Account

**Branch**: `feature/012-copy-plan` (feature id `012-copy-plan`; backlog item `002-ready-made-plans/003-copy-plan`) | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/012-copy-plan/spec.md`

## Summary

A signed-in user viewing a ready-made plan in the team gallery (011) presses **Copy to my
account**. In one database transaction the system creates, in that user's account, one inactive
plan named with the plan's Portuguese title, one user exercise per distinct template the plan uses
(Portuguese name and instructions, category, default duration and tempos; marked " (from the
team)" on a name clash) and one block per gallery block pointing to those copies. Plan and
exercises record their origin (team key, title at copy time, author "team"), shown as plain text on
the Plan screen and in the exercise library. Then the user is asked "Make “…” your active plan?":
**Yes** activates it and opens Practice; **Not now** (or Esc) opens the copy on the Plan screen,
inactive.

**Technical approach** (research R-01–R-18):

- `Plans.copy_ready_plan(scope, request_id, key, again: bool)` runs inside the existing 010
  `with_request/4` ledger transaction (user-row lock, `plan_changes` row with new action `copy`,
  replay of a repeated id). Order: replay → rate limit → plan limit → availability → copy-again
  warning → write exercises, clips, plan, blocks. Every refusal rolls back; every DB error aborts.
  So the copy is all or nothing (FR-006), at most once per id (FR-015), and only committed copies
  exist in the ledger — which makes the **rate limit** a simple count of `copy` ledger rows in the
  last 60 minutes (FR-014, successes only, no new table).
- `Gallery.fetch_for_copy/1` reads the listed plan, its blocks and templates `FOR SHARE`, so a
  concurrent team update waits and a copy is never a mix of two versions; `Gallery` still has no
  user write function.
- Pure `Plans.ReadyCopy` assigns exercise names (clash rule via existing `NameKey.normalize/1`,
  grapheme-safe shortening into 100 code points, " 2", " 3" …) and renumbers gallery positions
  (1–30, gaps) to dense user positions (0–29).
- One migration `add_plan_copy_origin`: `plans.origin` gains `gallery` + `source_key`,
  `source_title`, `source_author`; `exercises` gains the same three nullable columns; ledger action
  `copy` and two indexes. Copies are rows the user owns, independent of gallery rows (FR-007).
- UI: `GalleryPlanLive` gets the button (colocated hook `.CopyRequest` generating and keeping the
  client request id in `sessionStorage` until a terminal reply), the copy-again warning and the
  active-plan question as native `<dialog>`s (`confirm_dialog/1`), and a live status/alert region.
  `PlanLive` header shows `#plan-origin`; library and editor show "From the team".

**Headless assumptions** (no human to ask; each with the rejected alternative):

- *Copy lives in `Plans`, not `Gallery`* — it creates a user plan and must share the plan limit,
  ledger and user lock; rejected a new context (duplicates private ledger code) and `Gallery`
  (breaks 011's "no user write path") (R-01).
- *Rate limit counts committed `copy` ledger rows* — exact "successes only"; rejected an in-memory
  limiter (counts attempts, lost on restart) and counting copied plans (deleting a copy would free
  allowance) (R-05).
- *Client-generated request id kept in `sessionStorage` by a colocated hook* — needed for "retry
  after a dropped connection returns the existing copy"; rejected a server assign (regenerated on
  remount) and `localStorage` (a new tab would look like a retry) (R-03).
- *Copy-again warning enforced server-side* (`again: false` returns `{:already_copied, _}`) — covers
  the other-tab race; rejected a view-only pre-check (R-11).
- *Positions renumbered densely per day* — the user editor assumes contiguous 0–29; rejected
  `position − 1` (gaps) (R-09).
- *Exercise text taken from the template row's display copy* (Portuguese, including the "last
  Portuguese copy" of 011) — rejected reading `exercise_template_texts` `pt` (missing for a template
  that lost `pt`) (R-07).
- *Duplicating a copied plan (010) yields an own plan without origin* — 010 defines duplicates as
  `origin: :own`; rejected inheriting the origin (would make a duplicate trigger the copy-again
  warning, which the spec ties to copies of the ready-made plan) (data-model § 1).
- *The clash mark is stored in the interface language at copy time* (`" (da equipe)"` in pt_BR) —
  per clarification; never re-translated (R-08).
- *Refused requests (rate limit, plan limit, warning) do not record their id* — a retry with the same
  id is re-evaluated, which is the only way a refusal can later succeed; "returns the first outcome"
  applies to completed copies (R-04).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild into `app.js` (one colocated LiveView hook); Node 24.23.0 — all pinned in `mise.toml` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (colocated hooks, `{:reply, map, socket}`, `redirect/2`), Ecto SQL ~> 3.13 + Postgrex (`FOR SHARE`, `insert_all`, check constraints, partial index), Gettext ~> 1.0 (plurals), Jason. Oban ~> 2.20 present but not used by this feature (copy is synchronous; the existing `PruneChanges` job keeps pruning the ledger). No new Hex or npm package (R-18).

**Storage**: PostgreSQL 18 (compose service `db`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns once it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). One reversible migration `add_plan_copy_origin` altering `plans`, `exercises`, `plan_changes` ([data-model.md](./data-model.md)); no new table, no extension.

**Testing**: ExUnit against the compose `db` — pure `ReadyCopy` tests; DataCase for `Plans.copy_ready_plan/4` (fidelity, clash, warning, limits, rate limit, replay, fault seams at three steps, independence via `TeamContent.apply/2`, other data untouched, concurrency, 210-block performance); LiveViewTest by the DOM ids of [ui-copy.md](./contracts/ui-copy.md); catalog coverage test extended. Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` against the `MIX_ENV=e2e` build: new `e2e/tests/gallery-copy-*.spec.ts`, which join the chained gallery projects in `e2e/playwright.config.ts` by file name. Vitest unchanged. Entry points `mix precommit` and `scripts/check.sh` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–011 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 px.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root, client TypeScript in `assets/js/` (plus colocated hooks), browser tests in `e2e/`.

**Performance Goals**: A copy of a plan with 7 × 30 blocks completes and shows the question in < 3 s (SC-008): ≤ 8 statements in one transaction (lock, ledger insert, rate count, plan count, source read ×2, owned name keys, `insert_all` exercises, plan insert, `insert_all` blocks); ExUnit performance budget 500 ms server-side. Beginner path gallery → Practice in ≤ 3 actions and < 1 min (SC-001).

**Constraints**: All or nothing (FR-006); at most once per request id (FR-015); ≤ 10 successful copies per user per 60 min (FR-014); ≤ 100 plans (FR-005); copy owned by the scope user only, gallery-only source (FR-016); no change to other user data, no sessions/tempo entries/notes (FR-017); copies independent both ways (FR-007); plain-text rendering and no logging of names/titles/instructions (FR-018, Principle IV); WCAG AA, catalog-only text, 320–1920 px (FR-019).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent). This feature: 1 migration, `Plans.copy_ready_plan/4` + `copied_from_gallery?/2` + `snapshot/2` origin, new `Plans.ReadyCopy`, `Plan.copy_changeset/3`, `Gallery.fetch_for_copy/1`, `Exercise` source fields + `from_team?/1`, 3 fault seams, 2 test-only routes; `GalleryPlanLive` + `GalleryComponents` deltas, 1 colocated hook, `PlanComponents.plan_header` and `ExerciseComponents`/library deltas; ~16 catalog keys per locale; ~4 ExUnit files, ~4 Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.3.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations.

- [x] **I. Practice never stalls** — The practice session, engine and offline outbox are untouched; copying is an online CRUD action (spec: "not queued for later", not a practice fact), and its failure message says what happened and what to do with no error codes (FR-006, R-14).
- [x] **II. Durable data on the server, timing and audio on the device** — Copied plans, exercises, blocks and the ledger live in PostgreSQL; every function takes `%Scope{}`, the owner comes only from the scope, and gallery content is reachable only through the 011 gallery read (FR-016); no timing or audio moves to the server.
- [x] **III. Timing and audio accuracy** — N/A: no timer, metronome, tuner, recorder or clip playback is added or changed; a copied block's "metronome" tool is data only.
- [x] **IV. Privacy and untrusted content** — Copies never include notes, sessions, tempo entries, recordings or email; names, titles, instructions and origin text are rendered as escaped text (`data-user-data`) and never logged (`log: false`, events carry only a request id); usage measurement gets no plan content (R-16).
- [x] **V. Accessible and bilingual by construction** — Native modal dialogs with labels, focus return and Esc; live status/alert region; ≥ 44 px targets; text origin labels (not colour); 320–1920 px; ~16 new Gettext keys in `pt_BR` and `en` with plurals and interpolation, covered by the catalog test; axe + keyboard Playwright ([ui-copy.md](./contracts/ui-copy.md) § 7–8).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — spec.md stays technology-free; decisions are here and in research.md; no new table, service, dependency or job — the 010 ledger provides idempotency and the rate-limit count (R-05).
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline in this worktree; spec, plan and the coming `tasks.md` form the audit trail; every requirement maps to an automated test in [quickstart.md](./quickstart.md) § 6.
- [x] **Technology Stack** — Elixir + Phoenix contexts (`Plans`, `Gallery`, `Exercises`), PostgreSQL, LiveView for the Gallery and Plan screens, a TypeScript colocated LiveView hook, Gettext PT/EN; Oban available but not needed (synchronous copy); no deviation, no amendment.
- [x] **Repository language** — All artifacts of this feature are written in en-US; Portuguese appears only as catalog values.
- [x] **Quality gates: automated tests** — Server domain logic (`ReadyCopy`, `copy_ready_plan/4`, `fetch_for_copy/1`) gets ExUnit tests for every acceptance scenario; the practice engine and music-theory module are unchanged so their Vitest suites keep covering them; the hook's behavior is covered by Playwright.
- [x] **Quality gates: Principle III demonstration before merge** — N/A: no timing or audio path is touched (see III).
- [x] **Quality gates: human-only verification outside task checkboxes** — The only human check (visual polish at phone width, quickstart § 7) goes under `### Pre-merge manual verification` in `tasks.md` as plain bullets; everything else is automated.
- [x] **Quality gates: PR review of accessibility and data exposure** — New UI (copy button, two dialogs, status region, Plan origin line, "From the team" label) is enumerated in [ui-copy.md](./contracts/ui-copy.md) for reviewer checks; the copy exposes only team content to its own user.
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL 18 via `compose.yaml`, Playwright 1.65.2 already declared.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` is untouched by this feature.
- [x] **Wave rules** — The wave-006 public-gallery gate does not apply (team content only, no community publications); builds on merged 009, 010 and 011 within wave 002.

## Project Structure

### Documentation (this feature)

```text
specs/012-copy-plan/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 – R-18
├── data-model.md        # Phase 1: column changes, rows created, name and position rules, lifecycle
├── quickstart.md        # Phase 1: validation guide and spec-to-test map
├── contracts/
│   ├── contexts.md      # Plans.copy_ready_plan/4, ReadyCopy, Gallery.fetch_for_copy/1, Exercises deltas, seams, test routes
│   └── ui-copy.md       # DOM ids, events, outcomes, origin line, catalog keys, accessibility
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

No HTTP/JSON contract file: the feature adds no endpoint; its external interface is the LiveView UI
(ui-copy.md) and the context functions (contexts.md).

### Source Code (repository root)

```text
lib/guitar_ritual/
├── plans.ex                           # + copy_ready_plan/4, copied_from_gallery?/2, replay "copy",
│                                      #   snapshot/2 origin; rate-limit + warning checks in with_request
├── plans/plan.ex                      # origin [:own, :gallery], source_* fields, copy_changeset/3
├── plans/ready_copy.ex                # NEW pure: assign_names/3, fit/3, positions/1, distinct_templates/1
├── gallery.ex                         # + fetch_for_copy/1 (FOR SHARE reads; still no user write)
├── exercises/exercise.ex              # source_* fields (never cast), from_team?/1
└── exercises/fault_injection.ex       # documents seams :plan_copy_exercises | :plan_copy_plan | :plan_copy_blocks

lib/guitar_ritual_web/
├── live/gallery_plan_live.ex          # copy / copy_again / cancel_copy / activate_copy / not_now events
├── components/gallery_components.ex   # week/1: copy button + .CopyRequest colocated hook, status region
├── components/plan_components.ex      # plan_header/1: #plan-origin
├── components/exercise_components.ex  # "From the team" label
├── live/plan_live.ex                  # passes snapshot origin to header
├── live/exercises_live.ex, live/exercise_editor_live.ex   # show from-team label
├── controllers/test_support_controller.ex                 # + fail_next_copy, seed_copies
└── router.ex                          # + 2 test-only routes under /__test__

priv/
├── gettext/{default.pot,en,pt_BR}/…   # new catalog keys (ui-copy.md § 7)
└── repo/migrations/<ts>_add_plan_copy_origin.exs

assets/css/app.css                     # .plan-origin, copy button/status styles (Tailwind v4 classes + custom rules)

test/guitar_ritual/
├── plans/ready_copy_test.exs          # NEW pure rule tests
├── plans/copy_ready_plan_test.exs     # NEW context tests incl. seams, limits, independence
└── plans/copy_performance_test.exs    # NEW SC-008
test/guitar_ritual_web/
├── live/gallery_plan_live_test.exs    # extended: copy flow
├── live/plan_live_test.exs, live/exercises_live_test.exs, live/exercise_editor_live_test.exs  # extended: origin labels
└── catalog_coverage_test.exs          # extended (existing location)
test/support/gallery_fixtures.ex       # + helpers to load a plan with shared/clashing templates

e2e/
├── support/gallery.ts                 # + seedCopies, failNextCopy helpers
└── tests/gallery-copy-{flow,clash,again,resilience,a11y}.spec.ts   # NEW (join the gallery project chain)
```

**Structure Decision**: Single Phoenix project at the repository root, as in 001–011. Server code
goes in the existing `lib/guitar_ritual/` (new `plans/ready_copy.ex` beside `plans/plan.ex`,
`plans/block.ex`) and `lib/guitar_ritual_web/` (`live/`, `components/`, `controllers/`); the
migration and catalogs in the existing `priv/repo/migrations/` and `priv/gettext/`; styles in
`assets/css/app.css`; the only client code is a colocated hook inside
`lib/guitar_ritual_web/components/gallery_components.ex`, bundled into `assets/js/app.ts` by the
LiveView colocated-hooks build; tests in the existing `test/guitar_ritual/plans/`,
`test/guitar_ritual_web/live/`, `test/support/`, `e2e/support/` and `e2e/tests/`.

## Phase 0 — Research (complete)

[research.md](./research.md) resolves every open point: placement (R-01), atomicity and fault
seams (R-02), client request id (R-03), ledger action and replay (R-04), rate limit (R-05),
availability and source locking (R-06), copied fields (R-07), name clash rule (R-08), positions
(R-09), origin storage and display (R-10), copy-again warning (R-11), active-plan question (R-12),
plan limit (R-13), messages (R-14), accessibility (R-15), privacy/logging (R-16), tests (R-17),
dependencies (R-18). Every open technical question is resolved.

## Phase 1 — Design (complete)

- [data-model.md](./data-model.md) — `plans`/`exercises`/`plan_changes` deltas, rows per copy,
  name and position rules, lifecycle, validation map.
- [contracts/contexts.md](./contracts/contexts.md) — context function contracts, seams, test-only
  routes.
- [contracts/ui-copy.md](./contracts/ui-copy.md) — DOM ids, events, outcomes, catalog keys,
  accessibility.
- [quickstart.md](./quickstart.md) — validation guide and spec-to-test map.

Post-design Constitution Check: re-run against the artifacts above — all gates still pass.

## Implementation order (input for `/speckit-tasks`)

1. Migration `add_plan_copy_origin`; `Plan` and `Exercise` schema fields; `Plan.copy_changeset/3`.
2. `Plans.ReadyCopy` (pure) with its tests (US3 core).
3. `Gallery.fetch_for_copy/1`; `Plans.copy_ready_plan/4` with ledger action, replay, rate limit,
   plan limit, warning, seams; `copied_from_gallery?/2`; `snapshot/2` origin; context tests
   (US1, US4, US5, US6).
4. `GalleryPlanLive` events + `GalleryComponents` button/dialogs/status + `.CopyRequest` hook
   (US1, US2, US4, US5).
5. Plan header origin line; library/editor "From the team" (US1 AS3–AS4).
6. Catalog keys PT/EN, CSS, test-only routes, Playwright specs, performance test, `mix precommit`,
   `scripts/check.sh`.

## Complexity Tracking

No constitution violation requires justification. Recorded design trade-offs and headless
assumptions:

| Decision / assumption | Why needed | Simpler or alternative option rejected because |
|---|---|---|
| Copy in `Plans` via `with_request/4` | Shares plan limit, user lock and idempotency ledger (R-01) | New context duplicates private ledger code; `Gallery` must keep no user write path |
| Rate limit = count of committed `copy` ledger rows | Exactly "successes only", transactional, no new table (R-05) | ETS/Hammer limiter counts attempts and is lost on restart; counting plans lets deletes free allowance |
| Colocated hook + `sessionStorage` request id | Retry after a dropped connection must reuse the id (R-03) | Server-assigned id is regenerated on LiveView remount and would create a second copy |
| `FOR SHARE` on gallery source rows | No copy mixes two versions of a plan during a team update (R-06) | `REPEATABLE READ` conflicts with the user-row lock pattern; no lock risks a torn copy |
| Origin as columns on `plans` and `exercises` | Survives changes/removal of the original; no join (R-10) | FK to `gallery_plans` couples copies to gallery rows; shared origins table adds joins |
| Server-side copy-again check (`again:` flag) | Covers another tab copying between warning and confirm (R-11) | View-only pre-check misses that race |
| Dense position renumbering | User editor assumes contiguous 0–29 (R-09) | `position − 1` keeps gallery gaps the editor never produces |
| Refusals not recorded in the ledger | Lets a later retry with the same id succeed once the limit frees (R-04) | Recording refusals would freeze an id on its first refusal |

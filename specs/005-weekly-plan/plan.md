# Implementation Plan: Weekly plan in blocks

**Branch**: `feature/005-weekly-plan` (feature id `005-weekly-plan`) | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/005-weekly-plan/spec.md`

## Summary

Give each signed-in guitarist one weekly plan (Monday–Sunday) built from blocks that reference
exercises of their 003 library. A new context `GuitarRitual.Plans` owns three tables — `plans`
(one per user, unique `user_id`, created idempotently with `ON CONFLICT DO NOTHING`), `plan_blocks`
(day 1–7, contiguous position 0–29, duration/tempos/notes/tools with `CHECK` constraints mirroring the
changeset, `exercise_id ON DELETE CASCADE`) and `plan_changes` (idempotency ledger pruned by an Oban
cron worker) (R-01, R-03, R-06, R-08, R-09).

The Plan screen stays a LiveView (`PlanLive`) for the header, empty state and the library panel
(server search/filter identical to the Exercises screen, R-12), while the week and the selected-block
panel are rendered by a TypeScript hook `PlanBoard` (`phx-update="ignore"`) from an in-memory model.
Each action updates the screen immediately and enqueues a change with a client-generated UUID; changes
are sent one at a time over `pushEvent("change")`, applied by the server in a transaction that locks
the plan row and records the change id (at-most-once), and resent on reconnection or with backoff
≤ 30 s after a server failure. Unsaved changes show icon + text markers and an announced status; a
leave guard (extracted from the 003 editor into `leave_guard.ts`) plus moving `/plan` to its own
`live_session` guarantee a warning on every exit (R-02–R-05, R-13). "Today" is computed in the browser
from its reported time zone, falling back to America/Sao_Paulo (R-07). Deleting an exercise shows
"used in N blocks" and cascades (R-11). No new dependencies (R-20).

**Key assumption (headless plan)**: client-side rendering of the week is required because the spec
demands that changes appear and remain visible while disconnected; a fully server-rendered week was
rejected (see Complexity Tracking).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild; Node 24.23.0 — all from `mise.toml` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView 1.2.15 (hooks with `pushEvent` replies, `reconnected`/`disconnected` callbacks, streams), Ecto SQL ~> 3.13 + Postgrex (deferrable constraints, `FOR UPDATE`, `on_conflict`), Oban ~> 2.20 (cron prune of the change ledger), Gettext ~> 1.0, Jason. Client: `crypto.randomUUID`, `Intl.DateTimeFormat`, `Intl.PluralRules`, native `<dialog>`, existing `i18n/catalog.ts`. No new Hex or npm packages.

**Storage**: PostgreSQL 18 (compose service `db`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns once it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). New tables `plans`, `plan_blocks`, `plan_changes` ([data-model.md](./data-model.md)). Unsaved plan changes are never stored on the device.

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest `render_hook` + `assert_reply`, CaptureLog) against compose `db`; Vitest + happy-dom for `plan/model.ts`, `plan/sync.ts`, `plan/board.ts`, `leave_guard.ts`; Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` against the `MIX_ENV=e2e` build, using `context.setOffline`, `timezoneId` and `page.clock`. Single entry point `scripts/check.sh`; `mix precommit` before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–004 — Linux container (`mix release`) on one node + managed PostgreSQL; desktop, tablet and phone browsers 320–1920 px.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`, browser tests in `e2e/`.

**Performance Goals**: Totals visible < 1 s after any action (SC-002) — computed locally, so effectively one frame; change round trip < 200 ms on the target node; snapshot load < 100 ms with the maximum 210 blocks; create plan + first block < 1 min (SC-001).

**Constraints**: Owner check on every read and change, block exercise must share the owner (FR-019); at-most-once application of resent changes (FR-015); unsaved changes visible and guarded on leave (SC-004); no device persistence of plan changes (clarification); plain-text rendering of names/notes from TypeScript via `textContent` (Principle IV); every string from the catalogs (Gettext + `pt-BR.json`); no inline scripts (AGENTS.md); `phx-update="ignore"` on the hook container.

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent). Per user: 1 plan, ≤ 30 blocks/day (≤ 210). This feature: 3 tables, 1 context + 1 Oban worker, 1 LiveView rewritten (`PlanLive`), 1 LiveView extended (`ExerciseEditorLive`), 4 TypeScript modules (+ 1 extracted), 2 test-only routes, ~70 catalog keys.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Pre-research evaluation and post-design re-check give the same result: **PASS**,
no violations. Complexity Tracking records the design choices that add complexity and the rejected
alternatives.

**Principles**

- [x] **I. Practice never stalls** — No practice session here; the applicable rule (changes survive a dropped connection, are shown as pending and resent without duplicates or losses, messages say what happened and what will happen, no codes) is implemented by the client queue + server ledger (R-03, R-05, plan-sync-protocol.md).
- [x] **II. Server for durable data, device for timing/audio** — Plans and blocks live in PostgreSQL as source of truth; the client holds only unconfirmed changes in memory; every context call filters by `scope.user.id` and checks the exercise owner; `user_id`, `plan_id`, `exercise_id`, `day`, `position` are never cast (R-01, R-04, data-model § 2).
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)** — N/A: the metronome is only a stored on/off tool choice; no clicks, timer, tuner or video run in this feature (006 delivers the session).
- [x] **IV. Privacy and untrusted content** — Names and notes rendered via `textContent`/`value` only, XSS-shaped tests in Vitest and Playwright (R-16); `notes` added to `filter_parameters`, Repo `log: false`, sentinel CaptureLog test, no measurement events (R-19).
- [x] **V. Accessible and bilingual by construction** — `aria-pressed` selection/toggles, `aria-current="date"` + visible "Hoje", `aria-disabled` + reason for unavailable moves, polite/assertive live regions, focus to the day after removal, icon + text for unsaved and over-limit, 44 px targets, 320–1920 px, reduced motion, axe on every state; all strings from Gettext and `pt-BR.json` with plurals; English needs only texts (R-15, R-17, ui-plan-screen.md § 7).
- [x] **VI. Agnostic specs, technical decisions in the plan** — `spec.md` stays technology-free; all choices here and in research.md. Simplest fit: one ledger table instead of CRDTs, in-memory queue, client-side "today" instead of a tz-database dependency, cascade instead of manual multi-delete (R-03, R-07, R-11).
- [x] **VII. Autonomous development by default** — Built by the autonomous tool; every FR/scenario maps to an ExUnit, Vitest or Playwright check (traceability below); test seams compiled only with `:test_routes`.

**Technology Stack**

- [x] **Backend** — Elixir + Phoenix; new context `GuitarRitual.Plans` for the plans component (R-01).
- [x] **Database** — PostgreSQL 18; full-text search N/A (gallery only, wave 006).
- [x] **CRUD screens** — The Plan screen is a Phoenix LiveView; the week widget inside it is a hook (justified in Complexity Tracking, not a deviation from the stack row).
- [x] **Practice engine** — N/A: no practice session; `PlanBoard` is a plain LiveView hook that nevertheless follows the stack's hook shape (`phx-update="ignore"`, `disconnected`/`reconnected`).
- [x] **Metronome / Tuner / Recorder / Video** — N/A: only the metronome *flag* is stored; no audio or video runs.
- [x] **Offline queue (IndexedDB)** — N/A by clarification: the IndexedDB queue covers practice facts only; plan changes are held in memory and guarded on leave (spec clarification "kept on the device? → No").
- [x] **Tablature/fretboard editors, Music theory module** — N/A: not touched (wave 003).
- [x] **Background jobs** — Oban cron worker `Plans.Workers.PruneChanges` prunes the ledger (R-06); writes themselves are synchronous.
- [x] **Identity** — Reuses the 002 `Scope`; ownership by `users.id`.
- [x] **Languages** — Gettext (server) and `assets/js/i18n/locales/pt-BR.json` (client) for every string, plurals via `ngettext`/`tn`; only pt-BR ships, per 001 clarification.
- [x] **Deployment** — Same single node + managed PostgreSQL; one migration; backup/restore scripts unchanged (new tables are covered by `pg_dump`).
- [x] **Library versions pinned in lockfiles** — No changes to `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json`.

**Development workflow and gates**

- [x] **Repository language en-US** — All plan artifacts in en-US; Portuguese only in `.po` and `pt-BR.json`.
- [x] **Tooling declared in `.autonomous.toml`** — Needs only the mise toolchains, Docker (`db`) and Playwright 1.65.2 browsers, all declared.
- [x] **Spec Kit version / no `specify init --force`** — Untouched.
- [x] **Server domain logic has automated tests** — Context ops, constraints, ledger, ownership, cascade, worker, LiveView replies (quickstart § 2).
- [x] **Music-theory/practice-engine client tests** — N/A (neither touched); the new client modules have Vitest suites covering the spec's acceptance rules (quickstart § 3).
- [x] **Timing/audio limits demonstrated** — N/A: no timing/audio.
- [x] **PR review of accessibility and data exposure** — Plan screen and leave dialog covered by axe + keyboard walks at 320/1280 px; data exposure by ownership matrix, XSS and log-sentinel tests.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001 / US1-1 | R-09 | Context: two `create_plan` → 1 row; LiveViewTest `#create-plan` twice; Playwright double click |
| FR-002 / US1-2 | R-07 | Vitest today (UTC−3 at 2026-12-08T01:00Z → Monday; invalid zone → São Paulo); Playwright `timezoneId` + clock |
| FR-003, SC-002 / US1-6 | R-15 | Vitest totals after every op vs. `Plans.totals/1` oracle; Playwright totals |
| FR-004 | data-model § 6 | Vitest selection transitions; Playwright |
| FR-005, FR-012 / US1-3, US1-4 | R-02, R-04 | Context `add` at end; Vitest add; Playwright add twice |
| FR-006 / US1-5 | R-12, R-14 | LiveViewTest search/filter/empty/no-match/clear; Playwright shortcut round trip |
| FR-007, FR-021 / US2-2, US2-3 | R-10 | Changeset + constraint tables; reply `invalid`; Vitest pre-validation; Playwright refused values keep previous |
| FR-008, SC-005 / US2-1, US2-4 | data-model § 2 | Context seeding and no-leak test; Playwright two blocks of same exercise |
| FR-009 / US2-5 | R-10 | Notes 2,000/2,001 code points; `set_tool` tuner → invalid; debounce in Vitest |
| FR-010 / US3-1…4 | R-08, R-17 | Context moves + `unavailable`; Vitest availability matrix; Playwright `aria-disabled` |
| FR-011 / US3-5, US3-6 | R-08, R-17 | Context duplicate position; Vitest focus/selection; Playwright |
| FR-013 / US1-7 | ui § 3 | Vitest `data-rest`; Playwright six rest days |
| FR-014, FR-015, SC-003, SC-004 / US4-1…3 | R-03, R-05, R-13 | Ledger dedupe test; Vitest sync suite; Playwright offline/fault/leave specs with DB row counts |
| FR-016 / US4-4 | R-15 | Vitest 240/245; Playwright seeded day |
| FR-017 / US5-1 | http-routes | LiveViewTest link href; Playwright on rest day |
| FR-018, SC-007 / US5-2…4 | R-11 | Context cascade count; editor LiveViewTest dialog text 0/1/3; Playwright |
| FR-019 | R-01, data-model § 4 | Ownership matrix (plan, block, exercise × own/foreign/missing/malformed) |
| FR-020, SC-006 | R-17, ui § 6–7 | Catalog coverage test; axe + keyboard Playwright |
| FR-022 | R-08 | Context 31st add → `full`; DB position check; Playwright seeded full day |
| FR-023 | R-03 | Context LWW two writers; `gone` for removed block/exercise; Vitest drop of dependent changes |

## Project Structure

### Documentation (this feature)

```text
specs/005-weekly-plan/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-20)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── plans-context.md
│   ├── plan-sync-protocol.md
│   ├── http-routes.md
│   └── ui-plan-screen.md
├── checklists/requirements.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

Existing directories from 001–004; *(new)* marks files this feature creates, *(changed)* files it modifies.

```text
config/
├── config.exs                         # (changed) filter_parameters += notes; Oban cron PruneChanges
lib/guitar_ritual/
├── plans.ex                           # (new) context (contracts/plans-context.md)
├── plans/                             # (new)
│   ├── plan.ex, block.ex, change.ex   #   schemas + changesets (data-model.md)
│   ├── day.ex, tool.ex                #   day numbers/names keys, tool values + settable set
│   └── workers/prune_changes.ex       #   Oban cron (R-06)
└── exercises/fault_injection.ex       # (changed) keyed seam (:exercise_save, :plan_change)
lib/guitar_ritual_web/
├── router.ex                          # (changed) /plan in live_session :plan; test-only plan routes
├── components/plan_components.ex      # (new) empty state, library panel, leave dialog
├── controllers/test_support_controller.ex  # (changed) seed plan, fail next change
└── live/
    ├── plan_live.ex                   # (changed) placeholder → Plan screen (R-02, R-12)
    └── exercise_editor_live.ex        # (changed) block count in delete dialog, from=plan (R-11, R-14)
priv/
├── gettext/                           # (changed) default.pot, pt_BR default.po/errors.po
└── repo/migrations/                   # (new) <timestamp>_create_plans.exs
assets/
├── css/app.css                        # (changed) week grid, day/block, panel, markers, responsive
├── js/app.ts                          # (changed) register PlanBoard, PlanLibrary
├── js/leave_guard.ts                  # (new, extracted from exercise_editor.ts) (R-13)
├── js/exercise_editor.ts              # (changed) uses leave_guard
├── js/plan/model.ts, sync.ts, board.ts, library.ts   # (new) (R-02, R-05, R-07, R-12, R-15)
├── js/i18n/locales/pt-BR.json         # (changed) plan.* client keys
└── test/plan_model.test.ts, plan_sync.test.ts, plan_board.test.ts, leave_guard.test.ts  # (new)
test/
├── guitar_ritual/plans_test.exs, plans/{constraints,ownership}_test.exs, plans/workers/prune_changes_test.exs  # (new)
├── guitar_ritual/exercises_test.exs                               # (changed) cascade to blocks
├── guitar_ritual_web/live/plan_live_test.exs                      # (new)
├── guitar_ritual_web/live/exercise_editor_live_test.exs           # (changed)
├── guitar_ritual_web/plans_logging_test.exs                       # (new)
├── guitar_ritual_web/catalog_coverage_test.exs, navigation_test.exs  # (changed)
├── guitar_ritual/production_build_test.exs                        # (changed)
└── support/plans_fixtures.ex                                      # (new)
e2e/
├── support/plans.ts                   # (new) seed, fault, DB count helpers
└── tests/plan-*.spec.ts               # (new) see quickstart § 4
```

**Structure Decision**: Keep the single Phoenix project at the repository root established by
001-skeleton and extended through 004. Domain code goes into a new `GuitarRitual.Plans` context under
`lib/guitar_ritual/plans/`; web code into the existing `lib/guitar_ritual_web/live/`,
`lib/guitar_ritual_web/components/` and `lib/guitar_ritual_web/controllers/`; client code into
`assets/js/` (new `assets/js/plan/` subfolder); tests into the existing `test/`, `assets/test/` and
`e2e/tests/` trees. No new top-level project or service.

## Complexity Tracking

No constitution violations. Recorded design choices that add complexity, assumptions and rejected
alternatives (headless plan, no human to ask):

| Decision / assumption | Why needed | Simpler or alternative option rejected because |
|---|---|---|
| Week rendered by a client hook (`PlanBoard`) inside the LiveView (R-02) | FR-014/015: changes must appear and stay visible while disconnected; LiveView renders nothing offline | Server-rendered week cannot show offline edits; JS commands cannot hold a model or queue |
| Change ledger table + plan-row lock (R-03) | FR-015 at-most-once for non-idempotent moves; FR-023 order "as stored when they arrive" | Client-id-only idempotency fails for swaps; CRDT/version vectors far beyond the scale |
| Client-generated block UUIDs (R-04) | Edits on a block added offline must reference it before confirmation | Temporary-id remapping of queued changes is error-prone |
| Oban cron to prune the ledger after 7 days (R-06) | Bounded table growth | Keeping rows forever grows without limit; partitions are overkill |
| `/plan` in its own `live_session` (R-13) | Every exit becomes a document navigation, so `beforeunload` always warns (SC-004) | In-session `popstate` navigation cannot be intercepted; cost is a full page load when switching to/from Plan |
| Leave guard extracted from `exercise_editor.ts` (R-13) | One implementation for two screens | Duplicating ~80 lines; regression risk covered by the existing editor suite |
| "Today" computed in the browser (R-07) | Zone is the browser's and is not stored; `Intl` has the tz data | Server computation needs a new tz-database dependency |
| Library buttons re-labelled by a small hook (R-12) | Accessible name must name the selected day, which is client state | Server-tracked selection fails offline |
| Moves sent as directions, not target positions (R-03) | Clarification: positional changes apply to the order stored on arrival | Absolute positions would clobber concurrent reorders from another tab |
| Assumption: change reply timeout 10 s, backoff 1→30 s | Spec fixes only the 30 s cap | Fixed 30 s interval delays recovery after a short blip |
| Assumption: library search requires the connection; adding from the last shown list works offline | Search reuses server matching (FR-006) | Client-side index duplicates `NameKey` normalisation |

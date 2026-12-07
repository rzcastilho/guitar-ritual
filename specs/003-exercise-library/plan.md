# Implementation Plan: Exercise Library

**Branch**: `feature/003-exercise-library` (feature id `003-exercise-library`) | **Date**: 2026-12-07 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/003-exercise-library/spec.md`

## Summary

Give each signed-in guitarist a personal exercise library on the Phoenix 1.8 / LiveView app from
001/002 (Elixir 1.20.5, OTP 28.5, Node 24.23 from `mise.toml`; PostgreSQL 18 as compose service
`db`). A new context `GuitarRitual.Exercises` owns one table, `exercises` (name, category, default
duration, start/target bpm, instructions, `lock_version`, timestamps), with every rule enforced
twice — changeset messages next to each field and database `CHECK` constraints (R-02, R-03). A
`name_key` (trimmed, accent-stripped, lower-cased in Elixir) drives alphabetical ordering,
substring search and the duplicate-name warning with one normalisation (R-04). Every function takes
the 002 `Scope`, so missing and foreign ids produce the same 404 (R-07). The 001 placeholder
`ExercisesLive` becomes the list: server-side search (200 ms debounce) and category filter kept in
the address via `push_patch(replace: true)`, a reset stream, "N of M exercises" via `ngettext`, and
empty-library / no-results states (R-08). A new `ExerciseEditorLive` (`/exercises/new`,
`/exercises/:id`) saves explicitly, announces confirmation plus duplicate warning, detects saves
from another tab with Ecto's optimistic lock (Reload / Overwrite / Save as new) and keeps typed
values on any failure (R-05, R-06). A TypeScript hook `ExerciseEditor` renders the side summary
with no server round trip, tracks unsaved changes against a server-provided baseline and guards
in-product and browser navigation; native `<dialog>`s handle the three confirmations (R-09–R-11).
Six category colors with a visible name, all strings from Gettext, no exercise text in logs
(R-12–R-14). No new dependencies (R-18).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild; Node 24.23.0 — all from `mise.toml` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (streams, `push_patch`, hooks, form auto-recovery), Ecto SQL ~> 3.13 + Postgrex (`optimistic_lock`, check constraints), Gettext ~> 1.0, Jason. Oban ~> 2.20 is present but not used by this feature (no background work). Client: native `<dialog>`, `beforeunload`. No new Hex or npm packages (R-18).

**Storage**: PostgreSQL 18 (compose `db`, `localhost:5432`, `pg_isready` healthcheck; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). One new table `exercises` with six `CHECK` constraints and index `(user_id, name_key, inserted_at)` ([data-model.md](./data-model.md)). No extensions.

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest, CaptureLog) against compose `db`; Vitest + happy-dom for `exercise_editor.ts` and `dialog.ts`; Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` against the `MIX_ENV=e2e` build. Single entry point `scripts/check.sh`; `mix precommit` before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001/002 — Linux container (`mix release`) on one node + managed PostgreSQL; desktop, tablet and phone browsers 320–1920 px.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`.

**Performance Goals**: List usable < 2 s and search update < 1 s with 500 exercises per user (FR-018, SC-002); list query < 100 ms on 500 rows; create a minimal exercise in < 1 min (SC-001).

**Constraints**: Owner check on every list/open/save/delete (FR-019); identical not-found for missing/foreign/malformed ids; name/instructions/search text plain-text only and never logged (FR-020); summary updates without a server round trip (NFR-1.3 as clarified); explicit Save only; every string from Gettext (Principle V); no inline scripts or third-party assets (AGENTS.md).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent). This feature: 1 table, 1 context, 2 LiveViews (3 routes), 1 component module, 2 TypeScript modules, 2 test-only routes, ~60 Gettext keys.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Pre-research evaluation and post-design re-check give the same result: **PASS**, no violations. Complexity Tracking records assumptions and rejected alternatives only.

**Principles**

- [x] **I. Practice never stalls** — No practice session here; the applicable parts hold: a failed save keeps every typed value and offers retry, values survive reconnection (LiveView form auto-recovery), and failure messages say what happened and what to do without codes (R-06, FR-016).
- [x] **II. Server for durable data, device for timing/audio** — Exercises live in PostgreSQL as source of truth; every context function filters by `scope.user.id` and `user_id` is never cast (R-07); the device only renders the summary and tracks unsaved state. No timing/audio touched.
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)** — N/A: tempos are stored numbers only; no metronome, timer, tuner or video runs in this feature.
- [x] **IV. Privacy and untrusted content** — Name/instructions rendered only via HEEx escaping (XSS-shaped name test); `filter_parameters` extended with `name`, `instructions`, `q`, `exercise`; sentinel CaptureLog test; exercise name kept out of `<title>`; no measurement events (R-14, R-17, contracts/observability.md).
- [x] **V. Accessible and bilingual by construction** — Native modal dialogs with focus return, polite status + assertive alert regions, field errors tied via `aria-describedby`, focus to first invalid field, 44 px targets, categories always marker + text with ≥ 4.5:1 tokens, 320/1280 px layouts, axe on every state; all strings Gettext keys covered by `catalog_coverage_test.exs` (R-11–R-13, contracts/ui-screens.md § 5).
- [x] **VI. Agnostic specs, technical decisions in the plan** — `spec.md` stays technology-free; all choices live here and in research.md. Simplest fit: no new dependency, no DB extension, server-side filtering instead of a client index, optimistic lock instead of push sync (R-04, R-05, R-08, R-18).
- [x] **VII. Autonomous development by default** — Built by the autonomous tool; every FR/scenario maps to an automated ExUnit, Vitest or Playwright check (traceability below); test seams (`FaultInjection`, seed route) are compiled only into test/e2e builds.

**Technology Stack**

- [x] **Backend** — Elixir + Phoenix; new context `GuitarRitual.Exercises` (exercise-library component) (R-01).
- [x] **Database** — PostgreSQL 18; full-text search N/A (reserved for gallery, wave 006) — name search is a normalised substring match (R-04).
- [x] **CRUD screens** — Exercises list and editor are Phoenix LiveViews, as the stack lists "Exercises" (R-01, R-08).
- [x] **Practice engine** — N/A: no practice session; the editor hook is a plain LiveView hook, not the practice engine.
- [x] **Metronome / Tuner / Recorder / Video** — N/A: not in this feature (video clips arrive in 004).
- [x] **Offline queue (IndexedDB)** — N/A: library edits are not practice facts; offline saves fail visibly and keep values instead of queuing (spec EC-2.10).
- [x] **Tablature/fretboard editors, Music theory module** — N/A: wave 003; material section reads "Instructions only".
- [x] **Background jobs** — Oban unchanged; N/A for this feature (all writes synchronous and confirmed on screen).
- [x] **Identity** — Reuses 002 `Scope`; ownership by `users.id` (R-07).
- [x] **Languages** — Gettext keys (pt-BR) for every string including category names, plural count and validation messages; summary templates passed from Gettext via `data-*` so the client has no duplicate strings (R-09); EN needs only texts.
- [x] **Deployment** — Same single node + managed PostgreSQL; one migration; backup/restore scripts unchanged (quickstart § 6).
- [x] **Library versions pinned in lockfiles** — No changes to `mix.lock`, `assets/package-lock.json` or `e2e/package-lock.json`.

**Development workflow and gates**

- [x] **Repository language en-US** — All plan artifacts are en-US; Portuguese only in `.po` files.
- [x] **Tooling declared in `.autonomous.toml`** — Needs only mise toolchains, Docker (`db`) and Playwright 1.65.2 browsers, all already declared.
- [x] **Spec Kit version / no `specify init --force`** — Untouched.
- [x] **Server domain logic has automated tests** — Context CRUD, validation table, ordering, search, duplicates, optimistic lock, ownership matrix, failure path (quickstart § 2).
- [x] **Music-theory/practice-engine client tests** — N/A (neither touched); the new client modules have Vitest suites.
- [x] **Timing/audio limits demonstrated** — N/A: no timing/audio.
- [x] **PR review of accessibility and data exposure** — Both screens and three dialogs covered by axe + keyboard Playwright walks; data exposure covered by ownership matrix, XSS rendering and log-sentinel tests.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001 / US2-5, US2-8 | R-04, R-07, R-08 | Context ordering test (A, b, c; ties by `inserted_at`); two-user LiveViewTest + Playwright |
| FR-002 | R-08, ui-screens § 1 | LiveViewTest item fields; "Instructions only" present |
| FR-003, SC-006 | R-13 | Component test: every badge has marker + text; axe contrast |
| FR-004 / US2-2, US2-7 | R-04, R-08 | NameKey tests; LiveViewTest `render_change` + `assert_patch`; Playwright back button + "Back to list" |
| FR-005 / US2-1 | R-08 | LiveViewTest "3 of 11" / "11 of 11"; pt-BR plural `.po` test |
| FR-006 / US2-3, US2-6 | R-08 | LiveViewTest `#exercises-empty`, `#exercises-no-results`, `#clear-filters` |
| FR-007 / US1-3, US3-1 | R-15 | Editor LiveViewTest defaults; Playwright name-only save |
| FR-008, FR-010, SC-003 / US1-2, US1-4, US1-5 | R-03, data-model § 1 | Changeset table test + DB constraint test; LiveViewTest errors next to fields, count unchanged |
| FR-009 | R-02 | Name+instructions-only create test |
| FR-011 / US1-7 | R-09 | Vitest summary rendering; Playwright offline typing updates summary |
| FR-012 / US1-1, US1-8 | R-10, R-12 | LiveViewTest `#exercise-status`, `assert_patch` to `/exercises/:id`, second save updates |
| FR-013 / US1-6 | R-04, R-12 | Context `duplicate_name?` test (case/accent/whitespace; self excluded); LiveViewTest warning |
| FR-014 / US3-2, US3-3 | R-09, R-10, R-11 | Vitest dirty/intercept/beforeunload; Playwright Stay/Discard/reload dialog/clean leave |
| FR-015, SC-005 / US4 | R-11 | LiveViewTest two-step delete, cancel, no Delete on new; Playwright |
| FR-016, SC-005 / US5-1 | R-06 | LiveViewTest with `FaultInjection`; Playwright fault route + `setOffline` |
| FR-017 / US5-2…4 | R-05 | Context stale/not_found tests; LiveViewTest two editors; Playwright two tabs |
| FR-018, SC-002 | R-16 | ExUnit 500-row timing/index test; Playwright seeded 500 timing |
| FR-019, SC-004 / US3-4 | R-07 | Ownership matrix (list/get/update/delete × own/foreign/missing/malformed); signed-out redirect test |
| FR-020 | R-14 | CaptureLog sentinel test; XSS-shaped name LiveViewTest + Playwright |
| FR-021 | R-11–R-13, ui-screens § 5 | axe on all states at 320/1280 px; keyboard walk; catalog coverage test |

## Project Structure

### Documentation (this feature)

```text
specs/003-exercise-library/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-18)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── exercises-context.md
│   ├── http-routes.md
│   ├── ui-screens.md
│   └── observability.md
├── checklists/requirements.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

Existing directories from 001/002; *(new)* marks files this feature creates, *(changed)* files it modifies.

```text
config/
├── config.exs                         # (changed) filter_parameters += name, instructions, q, exercise
lib/guitar_ritual/
├── exercises.ex                       # (new) context (contracts/exercises-context.md)
└── exercises/                         # (new)
    ├── exercise.ex                    #   schema + changeset (data-model § 1)
    ├── category.ex                    #   fixed list, labels, color tokens
    ├── name_key.ex                    #   normalisation (R-04)
    └── fault_injection.ex             #   test/e2e-only seam, no-op in prod (R-06)
lib/guitar_ritual_web/
├── router.ex                          # (changed) /exercises/new, /exercises/:id; test-only seed/fault routes
├── navigation.ex                      # (changed) destination may list several live_views (R-17)
├── components/
│   ├── exercise_components.ex         # (new) category_badge, summary panel, confirm_dialog
│   └── core_components.ex             # (changed only if <.input> needs a number/radio-group variant)
├── controllers/test_support_controller.ex  # (changed) seed + fail-next-save actions
└── live/
    ├── exercises_live.ex              # (changed) placeholder → list (R-08)
    └── exercise_editor_live.ex        # (new) editor (R-05, R-06, R-10–R-12)
priv/
├── gettext/                           # (changed) default.pot, errors.pot, pt_BR default.po/errors.po
└── repo/migrations/                   # (new) <timestamp>_create_exercises.exs
assets/
├── css/app.css                        # (changed) category tokens, list, editor grid, summary, dialog
├── js/app.ts                          # (changed) register ExerciseEditor hook, dialog events
├── js/exercise_editor.ts              # (new) summary, dirty tracking, leave guard (R-09)
├── js/dialog.ts                       # (new) open/close + focus return (R-11)
└── test/exercise_editor.test.ts, test/dialog.test.ts   # (new)
test/
├── guitar_ritual/exercises_test.exs, exercises/name_key_test.exs        # (new)
├── guitar_ritual_web/live/exercises_live_test.exs, live/exercise_editor_live_test.exs  # (new)
├── guitar_ritual_web/exercises_logging_test.exs                         # (new)
├── guitar_ritual_web/catalog_coverage_test.exs                          # (changed) add editor screens
├── guitar_ritual/production_build_test.exs                              # (changed) test-only exercise routes absent
└── support/exercises_fixtures.ex                                        # (new)
e2e/
├── support/exercises.ts               # (new) seed, create helpers
└── tests/exercises-*.spec.ts          # (new) list, editor, delete, resilience, performance, a11y
```

**Structure Decision**: Keep the single Phoenix project at the repository root established by 001-skeleton and extended by 002. Domain code goes into a new `GuitarRitual.Exercises` context under `lib/guitar_ritual/exercises/`; web code into the existing `lib/guitar_ritual_web/live/` and `lib/guitar_ritual_web/components/`; client code into `assets/js/`; tests into the existing `test/`, `assets/test/` and `e2e/tests/` trees. No new top-level project or service.

## Complexity Tracking

No constitution violations. Recorded assumptions and rejected alternatives (headless plan, no human to ask):

| Decision / assumption | Why | Simpler or alternative option rejected because |
|---|---|---|
| Editor opened by full document load (plain `href`), not live navigation (R-10) | Browser back from a dirty editor must show the browser's leave-page prompt; only a document navigation fires `beforeunload` | Intercepting LiveView `popstate` is fragile and uncancellable |
| Client hook renders the summary and tracks dirty state (R-09) | Clarified NFR-1.3: values appear with no server round trip; dirty = differs from last stored | Server-rendered summary waits on a round trip; server dirty tracking still needs client link interception |
| `name_key` column computed in Elixir (R-04) | One normalisation for order, search, duplicates; no extension | `unaccent` is not IMMUTABLE (needs wrapper + extension); nondeterministic collations do not support `LIKE` |
| Server-side search/filter with debounce (R-08) | 500 rows per user is one indexed query; no duplicated logic in TS | Client-side index duplicates normalisation and ships all rows anyway |
| Optimistic lock with re-read on stale (R-05) | Atomic single-statement check; distinguishes changed vs deleted elsewhere | Timestamp compare is weaker; live PubSub sync not required by spec |
| Duration as `number` input with step 5, form `novalidate` (R-03) | Server catalog messages are the single source; refused-value path stays testable | `<select>` hides the refusal path; native browser messages are not from the catalog |
| Category filter `<select>` shows names without color markers (ui-screens § 1) | Native `<option>` cannot hold markup; text alone identifies a category, so no information depends on color; the selected value is echoed with its badge in the list items | A custom listbox adds ARIA complexity for no information gain; recorded as the one place color is absent while the name is present, consistent with FR-003 ("color never the only indicator") |
| Exercise name excluded from `<title>` (R-17) | Titles leak to history/screen-share | Name in title — mild usability gain, privacy cost |
| Instructions stored untrimmed; name trimmed (R-03) | Clarification: instructions "stored as typed" | Trimming both would alter user formatting |
| Test seams compiled only with `:test_routes` (R-06, R-16) | Failure and 500-row scenarios need deterministic triggers in ExUnit/Playwright | Mocks need a new dependency; manual verification is not automated |

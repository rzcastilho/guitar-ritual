# Implementation Plan: Day's practice session

**Branch**: `feature/006-daily-session` (feature id `006-daily-session`) | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/006-daily-session/spec.md`

## Summary

Replace the `/practice` placeholder with the day's practice session. A new context
`GuitarRitual.Practice` owns two tables: `practice_day_states` (DM-9, one row per user × session
date × practiced weekday: per-block remaining time and completion, block in focus, the set of blocks
already counted in a record, last-write-wins by device `saved_at`) and `practice_sessions` (DM-10,
immutable rows keyed by a client UUID: date, weekday, minutes, block count, plan reference). Plan
blocks are read through two new read functions in `Plans` (`day_blocks/2`, `day_counts/1`)
(R-01, R-09, data-model.md).

`PracticeLive` becomes a thin shell (no-plan state, live regions) around a TypeScript
`PracticeEngine` hook (`phx-update="ignore"`, `disconnected`/`reconnected`) that renders header,
block list, focus area, timer, tools panel, summary and rest-day picker from one `load` reply. The
session date and weekday are computed in the browser once at mount (zone fallback
America/Sao_Paulo) and never recomputed while the screen stays open, so a session crossing midnight
keeps its date (R-02–R-04). The timer runs on a wall-clock deadline and the zero chime is scheduled
on the Web Audio clock, so both stay correct in a background tab or after a locked screen (R-05,
R-06). Every state-changing action writes a local mirror in IndexedDB and appends a fact to an
IndexedDB outbox that sends facts one at a time, in order, over `POST /practice/facts` from any
signed-in page, under a cross-tab Web Lock, with backoff and an app-wide `beforeunload` warning
while facts are unsent (R-07, R-08, R-14). The server makes each fact idempotent: LWW state upsert,
and completion recording under a row lock against the counted set, so resends, double taps and two
tabs never create a second record, while a re-completion after "Restart timer" creates a new record
with only the newly completed blocks (R-09, R-10). Reopening merges current plan data (added blocks
pending, removed ones dropped, remaining time capped) (R-11). No new dependencies (R-20).

**Headless assumptions** (no human to ask; recorded with rejected alternatives in Complexity
Tracking): facts travel over HTTP rather than the LiveView socket so any page can drain them; a
timer whose leave could not be saved is restored from the last 1-second local checkpoint minus one
second; in-app navigation away from Practice is not blocked (facts are persisted), only closing the
browser warns; choosing another day on a rest day needs the connection.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild 0.25.4; Node 24.23.0 — all from `mise.toml` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (hooks with `pushEvent` replies, `disconnected`/`reconnected`), Ecto SQL ~> 3.13 + Postgrex (`ON CONFLICT … DO UPDATE … WHERE`, `FOR UPDATE`, jsonb, uuid[]), Oban ~> 2.20 (cron prune of old day states), Gettext ~> 1.0, Jason. Client platform APIs: IndexedDB, Web Locks, Web Audio (`AudioContext`, `OscillatorNode`), `Intl.DateTimeFormat`/`PluralRules`, `crypto.randomUUID`, `fetch`; existing `i18n/catalog.ts`, `session_owner.ts`, `offline_indicator.ts`. No new Hex or npm packages.

**Storage**: PostgreSQL 18 (compose service `db`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns once it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). New tables `practice_day_states`, `practice_sessions` ([data-model.md](./data-model.md)). Device: IndexedDB database `guitar-ritual` with stores `day_states` (local mirror) and `outbox` (pending facts).

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest `render_hook` + `assert_reply`, CaptureLog) against compose `db`; Vitest + happy-dom with injected clock, storage and AudioContext fakes for `time_zone.ts`, `practice/timer.ts`, `session.ts`, `outbox.ts`, `chime.ts`, `engine.ts`; Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` against the `MIX_ENV=e2e` build with `page.clock`, `timezoneId`, `context.setOffline`, two pages for two tabs. Single entry point `scripts/check.sh`; `mix precommit` before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–005 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 px.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`, browser tests in `e2e/`.

**Performance Goals**: Focus block and startable timer < 2 s after navigation for a day with 30 blocks in 95% of openings (SC-001) — one `load` round trip after join, payload ≤ 30 blocks; every timer/selection action is local (one frame); timer drift ≤ 1 s over 10 min including background/locked periods (SC-003); fact POST < 200 ms on the target node.

**Constraints**: Works offline once loaded (Principle I, FR-009); no server round trip per timer event (Principle II); session date fixed at screen load (FR-012); exactly-once completion records across resend/double tap/two tabs (FR-010, SC-004); owner check on every read/write and facts never sent under another account (FR-019, 001 R-15); plain-text rendering via `textContent` (Principle IV); every string from Gettext / `pt-BR.json`; no inline scripts; `phx-update="ignore"` on the hook container.

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent). Per user per day: ≤ 30 blocks per practiced weekday, a handful of facts per block, ~1–3 completed sessions. This feature: 2 tables, 1 context + 1 Oban worker, 2 `Plans` read functions, 1 LiveView rewritten (`PracticeLive`), 1 JSON controller, 7 TypeScript modules (+ 1 extracted), 3 test-only routes, ~70 catalog keys.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Pre-research evaluation and post-design re-check give the same result: **PASS**,
no violations. Complexity Tracking records the choices that add complexity and the rejected
alternatives.

**Principles**

- [x] **I. Practice never stalls** — After `load`, timer, instructions and notes run entirely in the hook; facts (block completed/restarted, session completed, day state) go to an IndexedDB outbox, are shown as pending (icon + text + announcement) and resent in order on reconnect without duplicates or losses (R-08, R-09); messages say what happened and what to do, no codes (ui-practice-screen.md § 8).
- [x] **II. Server for durable data, device for timing/audio** — Day states and completed sessions live in PostgreSQL; timer and chime run on the device with no per-event round trip; only durable facts are sent; every `Practice` function filters by `scope.user.id`, foreign `plan_id` is stored `NULL`, `user_id`/`plan_id` never cast (R-01, data-model § 7).
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)** — Timer on a wall-clock deadline, refreshed on visibility change (R-05); zero chime scheduled on the audio clock (R-06); automated verification in Vitest (fake clock, 10 min with hidden period, ≤ 1 s) and Playwright (`page.clock`), plus a documented device measurement (quickstart § 5). Metronome, tuner and video limits N/A (not in this feature).
- [x] **IV. Privacy and untrusted content** — Instructions, notes and names rendered with `textContent` + `pre-wrap`, XSS-shaped Playwright check; sessions are never published (no gallery yet); no microphone; payloads not logged (`log: false`, `filter_parameters` + `state`, `blocks`, sentinel CaptureLog test); no measurement events (R-16).
- [x] **V. Accessible and bilingual by construction** — State as text + icon, `aria-pressed` selection, `<progress>` with text equivalent, polite/alert live regions for timer state, zero message and pending facts, focus management, 44 px targets, 320–1920 px, reduced motion, axe in every view; all strings in Gettext and `pt-BR.json` with plurals; English needs only texts (R-15, ui-practice-screen.md § 7).
- [x] **VI. Agnostic specs, technical decisions in the plan** — `spec.md` stays technology-free; all choices here and in research.md. Simplest fit: no change ledger (idempotent ops), raw IndexedDB without a library, client-side date instead of a tz dependency, two tables (R-09, R-20).
- [x] **VII. Autonomous development by default** — Built by the autonomous tool; every FR/scenario maps to an ExUnit, Vitest or Playwright check (traceability below); test seams compiled only with `:test_routes`.

**Technology Stack**

- [x] **Backend** — Elixir + Phoenix; new context `GuitarRitual.Practice` for the practice-session component (R-01).
- [x] **Database** — PostgreSQL 18; full-text search N/A (gallery only, wave 006).
- [x] **CRUD screens** — N/A for the Practice screen itself (it is the practice engine row); the shell is still a LiveView inside the existing frame.
- [x] **Practice engine** — TypeScript `PracticeEngine` hook with `phx-update="ignore"` using `disconnected`/`reconnected`; no round trip per event (R-02).
- [x] **Metronome** — N/A: the metronome arrives in 008; the chime uses Web Audio scheduled on the audio clock, consistent with the metronome rule (no `setTimeout` timing of audio) (R-06).
- [x] **Tuner / Recorder / Video** — N/A: not in scope (spec Assumptions); the tools panel only lists tool names.
- [x] **Offline queue (IndexedDB)** — IndexedDB `outbox` for block completed/restarted, session completed and day state, resent on reconnect, idempotent on the server (R-08, R-09).
- [x] **Tablature/fretboard editors, Music theory module** — N/A: not touched (no material in this feature).
- [x] **Background jobs** — Oban cron `Practice.Workers.PruneDayStates` (R-17); fact writes are synchronous.
- [x] **Identity** — Reuses the 002 `Scope` and `session_owner.ts` for owner tagging of device facts.
- [x] **Languages** — Gettext (server) and `assets/js/i18n/locales/pt-BR.json` (client), plurals via `ngettext`/`tn`; only pt-BR ships (spec Assumptions).
- [x] **Deployment** — Same single node + managed PostgreSQL; one migration; new tables covered by existing `pg_dump` backup/restore scripts.
- [x] **Library versions pinned in lockfiles** — No changes to `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json`.

**Development workflow and gates**

- [x] **Repository language en-US** — All plan artifacts in en-US; Portuguese only in `.po` and `pt-BR.json` (examples in the UI contract are marked illustrative).
- [x] **Tooling declared in `.autonomous.toml`** — Needs only the mise toolchains, Docker (`db`) and Playwright 1.65.2 browsers, all declared.
- [x] **Spec Kit version / no `specify init --force`** — Untouched.
- [x] **Server domain logic has automated tests** — Context, constraints, ownership, worker, controller, LiveView replies, logging (quickstart § 2).
- [x] **Music-theory/practice-engine client tests** — Practice engine modules have Vitest suites covering the spec's acceptance rules (timer, focus, completion counting, merge, outbox, chime) (quickstart § 3); music theory N/A.
- [x] **Timing/audio limits demonstrated** — Timer limit demonstrated by automated tests and the measurement in quickstart § 5, logged in `docs/operations/performance-log.md` before merge.
- [x] **PR review of accessibility and data exposure** — Practice screen covered by axe + keyboard walk at 320/1280 px; data exposure by ownership matrix, XSS and log-sentinel tests.
- [x] **Wave 006 gallery gate** — N/A: no gallery content.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001 / US1-1, US3-3 | R-02, R-04 | LiveViewTest `#practice-no-plan`; `load` reply order; Playwright practice-today, practice-rest (no plan) |
| FR-002 | ui § 2 | Vitest progress/restart lowers; Playwright `#practice-progress` value + text |
| FR-003, FR-008 / US1-4, US1-5 | R-12 | Vitest focus/nextPending wrap/states; Playwright skip and return |
| FR-004 / US1-9 | R-16, ui § 4 | Vitest DOM; Playwright notes absent when empty, XSS literal |
| FR-005, FR-006 / US1-2, US1-3, US1-7 | R-05 | Vitest timer pause/switch/restart; Playwright |
| FR-007, FR-023 / US1-6 | R-06 | Vitest chime fake (scheduled/cancelled/blocked); Playwright `#practice-zero`, `#practice-alert`, no replay on re-select |
| FR-009, SC-003 / US1-10 | R-05 | Vitest 10-min hidden run ≤ 1 s; Playwright `page.clock` + visibility; quickstart § 5 |
| FR-010, SC-004 / US1-8, US3-9 | R-09, R-10 | Context: same fact twice, two tabs, re-completion 60 → +5, added block; Playwright practice-summary, practice-two-tabs |
| FR-011, FR-022, SC-005 / US2-1, US2-2 | R-07 | Vitest crash restore ≤ real; Playwright reload same day / next day |
| FR-012, SC-007 / US2-3, US2-9 | R-03 | Vitest `localDateFor`; context record date = fact date; Playwright practice-midnight |
| FR-013 / US2-4 | R-11 | Vitest `mergeState` (add/remove/cap/focus); `Plans.day_blocks` current values; Playwright practice-plan-change |
| FR-014, FR-024 / US3-1, US3-2, US3-4, US3-8 | R-13 | Context `open` rest day + last chosen weekday, `day_totals`; Playwright practice-rest |
| FR-015 / US3-5, US3-7 | R-10, R-11 | Vitest summary on open + pendingCompletion after removal; Playwright practice-summary |
| FR-016 / US3-6 | ui § 4 | Vitest tools panel; Playwright practice-tools |
| FR-017, FR-018 / US2-5…7 | R-08, R-14 | Vitest outbox (order, coalesce, backoff, 401, 422, owner); controller status codes; Playwright practice-offline (beforeunload, markers, 1 record) |
| FR-019 | data-model § 7 | Ownership tests (states, sessions, foreign plan_id); controller 401 |
| FR-020, SC-006 | R-15 | Catalog coverage test; axe + keyboard Playwright practice-a11y |
| FR-021, SC-001, SC-002 | R-04 | Playwright practice-performance (30 blocks < 2 s), 2 actions to start |
| EC-4.10 / US2-8 | R-07, R-09 | Context LWW; Playwright two pages |

## Project Structure

### Documentation (this feature)

```text
specs/006-daily-session/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-20)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── practice-context.md
│   ├── practice-protocol.md
│   ├── http-routes.md
│   └── ui-practice-screen.md
├── checklists/requirements.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

Existing directories from 001–005; *(new)* marks files this feature creates, *(changed)* files it modifies.

```text
config/
└── config.exs                         # (changed) Oban cron PruneDayStates; filter_parameters += state, blocks
lib/guitar_ritual/
├── plans.ex                           # (changed) day_blocks/2, day_counts/1
├── practice.ex                        # (new) context (contracts/practice-context.md)
├── practice/                          # (new)
│   ├── day_state.ex, completed_session.ex   # schemas + changesets (data-model.md)
│   ├── fact.ex                        #   fact decoding/validation
│   └── workers/prune_day_states.ex    #   Oban cron (R-17)
└── exercises/fault_injection.ex       # (changed) doc: key :practice_fact
lib/guitar_ritual_web/
├── router.ex                          # (changed) :practice_json pipeline, POST /practice/facts, test routes
├── controllers/practice_fact_controller.ex  # (new)
├── controllers/test_support_controller.ex   # (changed) fail-next-fact, sessions list, seed extras
└── live/practice_live.ex              # (changed) placeholder → session shell + load/load_day
priv/
├── gettext/                           # (changed) default.pot, pt_BR default.po/errors.po
└── repo/migrations/                   # (new) <timestamp>_create_practice.exs
assets/
├── css/app.css                        # (changed) practice layout, list, timer, progress, summary, rest picker
├── js/app.ts                          # (changed) register PracticeEngine; startOutbox() on signed-in pages
├── js/time_zone.ts                    # (new, extracted from plan/model.ts) todayFor + localDateFor (R-03)
├── js/plan/model.ts                   # (changed) imports time_zone.ts
├── js/practice/                       # (new)
│   ├── engine.ts                      #   hook + DOM rendering (ui-practice-screen.md)
│   ├── session.ts                     #   pure model: focus, states, progress, merge, pendingCompletion
│   ├── timer.ts                       #   wall-clock deadline timer
│   ├── chime.ts                       #   Web Audio chime
│   ├── store.ts                       #   IndexedDB adapter (day_states, outbox) + in-memory fallback
│   └── outbox.ts                      #   ordered single-flight sender, beforeunload
├── js/i18n/locales/pt-BR.json         # (changed) practice.* client keys
└── test/time_zone.test.ts, practice_{timer,session,outbox,chime,engine}.test.ts  # (new)
test/
├── guitar_ritual/practice_test.exs, practice/{constraints,ownership}_test.exs, practice/workers/prune_day_states_test.exs  # (new)
├── guitar_ritual/plans_test.exs                                   # (changed) day_blocks, day_counts
├── guitar_ritual_web/controllers/practice_fact_controller_test.exs # (new)
├── guitar_ritual_web/live/practice_live_test.exs                  # (new)
├── guitar_ritual_web/practice_logging_test.exs                    # (new)
├── guitar_ritual_web/catalog_coverage_test.exs, navigation_test.exs  # (changed)
├── guitar_ritual/production_build_test.exs                        # (changed)
└── support/practice_fixtures.ex                                   # (new)
e2e/
├── support/practice.ts                # (new) open practice, seed, fail-next-fact, sessions query, visibility helpers
└── tests/practice-*.spec.ts           # (new) see quickstart § 4
docs/operations/performance-log.md     # (changed) timer measurement entry (quickstart § 5)
```

**Structure Decision**: Keep the single Phoenix project at the repository root established by
001-skeleton and extended through 005. Domain code goes into a new `GuitarRitual.Practice` context
under `lib/guitar_ritual/practice/` next to the existing `lib/guitar_ritual/plans/`; web code into the
existing `lib/guitar_ritual_web/live/` and `lib/guitar_ritual_web/controllers/`; client code into
`assets/js/` (new `assets/js/practice/` subfolder beside `assets/js/plan/`); tests into the existing
`test/`, `assets/test/` and `e2e/tests/` trees. No new top-level project or service.

## Complexity Tracking

No constitution violations. Recorded design choices that add complexity, headless assumptions and
rejected alternatives:

| Decision / assumption | Why needed | Simpler or alternative option rejected because |
|---|---|---|
| Facts sent over `POST /practice/facts` (HTTP) while reads use LiveView events (R-08) | EC-5.3: pending facts are sent "the next time the product opens", whichever screen opens first | `pushEvent` only drains while `/practice` is mounted; Service Worker Background Sync is not available in Firefox/Safari |
| Local IndexedDB mirror of the day state + 1 s checkpoint (R-07) | FR-022: restore after a crash without more time than the timer had, without a server write per second | Server-only state needs a write per second (Principle II) or loses the last interval |
| Assumption: crash restore = last checkpoint − 1 s (floor 0) | Spec requires both "last saved remaining time" and "never more time than it had"; this satisfies both within the 1 s timing tolerance | Counting to "now" would keep counting while the page was closed, contradicting the clarification |
| Counted-block set under a row lock instead of a change ledger (R-09) | FR-010 exactly-once across resend, double tap and two tabs, plus re-completion records | A ledger alone does not dedupe two tabs (different fact ids); ledger + prune worker is more code |
| Web Lock around the outbox sender (R-08) | Two tabs share one IndexedDB queue; without the lock both could send the same fact | Server idempotency would still prevent duplicates, but `block_restarted` replays could reorder with completions |
| `todayFor` extracted to `time_zone.ts` (R-03) | Plan and Practice must agree on "today" | Duplicating the zone fallback risks divergence |
| Assumption: in-app navigation away from Practice is not blocked; only `beforeunload` warns (R-14) | Facts are already persisted on the device and drained app-wide | A leave dialog (005 style) adds friction with nothing to lose |
| Assumption: choosing another day on a rest day requires the connection (R-04) | Loading seven days of blocks up front multiplies the payload for a rare case | Preloading all days would work offline but costs every opening |
| Assumption: client-reported full durations are trusted for `minutes` (validated 5–120, step 5) (R-10) | Offline completions must count the durations the user practiced even if the plan changed before the fact arrived | Recomputing from the current plan loses removed/edited blocks |
| Assumption: day states pruned after 3 days (R-17) | DM-9 "discarded when the day ends", with slack for any time zone and late facts | Deleting at the server's midnight would break users east/west of UTC |

---

description: "Task list for 006-daily-session — Day's practice session"
---

# Tasks: Day's practice session

**Input**: Design documents from `/specs/006-daily-session/`

**Prerequisites**: plan.md, spec.md, research.md (R-01…R-20), data-model.md, contracts/ (practice-context.md, practice-protocol.md, http-routes.md, ui-practice-screen.md), quickstart.md

**Tests**: INCLUDED. plan.md (Testing, Requirement traceability) and quickstart.md §§ 2–4 require ExUnit, Vitest and Playwright coverage for every FR/scenario, and Constitution Principle III/VII require automated timing verification.

**Organization**: Tasks are grouped by user story so each can be implemented and tested independently. Foundational work shared by all stories (tables, context, fact endpoint, outbox, store, i18n scaffolding, test seams) is in Phase 2.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1, US2, US3 (maps to spec.md user stories)
- Field constraints are cited as `data-model.md` + `table.column` (canonical source; not restated here)

## Path Conventions

Single Phoenix project at repo root: `lib/guitar_ritual/`, `lib/guitar_ritual_web/`, `assets/js/`, `assets/test/`, `test/`, `e2e/`, `priv/` (plan.md "Project Structure"). Client tests live in `assets/test/`.

---

## Phase 1: Setup

**Purpose**: Configuration touched by every later phase. No new dependencies (R-20).

- [X] T001 Generate the migration with `mix ecto.gen.migration create_practice` and note its path (file body is written in T005) under `priv/repo/migrations/`
- [X] T002 [P] In `config/config.exs` add `"state"` and `"blocks"` to `filter_parameters` and register the Oban cron entry `{"45 3 * * *", GuitarRitual.Practice.Workers.PruneDayStates}` (R-16, R-17)
- [X] T003 [P] Add the `:practice_fact` key to the doc of `lib/guitar_ritual/exercises/fault_injection.ex` (R-18)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Server persistence + fact protocol, client store/outbox/date helpers, test seams. No user story can start before this phase completes.

**⚠️ CRITICAL**: Complete before Phase 3+.

### Server

- [X] T004 [P] Add `Plans.day_blocks(scope, weekday)` and `Plans.day_counts(scope)` in `lib/guitar_ritual/plans.ex` per contracts/practice-context.md (owner only, ordered by `position`, current exercise data, `log: false`); tests in `test/guitar_ritual/plans_test.exs` (order, current values after exercise edit, no plan → `nil`/all zeros, foreign user)
- [X] T005 Write the migration from T001: tables `practice_day_states` and `practice_sessions`, CHECKs, unique index, `(date)` and `(user_id, date)` indexes, FKs/`ON DELETE` rules exactly as in data-model.md §§ 1–2 (columns `practice_day_states.id` server-generated, `practice_day_states.user_id` FK → `users` `ON DELETE CASCADE` NOT NULL, `practice_day_states.plan_id` FK → `plans` `ON DELETE SET NULL` nullable, `practice_day_states.focus_block_id` uuid nullable and **not** a FK, `.date`, `.weekday`, `.blocks`, `.counted_block_ids`, `.saved_at`; `practice_sessions.id` uuid PK with no default (client-generated `session_id`, idempotency key), `practice_sessions.user_id` FK → `users` `ON DELETE CASCADE` NOT NULL, `practice_sessions.plan_id` FK → `plans` `ON DELETE SET NULL` nullable, `.minutes`, `.block_count`, `.date`, `.weekday`); constraint names as listed in data-model.md § 1
- [X] T006 [P] Create `lib/guitar_ritual/practice/day_state.ex` (`GuitarRitual.Practice.DayState` schema + changeset; `practice_day_states.user_id`/`practice_day_states.plan_id` set from `Scope`, never cast; `practice_day_states.focus_block_id` cast as nullable UUID with no `foreign_key_constraint`; `foreign_key_constraint` on `user_id` and `plan_id`; `unique_constraint` `practice_day_states_user_date_weekday_index` and `check_constraint`s per data-model.md § 1)
- [X] T007 [P] Create `lib/guitar_ritual/practice/completed_session.ex` (`GuitarRitual.Practice.CompletedSession`, immutable: insert changeset only; `@primary_key {:id, :binary_id, autogenerate: false}` so `practice_sessions.id` is the client-generated `session_id` set explicitly (idempotency key, `unique_constraint(:id, name: :practice_sessions_pkey)`); `practice_sessions.user_id`/`practice_sessions.plan_id` set from `Scope`, never cast, `plan_id` nullable (`ON DELETE SET NULL`); `foreign_key_constraint` on both; `check_constraint`s on `minutes`/`block_count` per data-model.md § 2)
- [X] T008 [P] Create `lib/guitar_ritual/practice/fact.ex`: decode/validate a fact map (kinds, `date` ISO, `weekday`, `state.blocks` keys UUID + `remaining_ms`/`completed` per data-model.md `practice_day_states.blocks`, `focus_block_id`, `saved_at`, `session_id`, session `blocks` 1–30 with durations per data-model.md § 5) returning `{:ok, fact} | {:invalid, field}` with field in `:kind | :date | :weekday | :state | :block_id | :session_id | :blocks`
- [X] T009 Create `lib/guitar_ritual/practice.ex` with `record_fact/2` for all four kinds (LWW upsert `WHERE saved_at <= EXCLUDED.saved_at`; `block_restarted` removes from `counted_block_ids`; `session_completed` under `FOR UPDATE` computing `new = blocks − counted`, insert with `ON CONFLICT DO NOTHING`; foreign `plan_id` → `NULL`; date ≤ utc_today+1; `FaultInjection.maybe_fail!(:practice_fact)` first; `log: false`) per contracts/practice-context.md and research R-09
- [X] T010 Add `open/3`, `open_day/3`, `list_sessions/2`, `day_totals/2` to `lib/guitar_ritual/practice.ex` (date window `[utc_today−1, utc_today+1]`, rest-day `practiced_weekday` = most recently saved other weekday, `{:empty, weekday}`, `:no_plan`) per contracts/practice-context.md and R-13
- [X] T011 [P] Create `lib/guitar_ritual/practice/workers/prune_day_states.ex` (Oban, queue `default`, `max_attempts: 3`, deletes `date < utc_today − 3`, never touches sessions)
- [X] T012 [P] Create `test/support/practice_fixtures.ex` (plan with blocks per weekday, day state and fact builders)
- [X] T013 [P] Tests `test/guitar_ritual/practice/constraints_test.exs` (CHECKs and unique `(user_id, date, weekday)` reject bad direct inserts) and `test/guitar_ritual/practice/workers/prune_day_states_test.exs`
- [X] T014 [P] Tests `test/guitar_ritual/practice/ownership_test.exs` (foreign `plan_id` stored `NULL`; user A never reads/changes B's states or sessions)
- [X] T015 Context tests `test/guitar_ritual/practice_test.exs`: LWW older `saved_at` never overwrites and never touches counted set; same fact twice → 1 record; two `session_completed` with different ids for same blocks → 1 record; 60 → restart 5-min block → record 2 `{1, 5}`, `day_totals` `%{sessions: 2, minutes: 65}`; added block → new record; record date = fact date (midnight); `open`/`open_day` shapes, rest day + last chosen weekday, date window
- [X] T016 In `lib/guitar_ritual_web/router.ex` add the `:practice_json` pipeline and `POST /practice/facts`; create `lib/guitar_ritual_web/controllers/practice_fact_controller.ex` (200 ok/duplicate, 422 with field, 401 JSON without redirect, 403 bad CSRF, 503 on DB error; ≤ 64 KB; no payload logging) per contracts/practice-protocol.md § 2
- [X] T017 [P] Test-only routes (compiled with `:test_routes`) `POST /__test__/practice/fail-next-fact`, `GET /__test__/practice/sessions`, and extend `/__test__/plans/seed` with per-group `instructions`/`notes`/`tools` in `lib/guitar_ritual_web/router.ex` and `lib/guitar_ritual_web/controllers/test_support_controller.ex` (R-18)
- [X] T018 [P] Tests `test/guitar_ritual_web/controllers/practice_fact_controller_test.exs` (all status codes via fail-next-fact for 503), `test/guitar_ritual_web/practice_logging_test.exs` (sentinel never logged), and extend `test/guitar_ritual/production_build_test.exs` (`/__test__/practice/*` absent in prod)

### Client

- [X] T019 [P] Extract `todayFor` from `assets/js/plan/model.ts` into new `assets/js/time_zone.ts`, add `localDateFor(now, zone) → {date, weekday}` with São Paulo fallback, re-import in `plan/model.ts` (R-03); test `assets/test/time_zone.test.ts` (UTC−3 at 2026-12-09T01:30Z → 2026-12-08 Tue; bad zone → São Paulo)
- [X] T020 [P] Create `assets/js/practice/store.ts`: IndexedDB adapter (DB `guitar-ritual` v1, stores `day_states` key `owner|date|weekday` and `outbox` auto-increment per data-model.md § 4), in-memory fallback with one-time "cannot store" notice flag, deletion of other-date entries on load
- [X] T021 Create `assets/js/practice/outbox.ts`: ordered single-flight sender under Web Lock `guitar-ritual-outbox` (visible-tab fallback), `owner_id` tagging via `session_owner.ts`, coalescing of consecutive `day_state` facts, 200/422 removal, 401/403 hold, 5xx/network/10 s timeout backoff 1→30 s, retry on `online`/`reconnected`/page load, `hasPending()` + change subscription, app-wide `beforeunload` (R-08, R-14; practice-protocol.md § 3)
- [X] T022 Test `assets/test/practice_outbox.test.ts` (in-order single flight; coalesce; backoff; 401 holds; 422 drops; other owner never sent; resend after timeout no duplicate) using an in-memory store adapter
- [X] T023 In `assets/js/app.ts` call `startOutbox()` on pages with `body[data-user-id]`
- [X] T024 [P] Add `practice.*` client keys (all strings of ui-practice-screen.md §§ 2–8 incl. plurals via `tn`) to `assets/js/i18n/locales/pt-BR.json` and server `practice.*` strings to `priv/gettext/default.pot` + `priv/gettext/pt_BR/LC_MESSAGES/default.po`/`errors.po`; run `mix gettext.extract --merge`; extend `test/guitar_ritual_web/catalog_coverage_test.exs`

**Checkpoint**: Facts can be posted, applied idempotently and queued on the device. Stories can begin.

---

## Phase 3: User Story 1 — Practice today's blocks with a timer (P1) 🎯 MVP

**Goal**: Open Practice, see today's blocks, run timers, complete blocks, see the summary and get exactly one recorded session.

**Independent Test**: Plan with today = 10/15/5 min: start/pause, complete 1, skip 2 via 3, return to 2 → summary "3 blocos · 30 min"; exactly one record dated today (`/__test__/practice/sessions`).

### Tests for User Story 1

- [X] T025 [P] [US1] `assets/test/practice_timer.test.ts`: countdown from duration, pause keeps time, seconds rounded up, 10-min run with 3 min hidden → |shown − real| ≤ 1 s, crash restore ≤ real remaining (checkpoint − 1 s)
- [X] T026 [P] [US1] `assets/test/practice_session.test.ts`: initial focus, `nextPending` wrap, derived state text, progress/restart lowers, `pendingCompletion` counts only uncounted blocks
- [X] T027 [P] [US1] `assets/test/practice_chime.test.ts` with fake `AudioContext`: scheduled at deadline on audio clock, cancelled on pause/select/complete/restart, blocked → `data-sound="blocked"`
- [X] T028 [P] [US1] `assets/test/practice_engine.test.ts`: DOM ids from ui-practice-screen.md, `aria-pressed`, announcements, zero message re-shown without sound, `textContent` rendering
- [X] T029 [P] [US1] `test/guitar_ritual_web/live/practice_live_test.exs`: `#practice-no-plan` + `#practice-no-plan-link`, `#practice-engine` hook attrs, `load` reply via `render_hook` + `assert_reply`, `invalid`/`retry` statuses
- [X] T030 [P] [US1] Playwright `e2e/support/practice.ts` helpers (open practice, seed, fail-next-fact, sessions query, visibility emulation) and specs `e2e/tests/practice-today.spec.ts` (SC-002: 2 actions), `practice-timer.spec.ts` (`page.clock`: 3 min hidden, 10-min drift ≤ 1 s, zero → `#practice-zero` + `#practice-alert` + `data-sound`), `practice-performance.spec.ts` (30 blocks, `#practice-start` < 2 s)

### Implementation for User Story 1

- [X] T031 [P] [US1] Create `assets/js/practice/timer.ts` (wall-clock deadline `endsAt`, 250 ms display refresh, immediate refresh on `visibilitychange`/`pageshow`/`focus`, clamp `[0, duration]`, injectable clock) per R-05
- [X] T032 [P] [US1] Create `assets/js/practice/chime.ts` (`AudioContext` resumed in the Start handler, two-oscillator synthesized chime scheduled at `currentTime + remaining`, cancel API, sound status) per R-06
- [X] T033 [US1] Create `assets/js/practice/session.ts`: model per data-model.md § 6 (entries, focus, derived block status, totals/progress, `nextPending`, `pendingCompletion`, initial focus on a fresh day, view transitions session ↔ summary)
- [X] T034 [US1] Rewrite `lib/guitar_ritual_web/live/practice_live.ex`: no-plan shell, live regions `#practice-status`/`#practice-alert`, `#practice-engine` (`phx-hook="PracticeEngine" phx-update="ignore"`, `data-sound`, `data-view`), `handle_event("load", …)` calling `Practice.open/3` with replies per practice-protocol.md § 1 (`no_plan`, `invalid`, `retry`, `ok`); Gettext strings; wrap in `<Layouts.app …>`
- [X] T035 [US1] Create `assets/js/practice/engine.ts` hook (`mounted`: compute date once via `localDateFor`, `load` with retry backoff, render header/progress/list/focus/timer/start-pause-restart-complete/zero message/summary view, focus management, announcements, local mirror writes + outbox enqueue of `day_state`/`block_completed`/`session_completed` on every state-changing action and on `pagehide`/hidden; `disconnected`/`reconnected` do not recompute date; `destroyed` cleanup) per ui-practice-screen.md §§ 1–5 and R-02, R-07, R-10, R-12
- [X] T036 [US1] Register `PracticeEngine` in `assets/js/app.ts` hooks
- [X] T037 [P] [US1] Practice layout CSS in `assets/css/app.css` (one column < 768 px, two ≥ 768 px, 44 px targets, focus ring, progress, state icons, `prefers-reduced-motion`, no horizontal scroll at 320 px) keeping the Tailwind v4 import header unchanged

**Checkpoint**: US1 fully functional and testable alone (MVP).

---

## Phase 4: User Story 2 — Leave, plan changes, connection drops (P2)

**Goal**: Progress survives leaving, plan edits, offline and midnight; completions are stored exactly once.

**Independent Test**: Complete 1 of 3, leave 4:00 on another, reload → same state; edit plan and reopen; go offline, complete a block, go online → saved once.

### Tests for User Story 2

- [X] T038 [P] [US2] Extend `assets/test/practice_session.test.ts` with `mergeState` (add pending / remove / cap remaining to new duration / completed kept / focus fallback) and extend `practice_timer.test.ts` with crash-restore cases; extend `practice_engine.test.ts` with pending markers (`#practice-sync`, per-block marker), "salvo" announcement, storage-unavailable notice
- [X] T039 [P] [US2] Playwright specs `e2e/tests/practice-leave.spec.ts` (US2-1/2: same day restore; next day all pending), `practice-midnight.spec.ts` (`timezoneId` America/Sao_Paulo, clock 23:50, offline/online 00:05, complete 00:10 → previous date), `practice-offline.spec.ts` (`setOffline`, "pendente", `beforeunload`, reconnect → 1 record; fail-next-fact retried, still 1 record), `practice-plan-change.spec.ts`, `practice-two-tabs.spec.ts` (two pages, 1 record, latest state)

### Implementation for User Story 2

- [X] T040 [US2] Add `mergeState(blocks, savedState)` and restore-from-checkpoint logic (running block restored paused at `checkpoint − 1 s`, floor 0; newer of local mirror vs server by `saved_at`; other-date entries ignored) to `assets/js/practice/session.ts` and `timer.ts` per R-07, R-11
- [X] T041 [US2] In `assets/js/practice/engine.ts`: 1 s checkpoint writes while running, apply restore + merge on `load`, per-block and header pending markers (icon + text), polite announcements for pending/saved, zero/alert messages for offline, 401 sign-in link, 422 rejected message (ui § 8), `reconnected` triggers outbox flush without recomputing the date
- [X] T042 [US2] Run `pendingCompletion` once after load/merge (day found fully completed with uncounted blocks → enqueue one `session_completed`), and drop counted ids of removed blocks locally only, in `assets/js/practice/engine.ts` per R-10, R-11
- [X] T043 [US2] Verify `Practice.open/3` returns current-plan blocks plus server state (state for the practiced weekday only, never another date) in `lib/guitar_ritual/practice.ex` and add a `practice_test.exs` case for plan change + midnight date window

**Checkpoint**: US1 and US2 work independently.

---

## Phase 5: User Story 3 — Rest day, already finished, no tool (P3)

**Goal**: Edge openings are understandable and recorded correctly.

**Independent Test**: Empty today → choose another day; all completed → summary → restart one → second record; block without tools → panel message.

### Tests for User Story 3

- [X] T044 [P] [US3] Extend `assets/test/practice_engine.test.ts` (rest picker with `aria-disabled` empty days, `#practice-choose-day`, offline `#practice-rest-offline`, tools panel both states, summary → session on restart) and `test/guitar_ritual_web/live/practice_live_test.exs` (`load_day` replies `ok`/`empty`/`no_plan`/`invalid`/`retry`)
- [X] T045 [P] [US3] Playwright specs `e2e/tests/practice-rest.spec.ts` (picker → Wednesday → reload reopens + `#practice-choose-day`; all-empty plan → plan link; no plan → `#practice-no-plan`), `practice-summary.spec.ts` (all completed on open → summary; restart 5-min block → record `{1, 5}`, day totals 65 min; removed pending block → summary + 1 record), `practice-tools.spec.ts` (`#practice-tools-plan-link`; metronome listed by name), `practice-a11y.spec.ts` (axe in every view at 320 and 1280 px, keyboard-only US1, 44 px targets, reduced motion, XSS-shaped instructions/notes literal)

### Implementation for User Story 3

- [X] T046 [US3] Add `handle_event("load_day", …)` to `lib/guitar_ritual_web/live/practice_live.ex` calling `Practice.open_day/3` with replies per practice-protocol.md § 1
- [X] T047 [US3] In `assets/js/practice/engine.ts` add: rest-day view (`#practice-rest`, `#practice-rest-days`, `#practice-rest-day-<n>`, all-empty note + `#practice-rest-plan-link`, offline `#practice-rest-offline`), practiced-day header and `#practice-choose-day`, `load_day` call with retry, summary-on-open and restart-from-summary flow, `block_restarted` fact enqueue, tools panel (`#practice-tools`, `#practice-tools-plan-link`), summary link `#practice-summary-plan-link`
- [X] T048 [P] [US3] CSS for rest picker, summary and tools panel in `assets/css/app.css`

**Checkpoint**: All user stories independently functional.

---

## Phase 6: Polish & Cross-Cutting Concerns

- [X] T049 [P] Extend `test/guitar_ritual_web/navigation_test.exs` for the Practice destination and confirm `/plan` "Praticar hoje" link reaches the session
- [X] T050 Manual timing measurement from quickstart § 5 on a phone and a desktop browser; log date, devices, browsers and measured difference in `docs/operations/performance-log.md` (Principle III) — waived by operator (not necessary now; manual device measurement not performed)
- [X] T051 [P] Re-run `mix gettext.extract --merge` and confirm `catalog_coverage_test.exs` passes with all `practice.*` keys
- [X] T052 Run `scripts/check.sh` and `mix precommit`; fix every pending issue; walk through quickstart § 6

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2** (T005 needs T001; T009–T010 need T005–T008; T016 needs T009; T021 needs T020; T022 needs T021; T023 needs T021) → stories.
- **US1** (Phase 3) depends only on Phase 2. T033 needs T031/T032 interfaces; T035 needs T031–T034; T036 needs T035.
- **US2** (Phase 4) builds on US1's engine/session files (T040–T042 edit the same files as T033/T035), so run after US1.
- **US3** (Phase 5) builds on US1's engine; independent of US2 except shared `engine.ts` edits (sequence T047 after T041/T042 if done in parallel branches).
- **Polish** after all stories.

```text
Setup → Foundational ─┬─▶ US1 (MVP) ─┬─▶ US2 ─┐
                       │               └─▶ US3 ─┴─▶ Polish
```

## Parallel Execution Examples

- Phase 2: T004, T006, T007, T008, T011, T012, T019, T020, T024 touch different files and can run together; then T013/T014/T017/T018 once their targets exist.
- US1: T025–T030 (all tests) in parallel; T031, T032, T037 in parallel.
- US2/US3 tests (T038/T039, T044/T045) in parallel within each phase.

## Implementation Strategy

- **MVP**: Phase 1 + Phase 2 + Phase 3 (US1) — today's session with timer, completion, summary and exactly-once record. Validate with the US1 independent test and `practice-today`/`practice-timer` Playwright specs.
- **Increment 2**: US2 (persistence, merge, offline, midnight). **Increment 3**: US3 (rest day, re-completion, tools).
- Finish with Phase 6; run `mix precommit` before handover.

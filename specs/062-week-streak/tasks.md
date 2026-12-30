---

description: "Task list for Practice week streak (062)"
---

# Tasks: Practice week streak

**Input**: Design documents from `/specs/062-week-streak/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-11), data-model.md, contracts/
(`progress-streak-context.md`, `practice-streak-protocol.md`, `ui-streak.md`), quickstart.md

**Tests**: Included. The plan, the contracts and SC-003/SC-006 require ExUnit, Vitest and targeted
Playwright tests. Browser runs use only `npm --prefix e2e run test:only -- <pattern>`; never the full
suite (AGENTS.md). Final gate: `scripts/check.sh fast`.

**Organization**: Grouped by user story. No table, column or migration is added (FR-014, FR-020).
Constraint citations point to `data-model.md` and the exact `Entity.field`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1 (summary), US2 (Progress block), US3 (weeks, zones, offline edges)

## Path Conventions

Phoenix monolith: server in `lib/fretmonk/` and `lib/fretmonk_web/`, client in `assets/js/`, tests in
`test/`, `assets/test/` and `e2e/tests/`, design docs in `docs/system-design/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Copy catalogs both stories read. PT and EN together (FR-018).

- [X] T001 [P] Add the server Gettext entries `progress.streak.*` listed in `contracts/ui-streak.md` § 3 (heading, current, current.label, longest, longest.label, keep, ended, invite, days, day.practiced, day.today, day.today_practiced, failed; `current`, `longest` and `ended` use `ngettext`) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` (check the domain file names used by existing entries); avoid every banned word of `contracts/ui-streak.md` § 3 and any `!`
- [X] T002 [P] Add the client keys `practice.summary.streak.{current,longest,days,day.practiced,day.today,day.today_practiced,saved}` (`current` and `longest` with plural forms) to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json` per `contracts/ui-streak.md` § 3; reuse the existing weekday-name entries

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Pure streak rules, the two read functions and test seeding. Blocks every story.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T003 Create `lib/fretmonk/progress/streak.ex` with pure `compute/2` and `state/1` per `contracts/progress-streak-context.md`: figures `ever?`, `current_counts?`, `run_before`, `current`, `longest`, `last_run` follow `data-model.md` Streak figures (§ 2.2) and state per Streak state (§ 2.3: `:none | :running | :pending | :ended`); consecutive weeks iff `Date.diff(b, a) == 7` (FR-024); no DB, no tier
- [X] T004 [P] Write `test/fretmonk/progress/streak_test.exs` with ≥ 12 histories (SC-003): weekends only, one-week gap, year turn, 2026 (53 ISO weeks), ≥ 100 weeks, older longer run (7 then 3), future-week session ignored, Monday with no session yet, first session ever, two sessions on one day; assert invariants of `contracts/progress-streak-context.md` (`longest >= current`, `current > 0 -> last_run == current`, `ever? == (mondays != [])`)
- [X] T005 Add `streak/2` and `streak_snapshot/2` to `lib/fretmonk/progress.ex` per `contracts/progress-streak-context.md`: one indexed query of counted Mondays with `practice_sessions.date <= week.sunday` and one of distinct dates in the base week (`data-model.md` `practice_sessions.date`, Practice week § 2.1), scoped to `scope.user.id`, `log: false`, no tier, tempo or sample-week reads (FR-015, FR-022, FR-026); `streak/2` returns the Progress view model (§ 2.5) including the seven week days (§ 2.4, no "missed" state); `streak_snapshot/2` uses `Date.beginning_of_week(date, :monday)` and returns the JSON-ready map of Streak snapshot (§ 3: `week`, `practiced`, `run_before`, `longest`, `last_run`, `ever`; `practiced` weekdays 1–7 of `week`); DB errors raise for callers to rescue
- [X] T006 [P] Write `test/fretmonk/progress/streak_query_test.exs`: session dated Sunday counts for that week in the Progress zone, Free account with 40 weeks (no tier filter), deleted plan keeps the streak, tempo entries only → `:none`, another user's sessions never counted, a session in a later week ignored (FR-025)
- [X] T007 Add test-build route `POST /__test__/practice/sessions/seed` in `lib/fretmonk_web/router.ex` (inside the existing `/__test__` scope) and its action in `lib/fretmonk_web/controllers/test_support_controller.ex`: inserts completed `practice_sessions` rows (user, dates) for the signed-in test account; add a case in `test/fretmonk_web/controllers/test_support_controller_test.exs`
- [X] T008 [P] Add `seedCompletedSessions(page, dates)` helper to `e2e/support/progress.ts` calling the route of T007

**Checkpoint**: `mix test test/fretmonk/progress` green; stories can start.

---

## Phase 3: User Story 1 - See the streak when a session ends (Priority: P1) 🎯 MVP

**Goal**: End-of-session summary shows current streak, longest streak and this week's days, session just finished already counted, online or offline.

**Independent Test**: Sessions in each of the last four weeks, none this week; finish a session; summary shows 5 weeks in a row, longest, today marked (SC-001). Offline with no snapshot shows "saved", no number.

### Tests for User Story 1

- [X] T009 [P] [US1] Write `assets/test/practice_streak.test.ts`: `projectStreak` cases of `data-model.md` § 3.1 (no snapshot or `week < W - 7` → saved; `week == W`; `week == W - 7` with and without `practiced`; `week > W` → saved), Sunday 23:59 vs Monday 00:01, year turn, device clock behind the snapshot, `renderStreak` ids of `contracts/ui-streak.md` § 2, and a banned-word scan of the `practice.summary.streak.*` keys in both locales
- [X] T010 [P] [US1] Write `assets/test/practice_streak_store.test.ts`: `getStreak`/`putStreak`/`removeOwner` on the memory store and fake IndexedDB, upgrade from `DB_VERSION` 1 to 2 keeps existing stores
- [X] T011 [P] [US1] Extend `test/fretmonk_web/live/practice_live_test.exs`: `load` ok reply carries `streak` (Streak snapshot § 3 fields), `streak: nil` when `Progress.streak_snapshot/2` raises and the reply is otherwise unchanged (FR-021), `no_plan`/`invalid`/`retry` replies have no `streak`; `streak` event replies `ok` / `invalid` (bad or out-of-window date) / `retry` per `contracts/practice-streak-protocol.md` § 2
- [X] T012 [P] [US1] Write `e2e/tests/practice-streak-summary.spec.ts` (group `practice`, by name): online five-week scenario (US1-1, US1-3, US1-6), second session same week keeps the count (US1-2), offline summary counts the session with no error (US1-4), fresh profile offline shows `#practice-summary-streak-saved` (US1-5), summary redraws from the server figures after the fact is confirmed (FR-023), no focus move

### Implementation for User Story 1

- [X] T013 [P] [US1] Create `assets/js/practice/streak.ts`: types `StreakSnapshot`, `StreakView`, pure `projectStreak(snapshot, today, localDates)` per `data-model.md` § 3.1 and `renderStreak(view, "compact")` producing the ids of `contracts/ui-streak.md` § 2 (`practice-summary-streak-{current,longest,days,day-N,saved}`, `data-kind`), day text for assistive technology from catalog keys (FR-019)
- [X] T014 [US1] Update `assets/js/practice/store.ts`: `DB_VERSION` 2, new object store `streaks` (key `owner_id`), `getStreak`, `putStreak`, `removeOwner` also deleting the `streaks` row, in both IndexedDB and memory implementations; fall back to memory when the store cannot open (`contracts/practice-streak-protocol.md` § 3)
- [X] T015 [US1] In `lib/fretmonk_web/live/practice_live.ex`: add `streak` to the `load` ok reply in `opening_reply` from `Progress.streak_snapshot(scope, date)` rescued to `nil`; add `handle_event("streak", %{"date" => date}, socket)` replying `ok` / `invalid` (validate with `Practice.date_in_window?/1`) / `retry` (rescue DB errors) per `contracts/practice-streak-protocol.md` §§ 1–2; log no payload
- [X] T016 [US1] Update `assets/js/practice/engine.ts`: keep the snapshot from `load` per account in the `streaks` store; collect dates of pending `session_completed` facts of this week from the outbox (research R-07); on summary compute `projectStreak`; after the outbox confirms `session_completed` (`ok` or `duplicate`) and on `reconnected` while the summary shows, push `streak {date}`, store the reply and redraw `#practice-summary-streak` in place without moving focus or announcing (FR-023); a `retry`/`invalid` reply keeps the projection silently
- [X] T017 [US1] Update `assets/js/practice/render.ts`: `renderSummary` inserts `<div id="practice-summary-streak">` after `#practice-summary-line` and before `#practice-summary-tempos` using `renderStreak`; the summary still opens when streak data is missing (FR-021)
- [X] T018 [US1] Add `week-streak` styles with `--fm-*` tokens only to `assets/css/app.css`: practiced = check shape, today = ring + visible label, neutral = small dot, seven days in one row from 320 points (each ≥ 36 points), no transitions under reduced motion, no danger or warning color (`contracts/ui-streak.md` § 4)
- [X] T019 [US1] Run `mix test test/fretmonk_web/live/practice_live_test.exs`, `npm --prefix assets test -- streak`, then `npm --prefix e2e run test:only -- practice-streak-summary` and fix failures

**Checkpoint**: US1 works alone, offline and online.

---

## Phase 4: User Story 2 - Read the streak on the Progress screen, in any state (Priority: P1)

**Goal**: Progress screen shows the streak block above the week bar in all four states (running, pending, ended, none), unaffected by week navigation, failing in isolation.

**Independent Test**: Four seeded accounts (running with session this week, running with none on a Wednesday, ended two weeks ago, never practiced); block matches US2 scenarios.

### Tests for User Story 2

- [X] T020 [P] [US2] Extend `test/fretmonk_web/live/progress_live_test.exs`: `#progress-streak[data-state]` for `running`, `pending` (keep note, no zero), `ended` (no current number, longest shown), `none` (invite only, no `#progress-streak-days`), `failed` (message shown while `#progress-stats` still renders, FR-021); `previous_week`/`next_week` and `?week=` leave the section unchanged (US2-6); Free account with 12-week old run shows longest 12 (US2-7); existing account with past sessions needs no action (US2-8); day items carry `data-practiced`/`data-today`; sample week never feeds the block (FR-026)
- [X] T021 [P] [US2] Write `test/fretmonk_web/streak_copy_test.exs`: scan every `progress.streak.*` entry of the Gettext catalogs (en and pt_BR, every plural form) for the banned words of `contracts/ui-streak.md` § 3 and `!` (SC-006)
- [X] T022 [P] [US2] Write `e2e/tests/progress-streak.spec.ts` (group `plans`, by name): the four states, today identified with text and shape, week controls leave the block unchanged, no horizontal overflow at 320 and 1440 points in light and dark (SC-007), keyboard focus order current → longest → days
- [X] T023 [P] [US2] Add a five-year daily-sessions case to `test/fretmonk/progress/performance_test.exs`: `Progress.streak/2` within the SC-004 budget (2 s)

### Implementation for User Story 2

- [X] T024 [US2] Add `<.week_streak>` function component to `lib/fretmonk_web/components/progress_components.ex` rendering `contracts/ui-streak.md` § 1 for the view model of `data-model.md` § 2.5: section ids, heading `progress-streak-heading`, stats (Card, Stat, Small marks), `<ol id="progress-streak-days" aria-label>` with seven items and assistive-technology text "practiced" / "today" / "today, practiced", state by shape and text not color alone (FR-019), plural copy with `ngettext`; no points, badges, share or repair controls (FR-017)
- [X] T025 [US2] Update `lib/fretmonk_web/live/progress_live.ex`: in `ensure_base/1` load `Progress.streak/2` once per connected mount against the base week with its own rescue setting a `streak_failed?` assign (never fails the rest of the screen); render `<.week_streak>` or the failure message after the header and loading/failed states and before `#progress-week-nav`; week navigation never reloads it
- [X] T026 [US2] Run `mix test test/fretmonk_web/live/progress_live_test.exs test/fretmonk_web/streak_copy_test.exs test/fretmonk/progress/performance_test.exs`, then `npm --prefix e2e run test:only -- progress-streak` and fix failures

**Checkpoint**: US1 and US2 both work; Progress and summary agree (FR-023).

---

## Phase 5: User Story 3 - Weeks, not days, and time zones, handled correctly (Priority: P2)

**Goal**: Weekend-only and rest-day practice keeps a streak; a session practiced Sunday and sent Monday counts for Sunday's week; year turns, 53-week years and DST do not break runs.

**Independent Test**: Seeded histories of SC-003 yield the expected current and longest in the block and the summary.

### Tests for User Story 3

- [X] T027 [P] [US3] Add Sunday-to-Monday cases to `assets/test/practice_streak.test.ts`: pending fact dated Sunday on a device date of Monday projects into the previous week (FR-012, FR-013); week boundaries in a non-default device zone
- [X] T028 [P] [US3] Add to `test/fretmonk/progress/streak_query_test.exs`: a session fact received on Monday with Sunday's `date` counts for Sunday's week; Progress zone fallback `America/Sao_Paulo`; DST-change weeks stay consecutive (FR-024)
- [X] T029 [US3] Add to `e2e/tests/practice-streak-summary.spec.ts` an offline Sunday-to-Monday scenario and to `e2e/tests/progress-streak.spec.ts` a weekends-only account keeping its streak, then run `npm --prefix e2e run test:only -- streak`

### Implementation for User Story 3

- [X] T030 [US3] Fix whatever T027–T029 expose in `lib/fretmonk/progress.ex`, `lib/fretmonk/progress/streak.ex` or `assets/js/practice/streak.ts`; if nothing fails, record "no change needed" in the PR description — **No change needed**: T027–T029 pass against the existing code (record in the PR description).

**Checkpoint**: all three stories independently verified.

---

## Phase 6: Polish & Cross-Cutting Concerns

- [X] T031 [P] Add § 31 "Week streak" to `docs/system-design/03-domain-components.md` (built from 02 § 5 Card, § 10 Stat, § 11 Small marks; states, ids, tokens) and update the Progress and Practice session rows in `docs/system-design/06-screens.md`; add the new client and server strings to `docs/system-design/strings.en-US.json` and `docs/system-design/strings.pt-BR.json` if those files list catalog keys
- [X] T032 [P] Confirm privacy and scope (FR-017, FR-020, FR-015): grep that `streak` appears in no publication, plan copy, public page, export or measurement event module and that `Fretmonk.Entitlements` is unchanged
- [X] T033 Run `npm --prefix e2e run test:only -- progress practice-summary design-conformance-layout` and `npm --prefix e2e run check:groups -- --union`; fix regressions
- [X] T034 Run `mix precommit` and `scripts/check.sh fast`; fix every pending issue (never the full browser suite)

### Pre-merge manual verification

Not checkbox tasks; for the reviewer (quickstart.md manual scenarios 1–8):

- Compare `/progress` and the session summary against `docs/system-design/screens/progress.png` and `screens/session.png` at 1440 and 320 points, both themes
- Screen-reader pass: current, longest, then each day's state in order, in PT and EN
- Offline summary in a real browser profile (DevTools offline) after the practice screen loaded and on a fresh profile

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 → stories → Phase 6. Phase 2 blocks all stories.
- Within Phase 2: T003 → T005; T004 after T003; T006 after T005; T007 → T008.
- US1 and US2 are independent after Phase 2 (distinct files except `assets/css/app.css`: T018 before T024 styling reuse, or coordinate); US3 follows US1 and US2 (it extends their tests).
- Within US1: T013, T014 first (parallel); T015 independent of them; T016 after T013–T015; T017 after T013; T019 last.
- Within US2: T024 → T025 → T026.

## Parallel Examples

- Phase 1: T001 ‖ T002.
- Phase 2: after T003, T004 ‖ T005; then T006 ‖ T007.
- US1 tests: T009 ‖ T010 ‖ T011 ‖ T012; implementation: T013 ‖ T014 ‖ T015.
- US2 tests: T020 ‖ T021 ‖ T022 ‖ T023.
- US1 (T013–T019) ‖ US2 (T024–T026) with two developers.

## Implementation Strategy

- **MVP**: Phase 1 + Phase 2 + US1 (summary). Ship-able alone.
- Then US2 (Progress block, where existing users first see their earned streak, SC-004), then US3 edge verification, then Polish.
- Validate each checkpoint with its targeted tests before moving on.

---

description: "Task list for Previous Weeks on the Progress Screen"
---

# Tasks: Previous Weeks on the Progress Screen

**Input**: Design documents from `/specs/028-previous-weeks/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-16), data-model.md, contracts/progress-context.md, contracts/ui-week-navigation.md, quickstart.md

**Tests**: Included. The spec (FR-012, SC-002, SC-006) and plan require automated ExUnit and Playwright verification.

**Organization**: Grouped by user story. No migration, no new dependency, no TypeScript change.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1..US4 from spec.md
- Paths are relative to the repository root. `data-model.md` is cited as `data-model.md` + `Entity.field`.

---

## Phase 1: Setup

**Purpose**: Confirm the environment and baseline before changing the 027 Progress code.

- [X] T001 Start the database (`docker compose up -d --wait db`) and run `mix test test/fretmonk/progress_test.exs test/fretmonk_web/live/progress_live_test.exs` to record the green 027 baseline; read `lib/fretmonk/progress.ex` and `lib/fretmonk_web/live/progress_live.ex` to confirm the names this plan extends (`resolve_week/3`, `week_summary/2`, `exercise_rows/1`, `count_tempos`)
- [X] T002 [P] Add the new msgids from contracts/ui-week-navigation.md section 4 (nav, previous, next, 4 label + 4 a11y patterns, `progress.month.short.1..12`, `progress.month.long.1..12`, past-week stat/chart wording, chart hint, empty current/past) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` with the exact EN/PT values from the contract

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Week model and context functions every story relies on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Extend the `week` type and `resolve_week/3` in `lib/fretmonk/progress.ex` with `current?: true` per data-model.md `Week.current?` and `Week.today_weekday`; update `@type week` and `@type summary` per contracts/progress-context.md
- [X] T004 Add `week_for/2` in `lib/fretmonk/progress.ex`: builds the week for a given Monday keeping the base `zone` and `today`, with `current?` and `today_weekday` (nil on past weeks) per data-model.md section 3
- [X] T005 Add pure `normalize_week/3` in `lib/fretmonk/progress.ex` implementing every row of the table in contracts/progress-context.md (ISO 8601 `YYYY-MM-DD` only; non-Monday → containing week; future → base Monday; before earliest → earliest; unparseable → base Monday; `canonical?` flag; base Monday string is non-canonical)
- [X] T006 Add `earliest_monday/2` in `lib/fretmonk/progress.ex`: one owner-scoped query computing `least()` of `users.inserted_at` converted to the device zone (data-model.md `users.inserted_at`), `practice_sessions.date` (data-model.md `practice_sessions.date`) and non-deleted `practice_tempo_entries.logged_at` (data-model.md `practice_tempo_entries.logged_at`, `practice_tempo_entries.deleted_at`), then the Monday of that date, never later than the base Monday; `log: false`
- [X] T007 Change the tempo count in `lib/fretmonk/progress.ex` to a half-open UTC range `[local Monday 00:00, local next Monday 00:00)` computed in PostgreSQL for the week's zone (R-06), excluding deleted entries (data-model.md `practice_tempo_entries.deleted_at`); extend `week_summary/2` with `current?` and `empty?` (data-model.md section 5) and make `today?` true only when `weekday == today_weekday`
- [X] T008 [P] Create `lib/fretmonk_web/week_label.ex` (pure `FretmonkWeb.WeekLabel`): `visible/2` and `accessible/2` taking `monday` and `today`, choosing same_month / cross_month / same_month_year / cross_year patterns per data-model.md section 7, month names from Gettext msgids only (R-07)
- [X] T009 [P] Write `test/fretmonk_web/week_label_test.exs`: EN and PT visible and accessible formats for same month, cross month, other-year same month, cross-year (SC-008 examples from quickstart.md section 3)
- [X] T010 Write `test/fretmonk/progress/week_navigation_test.exs`: `normalize_week/3` table, `earliest_monday/2` (sign-up only, older session, older tempo, deleted older tempo ignored, never later than current Monday), `week_for/2` shape
- [X] T011 Run `mix test test/fretmonk test/fretmonk_web/week_label_test.exs` and confirm the 027 `progress_test.exs` current-week results are unchanged

**Checkpoint**: Context and label module ready; user stories can start.

---

## Phase 3: User Story 1 - Browse earlier weeks (Priority: P1) 🎯 MVP

**Goal**: Previous/next week controls, label, per-week totals and chart, URL state, past-week wording.

**Independent Test**: With data in three weeks, open `/progress`, go back one week at a time checking label and numbers, then forward to the current week.

### Tests for User Story 1

- [X] T012 [P] [US1] Add to `test/fretmonk/progress_test.exs`: three seeded weeks return their own minutes, sessions, tempos and seven per-day values (SC-002); past weeks have no `today?` day (SC-004); Sunday 23:30 local tempo entry counts only in its own week for Asia/Tokyo and America/Sao_Paulo (US1-7); another user's data never appears (FR-015)
- [X] T013 [P] [US1] Add to `test/fretmonk_web/live/progress_live_test.exs`: `previous_week`/`next_week` change `#progress-week-label`, stat values and chart; `#progress-week-next` has `aria-disabled="true"` on the current week; `?week=` Monday, non-Monday, future, current Monday and unparseable values select and rewrite the address per contracts/ui-week-navigation.md section 1; two quick events step one week each from the last requested week; past weeks have no `data-today` day and `#progress-today-caption` uses the past wording; stat labels/notes and `#progress-chart-subtitle` use past-week wording
- [X] T014 [P] [US1] Add helpers for multi-week seeding to `e2e/support/progress.ts` and keyboard/history cases to `e2e/tests/progress.spec.ts`: Tab to previous, Enter, label changes, browser back/forward and reload restore the week (SC-007, FR-013)

### Implementation for User Story 1

- [X] T015 [US1] In `lib/fretmonk_web/live/progress_live.ex` add assigns `base_week`, `earliest_monday`, `requested_monday`, `has_data?` and implement `handle_params/3`: on connected mount resolve the base week, compute `earliest_monday/2`, call `normalize_week/3`, `push_patch(replace: true)` to the canonical path when not canonical, then load the week summary (R-01, R-03); add `week_path/1` with verified routes (`/progress` for current, `/progress?week=YYYY-MM-DD` otherwise)
- [X] T016 [US1] In `lib/fretmonk_web/live/progress_live.ex` add `handle_event("previous_week", ...)` and `handle_event("next_week", ...)` stepping ±7 days from `requested_monday` within `[earliest_monday, base_week.monday]` using `push_patch` (no-op out of bounds); assign label, summary and chart in one `handle_params/3` pass so they change together (R-02, FR-014)
- [X] T017 [US1] Add `week_nav/1` to `lib/fretmonk_web/components/progress_components.ex`: `<nav id="progress-week-nav">` with `#progress-week-previous`, `#progress-week-label` (`aria-live="polite"`, `aria-atomic="true"`, visible span `aria-hidden` + `.progress-sr-only` accessible sentence from `WeekLabel`), `#progress-week-next`; buttons use `.icon-button-circular-outline` with `<.icon name="hero-chevron-left|right">`, catalog `aria-label`s and `aria-disabled="true"` at bounds (R-11, R-12); render it above the stat tiles in `progress_live.ex`
- [X] T018 [US1] Apply past-week wording in `lib/fretmonk_web/components/progress_components.ex` and `progress_live.ex`: minutes label "Minutes", notes "in the week shown", `#progress-chart-subtitle` id and past subtitle, `#progress-today-caption` past text with no weekday, no `data-today` on past weeks; current-week texts unchanged
- [X] T019 [P] [US1] Style `.progress-week-nav`, the label and the unavailable state in `assets/css/app.css` with `--fm-*` tokens only (≥ 44-point targets, label wraps with `min-inline-size: 0`, dimmed via the disabled opacity token, no new motion, no `@apply`)
- [X] T020 [US1] Run the US1 tests (T012, T013) and `mix test test/fretmonk_web/live/progress_live_test.exs`, fixing failures

**Checkpoint**: User Story 1 works and is demonstrable as the MVP.

---

## Phase 4: User Story 2 - Honest empty and boundary weeks (Priority: P2)

**Goal**: Neutral empty-week message, navigation stopping at the earliest week, sample week unchanged, load-failure handling.

**Independent Test**: Go back to a week without data and check zeros plus message; keep going back until "previous week" is unavailable at the sign-up week.

### Tests for User Story 2

- [X] T021 [P] [US2] Add to `test/fretmonk/progress_test.exs`: empty week has `empty?: true`; a tempo-only week has `empty?: false`; weeks emptied by deleting entries (data-model.md `practice_tempo_entries.deleted_at`) show `empty?: true`
- [X] T022 [P] [US2] Add to `test/fretmonk_web/live/progress_live_test.exs`: `#progress-week-empty` on empty past week and on empty current week with history, absent on a tempo-only week; `#progress-week-previous` has `aria-disabled="true"` at the earliest week and does nothing; sign-up week shows zeros before sign-up; user with no data shows the sample week with no `#progress-week-nav` and `?week=` ignored without a redirect (R-13); week load failure shows `#progress-load-failed`, `#progress-retry` pointing to the requested week's path, the bar with the requested label and working controls, and no `#progress-stats`/`#progress-week`
- [X] T023 [P] [US2] Add to `e2e/tests/a11y.spec.ts` axe checks for current, past, empty, earliest and failed states, and to `e2e/tests/progress-layout.spec.ts` a 320-px check that the week bar does not overflow and buttons are ≥ 44 points

### Implementation for User Story 2

- [X] T024 [US2] Render `#progress-week-empty` in `lib/fretmonk_web/live/progress_live.ex` below the week bar when `summary.empty?` (data-model.md `summary.empty?`), plain secondary-text paragraph with `progress.empty.current` / `progress.empty.past`, no icon, link or accent color; style in `assets/css/app.css`
- [X] T025 [US2] In `lib/fretmonk_web/live/progress_live.ex` handle the sample state (no data ever): no week bar, `?week=` ignored and address left unchanged; handle load failure per FR-014: keep `week` and bar, set `summary` nil and `load_failed?`, retry `navigate` to `week_path(week)`, hide stats and chart, leave already-loaded exercise rows untouched
- [X] T026 [US2] Run the US2 tests (T021, T022) and fix failures

**Checkpoint**: Stories 1 and 2 work independently.

---

## Phase 5: User Story 3 - Per-exercise progress stays all-time (Priority: P2)

**Goal**: Exercise section identical across weeks and loaded once per mount.

**Independent Test**: Log entries for an exercise only in an old week; the exercise rows are identical on the current and past weeks.

### Tests for User Story 3

- [X] T027 [P] [US3] Add to `test/fretmonk/progress_test.exs`: `exercise_rows/1` returns identical first/last tempo, entry count and remaining distance regardless of week; an exercise with entries only outside the shown week still appears while the week's tempos total excludes them
- [X] T028 [P] [US3] Add to `test/fretmonk_web/live/progress_live_test.exs`: `#progress-rows` content is identical across three selected weeks (SC-006) and the rows are streamed once per mount

### Implementation for User Story 3

- [X] T029 [US3] In `lib/fretmonk_web/live/progress_live.ex` add `rows_loaded?` and stream `#progress-rows` only on the first successful load; week changes reload only the summary (R-09), keeping row order and content
- [X] T030 [US3] Run the US3 tests (T027, T028) and fix failures

**Checkpoint**: Exercise section verified independent of the selected week.

---

## Phase 6: User Story 4 - Years of history stay fast (Priority: P3)

**Goal**: Verified under 2 s per week with five years of data; no retention loss.

**Independent Test**: Seed five years of daily data and time current, mid and earliest weeks.

### Tests for User Story 4

- [X] T031 [P] [US4] Add bulk seed helpers (if needed) to `test/support/practice_fixtures.ex`
- [X] T032 [US4] Write `test/fretmonk/progress/performance_test.exs`: seed one user with 2026-01-05 … 2031-01-04 daily sessions, 5 tempo entries per day across ≥ 20 exercises (synthetic window due to the `practice_tempo_entries.logged_at` check, R-08, data-model.md `practice_tempo_entries.logged_at`); assert `week_summary/2` + `exercise_rows/1` < 2000 ms for the current week, a week ~2.5 years back and the earliest week; print timings
- [X] T033 [P] [US4] Add a retention test to `test/fretmonk/progress/week_navigation_test.exs`: running the configured Oban cron workers leaves `practice_sessions` and `practice_tempo_entries` row counts unchanged (FR-011)

### Implementation for User Story 4

- [X] T034 (no change needed: T032 passes, all weeks 57–81 ms) [US4] If T032 fails, adjust the queries in `lib/fretmonk/progress.ex` to use the existing indexes (`practice_sessions_user_id_date_index`, `practice_tempo_entries_user_logged_index`) and bound all aggregation to the week range; no full-history loading

**Checkpoint**: All user stories pass.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T035 [P] Update the Progress row in `docs/system-design/06-screens.md` with the week bar deviation and its states: current, past, empty, earliest, loading, error (FR-017)
- [X] T036 [P] Add `e2e/tests/progress-layout.spec.ts` checks for 1440 and 320 widths: no overflow, alignment, 44-point targets; confirm PT and EN labels render
- [X] T037 Run `mix gettext.extract --merge` and verify no missing or fuzzy entries for the new msgids in both catalogs
- [X] T038 Run the quickstart.md validation steps (ExUnit, performance, label, LiveView, Playwright)
- [X] T039 Run `mix precommit` and fix every pending issue

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2** (blocks all stories) → **Phases 3–6** → **Phase 7**.
- **US1** depends only on Phase 2. **US2** builds on the US1 LiveView (T015–T018). **US3** builds on T015. **US4** depends only on Phase 2 (context functions).
- Within a story: tests first (they should fail), then implementation. T003 → T004–T007 (same file, sequential); T015 → T016 → T017/T018; T024/T025 after T015.

## Parallel Opportunities

- Phase 2: T008 and T009 (label module and test) in parallel with the `progress.ex` chain.
- US1: T012, T013, T014 together; T019 (CSS) alongside T017/T018.
- US2: T021, T022, T023 together.
- US3: T027 and T028 together. US4 (T031–T033) can run in parallel with US2/US3 once Phase 2 is done.
- Polish: T035 and T036 together.

## Implementation Strategy

- **MVP**: Phase 1 + Phase 2 + Phase 3 (US1) — browse weeks with label, totals, chart and URL state. Validate, then add US2 (edges), US3 (all-time exercise verification), US4 (performance proof), then Polish.
- Commit after each phase checkpoint.

### Pre-merge manual verification

These steps need a person and are not task checkboxes. The operator performs them before merging and records the results in the PR description (quickstart.md § 6).

- Compare the `/progress` screen, including the new week bar, with `docs/system-design/screens/progress.png` at 1440 wide, and check it at 320 wide (Principle VIII).

---

description: "Task list for the Weekly Progress Screen"
---

# Tasks: Weekly Progress Screen

**Input**: Design documents from `/specs/027-progress-screen/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/progress-context.md, contracts/ui-progress-screen.md, quickstart.md

**Tests**: Included. SC-002 requires the scenarios of the three user stories to pass as automated acceptance checks, and plan.md lists the test files.

**Organization**: Grouped by user story. No migration or schema change (data-model.md §1).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1 (week totals and chart), US2 (per-exercise rows), US3 (navigation, summary link, empty state)
- Field constraints are defined in `data-model.md`; tasks cite `data-model.md` + `Entity.field` instead of repeating them.

## Path Conventions

Phoenix monolith: `lib/fretmonk/` (domain), `lib/fretmonk_web/` (web), `assets/js/` (client), `test/`, `e2e/`, `priv/gettext/`, `docs/system-design/`.

---

## Phase 1: Setup

**Purpose**: Skeleton files so later tasks touch distinct files.

- [X] T001 Create empty module skeletons with `@moduledoc` for `Fretmonk.Progress` in `lib/fretmonk/progress.ex`, `Fretmonk.Progress.Meter` in `lib/fretmonk/progress/meter.ex` and `Fretmonk.Progress.Sample` in `lib/fretmonk/progress/sample.ex`
- [X] T002 [P] Extract the public `Fretmonk.Practice.date_in_window?/1` from the private `check_window/2` in `lib/fretmonk/practice.ex` (no behavior change for Practice; contracts/progress-context.md last section) and keep existing practice tests green
- [X] T003 [P] Extend test fixtures in `test/support/practice_fixtures.ex` with helpers to create completed sessions with an explicit `date`/`minutes`, and tempo entries with explicit `logged_at`, `inserted_at`, `deleted_at`, `bpm` and exercise (including entries of a since-deleted exercise with frozen `exercise_name`)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Request context, route and LiveView shell shared by all stories.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 Implement `Fretmonk.Progress.resolve_week/3` in `lib/fretmonk/progress.ex`: zone validated against `pg_timezone_names` with fallback `America/Sao_Paulo`, `today` validated with `Practice.date_in_window?/1` with fallback to `Fretmonk.Clock.utc_now()` converted in PostgreSQL, Monday/Sunday/`today_weekday` per research.md R-04/R-05; all Repo calls `log: false`
- [X] T005 [P] Write `resolve_week/3` tests in `test/fretmonk/progress_test.exs`: unknown/empty/nil zone → America/Sao_Paulo (US1 #9), malformed or out-of-window `today`, Monday/Sunday bounds, results identical with DB session zone `UTC` and `Pacific/Kiritimati` (SC-006)
- [X] T006 [P] Add `connectZoneParams()` to `assets/js/time_zone.ts` returning `{time_zone, today}` (zone `""` when unavailable; `today` via existing `localDateFor`, fallback zone America/Sao_Paulo) and add tests in `assets/test/time_zone.test.ts`
- [X] T007 Change the LiveSocket `params` option in `assets/js/app.ts` to a function returning `_csrf_token` plus `connectZoneParams()` (depends on T006)
- [X] T008 Add `live "/progress", ProgressLive` inside the `:frame` live_session in `lib/fretmonk_web/router.ex`
- [X] T009 Create `FretmonkWeb.ProgressLive` shell in `lib/fretmonk_web/live/progress_live.ex` with `<Layouts.frame>`: dead render shows `#progress-page-header`, `#progress-heading`, `#progress-practice-today` (link to `/practice`, ≥ 44 pt) and `#progress-loading` (`aria-busy="true"`, no numbers); connected mount reads `time_zone`/`today` connect params and calls `Progress.resolve_week/3`; page title from `page_title.progress`
- [X] T010 [P] Create `lib/fretmonk_web/components/progress_components.ex` module skeleton (stat tile, day chart, tempo row function components to be filled by stories) and import it in the LiveView
- [X] T011 [P] Add the shared Gettext msgids (`menu.progress`, `page_title.progress`, `progress.intro`, `progress.practice_today`, loading/failed texts) in `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` per contracts/ui-progress-screen.md §3
- [X] T012 [P] Add base progress layout styles on `--fm-*` tokens only (page container alignment, tiles `repeat(auto-fit, minmax(220px, 1fr))`, section flex `1 1 420px` / `2 1 520px`, reduced-motion rule, focus ring) in `assets/css/app.css`

**Checkpoint**: `/progress` renders header, Practice today and loading placeholder.

---

## Phase 3: User Story 1 - See this week's study totals (Priority: P1) 🎯 MVP

**Goal**: Three weekly totals and a seven-day chart with today marked in text, hover/focus values and a text alternative.

**Independent Test**: Seed sessions and tempo entries on different days, open `/progress`, check the three totals and per-day values (US1 #1–9).

### Tests for User Story 1

- [X] T013 [P] [US1] Add `week_summary/2` tests in `test/fretmonk/progress_test.exs` for US1 #1, #4, #5 (near-midnight entry in Asia/Tokyo vs America/Sao_Paulo, SC-006), #7, #8, week boundary Sunday/Monday, zero days, `bar_height` and `show_value?` rules, owner scoping (FR-015); #6 is covered by only completed sessions being stored
- [X] T014 [P] [US1] Add LiveView tests in `test/fretmonk_web/live/progress_live_test.exs` (with `put_connect_params`): dead render has `#progress-loading` and no `#progress-stats`; connected render shows `#progress-stat-minutes-value`, `#progress-stat-sessions-value`, `#progress-stat-tempos-value`, seven `#progress-day-N` with `aria-label`, `data-today`, `tabindex="0"`, `#progress-chart-alt`, `#progress-today-caption`

### Implementation for User Story 1

- [X] T015 [US1] Implement `Fretmonk.Progress.week_summary/2` (real mode only for now) in `lib/fretmonk/progress.ex`: minutes/sessions from `practice_sessions.date` between Monday and Sunday, tempos from non-deleted entries using `TempoEntry.logged_at` converted with `AT TIME ZONE` in the resolved zone and excluding rows with `TempoEntry.deleted_at` set (data-model.md `practice_tempo_entries`), seven `days` with `bar_height`/`show_value?`/`today?` per data-model.md §3
- [X] T016 [P] [US1] Add US1 Gettext msgids (`progress.stat.*`, `progress.chart.*`, weekday short/long names where missing, plurals via `ngettext`) to `priv/gettext/default.pot`, `en` and `pt_BR` `.po`
- [X] T017 [US1] Implement stat tile and day chart components in `lib/fretmonk_web/components/progress_components.ex` per contracts/ui-progress-screen.md §2 (ids `progress-stats`, `progress-stat-*`, `progress-week`, `progress-chart` `role="list"`, `progress-day-1..7` `role="listitem"` `tabindex="0"`, hover/focus "<day>: <n> min" tooltip, hidden `progress-chart-alt`, bold today label plus `progress-today-caption`, value above bar only for max day and today)
- [X] T018 [US1] Render the loaded week section in `lib/fretmonk_web/live/progress_live.ex`: call `week_summary/2` on connected mount, assign summary, rescue `DBConnection.ConnectionError`/`Postgrex.Error` into `#progress-load-failed` with retry link to `/progress`
- [X] T019 [P] [US1] Add chart and tile styles (bar heights from `bar_height`, today bold, tooltip on hover and `:focus-visible`, no transitions under `prefers-reduced-motion`, stacking at 420 per DS 04 §1.2, 320 px no overflow) in `assets/css/app.css`

**Checkpoint**: US1 independently testable; MVP delivered.

---

## Phase 4: User Story 2 - See per-exercise improvement (Priority: P1)

**Goal**: One row per exercise with last, target, first, entries, remaining and an accessible progress bar.

**Independent Test**: Log tempo entries for exercises and check each US2 scenario (80→104 of 120 gives bar 60 and "16 bpm to go").

### Tests for User Story 2

- [X] T020 [P] [US2] Write `test/fretmonk/progress/meter_test.exs` with every example row of the table in contracts/progress-context.md (including 80/81/120 → 3, no division by zero) plus property-style checks of the invariants in data-model.md §4
- [X] T021 [P] [US2] Add `exercise_rows/1` tests in `test/fretmonk/progress_test.exs` for US2 #1–6, #8–10: first/last by `logged_at` with `inserted_at` tie-break, deleted entries ignored, deleted exercise grouped by frozen `exercise_name` with two same-name deleted exercises sharing a row and no target/bar, rename regroups under current name, target from last block in week order (max `plan_blocks.day`, then `plan_blocks.position`) else `exercises.default_target_bpm`, no active plan fallback, ordering by `first_at` then `NameKey.normalize/1`, owner scoping
- [X] T022 [P] [US2] Add LiveView tests in `test/fretmonk_web/live/progress_live_test.exs` for rows: `#progress-row-<key>`, bar with `aria-valuemin="0"`, `aria-valuemax="100"`, `aria-valuenow`, `aria-label`, `#progress-row-<key>-note`, reached state without "to go", deleted row with `-deleted` and no `-bar` element, row text escaped (Principle IV)

### Implementation for User Story 2

- [X] T023 [P] [US2] Implement `Fretmonk.Progress.Meter.fill/3` (integer round-half-up, clamp 0–100, `last >= target → 100`, `target <= first → 0`) and `reached?/2`/`remaining/2` helpers in `lib/fretmonk/progress/meter.ex`
- [X] T024 [US2] Implement `Fretmonk.Progress.exercise_rows/1` in `lib/fretmonk/progress.ex` per research.md R-07: group non-deleted entries by `TempoEntry.exercise_id` or frozen `TempoEntry.exercise_name`, current name from `Exercise.name`, target from `Block.target_bpm` of the active `Plan` (`Block.day`, `Block.position` max) else `Exercise.default_target_bpm` (all in data-model.md), `nil` target for deleted, fill via `Meter`, sort per data-model.md §4, stable `key` (`ex-<id>` / `deleted-<index>`, never the raw name)
- [X] T025 [P] [US2] Add US2 Gettext msgids (`progress.tempo.*`, `progress.row.*` with `ngettext` plurals on entry count, `progress.no_tempos`) to `priv/gettext/default.pot`, `en` and `pt_BR` `.po`
- [X] T026 [US2] Implement the tempo row component in `lib/fretmonk_web/components/progress_components.ex`: headline, `role="progressbar"` bar with min 0/max 100/value and full accessible name (`bar_label_to_go` / `bar_label_reached`), note sentence, "deleted" text mark, neutral styling when last < first, no bar/target for deleted rows
- [X] T027 [US2] Render `#progress-exercises` in `lib/fretmonk_web/live/progress_live.ex` with `<ul id="progress-rows" phx-update="stream">` fed by `stream(:rows, rows, reset: true)` and `#progress-no-tempos` text when real mode has sessions but no rows
- [X] T028 [P] [US2] Add row/bar styles (fill width from value, text never color-only, `min-width: 0` wrapping for long names, no bar transition under reduced motion) in `assets/css/app.css`

**Checkpoint**: US1 and US2 both work independently.

---

## Phase 5: User Story 3 - Reach Progress and get guidance when empty (Priority: P2)

**Goal**: Menu destination, summary link and the tagged sample week for users with no data.

**Independent Test**: Open the menu and the end-of-session summary and follow links; open Progress with a brand-new account.

### Tests for User Story 3

- [X] T029 [P] [US3] Update `test/fretmonk_web/navigation_test.exs`: Progress item after Gallery, href `/progress`, `aria-current="page"` and selected state on `/progress`
- [X] T030 [P] [US3] Add tests in `test/fretmonk/progress_test.exs` for `has_data?/1` and `week_summary/2` sample mode (US3 #3, #5: single session or single non-deleted entry of any week disables sample; deleting all entries returns sample) and in `test/fretmonk_web/live/progress_live_test.exs` for `#progress-sample-tag`, sample rows, `#progress-no-tempos` for sessions without entries (US3 #4) and `#progress-practice-today` present in every state (US3 #6)
- [X] T031 [P] [US3] Add a test in `assets/test/practice_render.test.ts` that the summary renders `#practice-summary-progress-link` with `href="/progress"`

### Implementation for User Story 3

- [X] T032 [P] [US3] Add the `:progress` destination after `:gallery` in `lib/fretmonk_web/navigation.ex` and make `ProgressLive` set `current_destination: :progress`
- [X] T033 [P] [US3] Implement `Fretmonk.Progress.Sample` in `lib/fretmonk/progress/sample.ex` (45/50/40 minutes Mon–Wed, 3 sessions, 7 tempos, three rows with catalog msgid names) and `Progress.sample_rows/0`
- [X] T034 [US3] Implement `Fretmonk.Progress.has_data?/1` and the `:sample` mode of `week_summary/2` in `lib/fretmonk/progress.ex` (real `today_weekday`, sample values from `Sample`)
- [X] T035 [US3] Render sample mode in `lib/fretmonk_web/live/progress_live.ex`: `#progress-sample-tag`, sample note variants (`progress.stat.*.note_sample`), sample rows from `Progress.sample_rows/0` through the same row component (depends on T034, T033)
- [X] T036 [P] [US3] Add the sample-tag and `progress.sample.exercise.*` msgids to `priv/gettext/default.pot`, `en` and `pt_BR` `.po`
- [X] T037 [P] [US3] Add the summary link in `assets/js/practice/render.ts` (`#practice-summary-progress-link` to `/progress`) and `practice.summary.progress_link` ("View progress" / "Ver progresso") in `assets/js/i18n/locales/en.json` and `assets/js/i18n/locales/pt-BR.json`

**Checkpoint**: All three stories functional.

---

## Phase 6: Polish & Cross-Cutting Concerns

- [X] T038 [P] Add Playwright seeding helpers in `e2e/support/progress.ts` (sessions, tempo entries, pinned clock, timezone)
- [X] T039 [P] Add `e2e/tests/progress.spec.ts`: menu → `/progress`, summary link → `/progress`, near-midnight entry with `timezoneId` `Asia/Tokyo` vs `America/Sao_Paulo`, each day reachable with Tab showing "<day>: <n> min", sample then real data
- [X] T040 [P] Add `e2e/tests/progress-layout.spec.ts`: no horizontal overflow at 320 px, targets ≥ 44 px, container alignment, 1440 px single view of totals (SC-001, SC-004)
- [X] T041 [P] Extend `e2e/tests/a11y.spec.ts` with axe checks for `/progress` sample and populated states
- [X] T042 [P] Update `docs/system-design/06-screens.md`: Progress route `/progress` → Built, states (loading, sample data, no tempo entries, populated, deleted exercise row, reached target, load failed) and the recorded deviations (fixed sample minutes regardless of weekday, empty-state wording vs control label)
- [X] T043 Run `mix gettext.extract --merge` and confirm PT/EN catalogs are complete with no fuzzy entries
- [X] T044 Run quickstart.md sections 1–4 and fix failures
- [X] T045 Run `mix precommit` and fix all pending issues

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 → stories → Polish.
- **US1** needs Phase 2 only. **US2** needs Phase 2 only (shares `progress_live.ex`, `progress_components.ex`, `progress.ex` and `app.css` with US1, so edits to those files serialize if done by one agent). **US3** needs Phase 2; T035 also needs the row component from US2 (T026) and `week_summary/2` from US1 (T015).
- Within a story: tests → domain (`progress.ex`/`meter.ex`) → components → LiveView.
- T007 depends on T006; T018 depends on T015, T017; T027 on T024, T026; T035 on T033, T034, T026.

## Parallel Examples

```text
Phase 2:  T005, T006, T010, T011, T012 together after T004
US1:      T013, T014, T016, T019 together; then T015 → T017 → T018
US2:      T020, T021, T022, T023, T025, T028 together; then T024 → T026 → T027
US3:      T029, T030, T031, T032, T033, T036, T037 together; then T034 → T035
Polish:   T038–T042 together
```

## Implementation Strategy

- **MVP**: Phases 1–3 (US1): totals and chart at `/progress`. Note that without US3 the screen has no menu entry or sample state, so ship US1+US2+US3 together for users; US1 alone is the demonstrable increment.
- **Incremental**: add US2 (rows), then US3 (navigation, summary link, sample week), then Polish.

### Pre-merge manual verification

These steps need a person and are not task checkboxes. The operator performs them before merging and records the results in the PR description (quickstart.md § 5).

- Compare the `/progress` screen with `docs/system-design/screens/progress.png` at 1440 wide, and check it at 320 wide (Principle VIII).

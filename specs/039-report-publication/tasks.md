---

description: "Task list for 039 Report a Publication"
---

# Tasks: Report a Publication

**Input**: Design documents from `/specs/039-report-publication/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (contexts.md, team-channel.md, ui.md), quickstart.md

**Tests**: Included. The constitution requires ExUnit coverage of server domain logic and Playwright coverage of UI flows (plan.md Constitution Check, Notes for `tasks`).

**Organization**: Grouped by user story. US1 (report flow) and US2 (forwarding) are both P1; the context from US1 is what US2 forwards, so US2 builds on the US1 server tasks.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US4, from spec.md
- Field constraints are cited as `data-model.md` `Entity.field`; the canonical rule is not restated.

## Path Conventions

Single Phoenix project: `lib/fretmonk/`, `lib/fretmonk_web/`, `priv/`, `config/`, `test/`, `e2e/`, `docs/`.

---

## Phase 1: Setup

**Purpose**: Configuration and dependencies for the new context. No new dependency is added.

- [X] T001 Add the `Fretmonk.Reports` config block (`channel`, `channel_url`, `channel_token`, `req_options`, `simulate`, `rate_max`, `rate_window_s`, `alert_count`, `alert_age_s`, per data-model.md § 7), the Oban `reports: 1` queue and the `{"* * * * *", Fretmonk.Reports.Workers.CheckBacklog}` cron entry in `config/config.exs`
- [X] T002 [P] Set per-environment values from data-model.md § 7 in `config/dev.exs` (`Channel.Simulated`, `REPORT_CHANNEL_SIMULATE`), `config/test.exs` (channel URL `https://channel.test/reports`, `req_options` plug `{Req.Test, Fretmonk.Reports.Channel}`) and `config/e2e.exs` (test route URL, self-signed TLS options)
- [X] T003 [P] Read `REPORT_CHANNEL_URL` and optional `REPORT_CHANNEL_TOKEN` in the prod block of `config/runtime.exs`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Tables, schemas and the form that every story needs.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 Generate the migration with `mix ecto.gen.migration create_publication_reports`, then create `publication_reports` and `report_backlog_alerts` in `priv/repo/migrations/<ts>_create_publication_reports.exs` exactly as data-model.md §§ 1–2: all columns (including the non-null snapshot columns `publication_reports.publication_title`, `publication_reports.publication_url`, `publication_reports.author_name`), the reason and comment check constraints (`publication_reports.reason`, `publication_reports.comment`), the FKs with their `ON DELETE` actions (`publication_reports.publication_id`, `publication_reports.reporter_id`), the three indexes, and the seeded one-row `report_backlog_alerts` (`report_backlog_alerts.id`, `report_backlog_alerts.alerted_at`). Run `mix ecto.migrate` and verify rollback/migrate
- [X] T005 [P] Create the `Fretmonk.Reports.Report` schema in `lib/fretmonk/reports/report.ex`: fields per data-model.md § 1 (`Report.id` generated server-side, `Report.reason` as `Ecto.Enum`, `Report.comment`, `Report.publication_title`, `Report.publication_url`, `Report.author_name`, `Report.forwarded_at`, `Report.inserted_at`), `create_changeset/2` that casts only `reason` and `comment` (programmatic fields set on the struct, data-model.md § 1 Changesets), and `reason_label_en/1` with the English labels of data-model.md § 4
- [X] T006 [P] Create the `Fretmonk.Reports.BacklogAlert` schema in `lib/fretmonk/reports/backlog_alert.ex` for `report_backlog_alerts` (data-model.md § 2)
- [X] T007 [P] Create the `Fretmonk.Reports.ReportForm` embedded schema in `lib/fretmonk/reports/report_form.ex`: `ReportForm.reason` required Ecto.Enum and `ReportForm.comment` trimmed, blank → `nil`, `String.length/1` limit, with the error message keys of data-model.md § 3
- [X] T008 [P] Create `test/support/reports_fixtures.ex`: helpers to build a published publication by another user (reuse `test/support/publications_fixtures.ex` and `accounts_fixtures.ex`), a report row and a payload
- [X] T009 Create the `Fretmonk.Reports` context skeleton in `lib/fretmonk/reports.ex` with `change_form/1` (contracts/contexts.md § 1; `action: :validate` only after the first submit) and `reported?/2` (any publication status; malformed id → `false`)

**Checkpoint**: Schema, form and read helpers exist; user stories can begin.

---

## Phase 3: User Story 1 - Report an inappropriate publication (Priority: P1) 🎯 MVP

**Goal**: A signed-in user reports another author's published plan from its gallery detail and sees the confirmation and a persistent "Report sent" state.

**Independent Test**: As B, report A's published plan with reason and comment; confirm the notice, the "Report sent" tag after reload, the stored row, that the plan is still listed, and that A sees nothing.

### Tests for User Story 1

> Write these first and confirm they fail.

- [X] T010 [P] [US1] ExUnit for `Reports.submit/4` happy path and validation in `test/fretmonk/reports_test.exs`: row stores snapshot columns (`Report.publication_title`, `Report.publication_url`, `Report.author_name`, `Report.reporter_name`), comment trimmed and blank stored as `nil` (`Report.comment`), missing reason → `{:error, changeset}` with nothing written, over-length comment refused, `reported?/2`, exactly one `ForwardReport` job enqueued with the row (`assert_enqueued`), and the publication still listed via `Fretmonk.Gallery`
- [X] T011 [P] [US1] LiveView test in `test/fretmonk_web/live/gallery_report_live_test.exs`: button `#gallery-report-button` shown to another user, panel opens (`#report-panel`, four `#report-reason-<code>` radios none checked), no-reason submit shows `#report-form-error` and keeps the comment, successful send shows `#report-received` and `#gallery-report-sent`, reload keeps the sent state, the author's view of the plan (`/gallery/publications/:id` and their publications list) contains no report indicator
- [X] T012 [P] [US1] Playwright `e2e/tests/gallery-report-flow.spec.ts`: A publishes, B reports (reason, comment, remaining-characters line), confirmation, "Report sent" after reload, plan still in gallery search, author's page unchanged. Add report helpers in `e2e/support/gallery.ts`

### Implementation for User Story 1

- [X] T013 [US1] Implement `Reports.submit/4` in `lib/fretmonk/reports.ex` following data-model.md § 6 steps 1–6 for the success path: validate `ReportForm`, transaction, read publication, insert `Report` (server-generated `Report.id`, snapshot columns `Report.publication_title` from the publication, `Report.publication_url` built server-side and `Report.author_name`/`Report.reporter_name` via `Accounts.display_name/1`, `Repo` calls with `log: false`) and `Oban.insert(ForwardReport.new(%{report_id: id}))` in the same transaction; map DB failures to `{:error, :failed}` (contracts/contexts.md § 1). Depends on T014 for the worker module name
- [X] T014 [P] [US1] Create the `Fretmonk.Reports.Workers.ForwardReport` module shell (Oban options per contracts/contexts.md § 3, `backoff/1`) in `lib/fretmonk/reports/workers/forward_report.ex`; the `perform/1` body is completed in T022
- [X] T015 [P] [US1] Add the report components in `lib/fretmonk_web/components/gallery_components.ex`: `report_control/1` (outline button `#gallery-report-button` with `aria-expanded`/`aria-controls`, or tag `#gallery-report-sent`), `report_panel/1` (`#report-panel`, `#report-panel-heading`, `#report-form`, fieldset `#report-reason` with radios skinned as toggle chips, `#report-comment`, `#report-comment-remaining` with `aria-live="polite"`, `#report-form-error` `role="alert"`, `#report-send` with `phx-disable-with`, `#report-cancel`) and the `#report-received` `role="status"` notice, per contracts/ui.md §§ 4–5
- [X] T016 [P] [US1] Add the report panel, radio-chip and notice styles (tokens `--fm-*` only, no `@apply`) in `assets/css/app.css` next to the gallery rules
- [X] T017 [US1] Wire `GalleryPlanLive` in `lib/fretmonk_web/live/gallery_plan_live.ex`: assigns `report`, `report_form`, `report_notice`, `report_error` (contracts/ui.md § 1); set `report: :sent` in `handle_params` when `Reports.reported?/2`; events `open_report`, `cancel_report`, `validate_report`, `send_report` handling the `{:ok, ...}` and `{:error, changeset}` outcomes; focus moves with `Phoenix.LiveView.JS` (panel heading on open, "Report" on cancel, notice on success); header control rendered only for community, non-own plans (contracts/ui.md § 2)
- [X] T018 [P] [US1] Add the report keys of contracts/ui.md § 6 (including plural forms) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`; mirror them in `docs/system-design/strings.en-US.json` and `strings.pt-BR.json` if those list published-plan strings; run the catalog parity test

**Checkpoint**: US1 is fully functional and testable on its own (delivery to the team follows in US2).

---

## Phase 4: User Story 2 - Reports always reach the team (Priority: P1)

**Goal**: Every stored report is forwarded once to the configured channel, retried until confirmed, and a backlog alert fires when forwarding stalls.

**Independent Test**: Submit with the channel up and check the payload; submit with it failing, check the same confirmation, recover, and check exactly one delivery; build a backlog and check exactly one alert.

### Tests for User Story 2

- [X] T019 [P] [US2] `test/fretmonk/reports/forward_report_test.exs` with `Req.Test` and `perform_job/2`: payload matches contracts/team-channel.md and contains no email, bearer header only when a token is set, 2xx sets `Report.forwarded_at`, 500/timeout/transport error/no URL leave it `NULL` and return `{:error, _}`, a forwarded report is never sent again, missing report returns `:ok`, detached reporter is sent as `{"id": null, "name": "deleted account"}`, `backoff/1` caps at 600 s, comment with markup stays plain JSON text
- [X] T020 [P] [US2] `test/fretmonk/reports/check_backlog_test.exs`: 10 pending → exactly one `report_backlog` error log (`alert: true`, only `count` and `oldest_age_seconds` metadata); 9 young → none; one older than 1 h → one; no second alert while above thresholds; re-arms only after both drop (`BacklogAlert.alerted_at`); sweep re-enqueues a pending report whose job is gone and does not duplicate an existing job; `Reports.log_channel_config/0` logs `report_channel_missing` for `Http` without URL and stays silent otherwise (use `ExUnit.CaptureLog`, aging rows through `Fretmonk.Clock`)
- [X] T021 [P] [US2] Playwright `e2e/tests/gallery-report-delivery.spec.ts`: delivery recorded at the test endpoint with title, address, author, reason, comment, reporter, date; with the channel failing the reporter sees the same confirmation, then after recover exactly one delivery

### Implementation for User Story 2

- [X] T022 [US2] Implement `ForwardReport.perform/1` in `lib/fretmonk/reports/workers/forward_report.ex`: load report with publication `user_id`, `:ok` when missing or `Report.forwarded_at` set, `Channel.deliver(Reports.payload(report))`, on `:ok` `UPDATE … SET forwarded_at WHERE id = ? AND forwarded_at IS NULL`, otherwise return `{:error, reason}` logged without user text (contracts/contexts.md § 3)
- [X] T023 [P] [US2] Create the channel behaviour and dispatch in `lib/fretmonk/reports/channel.ex`
- [X] T024 [P] [US2] Create `lib/fretmonk/reports/channel/http.ex`: `Req` POST with 10 s receive timeout, bearer header when configured, 2xx → `:ok`, other status → `{:error, {:status, code}}`, exceptions → `{:error, exception}`, no URL → `{:error, :not_configured}`, `req_options` from config
- [X] T025 [P] [US2] Create `lib/fretmonk/reports/channel/simulated.ex`: logs `report_forwarded` with the report id and succeeds or fails per `simulate` config
- [X] T026 [US2] Add `Reports.payload/1` and `Reports.log_channel_config/0` to `lib/fretmonk/reports.ex` (contracts/contexts.md § 1, contracts/team-channel.md): `submitted_at` from `Report.inserted_at` in UTC seconds with `Z`, `comment.text` `"none"` when no comment, reason label from `Report.reason_label_en/1`, no email
- [X] T027 [US2] Create `lib/fretmonk/reports/workers/check_backlog.ex` (`queue: :default, max_attempts: 1`): sweep pending reports oldest first and re-enqueue those without a live job (unique on `report_id`), then evaluate the thresholds from config (`alert_count`, `alert_age_s`), emit the single `Logger.error("report_backlog", event:, alert: true, count:, oldest_age_seconds:)`, persist and clear `BacklogAlert.alerted_at` (R-07)
- [X] T028 [US2] Call `Reports.log_channel_config/0` after the supervisor starts in `lib/fretmonk/application.ex`
- [X] T029 [P] [US2] Create `lib/fretmonk_web/test_support/report_channel.ex` (Agent recording e2e deliveries, started only when `:test_routes` is compiled in) and add the actions and routes `POST/DELETE/GET /__test__/reports/channel*` and `POST /__test__/reports/age` to `lib/fretmonk_web/controllers/test_support_controller.ex` and `lib/fretmonk_web/router.ex` (contracts/contexts.md § 5)
- [X] T030 [P] [US2] Create `docs/operations/report-channel.md`: endpoint and token configuration, the `report_backlog` alert tag and thresholds, simulated channel in dev, owners and response time marked as an operations decision, release gate for wave 006

**Checkpoint**: US1 and US2 work together; reports reach the team or are retried.

---

## Phase 5: User Story 3 - No repeat reports, no abuse, no self-reports (Priority: P2)

**Goal**: One report per user per publication, a per-user limit, and no report on own or team plans.

**Independent Test**: Second and concurrent submissions create one row; an 11th report in 24 h is refused with the wait and the typed text kept; own and team plans offer no control and forged events create nothing; signed-out visitors go to sign-in.

### Tests for User Story 3

- [X] T031 [P] [US3] Extend `test/fretmonk/reports_test.exs`: duplicate returns `{:ok, :already_reported}` without a write or second job; two concurrent submissions (two processes, `Ecto.Adapters.SQL.Sandbox.allow/3`, monitors, no sleeps) yield one row; 10 accepted then an 11th refused with `{:rate_limited, {:minutes | :hours, n}}` rounding up, refused attempts (duplicate, own, unavailable, invalid) not counted, rows older than the window not counted; own publication → `{:error, :not_found}` with nothing written
- [X] T032 [P] [US3] Extend `test/fretmonk_web/live/gallery_report_live_test.exs`: no `#gallery-report-button` on own publication and on `/gallery/plans/:key`; forged `send_report` on own plan creates nothing and shows nothing; duplicate send shows `#report-received` and the sent tag; rate-limited send keeps reason and comment and shows `#report-form-error`; signed-out request redirects to sign-in
- [X] T033 [P] [US3] Playwright `e2e/tests/gallery-report-limits.spec.ts`: second report blocked and shown as sent; 10 reports then an 11th refused with the form kept (using `POST /__test__/reports/age` for the window), no control on own and team plans, signed-out redirect

### Implementation for User Story 3

- [X] T034 [US3] Complete `Reports.submit/4` in `lib/fretmonk/reports.ex` with the remaining rules of data-model.md § 6: lock the reporter's `users` row `FOR UPDATE`, read the publication `FOR SHARE`, own publication → `{:error, :not_found}`, existing report → `{:ok, :already_reported}`, rate limit using `rate_max`/`rate_window_s` with whole-minute / whole-hour rounding, insert with `on_conflict: :nothing` and zero rows → `{:ok, :already_reported}`
- [X] T035 [US3] Handle `{:rate_limited, ...}` and `{:error, :not_found}` in `send_report` in `lib/fretmonk_web/live/gallery_plan_live.ex` (pluralized messages `report.error.rate_limited_*`; input kept; `:not_found` closes the panel silently) and make every report event a no-op unless the plan is a community publication not owned by the user (contracts/ui.md § 3)

**Checkpoint**: US1–US3 independently verifiable.

---

## Phase 6: User Story 4 - Reporting something that just disappeared (Priority: P3)

**Goal**: A report on a publication withdrawn meanwhile is refused with "no longer available"; an update in the meantime does not matter.

**Independent Test**: Open the form, withdraw, submit → message and no row; update instead → accepted.

### Tests for User Story 4

- [X] T036 [P] [US4] Extend `test/fretmonk/reports_test.exs`: withdrawn by author and by team → `{:error, :unavailable}` with nothing written; updated publication accepted and the snapshot reflects the state at report time; submit racing a withdraw (two processes) never leaves a report on a non-published publication; report kept after withdraw and republish and the earlier reporter still reports as reported
- [X] T037 [P] [US4] Extend `test/fretmonk_web/live/gallery_report_live_test.exs` and add `e2e/tests/gallery-report-unavailable.spec.ts`: withdraw while the panel is open, then send → unavailable state shown and no report row

### Implementation for User Story 4

- [X] T038 [US4] Make `Reports.submit/4` in `lib/fretmonk/reports.ex` return `{:error, :unavailable}` for a missing or non-`published` publication (read under `FOR SHARE`, data-model.md § 6 step 3), and handle it in `send_report` in `lib/fretmonk_web/live/gallery_plan_live.ex` by closing the panel and replacing the plan with the existing unavailable state (`plan: nil`, `report.error.unavailable`)

**Checkpoint**: All four stories functional.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T039 Implement `Reports.detach_reporter!/1` in `lib/fretmonk/reports.ex` (nulls `Report.reporter_id` and `Report.reporter_name`, also on forwarded rows) and call it in `delete_account/1` and `delete_own_account/1` in `lib/fretmonk/accounts.ex`, before the `users` delete and next to `Publications.erase_for_user!/1`
- [X] T040 [P] Extend `test/fretmonk/accounts_test.exs`: both deletion paths detach the reporter, a pending detached report is still forwarded as "deleted account", a forwarded one stays, deleting the author erases reports about their publications
- [X] T041 [P] Privacy tests: `e2e/tests/gallery-report-privacy.spec.ts` (author never sees reporter, existence or count on any author-reachable screen) and `e2e/tests/gallery-report-xss.spec.ts` (markup in the comment is inert in the form and in the forwarded JSON)
- [X] T042 [P] Accessibility test `e2e/tests/gallery-report-a11y.spec.ts`: keyboard-only flow, focus movement (panel heading, back to "Report" on cancel, notice on success), `role="alert"`/`role="status"`, live remaining count, state conveyed by text, 44-point targets at 320 and 1440, both languages
- [X] T043 Extend the `/gallery/publications/:id` conformance audit entry in `e2e/support/conformance.ts` to the panel-open and "Report sent" states (both themes, 1440/320)
- [X] T044 [P] Update `docs/system-design/06-screens.md` (Published plan states: report panel open, error, received, sent; replace "Denunciar … still not built" with the "Report sent" tag and radio-chip deviations) and `docs/system-design/02-components.md` § 2.1 (toggle chip as radio)
- [X] T045 Run the automated quickstart.md validation (migration rollback/migrate, `mix test`, Playwright suites) and `mix precommit`; fix pending issues. The manual walkthrough, the 1440-point picture comparison and the real HTTPS endpoint check are listed under "Pre-merge manual verification" below

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → **Foundational (2)** blocks all stories.
- **US1 (3)**, **US2 (4)**, **US3 (5)**, **US4 (6)** follow Foundational; US2 consumes `Reports.submit/4` from US1 (T013) and US3/US4 complete the same function and LiveView event (T034/T038, T035), so run them in priority order unless one person owns `reports.ex`.
- **Polish (7)** after the desired stories; T039 only needs Foundational.

### Within Each Story

- Tests before implementation and failing first; schemas before context; context before LiveView.
- T013 and T014 are mutually dependent only on the module name; create T014's shell first.
- T022 completes the worker body begun in T014.
- Edits to `lib/fretmonk/reports.ex` (T009, T013, T026, T034, T038, T039) and `gallery_plan_live.ex` (T017, T035, T038) are sequential.

### Parallel Opportunities

- Setup: T002, T003. Foundational: T005–T008 together after T004.
- US1: T010–T012 together; T015, T016, T018 together.
- US2: T019, T020, T021 together; T023–T025, T029, T030 together.
- US3/US4 tests (T031–T033, T036, T037) together; polish T040–T044 together.

## Parallel Example: User Story 1

```text
Task: "ExUnit for Reports.submit/4 in test/fretmonk/reports_test.exs"          (T010)
Task: "LiveView test in test/fretmonk_web/live/gallery_report_live_test.exs"    (T011)
Task: "Playwright e2e/tests/gallery-report-flow.spec.ts"                       (T012)
Task: "Report components in lib/fretmonk_web/components/gallery_components.ex" (T015)
Task: "Panel styles in assets/css/app.css"                                     (T016)
```

## Implementation Strategy

### MVP First (User Story 1)

1. Phases 1–2, then Phase 3; stop and validate the report flow end to end (storage, confirmation, sent state, author privacy).
2. US2 must follow before any release: without forwarding a report is stored but never reaches the team.

### Incremental Delivery

1. Setup + Foundational → US1 (reporting) → US2 (delivery and alert) → US3 (duplicates, limit, self/team) → US4 (unavailable) → Polish.
2. Each phase leaves the app working and `mix test` green; run `mix precommit` at the end.

## Notes

- `[P]` = different files, no dependency on unfinished tasks.
- Oban runs in `:manual` mode in ExUnit: use `assert_enqueued` and `perform_job/2`; never rely on cron.
- No `Process.sleep/1` in tests; use monitors and `:sys.get_state/1`.
- Commit after each task or logical group.

### Pre-merge manual verification

- Run `iex -S mix phx.server` and follow the quickstart.md "Manual walkthrough" (steps 1–7, two browsers: author and reader); record the result in the PR.
- Compare the Published plan screen (`/gallery/publications/:id`: "Report" button, open panel, error, "Report received" notice, "Report sent" tag) with its picture in `06-screens.md` § 2 at 1440 points wide, in both themes and both languages, and check it at 320; record the result in the PR.
- Point `REPORT_CHANNEL_URL` (and `REPORT_CHANNEL_TOKEN` if used) at a real HTTPS endpoint, submit a report and confirm the payload arrives and `forwarded_at` is set (quickstart.md "Production configuration check"); record the result in the PR.

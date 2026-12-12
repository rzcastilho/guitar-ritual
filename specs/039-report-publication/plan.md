# Implementation Plan: Report a Publication

**Branch**: `feature/039-report-publication` | **Date**: 2026-12-12 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/039-report-publication/spec.md` (backlog
`specs/autonomous/breakdown/006-community-gallery/003-report-publication.md`)

## Summary

A signed-in user can report another user's published plan from its gallery detail page
(`/gallery/publications/:id`). A new `Fretmonk.Reports` context stores one row per
(publication, reporter) in a new `publication_reports` table, with the reason, an optional
plain-text comment (≤ 1,000 characters) and a snapshot of the publication title, detail address
and author name. The report and an Oban `ForwardReport` job are committed in one transaction, so
the reporter's confirmation never waits on the team channel, and a stored report always has a
pending delivery. The worker POSTs a JSON body (contracts/team-channel.md) with `Req` to one
configured HTTPS endpoint; only a 2xx answer sets `forwarded_at`, anything else is retried with
backoff capped at 10 minutes and no practical attempt limit. A cron worker every minute
re-enqueues any pending report whose job is gone and emits exactly one tagged error-level
`report_backlog` alert when ≥ 10 reports are pending or the oldest is over 1 hour, with the
armed flag persisted in a one-row table. The UI adds the 03 §22 report panel to
`GalleryPlanLive`: an outline "Report" button (never on own publications or team plans), a
fieldset of four radio chips, a comment with remaining characters, "Send report"/"Cancel", a
neutral confirmation notice, and a persistent "Report sent" tag. Duplicates, the 10-per-24 h
limit, withdrawn publications and forged requests on one's own publication are refused without
writing. Account deletion detaches the reporter (pending reports still go out as "deleted
account"); erasing a publication cascades to its reports. Nothing about reports reaches any
author-facing screen.

Assumptions taken where the spec leaves a choice (rejected alternatives in research.md):

- The team channel is a neutral JSON POST with an optional bearer token (`REPORT_CHANNEL_URL`,
  `REPORT_CHANNEL_TOKEN`), not a vendor-specific webhook (R-08).
- "Report sent" is a non-interactive outline tag, not a disabled button; recorded as a deviation
  from 03 §22's "the header button reads Report sent" in `06-screens.md` (R-11).
- The reason group uses native radios skinned as toggle chips (R-12).
- The backlog alert's armed flag is persisted (one-row table) rather than in memory, so a restart
  during an outage cannot alert twice (R-07).
- The reporter's data export (035) does not gain a reports section (R-16, out of scope).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5 (`mise.toml`); no TypeScript change (no
hook added: focus moves use `Phoenix.LiveView.JS`); Node 24.23 (`mise.toml`) for the asset build
and Playwright.

**Primary Dependencies**: Phoenix 1.8 + Phoenix LiveView (versions in `mix.lock`), Ecto/Postgrex,
Oban 2.20 (new queue `reports`, new cron entry), Req 0.5 (outbound HTTPS, `Req.Test` stubs in
ExUnit), Jason, Gettext. No new dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, `localhost:5432`,
`pg_isready` healthcheck, `docker compose up --wait db`); `psql`/`pg_dump`/`pg_restore` through
`docker compose exec db`. One migration `create_publication_reports` adding
`publication_reports` and `report_backlog_alerts` (data-model.md). Oban jobs in the existing
`oban_jobs` table.

**Testing**: ExUnit (`Fretmonk.DataCase`, `FretmonkWeb.ConnCase`, `Phoenix.LiveViewTest`,
`LazyHTML`, `Oban.Testing` in `:manual` mode, `Req.Test`, `ExUnit.CaptureLog`); Playwright 1.65.2
(`e2e/`, `@playwright/test` pinned to `1.65.2`) against the e2e build with the test-only
simulated channel route; `mix precommit` as the final gate.

**Target Platform**: one Linux application node + managed PostgreSQL; evergreen browsers
320–1920 points wide.

**Project Type**: Phoenix web application (single Mix project: `lib/`, `assets/`, `priv/`,
`config/`, `test/`, `e2e/`).

**Performance Goals**: confirmation within 2 s of sending (SC-001; one short transaction, no
network call); 95 % of reports at the channel within 1 minute when it is up (SC-003; job
available on commit, queue polled every second); backlog alert within 5 minutes (SC-007; checked
every minute).

**Constraints**: one report per user per publication under concurrency (unique index + user-row
lock); 10 accepted reports per user per rolling 24 h; no report lost for a 24 h outage (Oban in
PostgreSQL + sweep); never resent after a 2xx; reporter identity and report existence invisible
to authors; comment plain text everywhere; all strings PT and EN; no email in the payload.

**Scale/Scope**: ≤ 1,000 users, ≤ 100 concurrent; at most 10 reports per user per day; 1 changed
screen (Published plan), 0 new routes for users (6 test-only routes), 2 new tables, 2 new
workers, 1 outbound integration.

All Technical Context items are resolved; research.md R-01 … R-18 records each decision.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.5.0. Result before Phase 0: **PASS**. Result after Phase 1: **PASS** (no change).

- [x] **I. Practice never stalls** — N/A: the feature touches only the gallery detail page, a new
  context and background workers; `/practice`, the practice engine and the offline queue are
  untouched.
- [x] **II. Durable data on the server; owner checks** — reports live only in PostgreSQL; the
  reporter id comes from the scope, the publication id from the route and is re-read under lock;
  a user can create reports only as themselves and read only their own "reported?" flag; own
  publications are refused server-side even for forged events (FR-007).
- [x] **III. Timing and audio accuracy** — N/A: no metronome, timer, tuner, clip or recorder code
  changes.
- [x] **IV. Privacy and untrusted content** — the reporter's identity and the existence/count of
  reports are never read by any author-facing query (R-16, tested); the payload omits email and
  carries display names and account ids only; the comment is trimmed, stored and forwarded as
  plain text (JSON-escaped, HEEx-escaped in the form, `log: false` on Repo calls); job args hold
  only the report id; a deleted reporter is detached.
- [x] **V. Accessible and bilingual** — fieldset/legend radio group (native checked state),
  labelled comment with a polite live remaining-count, `role="alert"` errors, `role="status"`
  confirmation, focus moved into the panel, back to "Report" on cancel and to the notice on
  success; "Report sent" is text; 44-point targets checked at 320/1440; every string is a gettext
  key with plurals in PT and EN (contracts/ui.md §6).
- [x] **VI. Agnostic specs; simplest solution** — technical choices only here and in research.md;
  one table plus a one-row alert table, existing Oban and Req, no cache, no new service or
  dependency; the one added piece of state (persisted armed flag) is justified in Complexity
  Tracking.
- [x] **VII. Autonomous development** — plan, contracts and quickstart are self-sufficient for
  `tasks`/`implement`; the simulated channel (Req.Test in ExUnit, test route in e2e) makes every
  delivery scenario automatable; the 1440-point picture comparison is routed to "Pre-merge manual
  verification".
- [x] **VIII. Design system conformance** — the panel is specified by 03 §22 and built from
  documented components (card, toggle chip, text area, outline/secondary buttons, neutral notice,
  tag) with `--fm-*` tokens only; one accent fill stays "Copy to my account"; "toggle chip as
  radio" is documented in 02 §2.1 and the "Report sent" tag deviation, panel states and removal of
  "Denunciar … still not built" are recorded in `06-screens.md`; the existing
  `/gallery/publications/:id` audit entry is extended to the panel-open and sent states; no
  formatted data values (durations, tempos) are introduced.
- [x] **Technology Stack** — Elixir + Phoenix context per architecture component (`Reports`),
  LiveView for the Gallery screen, PostgreSQL, Oban "with retry until confirmed (report
  forwarding)" exactly as the stack table names, Gettext PT/EN; no deviation.
- [x] **Repository language** — all artifacts in en-US; Portuguese only in
  `priv/gettext/pt_BR` and `docs/system-design/strings.pt-BR.json`.
- [x] **Workflow gates** — tooling already declared (`.autonomous.toml`, `mise.toml`,
  `compose.yaml`); server domain logic covered by ExUnit; no new page route, so no new registry
  row, but the touched route's registry row and audit entry are updated by a task; channel
  owners and response time recorded in `docs/operations/report-channel.md`; wave 006 still
  must not go public until a production endpoint is configured and 006/004 moderation exists
  (release gate, not code).

### Screens touched (Principle VIII, workflow rule)

| Screen | Route | Picture | Builds from |
|---|---|---|---|
| Published plan (changed: report control, panel, confirmation, sent state) | `/gallery/publications/:id` | `docs/system-design/screens/published-plan.png` | 03 §21 (header actions), §22 (report panel); 02 §1.1 (outline, secondary), §2.1 (toggle chip), §3 (text area, error), §5 (card), §8 (neutral notice, tag); 04 patterns for focus and announcements |
| Published plan, team plan variant (behavior only: no control) | `/gallery/plans/:key` | `published-plan.png` | unchanged |

`06-screens.md` updates: "Published plan" row states gain "report panel open", "report error",
"report received", "report sent"; the deviation list replaces "Denunciar and the report panel are
still not built" with "'Report sent' is an outline tag, not a button" and "reasons are radios
skinned as toggle chips". `02-components.md` §2.1 gains the radio use of the toggle chip.

## Project Structure

### Documentation (this feature)

```text
specs/039-report-publication/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-18
├── data-model.md        # Phase 1: tables, form, reason codes, transitions, config
├── quickstart.md        # Phase 1: run and validation guide
├── contracts/
│   ├── contexts.md      # Reports context, channel behaviour, workers, test routes
│   ├── team-channel.md  # outbound HTTPS payload and response semantics
│   └── ui.md            # Published plan screen: assigns, events, DOM ids, catalog keys
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── reports.ex                           # NEW: change_form/1, reported?/2, submit/4, detach_reporter!/1,
│                                        #      payload/1, log_channel_config/0
├── reports/                             # NEW directory
│   ├── report.ex                        # schema publication_reports, create_changeset, reason_label_en/1
│   ├── report_form.ex                   # embedded form: reason, comment (trim, ≤ 1,000)
│   ├── backlog_alert.ex                 # schema report_backlog_alerts (armed flag)
│   ├── channel.ex                       # behaviour + deliver/1 dispatch
│   ├── channel/http.ex                  # Req POST, 2xx = delivered
│   ├── channel/simulated.ex             # dev: log + succeed/fail
│   └── workers/{forward_report.ex,check_backlog.ex}
├── accounts.ex                          # CHANGED: detach_reporter!/1 in both deletion transactions
└── application.ex                       # CHANGED: Reports.log_channel_config/0 after start

lib/fretmonk_web/
├── live/gallery_plan_live.ex            # CHANGED: report assigns and events (:publication only)
├── components/gallery_components.ex     # CHANGED: report_control/1, report_panel/1, notice in week/1
├── controllers/test_support_controller.ex  # CHANGED: simulated channel + age actions (test routes)
├── test_support/report_channel.ex       # NEW: Agent recording e2e deliveries (test routes only)
└── router.ex                            # CHANGED: /__test__/reports/* (test routes only)

config/{config.exs,dev.exs,test.exs,e2e.exs,runtime.exs}   # CHANGED: Reports config, reports queue, cron
priv/repo/migrations/<ts>_create_publication_reports.exs  # NEW (mix ecto.gen.migration create_publication_reports)
priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}   # CHANGED
assets/css/app.css                       # CHANGED: report panel / radio-chip rules (tokens only)
docs/system-design/{02-components.md,06-screens.md,strings.en-US.json,strings.pt-BR.json}  # CHANGED
docs/operations/report-channel.md        # NEW: endpoint config, alert tags, owners/response time (ops decision)

test/fretmonk/reports_test.exs                                   # NEW
test/fretmonk/reports/{forward_report_test.exs,check_backlog_test.exs}   # NEW
test/fretmonk/accounts_test.exs                                  # CHANGED: detach / cascade
test/fretmonk_web/live/gallery_report_live_test.exs              # NEW
test/support/reports_fixtures.ex                                 # NEW
e2e/tests/gallery-report-{flow,delivery,limits,unavailable,privacy,a11y,xss}.spec.ts   # NEW
e2e/support/{gallery.ts,conformance.ts}                          # CHANGED: report helpers; panel states in audit
```

**Structure Decision**: single Phoenix project, as in every prior feature. Domain code goes in a
new `Fretmonk.Reports` context (`lib/fretmonk/reports.ex` and the new `lib/fretmonk/reports/`
directory under the existing `lib/fretmonk/`), with workers in `lib/fretmonk/reports/workers/`
following `lib/fretmonk/metrics/workers/`; web code in the existing `lib/fretmonk_web/live/`,
`lib/fretmonk_web/components/` and `lib/fretmonk_web/controllers/`; migration in
`priv/repo/migrations/`; catalogs in `priv/gettext/`; configuration in `config/`; server tests
in `test/fretmonk/` and `test/fretmonk_web/live/` with fixtures in `test/support/`; browser
tests in `e2e/tests/` with helpers in `e2e/support/`; design records in `docs/system-design/`
and operations notes in `docs/operations/`. All parent directories exist today; only
`lib/fretmonk/reports/`, `lib/fretmonk_web/test_support/` and `test/fretmonk/reports/` are new.

## Phase 0 and Phase 1 outputs

- [research.md](research.md) — R-01 context; R-02 table; R-03 one per user; R-04 publication
  state at submit; R-05 rate limit; R-06 Oban forwarding; R-07 sweep + backlog alert; R-08 channel;
  R-09 account deletion; R-10 missing configuration; R-11 UI placement; R-12 form accessibility;
  R-13 e2e simulated channel; R-14 untrusted text; R-15 strings; R-16 privacy toward the author;
  R-17 tests; R-18 out of scope.
- [data-model.md](data-model.md), [contracts/contexts.md](contracts/contexts.md),
  [contracts/team-channel.md](contracts/team-channel.md), [contracts/ui.md](contracts/ui.md),
  [quickstart.md](quickstart.md).

### Notes for `tasks`

- Order: migration + schemas + `ReportForm` → `Reports.submit/4`/`reported?/2` with ExUnit (US1,
  US3 server rules) → channel + `ForwardReport` (US2) → `CheckBacklog` sweep/alert (US2) → account
  deletion hooks → LiveView/components/strings (US1, US3, US4) → test routes + Playwright →
  docs (`06-screens.md`, `02-components.md`, `docs/operations/report-channel.md`).
- The `/gallery/publications/:id` registry row (`06-screens.md` §2) and its runtime conformance
  audit entry (`e2e/support/conformance.ts`, both themes, 1440/320) get a task extending them to
  the panel-open and "Report sent" states.
- Concurrency tests (double submit; submit vs. withdraw) use two processes with
  `Ecto.Adapters.SQL.Sandbox.allow/3` and monitors, not `Process.sleep/1`.
- Oban runs in `:manual` testing mode: assert enqueued jobs with `assert_enqueued`, run them with
  `perform_job/2`; never rely on the cron plugin in ExUnit.
- The 1440-point comparison of the Published plan screen (report button, open panel, error,
  received notice, sent tag) and a check against a real HTTPS endpoint go under
  `### Pre-merge manual verification`.

## Complexity Tracking

No constitution violation; nothing to justify. Recorded design choices a reviewer could
question:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| One-row `report_backlog_alerts` table for the armed flag | FR-011 asks for exactly one alert per backlog episode; a deploy or crash during a channel outage is likely | An in-memory GenServer (the `SignInMonitor` pattern) re-arms on restart and would alert again during the same outage |
| Cron sweep that re-enqueues pending reports | SC-002 "100 % eventually, none lost"; Oban discards after `max_attempts` and prunes old jobs | Relying on Oban alone leaves a report pending forever if its job is ever discarded, cancelled or pruned |
| Snapshot columns (title, URL, author name) on the report | The team must see what the reporter saw even after the author updates the publication (spec Clarifications) | Joining live publication data would show the updated text, not the reported one |
| Test-only HTTP endpoint for the e2e channel | Playwright must observe delivery, failure and recovery through the real `Req` client and Oban | A separate mock server process would need new tooling in `.autonomous.toml` |

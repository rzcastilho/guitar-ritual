# Implementation Plan: Usage Metrics for the Team

**Branch**: `feature/029-usage-metrics` | **Date**: 2026-12-11 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/029-usage-metrics/spec.md`

## Summary

Record a minimal usage event — internal account id, event type, calendar date — whenever an
account is created, a session is completed, a clean tempo is logged or a ready-made plan is
copied, and let the product team read four aggregate signals (consistency, tempo progress,
retention, growth) through the existing Team API with a Team identity. No screen is added.

Technical approach (details in [research.md](research.md)):

- New context `Fretmonk.Metrics` with one table `usage_events (id, account_id, type, date)`, no FK
  to `users` (R-01, R-02).
- Each emitting site (`Accounts.sign_in_with_identity/1`, `Practice.record_fact/2`,
  `Plans.copy_ready_plan/4`) detects "newly created" from signals it already has
  (`insert_all` counts, upsert `inserted_at`, `duplicate: false`) and, **after its transaction
  commits**, calls `Metrics.record/3`, which enqueues an Oban job and swallows any failure. The
  worker writes the event idempotently on a dedicated `:metrics` queue with long retries (R-03,
  R-04). Measurement can therefore never delay, fail or roll back a user action.
- `GET /team/metrics` on the existing `:team_api` pipeline computes all four signals on request
  in SQL from stored rows; tempo progress reads `practice_tempo_entries` + exercise targets, not
  events (R-05, R-06).
- A `BEFORE DELETE ON users` trigger replaces the deleted account's id on all its events by one
  fresh random UUID, in the same transaction, so any account removal anonymizes (R-07).
- The table-creating migration backfills events from existing data once (R-08); the privacy
  policy gains a bilingual measurement paragraph (R-09).

**Assumptions recorded** (spec was unambiguous; these are implementation-level choices):

- `plan_copied` counts copies of ready-made (gallery) plans only, not duplicates of a user's own
  plan (`Plans.duplicate_plan/3`) — rejected alternative: counting both, which would inflate M-4
  plan-adoption signals and contradict the backfill rule "origin is a ready-made plan".
- An event whose account was removed before the background write runs is dropped, not written
  under a random id — rejected alternative: writing it under a new random id, which would split
  one person's history across two random ids and could not be reconciled anyway.
- Backfill lives in the migration rather than a re-runnable task — rejected alternative: a mix
  task with a "done" marker, which needs extra state and a cutoff to avoid overlapping live events.

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (pinned in `mise.toml`); no client
TypeScript changes (the practice engine and offline queue are untouched — emission is server-side).

**Primary Dependencies**: Phoenix 1.8 (controller + JSON view on the Team API), Ecto SQL /
Postgrex, Oban 2.24 (new `:metrics` queue, `RecordEvent` worker), Gettext (privacy text). No new
dependency.

**Storage**: PostgreSQL 18 via Docker Compose service `db` (localhost:5432, `pg_isready`
healthcheck; `docker compose up -d --wait db`). New table `usage_events`, new plpgsql trigger on
`users`; `gen_random_uuid()` is built in. psql via `docker compose exec db`.

**Testing**: ExUnit (`DataCase`, `ConnCase`, `Oban.Testing` with `testing: :manual`) for all
domain logic, emission, the worker, anonymization, backfill and the API. No Playwright spec: no
screen is added or changed in layout (the privacy page only gains a paragraph, covered by
ExUnit). Playwright 1.65.2 stays pinned and the existing suite must stay green; its layout specs
already cover `/privacy` through `e2e/support/screens.ts`.

**Target Platform**: Linux server, one application node + managed PostgreSQL (Fly deployment in
`docs/operations/fly-deploy.md`).

**Project Type**: Phoenix web application (single Mix project).

**Performance Goals**: User actions see no added wait from measurement beyond one job-row insert
after commit, and none at all when measurement is failing (SC-001). An event is visible in
signals within one minute of the action when healthy (SC-006: worker runs within seconds; signals
are computed on each request). `GET /team/metrics` answers in < 1 s at target scale.

**Constraints**: Events hold only id/type/date (FR-002/003); no identifier or content in responses
(FR-009); Team identity only (FR-010); `log: false` on the route and on metrics queries and job
logging carries no args (Principle IV); measurement never on the user's transaction (FR-004).

**Scale/Scope**: ≤ 1 000 users, ≤ 100 concurrent; order of 10⁵–10⁶ events per year; four
emission sites, one endpoint, one table, one worker, one migration, two gettext strings.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution v1.4.2. Pre-research and post-design results are identical.

- [x] **I. Practice never stalls** — Emission runs after the practice fact's transaction commits
  and any scheduling failure is swallowed; the worker retries in the background, so the offline
  queue's resend/idempotency behavior and `PracticeFactController` responses are unchanged. Resent
  facts create no row, therefore no event (R-03, R-04).
- [x] **II. Durable data on the server, timing on the device** — Events and signals are server
  data in PostgreSQL; nothing new runs on the device or adds a per-event round trip. Every
  emission uses the caller's scope's own user id; signals expose only aggregates.
- [x] **III. Timing and audio accuracy** — N/A: the feature touches no metronome, timer, tuner,
  recorder or video code and no client code at all.
- [x] **IV. Privacy and untrusted content** — Events store only account id, type, date (no
  content, names, tempo values, record ids); responses carry only counts, ratios and periods;
  route and queries are `log: false`; account removal anonymizes via trigger; privacy policy text
  updated (FR-011, R-07, R-09).
- [x] **V. Accessible and bilingual by construction** — The only UI change is one privacy
  paragraph, added as a gettext key with PT and EN translations (checked by
  `catalog_coverage_test.exs`); no new controls.
- [x] **VI. Agnostic specs, technical decisions in the plan** — spec.md is technology-free; all
  choices here follow the Technology Stack table (Phoenix contexts, PostgreSQL, Oban "retry until
  confirmed (measurement events)"). Simplest design for one node: on-request SQL, no rollups,
  caches or external analytics.
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline; every rule
  here is verifiable from spec/plan/tasks; no human-only step is a checkbox (the manual checks,
  reading `/privacy` wording and checking it at 320 points, go under Pre-merge manual verification in tasks.md).
- [x] **VIII. Design system conformance** — No new screens. `/privacy` is a changed screen (one
  new paragraph): it keeps its existing components and tokens; the new paragraph reuses the
  existing `<p>` styling, so no raw values and no `docs/system-design/` change. It has no picture
  (`06-screens.md`: text page, no design source), so there is no 1440-point comparison; the
  320-point check is listed under Pre-merge manual verification in tasks.md, and the existing
  Playwright layout specs already cover `/privacy` via `e2e/support/screens.ts`.
- [x] **Technology Stack** — Elixir + Phoenix context per component (`Fretmonk.Metrics`),
  PostgreSQL, Oban for measurement events with retry, Gettext PT/EN; no deviation.
- [x] **Repository language** — All artifacts for this feature are in en-US; UI strings in PT live
  only in `priv/gettext/pt_BR`.
- [x] **Quality gates** — Server domain logic gets ExUnit tests including every acceptance
  scenario (R-10); no timing/audio limits apply; `mix precommit` must pass.

## Project Structure

### Documentation (this feature)

```text
specs/029-usage-metrics/
├── plan.md                       # This file
├── research.md                   # Phase 0: decisions R-01 … R-10
├── data-model.md                 # Phase 1: usage_events, trigger, job args, signal shapes
├── quickstart.md                 # Phase 1: validation guide
├── contracts/
│   ├── team-metrics-api.md       # GET /team/metrics
│   └── metrics-context.md        # Fretmonk.Metrics API, worker, emission points, seams
└── tasks.md                      # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── metrics.ex                          # NEW context: record/3, signals/1, event_types/0
├── metrics/
│   ├── usage_event.ex                  # NEW Ecto schema
│   └── workers/record_event.ex         # NEW Oban worker (queue :metrics)
├── accounts.ex                         # CHANGED: emit account_created; delete_account/1
├── practice.ex                         # CHANGED: emit session_completed / tempo_logged post-commit
├── plans.ex                            # CHANGED: emit plan_copied post-commit
└── exercises/fault_injection.ex        # CHANGED: document :metrics_enqueue / :metrics_write seams

lib/fretmonk_web/
├── router.ex                           # CHANGED: get "/metrics" in scope "/team" (:team_api, log: false)
├── controllers/team_metrics_controller.ex   # NEW
├── controllers/team_metrics_json.ex         # NEW
└── controllers/page_html/privacy.html.heex  # CHANGED: measurement paragraph

priv/repo/migrations/<ts>_create_usage_events.exs   # NEW: table, indexes, check, trigger, backfill
priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}  # CHANGED
config/config.exs                       # CHANGED: Oban queues [default: 10, metrics: 5]
docs/operations/team-content.md         # CHANGED: how to call GET /team/metrics

test/fretmonk/
├── metrics_test.exs                    # NEW: signal calculations (SC-004)
├── metrics/                            # NEW: record_event_test, emission_test,
│                                       #      anonymization_test, backfill_test
└── migrations_test.exs                 # CHANGED: append new migration version
test/fretmonk_web/controllers/team_metrics_controller_test.exs  # NEW
```

**Structure Decision**: Single Phoenix project, as in every prior feature. Domain code goes in
the existing `lib/fretmonk/` (new `metrics/` subdirectory beside `practice/`, `plans/`), the HTTP
surface in the existing `lib/fretmonk_web/controllers/` next to `team_content_controller.ex`, the
migration in `priv/repo/migrations/`, and tests mirror them under `test/fretmonk/` and
`test/fretmonk_web/controllers/`. `assets/` and `e2e/` are untouched.

## Complexity Tracking

No constitution violations. Three design points that go slightly beyond the minimum or read a
requirement in a specific way, recorded for the `analyze` gate:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|--------|------------|-------------------------------------|
| Database trigger for anonymization | Spec requires that *any* account removal anonymizes, and existing FKs cascade on raw deletes | An Elixir-only function can be bypassed by a direct delete or a future code path |
| Random `id` column on events beyond the three facts | Makes background retries idempotent so a session is never counted twice | Without it, a retried job whose commit was not acknowledged would duplicate an event; deterministic ids derived from source records would re-link events to records |
| Bounded retry (`max_attempts: 500`, backoff capped at 10 min, about 3.4 days in total) as the reading of FR-004 "retried until stored" and the stack row "retry until confirmed" | Oban requires a finite `max_attempts`; 500 attempts keep the job retrying through any realistic outage of the single database, so in practice every event is stored. Only a write that keeps failing for about 3.4 days is discarded, never shown to the user, the same treatment the spec already accepts for an event that cannot be scheduled | Unbounded retry is not expressible in Oban; a very large `max_attempts` would keep a job that fails for a non-transient reason (e.g. a bug) retrying forever every 10 min, filling logs and the `:metrics` queue without ever storing the event |

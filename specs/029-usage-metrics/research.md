# Research: Usage Metrics for the Team (029)

**Feature**: `029-usage-metrics` | **Spec**: [spec.md](spec.md) | **Plan**: [plan.md](plan.md)

The Technical Context left no open unknowns: the stack is fixed by the constitution and
`.autonomous.toml`, and the spec's Clarifications settle every behavior. The decisions below
settle *how*, based on the code as it is on this branch.

---

## R-01 — Where events live: a new `Fretmonk.Metrics` context and one `usage_events` table

- **Decision**: New context `Fretmonk.Metrics` (component "measurement" of the logical
  architecture) owning one table `usage_events (id uuid PK, account_id uuid NOT NULL,
  type text NOT NULL, date date NOT NULL)`. `type` is a `text` column with a check constraint
  listing the allowed values, mapped to `Ecto.Enum` in the schema. No foreign key to `users`.
- **Rationale**: Contexts by architecture component is the constitution's backend rule. No foreign
  key because, after anonymization (R-07), `account_id` holds random identifiers that match no
  user, and because existing `users` FKs are `ON DELETE CASCADE`, which would *delete* events
  (spec requires anonymization, not deletion). `text + CHECK` (the pattern already used for
  `plans.origin` and `plan_changes.action`) lets FR-013 add `plan_published` / `report_sent` by
  replacing the check constraint, with no change to existing rows.
- **Alternatives**: PostgreSQL `ENUM` type (adding a value is fine, but every other table here uses
  `text + CHECK`; consistency wins); storing events in Oban job rows only (jobs are pruned; not a
  durable record); a time-series/analytics service (violates "simplest for one node, ≤ 1 000
  users", Principle VI).

## R-02 — The `id` column

- **Decision**: Each event has a random UUID primary key generated *when the event is scheduled*
  (in the job args), and the worker writes with `ON CONFLICT (id) DO NOTHING`.
- **Rationale**: Oban retries a job whose insert committed but whose acknowledgement was lost; the
  pre-generated id makes the write idempotent, so the "exactly one `session_completed` per
  session" guarantee also holds at the measurement layer. The id is random, derived from nothing,
  and never leaves the database (FR-009), so it is not one of the "other record identifiers"
  FR-003 forbids (those are plan / exercise / block / session ids).
- **Alternatives**: Oban `unique:` options on (account, type, date) — wrong, two sessions on one
  day are two legitimate events; deterministic ids derived from the source record (e.g. UUIDv5 of
  the session id) — would let anyone holding the source id re-link the event to the record,
  against FR-003's intent.

## R-03 — Recording outside the user's action (FR-004, SC-001)

- **Decision**: Each emitting site computes, *inside* its existing transaction, whether a record
  was newly created and the event's date; *after* the transaction commits it calls
  `Metrics.record(account_id, type, date)`. `record/3` builds a
  `Fretmonk.Metrics.Workers.RecordEvent` job and calls `Oban.insert/1` wrapped in a `rescue`/
  `catch` that logs a warning (no payload, no identifiers) and returns `:ok` whatever happens.
  The worker inserts the row. Worker: queue `:metrics` (limit 5), `max_attempts: 500`, custom
  `backoff/1` = `min(2^attempt, 600)` seconds (retries for several days at ≤ 10 min apart).
- **Rationale**: Never inside the user's transaction, so a measurement failure can never roll the
  action back (spec: "never rolls back because of measurement"). The user's request only pays one
  small job-row insert; the event write and any retry happen in the background. If even
  `Oban.insert` fails, that single event is lost silently — exactly the loss the spec allows. A
  dedicated queue keeps measurement retries from delaying session pruning or other jobs.
- **Alternatives**: `Oban.insert` inside the action's transaction (transactional outbox; no loss,
  but a job-insert failure would abort the user's action — forbidden); `Task.start` to enqueue
  asynchronously (adds an unsupervised process and makes tests racy for a ~1 ms gain); writing the
  event directly in the request (puts measurement on the user's path; no retry).

## R-04 — Detecting "newly created" at each site (FR-001, US1 scenarios 2, 3, 5)

| Event | Site | "New" signal already present in the code |
|---|---|---|
| `account_created` | `Accounts.sign_in_with_identity/1` (upsert on `[:provider, :provider_uid]`, `returning: true`) | Set `inserted_at` explicitly on the struct to `now` (`Clock.utc_now/0`, already second-truncated); on conflict the returned row carries the *old* `inserted_at`, so `user.inserted_at == now` ⇔ inserted. A partial unique index `ON usage_events (account_id) WHERE type = 'account_created'` backs this so a same-second re-sign-in can never produce a second event (the worker's `ON CONFLICT DO NOTHING` absorbs it). Date: `DateTime.to_date(now)` (UTC). |
| `session_completed` | `Practice.record_session/5` | `Repo.insert_all(... on_conflict: :nothing)` returns `{1, _}` only for a new row. Date: `fact.date` (the session's stored local date). |
| `tempo_logged` | `Practice.apply_fact/4` for `:tempo_logged` | Same `{1, _}` vs `{0, _}`. Date: UTC date of the server save (`DateTime.to_date(now)`). A `tempo_deleted` tombstone is never a `tempo_logged` event. |
| `plan_copied` | `Plans.copy_ready_plan/4` | `{:ok, %{duplicate: false}}`; a replayed request id returns `duplicate: true`, refusals and `:failed` return other shapes. Date: UTC date of the save. `duplicate_plan/3` (copy of an own plan) is *not* `plan_copied`: M-4/INT-8 count copies of ready-made plans only (spec Clarifications, backfill rule "origin is a ready-made plan"). |

`apply_fact/4` and `record_session/5` currently return `:applied | :duplicate`; they will return
the pending event alongside (e.g. `{:applied, {:session_completed, date}}`) so `record_fact/2`
records it after `Repo.transaction/2` returns. `record_fact/2`'s public return value is unchanged.

## R-05 — Signal computation: on request, in SQL, from stored rows

- **Decision**: `Metrics.signals(today)` runs four read-only queries (`log: false`) and returns a
  plain map; `today` defaults to `Clock.utc_now() |> DateTime.to_date()` so tests pin it.
  - **Consistency**: `generate_series` of the 12 Mondays ending with `date_trunc('week', today)`
    LEFT JOIN `usage_events` (`type = 'session_completed'`) grouped by
    `date_trunc('week', date)`; `count(*)`, `count(DISTINCT account_id)`,
    `round(sessions::numeric / NULLIF(active, 0), 2)`.
  - **Tempo progress**: from `practice_tempo_entries` (non-deleted, `exercise_id IS NOT NULL`)
    joined to `exercises.default_target_bpm > 0`; per `(user_id, exercise_id)` with
    `count(*) >= 2`, first/last BPM by `(logged_at, id)` via window functions
    (`first_value … ORDER BY logged_at, id` over the partition), progress =
    `(last − first) * 100.0 / target`; aggregates `count`, `round(avg, 1)`,
    `round(percentile_cont(0.5) WITHIN GROUP (ORDER BY progress), 1)`.
  - **Retention**: cohort = `date_trunc('month', date)` of `account_created`; member matured when
    `date + 37 < today`; retained when an `EXISTS` `session_completed` for the same `account_id`
    with `date BETWEEN signup + 30 AND signup + 37`; 12 months series LEFT JOIN, newest first,
    `round(retained * 100.0 / NULLIF(matured, 0), 1)`.
  - **Growth**: 12 month series LEFT JOIN `account_created` counts, zeros kept.
- **Rationale**: SC-006 ("within one minute") is met trivially because nothing is cached. At the
  target scale (≤ 1 000 users ⇒ well under a million events a year) each query is a single index
  range scan; `numeric` rounding in PostgreSQL is half-away-from-zero and exact, so hand-calculated
  values in SC-004 match. Values are converted from `Decimal` to JSON numbers in the view (Jason
  would otherwise encode `Decimal` as strings); empty ratios are `null`.
- **Alternatives**: materialized views / nightly rollups (stale, more moving parts, unnecessary at
  this scale); computing in Elixir after loading rows (more memory, same result).

## R-06 — Team access: extend the existing `:team_api` pipeline

- **Decision**: `GET /team/metrics` in the existing `scope "/team"` with `pipe_through :team_api`
  (`FretmonkWeb.TeamAuth`: `Authorization: Bearer grt_…`, never reads the session, `401
  {"error":"unauthorized"}` for missing/invalid/revoked/expired, `cache-control: no-store`),
  declared `log: false`, served by `FretmonkWeb.TeamMetricsController` + `TeamMetricsJSON`.
  Read-only: no `team_changes` / operations-log row (spec: not an INT-7 operation).
- **Rationale**: Reuses the Team identity and refusal behavior verbatim (FR-010, US2 scenario 5);
  no new auth path, no screen (FR-015).
- **Alternatives**: a mix/release task printing signals (requires shell access to production —
  that *is* "querying raw data", against SC-003); a LiveView admin screen (spec: no screen).

## R-07 — Anonymization on any account removal: a database trigger

- **Decision**: A `BEFORE DELETE ON users FOR EACH ROW` trigger
  `usage_events_anonymize()` declares `new_id uuid := gen_random_uuid()` (generated once per
  deleted user) and runs `UPDATE usage_events SET account_id = new_id WHERE account_id = OLD.id`. It runs inside the deleting statement's transaction, so it is
  one step with the removal (FR-012). No mapping is stored. Types and dates are untouched.
  `Accounts.delete_account/1` is added as the context entry point (plain `Repo.delete/1`) for the
  future FR-1.11 flow and for tests, but the guarantee does not depend on callers using it.
- **Race with pending jobs**: the worker, in one transaction, runs
  `SELECT 1 FROM users WHERE id = $account_id FOR KEY SHARE` and only if a row is returned
  inserts the event (`ON CONFLICT (id) DO NOTHING`). If the account is gone the job completes as
  `:discard`-equivalent (`:ok`, nothing written) — an event for an erased person is better lost
  than re-identifying. `FOR KEY SHARE` makes a concurrent delete wait until the insert commits, so
  the trigger then anonymizes it too.
- **Job args**: completed `RecordEvent` jobs carry `account_id` in `oban_jobs.args` until the
  `Oban.Plugins.Pruner` removes them (default 60 s after completion); retrying jobs for a deleted
  account self-discard on next attempt. Documented as accepted; no extra purge code.
- **Rationale**: "any removal of an account runs it" (spec) is only guaranteed if the database
  enforces it; PostgreSQL 18 has `gen_random_uuid()` built in.
- **Alternatives**: Elixir-only `Metrics.anonymize/1` called from a delete function (a raw delete,
  a cascade or a future code path could skip it); deleting events (changes past aggregates,
  violates US3 scenario 2); hashing the id (a hash of a known id is re-identifiable).

## R-08 — Backfill (FR-014): inside the migration that creates the table

- **Decision**: The migration that creates `usage_events` runs, in its `up`, four
  `INSERT … SELECT gen_random_uuid(), …` statements after creating the table, trigger and indexes:
  - `account_created`: every `users` row, date `inserted_at::date` (stored UTC).
  - `session_completed`: every `practice_sessions` row, date = `date`.
  - `tempo_logged`: every `practice_tempo_entries` row **except tombstones** (`deleted_at =
    inserted_at`, which only `tempo_deleted` for an unknown id produces), date =
    `(logged_at AT TIME ZONE 'UTC')::date`; soft-deleted real entries included (spec).
  - `plan_copied`: every `plans` row with `origin = 'gallery'`, date `inserted_at::date` (UTC).
  `down` drops the trigger, function and table.
- **Rationale**: The migration runs exactly once per database (`schema_migrations`), in one
  transaction, *before* the new code starts emitting live events (single node: `bin/migrate`
  before start), so there is no window where a record is both backfilled and live-emitted. A
  second `mix ecto.migrate` is a no-op; `down` + `up` starts from an empty table — "running twice
  creates no duplicates". Raw SQL inside the migration avoids depending on application modules
  that may change later.
- **Alternatives**: a standalone mix task with a "done" marker (needs a marker table and a cutoff
  timestamp to avoid overlapping live events — more state for no gain); Oban one-off job (same
  overlap problem).

## R-09 — Privacy policy text (FR-011)

- **Decision**: New gettext key `privacy.usage_measurement`, rendered as its own paragraph after
  `privacy.body` in `privacy.html.heex`, with PT (`pt_BR`) and EN translations stating: only the
  type and date of account creation, completed sessions, logged tempos and copied plans are
  recorded per account to measure product use; never the content of exercises, notes or plans;
  deleting the account removes the link between those records and the person.
- **Rationale**: One new string with catalog entries in both languages (Principle V); the existing
  `catalog_coverage_test.exs` will catch a missing translation.
- **Alternatives**: editing `privacy.body` (a longer single msgid; harder to review the added
  sentence).

## R-10 — Testing strategy

- **ExUnit (DataCase)**: `test/fretmonk/metrics_test.exs` (signals from hand-built events and
  tempo entries with a pinned `today`, incl. zeros/empties, negative progress, maturation boundary
  day 37 vs 38), `test/fretmonk/metrics/record_event_test.exs` (worker idempotency, discard for
  removed account, injected failure then success), `test/fretmonk/metrics/emission_test.exs`
  (each site emits once; resend/replay/refusal emits nothing; action succeeds when enqueue
  raises), `test/fretmonk/metrics/anonymization_test.exs` (delete user ⇒ no event carries id; one
  shared random id; signals equal before/after), `test/fretmonk/metrics/backfill_test.exs`
  (migrate down/up the 029 migration over seeded rows; counts and tombstone exclusion).
- **ConnCase**: `test/fretmonk_web/controllers/team_metrics_controller_test.exs` (200 body shape,
  401 for each refusal case incl. user cookie only, `no-store`, no identifiers in body),
  plus `team_metrics_logging_test` style assertion that nothing about the request is logged.
- **Fault seams**: `FaultInjection` gains `:metrics_enqueue` (raise in `Metrics.record/3` before
  `Oban.insert`) and `:metrics_write` (raise in the worker) — both no-ops outside `:test_routes`
  builds.
- **Oban**: tests already run with `testing: :manual`; use `Oban.Testing` (`assert_enqueued`,
  `perform_job/2`) and `Oban.drain_queue(queue: :metrics)`. The `:metrics` queue is added in
  `config/config.exs`; `test.exs` overrides plugins only, so the queue config is inherited.
- **Playwright**: no new screen and no layout change, so no new layout spec. The privacy page is
  existing; its text change is covered by ExUnit (`public_pages_test.exs`).
- **Migrations test**: `test/fretmonk/migrations_test.exs` keeps an exact list of versions — the
  new migration's version must be appended there.

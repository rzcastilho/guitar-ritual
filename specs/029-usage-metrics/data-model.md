# Data Model: Usage Metrics for the Team (029)

**Feature**: `029-usage-metrics` | Decisions: [research.md](research.md) R-01, R-02, R-07, R-08

One new table, one trigger, no change to existing tables. Signals are derived on request and are
not stored.

## 1. `usage_events` (new) — schema `Fretmonk.Metrics.UsageEvent`

| Column | Type | Null | Notes |
|---|---|---|---|
| `id` | `uuid` PK | no | Random, generated when the event is scheduled (job args) or by `gen_random_uuid()` in the backfill. Idempotency key for worker retries (R-02). Never exposed. |
| `account_id` | `uuid` | no | The user's internal `users.id`; after account removal, a random id shared by all that person's events (R-07). **No FK** to `users`. |
| `type` | `text` | no | `Ecto.Enum` values `account_created`, `session_completed`, `tempo_logged`, `plan_copied`. |
| `date` | `date` | no | Calendar date, no time of day (date rules below). |

No timestamps columns: an event holds exactly identifier, type and date (FR-002). The `id` is a
surrogate key, random and derived from nothing (R-02).

**Constraints and indexes**

- `CHECK (type IN ('account_created','session_completed','tempo_logged','plan_copied'))`, named
  `usage_events_type_valid`. FR-013: adding `plan_published` / `report_sent` later = drop and
  recreate this check with the extra values; existing rows untouched.
- Unique partial index `usage_events_account_created_index ON (account_id) WHERE type =
  'account_created'` — at most one creation event per account (backs R-04).
- Index `usage_events_type_date_index ON (type, date)` — every signal query filters by type and
  a date range.
- Index `usage_events_account_id_index ON (account_id)` — anonymization `UPDATE` and the
  retention `EXISTS` lookup.

**Date rules** (spec Clarifications)

| Type | Live date | Backfill date |
|---|---|---|
| `account_created` | UTC date of the account insert (`users.inserted_at`) | `users.inserted_at::date` |
| `session_completed` | `practice_sessions.date` (user's local practice date) | same |
| `tempo_logged` | UTC date of the server save | `(logged_at AT TIME ZONE 'UTC')::date`; tombstones (`deleted_at = inserted_at`) excluded |
| `plan_copied` | UTC date of the server save of a ready-made plan copy | `plans.inserted_at::date` where `origin = 'gallery'` |

The date is fixed when the event is scheduled; a background retry never changes it.

**Lifecycle**

```text
user action commits ──► Metrics.record/3 ──► oban_jobs (RecordEvent, queue :metrics)
                              │ enqueue fails: event lost, logged, user unaffected
                              ▼
                       worker: lock users row FOR KEY SHARE
                         ├─ account exists  → INSERT … ON CONFLICT (id) DO NOTHING → stored
                         ├─ account removed → nothing written, job completes
                         └─ error           → retried (backoff ≤ 10 min, up to 500 attempts)

stored ──(DELETE FROM users)──► trigger: account_id := one random uuid  → anonymized (terminal)
```

Events are never updated otherwise and never deleted by the application. Later deletion of the
user's tempo entry, session or plan does not touch them.

## 2. Trigger `usage_events_anonymize` on `users` (new)

- `BEFORE DELETE ON users FOR EACH ROW EXECUTE FUNCTION usage_events_anonymize()`.
- Function body (plpgsql): `new_id := gen_random_uuid(); UPDATE usage_events SET account_id =
  new_id WHERE account_id = OLD.id; RETURN OLD;`
- Runs in the deleting transaction: removal and anonymization commit or roll back together.
  No mapping table; `new_id` exists only in the updated rows.

## 3. Job args — `Fretmonk.Metrics.Workers.RecordEvent`

`%{"id" => uuid, "account_id" => uuid, "type" => "session_completed", "date" => "2026-12-11"}` —
the same three facts plus the event id; nothing else. Queue `:metrics`, `max_attempts: 500`,
`backoff: min(2^attempt, 600)` seconds. Completed jobs are removed by `Oban.Plugins.Pruner`.

## 4. Source data read by signals (existing, unchanged)

| Table | Used for | Columns read |
|---|---|---|
| `practice_tempo_entries` | Tempo progress (M-2) | `user_id`, `exercise_id`, `bpm`, `logged_at`, `id`, `deleted_at IS NULL` |
| `exercises` | Tempo progress target | `id`, `default_target_bpm` (> 0) |

Entries whose `exercise_id` is `NULL` (exercise deleted, R-03 of feature 008) are excluded: they
have no target.

## 5. Derived signals (not stored) — returned by `Metrics.signals/1`

| Signal | Fields per row | Period | Empty rule |
|---|---|---|---|
| Consistency | `week_start` (Monday), `sessions`, `active_users`, `sessions_per_active_user` (2 dp) | 12 Monday–Sunday weeks ending with the current one, newest first | `active_users = 0` ⇒ ratio `nil` |
| Tempo progress | `pairs`, `mean_percent` (1 dp), `median_percent` (1 dp) | all time | `pairs = 0` ⇒ mean and median `nil` |
| Retention | `month` (first day), `cohort_size`, `matured`, `retained`, `retention_percent` (1 dp) | 12 sign-up months ending with the current one, newest first | `matured = 0` ⇒ percent `nil` |
| Growth | `month`, `accounts` | 12 months ending with the current one, newest first | zero months kept |

Definitions (spec FR-005 – FR-008):

- **Active user** of a week: distinct `account_id` with ≥ 1 `session_completed` dated that week.
- **Tempo pair**: `(user_id, exercise_id)` with ≥ 2 non-deleted entries and target > 0;
  progress = `(last.bpm − first.bpm) × 100 / target`, first/last ordered by `(logged_at, id)`.
  May be negative.
- **Cohort**: accounts whose `account_created.date` is in the month. **Matured**: `signup + 37 <
  today` (UTC). **Retained**: matured and ≥ 1 `session_completed` with `date` in
  `[signup + 30, signup + 37]`.
- "Today" is the UTC date at request time (`Clock.utc_now/0`), injectable for tests.

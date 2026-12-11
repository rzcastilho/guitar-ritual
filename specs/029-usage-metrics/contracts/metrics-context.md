# Contract: `Fretmonk.Metrics` context and emission points

**Feature**: `029-usage-metrics` | Decisions: [research.md](../research.md) R-03, R-04, R-05, R-07

Internal interface used by other contexts and by the Team API controller.

## `Fretmonk.Metrics`

| Function | Returns | Behavior |
|---|---|---|
| `record(account_id, type, %Date{})` | `:ok` always | Schedules one `RecordEvent` job with a fresh event id. Must be called **after** the caller's transaction commits. Any exception or error while scheduling is caught, logged as a warning without identifiers, and swallowed (the event is lost). `type` ∈ `:account_created | :session_completed | :tempo_logged | :plan_copied`. Calls `FaultInjection.maybe_fail!(:metrics_enqueue)` first. |
| `signals(today \\ utc_today())` | `%{as_of, consistency, tempo_progress, retention, growth}` | Read-only, `log: false`; shapes per data-model.md § 5. Raises on DB error (controller answers 503). |
| `event_types()` | `[atom]` | The allowed types, single source for the schema enum. |

## `Fretmonk.Metrics.Workers.RecordEvent` (Oban worker)

- Queue `:metrics`, `max_attempts: 500`, `backoff/1` = `min(2^attempt, 600)` s.
- `perform/1`: calls `FaultInjection.maybe_fail!(:metrics_write)`; then in one transaction locks
  `users` row `FOR KEY SHARE`; if found, inserts the event `ON CONFLICT DO NOTHING` (on `id`, and
  on the `account_created` partial unique index); if not found, writes nothing. Returns `:ok` in
  both cases; raises on DB error (Oban retries).

## `Fretmonk.Accounts.delete_account(%User{})`

`{:ok, user} | {:error, changeset}` — deletes the user row; the database trigger anonymizes
their events in the same transaction. Entry point for the future account-deletion flow (FR-1.11)
and for tests. No UI.

## Emission points (changed functions; public return values unchanged)

| Function | Emits | When |
|---|---|---|
| `Accounts.sign_in_with_identity/1` | `account_created`, date = UTC date of `now` | The upsert inserted (returned `inserted_at == now`), not on a returning sign-in |
| `Practice.record_fact/2` (`session_completed`) | `session_completed`, date = `fact.date` | A new `practice_sessions` row was inserted; `:duplicate` emits nothing |
| `Practice.record_fact/2` (`tempo_logged`) | `tempo_logged`, date = UTC date of the save | A new `practice_tempo_entries` row was inserted; resends, `tempo_deleted` and invalid facts emit nothing |
| `Plans.copy_ready_plan/4` | `plan_copied`, date = UTC date of the save | Result `{:ok, %{duplicate: false}}`; replays, `:already_copied`, rate-limit, limit, not-found, `:gone`, `:failed` emit nothing |

All emissions happen after `Repo.transaction/2` returns successfully, never inside it.

## Fault-injection seams (only in `:test_routes` builds)

- `:metrics_enqueue` — next `Metrics.record/3` raises before `Oban.insert/1` (simulates "could
  not even be scheduled").
- `:metrics_write` — next `RecordEvent.perform/1` raises (simulates "measurement failing").

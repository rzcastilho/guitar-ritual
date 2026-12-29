# Contract: Server context `Fretmonk.Reminders` (063)

New context `lib/fretmonk/reminders.ex` with modules under `lib/fretmonk/reminders/`. Web code calls
only the public functions below. All functions taking a `Scope` read the user id from it only.

## 1. Public functions

| Function | Returns | Notes |
|---|---|---|
| `get_settings(scope)` | `%Settings{} \| nil` | |
| `change_settings(scope_or_settings, attrs)` | `Ecto.Changeset.t()` | for the form; `time_of_day` default `~T[19:00:00]` |
| `save(scope, attrs, device_zone)` | `{:ok, %Settings{}} \| {:error, changeset}` | first insert puts `valid_zone(device_zone)`; later saves never change the zone; `armed_at` rules of data-model § 1 |
| `use_zone(scope, zone)` | `{:ok, %Settings{}} \| {:error, :invalid_zone \| :no_settings}` | FR-011 |
| `valid_zone(zone)` | IANA string | unknown, empty or nil → `"America/Sao_Paulo"` |
| `turn_off_by_token(token_binary)` | `{:ok, locale} \| :error` | sets `enabled = false`; idempotent; `:error` when no row |
| `record_report(payload_map)` | `:ok` | webhook semantics of http-routes § 4 |
| `export(user)` | map or `nil` | data-model § 5 |
| `unsubscribe_url(settings)` | string | uses `FretmonkWeb.Endpoint.url/0` |

Internal modules: `Settings`, `Day` (schemas), `Schedule` (pure: `due_at/3`, `local_date/2`),
`Eligibility` (`today/3`, research R-08), `Email` (builder), `Mailer`, `FakeMailbox` (dev/e2e
adapter), `NotConfigured` (prod adapter without credentials), `Workers.Dispatch`, `Workers.Deliver`, `Workers.PruneDays`.

`Fretmonk.Plans` gains `reminder_day_blocks(user_id, weekday)` →
`[%{plan_id, name, blocks: [%{id, duration_minutes}]}]` in plan order (active plans only).

## 2. Workers

| Worker | Queue | Trigger | Uniqueness | Behaviour |
|---|---|---|---|---|
| `Dispatch` | `reminders` | cron `* * * * *` | `unique: [period: 50]` | scans enabled, not stopped settings; enqueues `Deliver` for dates whose `due_at <= now < due_at + 2h`, `due_at > armed_at`, no day row (today and yesterday in the saved zone) |
| `Deliver` | `reminders` | Dispatch | `keys: [:user_id, :date]`, states all but `completed/cancelled/discarded`, `period: :infinity` | research R-07; `max_attempts: 20`, backoff `min(30 * 2^(n-1), 600)` s |
| `PruneDays` | `default` | cron `0 4 * * *` | — | deletes `reminder_days` with `date < today_utc - 30` |

## 3. Configuration

```elixir
# config/config.exs
config :elixir, :time_zone_database, Tz.TimeZoneDatabase
config :fretmonk, Fretmonk.Reminders.Mailer, adapter: Fretmonk.Reminders.FakeMailbox
config :swoosh, :api_client, Swoosh.ApiClient.Req
# queue reminders: 5; crontab gains Dispatch and PruneDays
# config/test.exs
config :fretmonk, Fretmonk.Reminders.Mailer, adapter: Swoosh.Adapters.Test
# config/runtime.exs (prod): Postmark when POSTMARK_SERVER_TOKEN is set; otherwise the
# Fretmonk.Reminders.NotConfigured adapter (every send is a temporary error, so reminders are
# dropped at 2 h) and a boot warning. FakeMailbox is never selected in prod.
```

Environment variables (documented in `docs/operations/production-config.md`): `POSTMARK_SERVER_TOKEN`,
`POSTMARK_MESSAGE_STREAM` (default `reminders`), `REMINDER_FROM_EMAIL`, `POSTMARK_WEBHOOK_SECRET`.
Production refuses to boot with `POSTMARK_SERVER_TOKEN` set and `REMINDER_FROM_EMAIL` unset.

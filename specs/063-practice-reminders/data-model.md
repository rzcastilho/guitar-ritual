# Data model: Practice reminders (063)

Two new tables, one migration (`mix ecto.gen.migration create_reminders`). No change to existing
tables. Both tables cascade from `users`, so account deletion (spec 036) erases them with no new code.
Existing accounts get no row: no row means reminders off (FR-002).

## 1. `reminder_settings` — one per account

Schema `Fretmonk.Reminders.Settings` (`lib/fretmonk/reminders/settings.ex`). Created on the first save
of the Reminders screen; kept (with `enabled = false`) when reminders are turned off.

| Column | Type | Null | Default | Rule |
|---|---|---|---|---|
| `id` | `binary_id` | no | generated | primary key |
| `user_id` | `binary_id` → `users.id` | no | | `on_delete: :delete_all`; unique index `reminder_settings_user_id_index`; set from the `Scope`, never cast |
| `enabled` | `boolean` | no | `false` | the switch |
| `time_of_day` | `time` | no | `19:00:00` | check `reminder_settings_time_step`: `extract(second from time_of_day) = 0 and extract(minute from time_of_day)::int % 15 = 0` (FR-004) |
| `time_zone` | `string` (≤ 64) | no | | IANA identifier validated with `Tz` before insert; set from the device on the first save, or `America/Sao_Paulo` (FR-009); changed only by the "use this device's zone" action (FR-010, FR-011) |
| `armed_at` | `utc_datetime` | no | | set to now when `enabled` becomes true or `time_of_day`/`time_zone` change; a date's reminder is eligible only when its due instant is later (FR-005, FR-025, research R-06) |
| `stopped_reason` | `Ecto.Enum` `[:rejected]` | yes | `null` | set with `enabled = false` at the 3rd consecutive permanent rejection (FR-032); cleared when turned on again (FR-034) |
| `rejection_count` | `integer` | no | `0` | check `>= 0`; consecutive permanent rejections; reset by a delivery report or by turning on (FR-033, FR-034) |
| `unsubscribe_token` | `binary` (32 bytes) | no | | random (`:crypto.strong_rand_bytes(32)`) at insert, never rotated, never cast; unique index `reminder_settings_unsubscribe_token_index` (FR-026, FR-028) |
| `inserted_at`, `updated_at` | `utc_datetime` | no | | |

Partial index `reminder_settings_enabled_index` on `(user_id) WHERE enabled` for the dispatcher scan.

**Changesets**

- `save_changeset(settings, attrs, now)` casts only `enabled` and `time_of_day`. Validates the step
  rule. If `enabled` changes to true: sets `armed_at = now`, `rejection_count = 0`,
  `stopped_reason = nil`. If `time_of_day` changes while enabled: sets `armed_at = now`.
- `zone_changeset(settings, zone, now)` sets `time_zone` (validated) and `armed_at = now`. Not reachable
  from form params; called only by the "use this device's zone" event.
- `time_zone` on the first insert is put on the struct by `Reminders.save/3` from the validated device
  zone, never cast.

**State transitions** (`enabled`, `stopped_reason`)

```text
(no row) --save on--> on
on --save off / link / one-click--> off            (stopped_reason unchanged = nil)
on --3rd permanent rejection--> off+rejected
off --save on--> on                                (count reset)
off+rejected --save on--> on                       (count reset, reason cleared)
off+rejected --link--> off+rejected                (link changes nothing else, FR-028)
```

## 2. `reminder_days` — the handled day

Schema `Fretmonk.Reminders.Day` (`lib/fretmonk/reminders/day.ex`). One row per account and calendar
date in the zone saved when the reminder was due (FR-016). Not shown, not exported; deleted after 30
days by `Fretmonk.Reminders.Workers.PruneDays`.

| Column | Type | Null | Rule |
|---|---|---|---|
| `id` | `binary_id` | no | primary key |
| `user_id` | `binary_id` → `users.id` | no | `on_delete: :delete_all` |
| `date` | `date` | no | local date in the saved zone; unique index `reminder_days_user_id_date_index` on `(user_id, date)` |
| `status` | `Ecto.Enum` `[:sending, :sent, :skipped, :dropped]` | no | see transitions |
| `due_at` | `utc_datetime` | no | due instant computed for that date (research R-05) |
| `attempt_ref` | `bigint` | yes | Oban job id that owns a `sending` row (research R-07) |
| `handover_at` | `utc_datetime` | yes | committed just before the mailer call, cleared on a returned temporary error; still set on retry = crash mid-call → `dropped` (research R-07 step 6) |
| `provider_message_id` | `string` (≤ 128) | yes | id returned by the sending service; index for the webhook lookup |
| `rejected_at` | `utc_datetime` | yes | set once when a permanent rejection is counted for this message (idempotent webhook) |
| `inserted_at`, `updated_at` | `utc_datetime` | no | |

Index `reminder_days_date_index` on `date` for pruning.

**State transitions**

```text
(none) --not eligible (rest day, no active plan, complete)--> skipped
(none) --later than due_at + 2h--> dropped
(none) --eligible--> sending --accepted--> sent
                     sending --temporary error--> sending (same attempt_ref, retried)
                     sending --later than due_at + 2h on retry--> dropped
                     sending --retry finds handover_at set (crash mid-call)--> dropped (nothing sent)
                     sending --permanent error--> dropped (rejected_at set, count +1)
sent --bounce webhook (permanent)--> sent (rejected_at set, count +1)
sent --delivery webhook--> sent (count reset on the settings)
```

A final row (`sent`, `skipped`, `dropped`) is never changed back; no second row for the same date can
exist.

## 3. Derived values (not stored)

- **Due instant** for `(date, time_of_day, time_zone)`: `DateTime.new/4`; gap → first moment after;
  ambiguous → first occurrence (FR-012).
- **Today's summary** (`Fretmonk.Reminders.Eligibility`): blocks of active plans on today's weekday,
  grouped per plan in plan order (`Plans.plan_ranks/1`), each `%{name, blocks, minutes}`, with totals.
  Complete when every listed block id has `completed: true` in today's `practice_day_states.blocks`
  for `(user_id, date, weekday)`.
- **Reminders screen view**: `%{enabled, time_of_day, time_zone, stopped_reason, device_zone,
  zone_differs?}`.

## 4. Existing entities read

| Entity | Table | Read for |
|---|---|---|
| Account | `users` (`email`, `locale`) | recipient, language at sending time (FR-017, FR-035) |
| Plan | `plans` (`active`, `name`, `order_position`, `inserted_at`) | active plans with blocks today, order |
| Block | `blocks` (`day`, `duration_minutes`) | count and minutes |
| Day state | `practice_day_states` (`date`, `weekday`, `blocks`) | completion (clarify review) |

## 5. Export shape (FR-038)

`account.reminders` in the export document (`Fretmonk.DataExport`):

```json
{ "enabled": true, "time_of_day": "19:00", "time_zone": "America/Sao_Paulo", "stopped_for_rejections": false }
```

`null` when the account never saved the setting. The token, counters, `armed_at` and day rows are not
exported.

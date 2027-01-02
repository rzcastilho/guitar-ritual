# Data model: 14-day Pro trial and opening Pro to the public

Phase 1 of [plan.md](./plan.md). One migration (`priv/repo/migrations/<ts>_trials_and_launch.exs`,
generated with `mix ecto.gen.migration trials_and_launch`): one altered table, two new tables.
Decisions referenced as R-nn are in [research.md](./research.md).

## 1. `sales_state` (altered, 070 singleton)

| Column | Type | Notes |
|---|---|---|
| `first_opened_at` | `utc_datetime`, null | New. Set once by the first successful `Launch.open/1`; never cleared. Reported by every later run ("already open since"). |

`open`, `changed_at`, `changed_by` unchanged. `Launch.open/1` and `Launch.close/1` lock this row
`FOR UPDATE`; sign-up reads it `FOR SHARE` (R-03).

## 2. `trials` (new) — schema `Fretmonk.Billing.Trial`

| Column | Type | Rules |
|---|---|---|
| `user_id` | `binary_id`, PK, FK `users` `ON DELETE CASCADE` | At most one trial per account, structurally (FR-010). Cascade erases it on deletion (FR-019). |
| `origin` | enum `at_opening`, `at_sign_up` | `at_opening`: granted by `Launch.open/1`; `at_sign_up`: granted at account creation while open (or by the sweep's grant-missing pass). |
| `starts_at` | `utc_datetime`, not null | The opening instant or the account's creation instant. |
| `ends_at` | `utc_datetime`, not null | `starts_at + trial_days × 86 400 s`; recomputed only on resume (`now + remaining_seconds`). |
| `state` | enum `running`, `paused`, `ended`, `converted` | See § 2.1. |
| `remaining_seconds` | `integer`, null | Set only while `paused`: `ends_at − paused instant`, ≥ 0. |
| `converted_at` | `utc_datetime`, null | The payment instant that converted it (R-11). |
| `announced_at` | `utc_datetime`, null | When the opening announcement was enqueued; null for `at_sign_up` trials forever (new accounts are not announced). |
| `announcement_email_state` | enum `pending`, `sent`, `failed`, null | Null when no announcement is due. |
| `notice_dismissed_at` | `utc_datetime`, null | The on-screen announcement is shown while `announced_at` set and this is null (R-09). |
| `ending_email_at` | `utc_datetime`, null | When the 72-hour email was enqueued; never reset (sent at most once per trial). |
| `ending_email_state` | enum `pending`, `sent`, `failed`, null | |
| `inserted_at`, `updated_at` | `utc_datetime` | |

Checks: `ends_at > starts_at`; `remaining_seconds IS NOT NULL` iff `state = 'paused'`;
`converted_at IS NOT NULL` iff `state = 'converted'`. Indexes: `(state, ends_at)` for the sweep.

Grant rule (FR-004, FR-010): a trial row is inserted only for a user with no `trials` row **and** no
row in `pro_entitlements`, `subscriptions` or applied `payments` (billing history), always with
`ON CONFLICT (user_id) DO NOTHING`. Linking a sign-in method (067) never calls the grant.

### 2.1 State transitions

```text
          open / sign-up while open
                    │
                    ▼
   close ┌──────► running ──────── payment (R-11) ───────► converted
  ┌──────┤          │  ▲                                      ▲
  ▼      │   ends_at ≤ now (sweep)                            │
paused ──┘          │  └──── reopen: ends_at = now + remaining │
  (reopen)          ▼                                          │
                  ended ── payment within conversion window ───┘
```

- `running → paused`: `Launch.close/1` (FR-032).
- `paused → running`: `Launch.open/1` on reopen; days left identical (US8-5).
- `running → ended`: `TrialSweep` at `ends_at`; tier becomes `Tier.desired/2` (Free unless a paid
  period or grace covers it).
- `running → converted`: any applied payment while running (US4).
- `ended → converted`: an applied payment with `paid_at ≤ ends_at + conversion_window_days`.
- `ended` and `converted` are final; no transition creates a second row.

## 3. `sales_openings` (new) — schema `Fretmonk.Billing.SalesOpening`, read-only for the product

| Column | Type | Notes |
|---|---|---|
| `id` | `bigserial` | |
| `kind` | enum `open`, `reopen`, `close` | |
| `at` | `utc_datetime`, not null | The instant of the state change. |
| `run_by` | `string`, not null | Name given with `--by` / `by:` (who ran the action and made the statement). |
| `terms_published_statement` | `boolean`, not null | `true` for `open`/`reopen` (refused otherwise); `false` for `close`. |
| `test_purchase_statement` | `boolean`, not null | Test purchase of each period and payment method stated as working: `true` for `open`/`reopen` (refused otherwise); `false` for `close`. |
| `trials_granted` | `integer` | New trials inserted by this run. |
| `trials_resumed` | `integer` | Paused trials resumed (reopen). |
| `trials_paused` | `integer` | Running trials paused (close). |
| `announcements_enqueued` | `integer` | |

A refused or already-open run writes no row (FR-002, FR-003). Email sent/failed counts reported by
the action (FR-006) are read from `trials.announcement_email_state` at report time.

## 4. Tier values (in `Fretmonk.Entitlements`, no table)

| Function | Default | Config key |
|---|---|---|
| `trial_days/0` | 14 | `:trial_days` |
| `trial_notice_hours/0` | 72 | `:trial_notice_hours` |
| `session_bound_ms/0` | 14 400 000 (4 h) | `:session_bound_ms` |
| `conversion_window_days/0` | 7 | `:conversion_window_days` |
| `email_retry_window_hours/0` | 24 | `:email_retry_window_hours` |

Read with the module's existing `setting/2`; overridable in `config/runtime.exs` from the
environment (documented in `docs/operations/production-config.md`).

## 5. Derived: desired tier (R-05, `Fretmonk.Billing.Tier`)

```text
desired(user, now) =
  :pro   if not Sales.open?()
  :pro   if trial.state in (running, converted) and trial.ends_at > now
                                   # converted: paid Pro stopping early never costs trial days
  :pro   if pro_entitlements.paid_until > now or a subscription covers now (070/071 rule)
  :free  otherwise
```

Written to `users.tier` by the opening/closing action, the trial sweep and 070's `end_period/2`.

## 6. Derived: team figures (R-12)

| Figure | Definition |
|---|---|
| `on_trial` | `users.tier = pro` and trial `running` |
| `pro_subscribed` | `users.tier = pro`, paid period/grace covers now, and not counted above (paid wins over trial after conversion, since the trial is then `converted`) |
| `free` | `users.tier = free` |
| `pro_other` | remaining accounts (on Pro by neither: sales closed, or created while closed) |
| `total` | count of `users`; `on_trial + pro_subscribed + free + pro_other = total` |
| `trials.decided` | `converted`, or `ended` with `ends_at + 7 d ≤ now` |
| `trials.undecided` | `running`, `paused`, or `ended` with `ends_at + 7 d > now` |
| `trials.conversion_share` | `converted / decided`, one decimal place; `nil` (not available) when `decided = 0` |

Each trial figure is also given per `origin`. No identifier, email or name leaves the query.

## 7. Export (`Fretmonk.DataExport`, `format_version` 3)

`"trial"`: `{"origin", "starts_at", "ends_at", "state", "converted_at"}` with `state` as the
translated word of § 2 in the account's language; the key is absent when the account has no trial.
Email markers and the dismissal instant are operational and not exported.

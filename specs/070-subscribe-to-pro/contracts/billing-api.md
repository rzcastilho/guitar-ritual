# Contract: `Fretmonk.Billing` context and `Entitlements` additions (070)

Server API used by the web layer, the workers and the tests. Types follow
[data-model.md](../data-model.md).

## `Fretmonk.Entitlements` (additions; still the one place for tier values)

| Function | Returns |
|---|---|
| `prices/0` | `%{{currency, plan} => cents \| nil}` for `usd`/`brl` × `monthly`/`yearly` |
| `price(currency, plan)` | `{:ok, cents}` \| `:unset` |
| `prices_set?/0` | all four are integers |
| `minimum_purchase_age/0` | `18` |
| `comparison/0` | `%{free: for_tier(:free), pro: for_tier(:pro), pro_tools: locked_tools(:free)}` — what the plans page renders |

## `Fretmonk.Billing.Sales`

| Function | Returns |
|---|---|
| `open?/0` | stored `open` and `openable?/0` |
| `openable?/0` | `Entitlements.prices_set?() and Application.get_env(:fretmonk, :cancel_in_product, false)` |
| `put(open, changed_by)` | `:ok` — team/test tooling only; no web caller outside `/__test__` |

## `Fretmonk.Billing`

| Function | Contract |
|---|---|
| `plan_view(scope, now \\ Clock.utc_now())` | `{:offers, offers}` \| `{:current, summary}` \| `{:pix_pending, purchase}` \| `{:confirming, purchase}`; `offers` carries `tail_of: paid_until` when inside the last 7 days of a Pix period (FR-019) |
| `summary(choice, scope, now)` | `{:ok, %{amount, currency, plan, method, renews?: boolean, next_charge_at \| ends_at, starts_at}}` (the other of `next_charge_at`/`ends_at` is `nil`) \| `{:error, :price_unset \| :invalid_choice}` — the exact values the summary shows and `start_purchase/2` uses; `choice` is `%{plan, currency, method}` |
| `start_purchase(scope, %{plan, currency, method, age_confirmed: true, pix_reminder_opt_in: boolean})` (`pix_reminder_opt_in` ignored for card) | `{:ok, %{redirect_url}}` (card) \| `{:ok, %Purchase{}}` (pix) \| `{:error, :sales_closed \| :age_not_confirmed \| :already_pro \| :price_unset \| :provider_unavailable \| :not_configured}`; creates nothing on error (FR-021, FR-026) |
| `new_pix_code(scope)` | voids the current code, same as `start_purchase/2` with the last choice |
| `get_purchase(scope, id)` | the account's purchase or `nil` (owner check, Principle II) |
| `apply_event(event)` | see [webhook.md](./webhook.md) § 3; `:ok` \| `{:error, reason}` (Oban retries) |
| `end_paid_periods(now)` | count of accounts moved to Free (FR-020) |
| `turn_off_pix_reminders(token)` | `{:ok, locale}` \| `:error` |
| `list_issues(opts)` | issues, newest first (used by `mix billing.issues`) |

## `Fretmonk.Billing.Period`

`add(%DateTime{}, :monthly | :yearly) :: DateTime.t()` — same instant of day; day clamped to the last
day of a shorter month (31 Jan → 28/29 Feb; 29 Feb + 1 year → 28 Feb).

## Workers (Oban)

| Worker | Queue | Uniqueness | Schedule |
|---|---|---|---|
| `Billing.Workers.ApplyEvent` | `billing` | `event_id` | on webhook |
| `Billing.Workers.VoidPurchase` | `billing` | `purchase_id` | after any new purchase (card or Pix) and after a paid one, for the account's other `awaiting_payment` purchases |
| `Billing.Workers.CancelDuplicateSubscription` | `billing` | subscription ref | after a `duplicate_paid` card invoice (webhook.md § 3) |
| `Billing.Workers.EndPaidPeriods` | `billing` | period 60 s | cron `* * * * *` |
| `Billing.Workers.DeliverPaymentConfirmation` | `billing_email` | `payment_id` | after apply; retries (max 20) |
| `Billing.Workers.DispatchPixReminders` | `billing_email` | period 3600 s | cron `0 * * * *` |
| `Billing.Workers.DeliverPixReminder` | `billing_email` | `user_id` + `paid_until` | by dispatch |
| `Billing.Workers.ExpirePixCodes` | `billing` | period 60 s | cron `* * * * *` (marks `awaiting_payment` Pix purchases past `expires_at` as `expired` and broadcasts) |

## Mix task

`mix billing.issues [--since YYYY-MM-DD] [--kind KIND]` — prints kind, time, account id, provider ref,
amount and currency; never card data, never email addresses.

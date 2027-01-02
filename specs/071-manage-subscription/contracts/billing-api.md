# Billing context, provider behaviour and workers (additions)

Everything extends feature 070's `Fretmonk.Billing` (`lib/fretmonk/billing.ex`). Functions take the
caller's `%Scope{}`; the account id comes only from the scope (Principle II). Return shapes are the
contract; bodies belong to implementation.

## Provider behaviour (`Fretmonk.Billing.Provider`, new callbacks)

```elixir
@callback cancel_at_period_end(ref :: String.t()) :: :ok | {:error, error()}
@callback resume(ref :: String.t()) :: :ok | {:error, error()}
@callback schedule_switch(ref :: String.t(), %{plan: plan, currency: currency, amount: pos_integer(), effective_at: DateTime.t()}) ::
            {:ok, %{schedule_ref: String.t()}} | {:error, error()}
@callback unschedule_switch(ref :: String.t(), schedule_ref :: String.t()) :: :ok | {:error, error()}
@callback start_card_change(ref :: String.t(), %{success_url: String.t(), cancel_url: String.t()}) ::
            {:ok, %{session_ref: String.t(), redirect_url: String.t()}} | {:error, error()}
@callback attach_card(ref :: String.t(), setup_ref :: String.t()) ::
            {:ok, %{brand: String.t(), last4: String.t()}} | {:error, error()}
@callback retry_open_invoice(ref :: String.t()) :: :ok | {:error, error()}
@callback fetch_subscription(ref :: String.t()) ::
            {:ok, %{status: String.t(), cancel_at_period_end: boolean(), current_period_end: DateTime.t(),
                    schedule_ref: String.t() | nil, card_brand: String.t() | nil, card_last4: String.t() | nil}}
            | {:error, error()}
```

`Provider.call(fun, args)` runs the adapter call bounded by `Entitlements.provider_wait_ms/0`; a
timeout or exception is `{:error, :provider_unavailable}` (FR-022). `Stripe` implements them with Req
(`receive_timeout` = the same bound); `SimulatedProvider` keeps the state in
`SimulatedProvider.Store` and honours the down switch and an injected delay.

## Reading

| Function | Returns |
|---|---|
| `ever_paid?(scope)` | `boolean()` — at least one `payments` row for the account |
| `subscription_access(scope)` | `:screen \| :plans_page \| :not_found` (FR-001 table) |
| `subscription_view(scope, now \\ Clock.utc_now())` | view map (data-model.md § 9), from rows only, `last_known: false` |
| `refresh(scope)` | `{:ok, view}` after reading the company and correcting drift (mismatch issue), or `{:error, :provider_unavailable}` |
| `get_receipt(scope, id)` | `%{payment, seller, method_label, state}` or `nil` |
| `delete_notice(scope)` | `:subscription_ends \| :none` |
| `export(user)` | `%{subscriptions: [...], payments: [...]}` — plain values, no card data, no references |

## Owner actions

All lock account → subscription, re-check, call the company inside the lock, write only on `:ok`,
record a `subscription_events` row (unique), enqueue the email, broadcast
`{:subscription_changed, id}` after commit.

| Function | Success | Errors |
|---|---|---|
| `cancel(scope)` | `{:ok, %{ends_at: dt}}` or `{:ok, :already}` | `:not_allowed`, `:provider_unavailable` (nothing written; `ReconcileSubscription` enqueued) |
| `undo_cancel(scope)` | `{:ok, %{next_charge_at: dt}}` / `{:ok, :already}` | `:not_allowed` (ended or not cancelled), `:provider_unavailable` |
| `switch_summary(scope)` | `{:ok, %{to_plan, amount, currency, effective_at}}` | `:not_allowed` (Pix, cancelled, grace; with reason atom) |
| `confirm_switch(scope, shown_amount)` | `{:ok, switch}` / `{:ok, :already}` | `{:price_changed, summary}`, `:not_allowed`, `:provider_unavailable` |
| `undo_switch(scope)` | `{:ok, :undone}` / `{:ok, :already}` | `:provider_unavailable` |
| `start_card_change(scope, urls)` | `{:ok, redirect_url}` | `:not_allowed` (Pix, ended), `:provider_unavailable` |

Cancel during a grace sets `cancel_effective_at = grace_ends_at`, closes the grace's retries at the
company (`cancel_at_period_end` plus `retry` off) and keeps Pro to the grace end (FR-008). Cancel
discards a scheduled switch (`discarded`, event `switch_discarded`, no own email).

## Event application (`apply_event/1`, new and extended types)

| Type (reduced) | Effect |
|---|---|
| `invoice.payment_failed` `{subscription, object_id, due_at, attempt}` | open or update the grace (unique per due instant); subscription `past_due`; `paid_until` = grace end; event `renewal_failed` + email once |
| `invoice.paid` (extended: `card_brand`, `card_last4`, `billing_reason`) | 070 behaviour; plus: payment `plan` and short form; an open grace for `period_start` → `fixed` (event `renewal_fixed`, no email); an expired grace → honoured once, subscription stays `ended`; a scheduled switch whose `effective_at` = `period_start` → `applied`, subscription plan/amount updated |
| `customer.subscription.updated` `{object_id, status, cancel_at_period_end, current_period_end}` | correct drift only (R-09), mismatch issue when the row disagreed |
| `customer.subscription.deleted` | 070 `ended`; plus `ended_at` and `ended_reason` (`cancelled` if `cancel_effective_at` set, else kept) |
| `checkout.session.completed` `mode=setup` `{object_id, setup_ref, subscription}` | `attach_card/2`; short form stored; event `card_changed` + email; if `past_due`, `retry_open_invoice/1` |
| `checkout.session.expired` `mode=setup` | event `card_change_failed` (no email) |
| `charge.refunded` / `charge.dispute.created` | 070 issue; plus `payments.state` = `refunded` / `disputed` |

## Deletion

`end_for_deleted_account!(user_id)` — called inside `Accounts.delete_own_account/1`'s transaction
before the delete: live subscription `ended` (`account_deleted`), scheduled switch `discarded`, open
grace `deleted`, `CancelDeletedSubscription` job inserted in the same transaction. No email.

## Workers (queue `billing`)

| Worker | Trigger | Retry |
|---|---|---|
| `ExpireRenewalGraces` | cron `* * * * *` | sweep is idempotent |
| `CancelEndedSubscription` | grace expired | until `:ok`, max_attempts 20 |
| `CancelDeletedSubscription` | deletion | until `:ok`, max_attempts 50; after the first failure records `cancel_pending` issue once |
| `ReconcileSubscription` | unconfirmed action, mismatch | `fetch_subscription/1`, writes the real state, unique per subscription for 60 s |
| `DeliverSubscriptionEmail` | each emailing event | unique per `event_id`, backoff; locale read at send time, fallback `en` |

## Values (`Fretmonk.Entitlements`)

`renewal_grace_days/0` (7), `minimum_renewal_retries/0` (3), `provider_wait_ms/0` (5000), `seller/0`.
`Sales.openable?/0` = prices set ∧ `:cancel_in_product` ∧ seller name set.

## Emails (`Fretmonk.Billing.SubscriptionEmail`)

Kinds: `cancellation_confirmed` (end date; "the plan switch will not happen" when one was discarded),
`cancellation_undone` (next charge date), `switch_scheduled` (new plan, amount, date),
`switch_undone`, `renewal_failed` (how to fix, grace end date, link `/account/subscription`),
`renewal_not_fixed` (why Pro ended, nothing deleted), `card_changed` (new short form). Subject and body
through Gettext; plain text + HTML; no error codes; no card number.

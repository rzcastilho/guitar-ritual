# Contract: payment confirmations (070)

Inbound contract between the payment company (Stripe, research R-01) and
`POST /webhooks/payments/stripe`. The simulated provider sends the same shape, signed with the test
secret.

## 1. Verification

1. Read `Stripe-Signature`; parse `t` and every `v1`.
2. Reject if `t` is missing, not an integer, or `|now - t| > 300` s.
3. Compute `HMAC-SHA256(STRIPE_WEBHOOK_SECRET, "#{t}.#{raw_body}")`, hex; accept if it equals any `v1`
   under `Plug.Crypto.secure_compare/2`.
4. Reject → `400`, empty body, one `payment_issues` row `kind: forged` (no account, `provider_ref` =
   the body's `id` when it parses as JSON, else null). Nothing else is written or logged.

## 2. Reduction

Only these fields are read from the verified JSON and passed to the job (no payload stored):

| Event type | Fields used |
|---|---|
| `checkout.session.completed` | `id`, `data.object.id`, `metadata.purchase_id`, `subscription`, `payment_status` |
| `checkout.session.expired` | `id`, `metadata.purchase_id` |
| `invoice.paid` | `id`, `data.object.id` (invoice), `subscription`, `amount_paid`, `currency`, `lines.data[0].period.start/end`, `subscription_details.metadata.purchase_id`, `status_transitions.paid_at` |
| `payment_intent.succeeded` | `id`, `data.object.id`, `amount_received`, `currency`, `payment_method_types`, `metadata.purchase_id`, `created` |
| `payment_intent.payment_failed`, `payment_intent.canceled` | `id`, `data.object.id`, `metadata.purchase_id` |
| `customer.subscription.deleted` | `id`, `data.object.id` |
| `charge.refunded`, `charge.dispute.created` | `id`, `data.object.payment_intent` or `invoice`, `amount`, `currency` |

Card-only PaymentIntents created by Checkout (`payment_method_types` without `pix`) are ignored in favour
of `invoice.paid`, so one card payment is counted once.

## 3. Application rules (`Fretmonk.Billing.apply_event/1`, in one transaction)

| Case | Effect |
|---|---|
| `payment_events` already has `(provider, event_id)` | webhook answers `200`, no job |
| purchase unknown or its `user_id` is null (account deleted) | issue `unknown_account`; nothing else (US4-3) |
| amount or currency ≠ purchase (first payment) or subscription (renewal) | issue `mismatch`; nothing else (FR-016) |
| `payments` already has `(provider, provider_ref)` | no-op (SC-003) |
| first paid card invoice of a purchase whose account already has an `active` or `past_due` subscription (a second card purchase that slipped past R-09) | no second subscription row (the partial unique index of data-model § 3 is never hit); insert the payment covering `max(paid_at, paid_until)` + one period, so it is not lost; `paid_until` = that end; purchase `paid`; issue `duplicate_paid`; enqueue `CancelDuplicateSubscription` (retried `provider.cancel_subscription/1` after commit) so the new subscription never renews (US5-3); enqueue confirmation email |
| paid card invoice | insert payment (covers the invoice period, or the deferred period, R-06); subscription `active`, `current_period_end = max`; `paid_until = max`; tier `:pro`; purchase `paid`; enqueue one confirmation email |
| Pix `payment_intent.succeeded` | insert payment covering `max(paid_at, paid_until)` + one period; `paid_until` = that end; tier `:pro`; purchase `paid` even if `expired`/`voided` (issue `duplicate_paid` when `voided`, when the account already had more than 7 days left, or when it has an `active` or `past_due` subscription); enqueue confirmation email |
| any payment applied above | after commit, enqueue `VoidPurchase` for every other `awaiting_payment` purchase of the account, whatever its method (card: expire the Checkout Session; Pix: cancel the PaymentIntent), so a second tab cannot pay (US5-3) |
| failed / canceled / session expired | purchase state only (`refused`/`cancelled`/`expired`); no payment |
| subscription deleted | subscription `ended`; Pro ends at `paid_until` by `EndPaidPeriods` |
| refund / dispute | issue `refund` / `chargeback`; tier and `paid_until` unchanged |

After commit: broadcast `{:purchase_updated, purchase_id}` and, when the tier changed,
`{:tier_changed, :pro}` on `"billing:user:<id>"`. Sales state is never read.

## 4. Provider behaviour (`Fretmonk.Billing.Provider`)

```elixir
@callback start_card_checkout(purchase, %{success_url: String.t(), cancel_url: String.t(),
            email: String.t(), defer_until: DateTime.t() | nil}) ::
            {:ok, %{session_ref: String.t(), redirect_url: String.t()}} | {:error, :provider_unavailable | :not_configured}
@callback start_pix(purchase, ttl_s :: pos_integer()) ::
            {:ok, %{payment_ref: String.t(), code: String.t(), qr_url: String.t(), expires_at: DateTime.t()}}
            | {:error, :provider_unavailable | :not_configured}
@callback void(purchase) :: :ok | {:error, term()}   # card: expire the session; Pix: cancel the PaymentIntent
@callback cancel_subscription(subscription_ref :: String.t()) :: :ok | {:error, term()}   # immediate, no renewal
@callback webhook_secret() :: String.t() | nil
```

Each call has a 10 s Req timeout and no retry inside the request (the LiveView answers at once; FR-021).

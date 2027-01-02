# Data model: Subscribe to Pro (070)

Phase 1 of [plan.md](./plan.md). PostgreSQL tables added by one migration
(`mix ecto.gen.migration create_billing`). Ids are `binary_id` like the rest of the schema. Amounts are
integer minor units; currencies are `usd` | `brl`. Decisions referenced as R-nn are in
[research.md](./research.md).

## 1. `sales_state` (singleton) — Sales state

| Field | Type | Rules |
|---|---|---|
| `id` | integer, PK | always `1` (check constraint `id = 1`) |
| `open` | boolean, not null | default `false`; the migration inserts the closed row |
| `changed_at` | utc_datetime | |
| `changed_by` | text | free text for team tooling (e.g. `test`, `mix`) |

Read by `Billing.Sales.open?/0` = `open and openable?()` (R-03). No product route writes it.

## 2. `purchases` — Purchase (and Pix code)

| Field | Type | Rules |
|---|---|---|
| `id` | binary_id PK | |
| `user_id` | FK users, `on_delete: :nilify_all`, nullable | set programmatically, never cast |
| `plan` | enum `monthly` \| `yearly` | |
| `method` | enum `card` \| `pix` | `pix` only with `currency = brl` |
| `currency` | enum `usd` \| `brl` | |
| `amount` | integer > 0 | copied from `Entitlements.price/2` at start; never recomputed |
| `state` | enum (below) | |
| `age_confirmed_at` | utc_datetime, not null | FR-007 |
| `starts_at` | utc_datetime, nullable | when the bought period starts if deferred (FR-019) |
| `provider` | text | `stripe` \| `simulated` |
| `provider_session_ref` | text, nullable | Checkout Session id (card) |
| `provider_payment_ref` | text, nullable, unique with provider | PaymentIntent id (Pix) |
| `provider_subscription_ref` | text, nullable | set by `checkout.session.completed` |
| `pix_code` | text, nullable | cleared on terminal state (R-14) |
| `pix_qr_url` | text, nullable | HTTPS only; cleared on terminal state |
| `expires_at` | utc_datetime, nullable | Pix: `inserted_at + 30 min` |
| `pix_reminder_opt_in` | boolean, not null, default false | the optional unticked box of the Pix summary (FR-019); `false` for card |
| `inserted_at`, `updated_at` | utc_datetime | |

Index: `(user_id, state)`.

State transitions:

```text
started ──(company call ok)──> awaiting_payment ──(verified payment)──> paid
   │                                 ├──(refused)──────────> refused
   │                                 ├──(buyer left/cancel)─> cancelled
   │                                 ├──(30 min, Pix / session expired)─> expired
   │                                 └──(new purchase of either method started,
   │                                     or another purchase of the account paid)──> voided
   └──(company call failed)──> deleted in the same transaction (no half-made purchase, FR-021)
expired | voided | cancelled ──(real payment still arrives)──> paid  (honored, issue duplicate_paid for voided; a card one also gets its subscription cancelled, webhook.md § 3)
```

`refused`, `cancelled`, `expired`, `voided` create no payment, no subscription, no Pro.

## 3. `subscriptions` — Subscription (card)

| Field | Type | Rules |
|---|---|---|
| `id` | binary_id PK | |
| `user_id` | FK users, `on_delete: :nilify_all` | |
| `purchase_id` | FK purchases | the purchase that created it |
| `plan`, `currency`, `amount` | as purchases | renewal amount checked against this, not the current price (FR-004) |
| `provider_subscription_ref` | text, unique | |
| `state` | enum `incomplete` \| `active` \| `past_due` \| `ended` | |
| `current_period_end` | utc_datetime | from the last applied invoice |
| timestamps | | |

At most one `active` or `past_due` subscription per user (partial unique index). A second card purchase paid while one exists never creates a row: it is applied as a `duplicate_paid` payment and its company subscription is cancelled (webhook.md § 3), so `ApplyEvent` never retries on this index.

## 4. `payments` — Payment record

| Field | Type | Rules |
|---|---|---|
| `id` | binary_id PK | |
| `user_id` | FK users, `on_delete: :nilify_all` | |
| `purchase_id` | FK purchases, nullable | renewals point at the subscription's purchase |
| `subscription_id` | FK subscriptions, nullable | |
| `provider`, `provider_ref` | text | **unique** `(provider, provider_ref)` (invoice id or PaymentIntent id) — SC-003 |
| `method` | enum `card` \| `pix` | method type only, no card data |
| `amount`, `currency` | | must equal the purchase/subscription values (FR-016) |
| `paid_at` | utc_datetime | company's time |
| `covers_from`, `covers_until` | utc_datetime | the stretch this payment adds (R-06) |
| `confirmation_email_sent_at` | utc_datetime, nullable | |
| `inserted_at` | utc_datetime | |

## 5. `pro_entitlements` — Pro period (one row per account that ever paid)

| Field | Type | Rules |
|---|---|---|
| `user_id` | PK, FK users `on_delete: :delete_all` | the row locked `FOR UPDATE` by every apply (R-05) |
| `paid_until` | utc_datetime | max end of applied payments (R-06) |
| `source` | enum `card` \| `pix` | method of the latest payment |
| `pix_reminder_for` | utc_datetime, nullable | the `paid_until` already reminded (R-10) |
| `pix_reminders_on_at` | utc_datetime, nullable | set (and `pix_reminders_off_at` cleared) when a Pix payment of a purchase with `pix_reminder_opt_in` is applied; cleared when a Pix payment without it is applied; never changes Pro |
| `pix_reminders_off_at` | utc_datetime, nullable | set by the stop link; never changes Pro |
| `reminder_off_token_hash` | binary, unique, nullable | SHA-256 of the stop link token |
| timestamps | | |

Derived: "Pix period with more than 7 days left" = `source = pix and paid_until > now + 7 days` and no
active subscription.

## 6. `payment_events` — Payment confirmation (dedupe ledger)

| Field | Type | Rules |
|---|---|---|
| `id` | bigserial PK | |
| `provider`, `event_id` | text | **unique** `(provider, event_id)` |
| `type` | text | |
| `received_at`, `processed_at` | utc_datetime | `processed_at` set by `ApplyEvent` |

The event payload is not stored; `ApplyEvent` receives the verified, reduced event map in its Oban args
(ids, amounts, currency, periods, metadata.purchase_id; never card data, R-14).

## 7. `payment_issues` — Payment issue (FR-027)

| Field | Type | Rules |
|---|---|---|
| `id` | bigserial PK | |
| `kind` | enum `forged` \| `unknown_account` \| `mismatch` \| `duplicate_paid` \| `refund` \| `chargeback` | |
| `user_id` | FK users `on_delete: :nilify_all`, nullable | |
| `provider_ref` | text, nullable | |
| `amount`, `currency` | nullable | |
| `inserted_at` | utc_datetime | |

Listed by `mix billing.issues [--since DATE]` (team tooling).

## 8. Existing fields touched

- `users.tier` (057): written by `Fretmonk.Billing` only (`:pro` on applied payment, `:free` by
  `EndPaidPeriods` while sales are open). No schema change.
- `users.locale`: read for email language.

## 9. Configuration (not tables)

- `config :fretmonk, Fretmonk.Entitlements, prices: %{…}` (R-04) and `minimum_purchase_age/0` = 18.
- `config :fretmonk, :cancel_in_product, false` (true only in `dev.exs` and `test.exs` until 004 delivers cancelling).
- `config :fretmonk, Fretmonk.Billing, provider: Fretmonk.Billing.Stripe | Fretmonk.Billing.SimulatedProvider`,
  `pix_code_ttl_s: 1800`.
- `config :fretmonk, :simulated_payments, true` in dev/test only (compiles the simulator and its routes).
- Runtime env: `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, optional `STRIPE_API_BASE`
  (documented in `docs/operations/production-config.md`).

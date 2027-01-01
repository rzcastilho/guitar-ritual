# Data model: Manage, cancel and renew a subscription

One migration, `mix ecto.gen.migration manage_subscriptions`, changes the tables of feature 070
(`priv/repo/migrations/20270101013409_create_billing.exs`) and adds three. Enums stay short strings
with check constraints, amounts integer minor units, instants `utc_datetime`, as in 070. No column
holds a card number, security code, bank data or a raw webhook payload (FR-016, SC-009).

## 1. `subscriptions` (changed)

| Column | Type | Notes |
|---|---|---|
| `card_brand` | string(16), null | Short form: `visa`, `mastercard`, `amex`, … Display only; never exported. |
| `card_last4` | string(4), null | Last four digits. Display only; never exported. Check `card_last4 ~ '^[0-9]{4}$'`. |
| `cancel_requested_at` | utc_datetime, null | Set when the company confirmed `cancel_at_period_end` (R-01). |
| `cancel_effective_at` | utc_datetime, null | The last Pro instant = `current_period_end` at cancel time, or `grace_ends_at` when cancelled during a grace. |
| `ended_at` | utc_datetime, null | When the subscription ended. |
| `ended_reason` | string(16), null | `cancelled`, `renewal_failed`, `account_deleted`, `duplicate` (070's duplicate cancel). |
| `provider_schedule_ref` | text, null | The company's schedule reference while a switch is scheduled (R-02). |

State check unchanged: `incomplete`, `active`, `past_due`, `ended`. Derived display states:

```text
active ──cancel──▶ active + cancel_effective_at ──period end (subscription.deleted)──▶ ended(cancelled)
   ▲                     │ keep my subscription
   └─────────────────────┘
active ──invoice.payment_failed──▶ past_due (grace open)
past_due ──invoice.paid (retry or new card)──▶ active (grace fixed)
past_due ──grace_ends_at reached──▶ ended(renewal_failed)
past_due ──cancel──▶ past_due + cancel_effective_at = grace_ends_at ──▶ ended(cancelled)
any not ended ──account deleted──▶ ended(account_deleted)
```

Rules: cancel allowed from `active`/`past_due` without `cancel_effective_at`; undo allowed while
`cancel_effective_at > now` and state not `ended`; switch allowed only from `active` without
`cancel_effective_at`; card change allowed from every state but `ended`. The partial unique index
`subscriptions_one_live_per_user_index` (070) is unchanged.

## 2. `plan_switches` (new)

| Column | Type | Notes |
|---|---|---|
| `id` | binary_id PK | |
| `subscription_id` | FK subscriptions, on_delete delete_all | Set on the struct, never cast. |
| `from_plan`, `to_plan` | string(8) | `monthly` / `yearly`; check `from_plan <> to_plan`. |
| `currency` | string(3) | The subscription's currency. |
| `amount` | integer > 0 | Target price captured at confirmation (FR-026). |
| `effective_at` | utc_datetime | The current period end when confirmed. |
| `state` | string(12) | `scheduled`, `undone`, `discarded`, `applied`. |
| `inserted_at`, `updated_at` | utc_datetime | |

Unique partial index `plan_switches_one_scheduled_index` on `(subscription_id)` where
`state = 'scheduled'`: only the last confirmed switch applies. `applied` is set when the
`invoice.paid` of `effective_at` arrives with `to_plan`; the subscription's `plan` and `amount` are
then updated to the switch's values.

## 3. `renewal_graces` (new)

| Column | Type | Notes |
|---|---|---|
| `id` | bigserial PK | |
| `subscription_id` | FK subscriptions, on_delete delete_all | |
| `due_at` | utc_datetime | The renewal's due instant (the failed invoice's period start). |
| `grace_ends_at` | utc_datetime | `due_at + Entitlements.renewal_grace_days()` calendar days, same instant of day. |
| `attempts` | integer ≥ 1 | Failures reported by the company. |
| `provider_invoice_ref` | text | The failed invoice, for `retry_open_invoice/1`. |
| `outcome` | string(12), null | `null` (open), `fixed`, `expired`, `cancelled`, `deleted`. |
| `closed_at` | utc_datetime, null | |

Unique index `(subscription_id, due_at)`: one grace per renewal. Index on `grace_ends_at` where
`outcome IS NULL` for the `ExpireRenewalGraces` sweep.

## 4. `subscription_events` (new)

| Column | Type | Notes |
|---|---|---|
| `id` | bigserial PK | |
| `subscription_id` | FK subscriptions, on_delete nilify_all | |
| `user_id` | FK users, on_delete nilify_all | |
| `kind` | string(24) | `cancelled`, `cancellation_undone`, `switch_scheduled`, `switch_undone`, `switch_discarded`, `renewal_failed`, `renewal_fixed`, `renewal_not_fixed`, `ended`, `card_changed`, `card_change_failed`. |
| `dedupe_key` | text | The instant or company reference that makes the event unique (e.g. `cancel_requested_at`, `due_at`, setup session ref). |
| `data` | map (jsonb) | Plain values only: dates, plan, amount, currency, reason. Never card data. |
| `email_sent_at` | utc_datetime, null | |
| `inserted_at` | utc_datetime | |

Unique index `(subscription_id, kind, dedupe_key)` (FR-018): a repeated press or a repeated company
event adds nothing. Only the kinds listed in FR-024 enqueue an email.

## 5. `payments` (changed)

| Column | Type | Notes |
|---|---|---|
| `state` | string(10), default `paid` | `paid`, `refunded`, `disputed`; set by `charge.refunded` / `charge.dispute.created` (070 already records the issue). |
| `plan` | string(8), null | `monthly` / `yearly`; backfilled from the purchase or subscription. |
| `card_brand`, `card_last4` | string, null | Short form of the card that paid; null for Pix. Never exported. |

Receipts are read from this table; every row has one (FR-004). Owner check on `user_id`.

## 6. `pro_entitlements` (changed)

| Column | Type | Notes |
|---|---|---|
| `pro_ended_at` | utc_datetime, null | Set by `EndPaidPeriods` when the account moves to Free. |
| `pro_ended_reason` | string(16), null | `cancelled`, `renewal_failed`, `pix_ended` (no value for a deletion: the row goes with the account). Cleared when Pro returns. |

`paid_until` is extended to `grace_ends_at` when a grace opens, so 070's sweep keeps Pro during the
grace and ends it at exactly that instant (SC-006).

## 7. `payment_issues` (unchanged schema)

Kinds reused: `unknown_account` (late charge for a deleted account), `mismatch` (state read from
the company differs from the row, R-09), `refund`, `chargeback`. New kind `cancel_pending`
(a deleted account's subscription whose cancellation is still being retried after the first failed
attempt); the check constraint gains it.

## 8. Values held in one place (`Fretmonk.Entitlements`, config)

| Function | Default | Source |
|---|---|---|
| `renewal_grace_days/0` | 7 | FR-008 |
| `minimum_renewal_retries/0` | 3 | FR-008 (checked by the simulator and documented for the company's dashboard) |
| `provider_wait_ms/0` | 5 000 | FR-022 |
| `seller/0` | `%{name: nil, identification: nil}` | FR-004; `Sales.openable?/0` requires `name` |

## 9. View structs (no table)

- `Billing.subscription_view/2` → `%{kind: :card | :pix | :ended, plan, currency, amount,
  method_label, state, next_charge_at, ends_at, cancel_effective_at, switch, grace, ended_reason,
  payments: [...], actions: [:cancel, :undo_cancel, :switch, :undo_switch, :change_card, :buy_again],
  last_known: boolean}`.
- `Billing.get_receipt/2` → payment row + seller + method label.

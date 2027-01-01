# HTTP routes and screen contract

All product routes are in the `:require_authenticated_user` live session next to `/account/pro`
(router `lib/fretmonk_web/router.ex`), **not** behind 070's `RequireSalesOpen` plug. Every text comes
from Gettext (`billing.subscription.*`), PT and EN.

## `GET /account/subscription` — `FretmonkWeb.SubscriptionLive, :index`

Access (FR-001):

| Account | Sales open | Sales closed |
|---|---|---|
| ever paid (≥ 1 `payments` row) | screen | screen |
| never paid (incl. Pro without payment) | `push_navigate` → `/account/pro` | not-found page (same as an unknown address) |
| signed out | sign-in redirect (existing pipeline) | sign-in redirect |

Stable DOM ids (tests reference them):

| Id | Shown when | Content |
|---|---|---|
| `#subscription-summary` | always | plan, price + currency (`FretmonkWeb.Format.money/2`), method short form (`#subscription-method`), state |
| `#subscription-next-charge` | card, active, not cancelled | date of next charge |
| `#subscription-ends` | cancelled, Pix, or late-paid after expiry | "Pro until DATE" (+ "does not renew" for Pix / late-paid) |
| `#subscription-ended` | ended | reason sentence (cancelled / renewal on DATE could not be charged / Pix period ended) and, while sales open, link to `/account/pro` |
| `#subscription-grace` | open grace | `role="alert"`: what happened, grace end date, `#change-card` |
| `#subscription-switch-scheduled` | switch scheduled | current plan until DATE, new plan and amount from DATE, `#undo-switch` ("Keep my plan") |
| `#subscription-last-known` | refresh failed or timed out | `role="status"`: data is last known, actions need the company, try later |
| `#subscription-result` | after an action | `role="status"` (done) or `role="alert"` (not done + consequence) |
| `#cancel-subscription` | card, active or past_due, not cancelled | opens `#cancel-confirm` |
| `#cancel-confirm` | after `#cancel-subscription` | last Pro day, nothing more charged, nothing deleted, terms link; `#confirm-cancel`, `#keep-subscription` |
| `#undo-cancel` | cancelled, before end | "Keep my subscription" |
| `#switch-plan` | card, active, not cancelled, no grace | opens `#switch-confirm` |
| `#switch-unavailable` | card, past_due or cancelled | why + what to do |
| `#switch-confirm` | after `#switch-plan` | new plan, full amount + currency, "nothing charged today", charge date; `#confirm-switch`, `#keep-plan` |
| `#change-card` | card, not ended | `phx-click` → redirect to company page |
| `#buy-another-period` | Pix, sales open | link to `/account/pro` |
| `#payments` | always | list newest first; each `#payment-<id>` with date, plan, period, amount, currency, method type, state tag, link `#receipt-link-<id>` |
| `#subscription-terms` | always | links to terms and privacy (FR-028) |

Events (`phx-click`, all re-check state server-side; none fires on mount, FR-017):
`open_cancel`, `confirm_cancel`, `close_confirm`, `undo_cancel`, `open_switch`,
`confirm_switch` (param `amount` = amount shown), `undo_switch`, `change_card`.

Async: on connected mount `start_async(:refresh, …)` bounded by `provider_wait_ms`; result
`{:ok, view}` replaces the assigns, failure sets `last_known`. PubSub `billing:user:<id>` message
`{:subscription_changed, id}` re-reads the view.

## `GET /account/subscription/card/return` — `SubscriptionLive, :card_return`

Query `session_id` (company's session reference) or `canceled=1`. Shows the screen with
`#subscription-result`: "card change being confirmed" (until the webhook applies, then "card
changed" with no reload), or "card not changed" on `canceled=1` / expired. Reads nothing of the card
from the query.

## `GET /account/subscription/receipts/:id` — `FretmonkWeb.SubscriptionReceiptLive`

Owner only (`Billing.get_receipt(scope, id)`); any other id, malformed id or other owner → not-found
page (FR-004). Ids: `#receipt` with `#receipt-date`, `#receipt-plan`, `#receipt-period`,
`#receipt-amount`, `#receipt-method`, `#receipt-reference`, `#receipt-seller`, `#receipt-state`
(refunded / disputed label), `#print-receipt` (colocated hook `.PrintReceipt` → `window.print()`),
back link to `/account/subscription`. Print CSS hides the app shell. Access does not depend on the
sales state.

## Changed screens

- **Account menu** (`FretmonkWeb.AccountMenu`): `#account-menu-subscription` → `/account/subscription`
  when ever paid; else `#account-menu-pro` (070) while sales open; else neither.
- **Account deletion** (`/account/delete`, `AccountDeleteLive`): `#delete-subscription-notice`
  when the account has a subscription that has not ended: it ends, nothing more is charged, no
  refund in the product, link to terms. Absent otherwise (US6-4).
- **Fretmonk Pro** (`/account/pro`, 070 `{:current, _}` view): gains a link to
  `/account/subscription`.

## Webhook `POST /webhooks/payments/stripe` (070, extended)

New reduced types (see [billing-api.md](./billing-api.md) § Event): `invoice.payment_failed`,
`customer.subscription.updated`, and `checkout.session.completed` / `.expired` with `mode=setup`.
`invoice.paid` additionally reduces `card_brand`, `card_last4` and `billing_reason`.

## Test-support routes (`/test/*`, only with `:simulated_payments`)

| Route | Effect |
|---|---|
| `POST /test/billing/renewal-failed` | `{email, attempts?}`: the simulator sends `invoice.payment_failed` for the account's next due instant |
| `POST /test/billing/renewal-paid` | `{email}`: the simulator sends `invoice.paid` for the open grace (a retry succeeded) or the next period |
| `POST /test/billing/advance` | `{email, to: "period_end" \| "grace_end"}`: moves the account's instants back so the sweep acts now, and runs the sweeps |
| `POST /test/billing/card-change` | `{session_ref, outcome: "accepted" \| "refused" \| "abandoned", last4?}` |
| `POST /test/billing/state-mismatch` | `{email}`: the simulator's copy of the subscription differs from the row |
| `POST /test/payments/provider-down` | 070's down switch, with optional `delay_ms` to exceed `provider_wait_ms` |
| `GET /test/billing/emails` | subscription email kinds sent to `{email}` (count per kind, for "once") |
| `GET /test/billing/company-calls` | `{cancels, cancel_pending}`: cancellations the simulator received and `cancel_pending` issues, node-wide (compare before and after) |

The simulator's checkout page (`/__simulated_payments/checkout/:ref`) gains the setup mode.

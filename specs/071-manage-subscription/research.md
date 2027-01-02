# Research: Manage, cancel and renew a subscription

Feature 071 (wave 013, item 004, manage-subscription). Every decision builds on what feature 070
delivered: the `Fretmonk.Billing` context, the `Fretmonk.Billing.Provider` behaviour with the Stripe
adapter (called with Req) and the `SimulatedProvider` (compiled only with `:simulated_payments`), the
webhook `POST /webhooks/payments/stripe` with signature check and the `payment_events` dedupe ledger,
the `ApplyEvent` Oban worker that locks the account row, the tables `purchases`, `subscriptions`,
`payments`, `pro_entitlements`, `payment_issues`, and the sales state (closed by default,
`Sales.openable?/0` requiring prices and `:cancel_in_product`).

No item in the Technical Context was left unresolved; the points below are the ones that
needed a choice.

## R-01 Cancel at period end and undo

- **Decision**: two new provider callbacks, `cancel_at_period_end(ref)` and `resume(ref)`. Stripe:
  `POST /v1/subscriptions/:id` with `cancel_at_period_end=true|false`. The product writes
  `subscriptions.cancel_requested_at` / `cancel_effective_at` only after the company answers `:ok`
  inside the bounded wait (R-09). Undo clears both columns after `resume` answers `:ok`. At the period
  end the company sends `customer.subscription.deleted`, which 070 already turns into `state: :ended`;
  this feature adds `ended_reason: :cancelled` and `ended_at`.
- **Rationale**: the company is the one that charges, so the stop must be recorded there first
  (FR-006, FR-023: never show a state the company does not hold). Cancel-at-period-end keeps the paid
  period without any product-side timer.
- **Alternatives considered**: cancelling immediately and keeping Pro through `pro_entitlements` only
  (undo would then need a new subscription, which is a purchase, contradicting FR-006); recording the
  cancel in the product and pushing it to the company from a job (the screen would claim a
  cancellation the company may never hold; a charge could still land).

## R-02 Plan switch at the next renewal

- **Decision**: provider callbacks `schedule_switch(ref, plan, currency, amount, effective_at)` and
  `unschedule_switch(ref)`. Stripe: a Subscription Schedule created `from_subscription`, with the
  current phase ending at `current_period_end` and a second phase on the target price with
  `proration_behavior=none`; undo releases the schedule (`POST /v1/subscription_schedules/:id/release`)
  after restoring a single phase. The amount charged is the target plan's price from
  `Entitlements.price/2` in the **subscription's currency**, captured on the switch row at
  confirmation (FR-026). The Stripe price object for that amount is looked up by `lookup_key`
  `fretmonk_<currency>_<plan>_<amount>`, created once if missing.
- **Rationale**: changing the price of a Stripe subscription across intervals (month ↔ year) resets
  the billing cycle and invoices at once, which would charge today; a schedule is the company's own
  "change at next renewal". Only the last confirmed switch applies (unique live switch per
  subscription, R-06).
- **Alternatives considered**: immediate switch with proration (out of scope by spec assumption);
  product-side switch applied when the renewal invoice arrives (the company would already have charged
  the old price).
- **Price changed before confirm** (US4-7): the summary carries the amount it showed; `confirm_switch`
  compares it with `Entitlements.price/2` and answers `{:error, {:price_changed, new_summary}}`, and
  the screen redraws the summary.

## R-03 Change card on the company's page

- **Decision**: a Stripe Checkout Session in `setup` mode (`setup_intent_data.metadata.subscription_id`)
  started by `start_card_change(ref, urls)`; the person is sent to its `redirect_url`, comes back to
  `/account/subscription/card/return`. The outcome is applied only from the webhook
  `checkout.session.completed` with `mode=setup` (FR-015: applied even if the owner never returns): the
  `ApplyEvent` job calls `attach_card(ref, setup_intent_ref)` (Stripe: set the subscription's
  `default_payment_method`) which returns `%{brand, last4}`, stores the short form, records a
  `card_changed` event and, when the subscription is `past_due`, calls `retry_open_invoice(ref)`
  (Stripe: `POST /v1/invoices/:id/pay`). Abandon → `checkout.session.expired` or the `canceled=1`
  return: nothing changes, the screen says the card was not changed.
- **Rationale**: card data never reaches the product (constitution IV, FR-016); the hosted page is
  the same pattern 070 uses for checkout. Only brand and last four digits are kept.
- **Alternatives considered**: the Stripe Billing Portal (it also offers cancel and plan change,
  bypassing the product's confirmations and emails, and its texts are not ours); Stripe Elements in
  the product (card field in our page, against FR-016 and the stack row).

## R-04 Payment method short form

- **Decision**: `subscriptions.card_brand` / `card_last4` and the same two columns on `payments`
  (the card used for that payment), filled from `invoice.paid` (`charge.payment_method_details.card`,
  reduced by `Billing.Event` to `card_brand` and `card_last4`) and from `attach_card/2`. Pix payments
  show "Pix". The data export **omits** both columns (FR-016, FR-021).
- **Rationale**: the receipt needs the short form of the card that actually paid, which may differ
  from the current card.
- **Alternatives considered**: reading the short form live from the company on every render (slow,
  fails when the company is down, R-09).

## R-05 Failed renewal and the 7-day grace

- **Decision**: reduce two more event types: `invoice.payment_failed` (subscription ref, invoice ref,
  due instant = `period_start` of the failed invoice, attempt count) and
  `customer.subscription.updated` (status, `cancel_at_period_end`, `current_period_end`, schedule
  ref), used only to correct drift (R-09). On the first `invoice.payment_failed` for a due instant the
  product inserts one `renewal_graces` row (`due_at`, `grace_ends_at = due_at + 7 days`, attempts),
  sets the subscription `past_due`, extends `pro_entitlements.paid_until` to `grace_ends_at` (so
  070's `EndPaidPeriods` keeps Pro during the grace), records `renewal_failed` and enqueues its email.
  Later failures increment `attempts` only. `invoice.paid` for that due instant closes the grace as
  `fixed`; 070's max-of-ends period rule already counts the paid period from the invoice's
  `period_start`, i.e. from the original due date (FR-010).
- **Grace expiry**: a new per-minute Oban cron `ExpireRenewalGraces` closes each grace with
  `grace_ends_at <= now` and no payment as `expired`: the subscription becomes `ended` with
  `ended_reason: :renewal_failed`, an Oban job calls the existing `cancel_subscription/1` at the company
  (retry until `:ok`, so no later attempt is made), `renewal_not_fixed` is recorded and its email sent.
  The tier moves to Free through 070's `EndPaidPeriods` (paid_until = grace end).
- **Retries**: the company's retry schedule is configured in the Stripe dashboard (Smart Retries off,
  custom schedule: days 1, 3, 5 and 7 after the due date, then "leave the subscription past due") and
  documented in `docs/operations/production-config.md`; the product's cron, not the company, decides
  the end. The simulator retries on its own clock at +1, +3, +5 and +6 days 23 h, so tests prove "at
  least three, the last within the final 24 hours".
- **Grace length** `renewal_grace_days: 7`, **minimum retries** `3` live in `Fretmonk.Entitlements`
  beside the tier values (FR-008, constitution IX "one server module").
- **Late payment after expiry** (FR-011): an `invoice.paid` for an expired grace's due instant is
  applied once (payments unique on the company reference, as in 070): `paid_until` becomes the
  invoice's `period_end`, tier Pro, the subscription stays `ended` (it was cancelled at the company),
  the screen shows "Pro until DATE — does not renew".
- **Alternatives considered**: letting Stripe cancel the subscription after its last retry (the end
  instant would be the company's retry time, not due + 7 days exactly); a per-grace scheduled Oban job
  (a per-minute sweep is simpler, idempotent, and matches `EndPaidPeriods`).

## R-06 Exactly once (FR-018, SC-008)

- **Decision**: every owner action runs in a transaction that locks the account row then the
  subscription row (`FOR UPDATE`, the same order as 070's `ApplyEvent`), re-checks the state, and is a
  no-op answering `{:ok, :already}` when the state already holds (second "Confirm cancellation" from
  another device). The company call is made while the lock is held (bounded by R-09's timeout), so two
  presses cannot both call. Events are stored in `subscription_events` with a unique index on
  `(subscription_id, kind, dedupe_key)`; each email job is an Oban job `unique: [keys: [:event_id],
  period: :infinity]`, so one event → one email.
- **Rationale**: the target scale (one node, ~100 concurrent) makes a row lock cheaper and simpler
  than an idempotency-key table.
- **Alternatives considered**: client idempotency keys per press (two devices produce two keys).

## R-07 Subscription screen: one LiveView, rendered at once, then refreshed

- **Decision**: `FretmonkWeb.SubscriptionLive` at `/account/subscription` with live actions `:index`
  and `:card_return`, plus `FretmonkWeb.SubscriptionReceiptLive` at
  `/account/subscription/receipts/:id`. `mount` renders from the product's rows
  (`Billing.subscription_view/2`), then `start_async(:refresh, fn -> Billing.refresh(scope) end)` reads
  the company's state (R-09). Confirmations (cancel, switch) are in-page panels, not routes: the
  summary and its confirm button sit together (FR-029, 44-point targets). Updates arrive over the 070
  PubSub topic `billing:user:<id>` so two tabs agree (US2-6).
- **Access** (FR-001): a plug-less check in `mount`: `Billing.ever_paid?(scope)` → screen; else sales
  open → `push_navigate` to `/account/pro`; else raise `FretmonkWeb.NotFoundError` (the same not-found
  page as 070's closed routes). The screen does not go through 070's `RequireSalesOpen` plug.
- **Menu**: `AccountMenu` shows `#account-menu-subscription` (→ `/account/subscription`) when the
  account ever paid; otherwise 070's `#account-menu-pro` while sales are open; otherwise nothing.
- **Alternatives considered**: extending `ProLive` (its routes sit behind the sales-open plug, and the
  screen must survive closed sales); separate routes per confirmation (a reload would lose nothing
  but adds four registry rows with no benefit).

## R-08 Receipts

- **Decision**: a LiveView page built from one `payments` row, owner-checked through
  `Billing.get_receipt(scope, id)` (nil → not-found page, also for a malformed id). A "Print or save"
  button dispatches `window.print()` through a colocated hook `.PrintReceipt`; print styles in
  `app.css` hide the shell. Seller name and seller identification come from config
  `Fretmonk.Entitlements` `seller: %{name: ..., identification: ...}`; `Sales.openable?/0` also
  requires the seller name (FR-004).
- **Alternatives considered**: a generated PDF (new dependency, not needed: the browser saves to PDF).

## R-09 The company is unavailable (FR-022, FR-023)

- **Decision**: every call made from a screen goes through `Billing.Provider.call/2`, which wraps the
  adapter in a `Task` with a bounded wait `provider_wait_ms` (default 5 000, held in
  `Fretmonk.Entitlements` with the other values). Timeout or error → `{:error, :provider_unavailable}`:
  the action answers **not done**, nothing is written, and an Oban job `ReconcileSubscription` is
  enqueued to read the real state later (the company may have applied it). `refresh/1` calls
  `fetch_subscription(ref)`; a difference with the row is written to the row and recorded as a
  `payment_issues` entry of kind `mismatch` (070's kind, reused), then broadcast. Failure → the view
  is marked `last_known: true`.
- **Rationale**: the screen never stalls; practice never reads the company (Principle I).
- **Alternatives considered**: a circuit breaker (unneeded at this scale).

## R-10 Account deletion (FR-019, FR-020)

- **Decision**: `Accounts.delete_own_account/1` calls `Billing.end_for_deleted_account!(user_id)`
  inside its transaction, before the `users` delete: the live subscription becomes `ended` with
  `ended_reason: :account_deleted`, any scheduled switch is `discarded`, any open grace closed, and an
  Oban job `CancelDeletedSubscription` (args: provider and subscription ref, no account id) is inserted
  in the same transaction. The job calls the existing `cancel_subscription/1` (immediate) and retries
  with backoff until `:ok` (max_attempts 50, about a week). Deletion never waits on the company. A
  charge that still arrives finds no account (user_id nilified) and becomes 070's `unknown_account`
  issue. `AccountDeleteLive` shows the subscription paragraph when `Billing.delete_notice(scope)` says
  there is a subscription that has not ended.
- **Alternatives considered**: calling the company synchronously before deleting (deletion would
  depend on a peripheral, against Principle IX and FR-020).

## R-11 Data export (FR-021)

- **Decision**: `DataExport` gains a top-level `"billing"` object with `"subscriptions"` (plan,
  state, currency, amount, current period end, cancel effective date, scheduled switch, ended reason
  and date) and `"payments"` (paid_at, amount, currency, plan, method type, state, period covered),
  produced by `Billing.export(user)`. No `card_brand`, `card_last4`, provider reference or Pix code.
  A never-paid account exports `"payments": []` and `"subscriptions": []`. `format_version` is bumped.

## R-12 Emails (FR-024)

- **Decision**: one module `Fretmonk.Billing.SubscriptionEmail` with one builder per kind
  (`cancellation_confirmed`, `cancellation_undone`, `switch_scheduled`, `switch_undone`,
  `renewal_failed`, `renewal_not_fixed`, `card_changed`), one Oban worker `DeliverSubscriptionEmail`
  (queue `billing`, args `event_id`, unique per event, retry with backoff). The language is read from
  `users.locale` when the job runs, falling back to English; the address is the account's email.
  Cancelling discards a scheduled switch without a separate email; the cancellation email says it.
  No email for a cancelled period ending, a Pix period ending or a deletion.
- **Alternatives considered**: sending from the LiveView process (no retry; a failed send could block
  the action).

## R-13 Tier after the end with sales closed

- **Decision**: moving to Free stays 070's `EndPaidPeriods` rule: only while sales are open. With
  sales closed every account is Pro (constitution IX, PR-6), so the subscription still ends at the
  company and on the screen, and the tier change happens if and when sales open.
- **Alternatives considered**: moving to Free regardless of the sales state (would break "every
  account on Pro until the team opens sales").

## R-14 Opening sales

- **Decision**: this feature delivers cancelling in the product, so it sets `config :fretmonk,
  :cancel_in_product, true` in `config/config.exs`. Sales stay closed: the stored switch is still off
  and `openable?/0` now also requires the seller name, which is unset in production config until the
  team sets it (feature 005 opens sales).

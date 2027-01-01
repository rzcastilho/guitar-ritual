# Research: Subscribe to Pro (070)

Phase 0 of [plan.md](./plan.md). Every open point of the Technical Context is settled here. Format per
item: Decision, Rationale, Alternatives considered.

## R-01 Payment company

**Decision**: Stripe, behind a behaviour `Fretmonk.Billing.Provider`. `Fretmonk.Billing.Stripe`
(Req) is the production adapter; `Fretmonk.Billing.SimulatedProvider` is a local fake compiled only
when `config :fretmonk, :simulated_payments, true` (dev, test, e2e), like `Fretmonk.Accounts.SimulatedGoogle`.
A production build has no simulator module, and the Stripe adapter with no `STRIPE_SECRET_KEY`
answers `{:error, :not_configured}` (the plans page says payment cannot be started, nothing is created).

**Rationale**: the constitution (Technology Stack, Payments row) requires a company with a hosted
checkout, signed webhooks, cards, Pix, USD and BRL, and subscriptions. Stripe covers all: Checkout
Sessions in `subscription` mode for cards (hosted page, FR-008), PaymentIntents with
`payment_method_types: ["pix"]` and `payment_method_options.pix.expires_after_seconds` for Pix, whose
`next_action.pix_display_qr_code` returns the copy-paste code and a QR image URL without any bank or card
data reaching the product (FR-010); webhooks signed with HMAC-SHA256. No operator choice is recorded in
the repository (`specs/autonomous/breakdown/README.md` lists it as an open prerequisite), so this plan picks
and records it (spec Clarifications: "the plan must pick one"). Pix on Stripe needs a Brazilian Stripe
account; the operator confirms this with the account set-up before sales open (005 gate).

**Alternatives considered**: Mercado Pago (strong Pix, weak USD card subscriptions); Pagar.me / Asaas
(BRL only); Paddle / Lemon Squeezy as merchant of record (no Pix). The behaviour keeps the switch to
another company a change of one adapter module plus configuration.

## R-02 Where card checkout and Pix happen

**Decision**: Card: the product creates a Checkout Session (mode `subscription`, `line_items.price_data`
in the purchase's currency and amount, `client_reference_id` = purchase id, `metadata.purchase_id`,
`customer_email` = account email, `success_url`/`cancel_url` = `/account/pro/return?purchase=<id>`) and
redirects the browser to its `url`. Pix: the product creates a PaymentIntent (BRL, amount, `pix`,
`expires_after_seconds: 1800`, `metadata.purchase_id`), confirms it server-side and renders the returned
code, QR image (as `<img>` with alt text) and expiry time on the plans page.

**Rationale**: no card field exists in the product (FR-008, SC-006); Pix must show the code before
paying inside the product (US3-1). Stripe Pix QR images are served by Stripe over HTTPS; only the URL
and the copy-paste string are stored for the purchase's 30-minute life.

**Alternatives considered**: Stripe Elements embedded card field (puts a card form in a product page,
even if iframed; rejected by FR-008's plain reading). Checkout Session for Pix too (shows the code on
the company's page, not the product's; US3 wants the product to show it and update by itself).

## R-03 Sales state (FR-001)

**Decision**: a singleton table `sales_state` (one row, `open boolean default false`, `changed_at`,
`changed_by text`), created closed by the migration. `Fretmonk.Billing.Sales.open?/0` returns true only
when the row is open **and** `openable?/0` holds: all four prices set (R-04) and
`config :fretmonk, :cancel_in_product` is true (false in `config.exs`; set by feature 004; `dev.exs` and `test.exs`
set it true). No screen or public route writes the row. Writers in this feature: the test-support
route `POST /__test__/sales` (compiled only with `:test_routes`) and `Fretmonk.Billing.Sales.put/2` used
by ExUnit. Feature 005 adds the operator's opening action on the same row.
The read is not cached: one primary-key query per request is cheap at this scale (Principle VI), and
no cache means no stale "open" after the row closes.

**Rationale**: closed by default on a fresh install, a test database and production; reloading shows the
page as soon as the row opens (US6-3) with no release. Honoring confirmations never reads the sales
state (FR-017, US4-6).

**Alternatives considered**: environment variable (needs a restart, US6-3 says no release; a restart is
close, but a DB row is also where 005 records the opening); a compile-time flag (needs a release).

## R-04 Prices and minimum age in one place (FR-003, FR-004, FR-007)

**Decision**: `Fretmonk.Entitlements.prices/0` is the only reader of
`config :fretmonk, Fretmonk.Entitlements, prices: %{{:usd, :monthly} => 500, {:usd, :yearly} => 3900,
{:brl, :monthly} => nil, {:brl, :yearly} => nil}` (integer minor units). `config.exs` holds USD and
`nil` BRL; `dev.exs` and `test.exs` set the working placeholder 1990 and 14900 (R$ 19,90 and R$ 149).
`Entitlements.price(currency, plan)` returns `{:ok, cents}` or `:unset`. `Entitlements.minimum_purchase_age/0`
returns 18. The Free/Pro comparison on the page reads `Entitlements.for_tier/1` limits and
`Entitlements.locked_tools/1` (069); the template holds no number.
A purchase copies `amount` and `currency` at start; a subscription keeps its own `amount`, and renewals
are checked against it, not against the current price (FR-004 renewal rule).

**Rationale**: constitution IX: one server module for tier values; prices sit beside them. Unset BRL
blocks `openable?/0`.

**Alternatives considered**: prices in a DB table (a screen-free team edit, but a second place for
values that rarely change); prices as Stripe Price objects (the product would not know the amount shown
before the summary without an API call).

## R-05 Verifying and de-duplicating confirmations (FR-014 to FR-017)

**Decision**: `POST /webhooks/payments/stripe` (raw body kept by a body reader in the endpoint for this
path only). `Stripe-Signature` is verified with HMAC-SHA256 over `"#{t}.#{raw_body}"` against
`STRIPE_WEBHOOK_SECRET`, constant-time compare, timestamp tolerance 300 s. Failure → `400` with an empty
body and a `payment_issues` row of kind `forged` (no account, no payload stored beyond the event id if
parseable). Success → insert `payment_events` (unique `provider, event_id`; conflict = already seen,
answer `200`), enqueue Oban `Fretmonk.Billing.Workers.ApplyEvent` (queue `billing`, unique on
`event_id`), answer `200`. The job runs in one transaction, locks the account's `pro_entitlements` row
(`FOR UPDATE`, inserted if missing) and applies the event. `payments` has a unique index on
`(provider, provider_ref)` (invoice id for card, PaymentIntent id for Pix), so a repeat cannot add a
period even if two events describe the same money.

Handled event types: `checkout.session.completed` (links the subscription id to the purchase),
`invoice.paid` (card first payment and renewals), `payment_intent.succeeded` (Pix),
`payment_intent.payment_failed` / `checkout.session.expired` / `payment_intent.canceled` (purchase state
only), `charge.refunded`, `charge.dispute.created` (issue only), `customer.subscription.deleted`
(subscription state; Pro ends at paid end). Others are stored and ignored.

**Rationale**: the webhook answers fast and the work retries (Oban "retry until confirmed"); the row
lock serialises concurrent events for one account (US4-1 "even at the same moment"); the unique index
is the last line against double grants (SC-003).

**Alternatives considered**: applying in the request (no retry on a DB hiccup, the company would retry
anyway, but failures would show as 500s); polling the company (slower than one minute, SC-001).

## R-06 Pro period arithmetic and order independence (FR-009, FR-017, FR-019)

**Decision**: `pro_entitlements.paid_until` is the account's paid end. Card invoices carry
`period_start`/`period_end` from the company; applying one sets `paid_until = max(paid_until,
period_end)` — order-independent. A Pix payment adds one period starting at
`max(confirmed_at, paid_until)` using `Fretmonk.Billing.Period.add/2` (`DateTime` + `Date.shift/2` with
month clamping: 31 Jan + 1 month = 28/29 Feb, 29 Feb + 1 year = 28 Feb), same instant of day. A Pix
payment's coverage is stored on the `payments` row (`covers_from`, `covers_until`) when applied, so a
retry never recomputes it. Two Pix payments in either order end at the same instant except on
month-end clamping chains, which the spec's "same day or last day" rule accepts.
Card bought inside the last 7 days of a Pix period: the Checkout Session sets
`subscription_data.trial_end = Period.add(paid_until, plan)` and adds the first period as a one-time
line (`add_invoice_items` with the same amount), so the buyer is charged at confirmation and the next
charge is at Pix end plus one period (FR-019); the product stores the first payment as covering
`paid_until → paid_until + period`.

**Rationale**: max-of-ends makes card renewals commutative (US4-4); chaining makes a Pix period never
lose a paid day.

**Alternatives considered**: a `pro_periods` table with one row per stretch and a union query (more
rows, same answer; the payments rows already keep each stretch).

## R-07 Tier writes and expiry (FR-012, FR-020)

**Decision**: `users.tier` is written only by `Fretmonk.Billing` (and the existing test-support route):
set to `:pro` inside the apply transaction when a payment is applied. An Oban cron job
`Fretmonk.Billing.Workers.EndPaidPeriods` runs every minute and sets `:free` for accounts whose
`pro_entitlements.paid_until < now`, with no subscription in state `active`/`past_due` whose current
period covers now, and only while sales are open (before sales open every account stays Pro, PR-6).
Accounts with no `pro_entitlements` row are never touched (trial/default Pro belongs to 005).
After commit the job and the apply worker broadcast `{:tier_changed, tier}` on
`"billing:user:#{id}"` (Phoenix.PubSub).

**Rationale**: a practice session reads the tier at mount and on the next block/reload (US7-3,
Principle I); the broadcast is consumed only by the plans page LiveView, never by the practice LiveView.

**Alternatives considered**: computing the tier on read from payments (touches every Entitlements
caller; 057 stores the tier as a field).

## R-08 Live update of the open page (US2-3, US3-3)

**Decision**: `FretmonkWeb.ProLive` subscribes to `"billing:user:#{id}"` when connected and reloads
its state on `{:purchase_updated, id}` / `{:tier_changed, _}`. On `/account/pro/return` it shows
"Your payment is being confirmed" until the purchase is paid or refused. Status changes are announced
through a `role="status"` region.

**Alternatives considered**: client polling (a timer per page for the same effect).

## R-09 Second purchase and double clicks (FR-018, edge cases)

**Decision**: `Billing.start_purchase/2` runs in a transaction that locks the account's entitlement row
and refuses when an `active` subscription exists or a Pix period has more than 7 days left
(`{:error, :already_pro}`). It voids every earlier `awaiting_payment` purchase of the account, whatever its
method (`VoidPurchase` after commit: Pix cancels the PaymentIntent, card expires the Checkout Session; a
failed call is retried by Oban), so a card session and a Pix code are never payable at once; applying a
payment voids the account's other `awaiting_payment` purchases the same way. The continue button is `phx-disable-with` and the
LiveView ignores a second `continue` while one is in flight. A payment that still lands on a voided
purchase is applied (FR-011) and recorded as `duplicate_paid` issue; a second card subscription is not
stored, is cancelled at the company at once (`CancelDuplicateSubscription`) and never renews (US5-3).

## R-10 Emails (FR-012, FR-019, FR-028)

**Decision**: Swoosh through the existing `Fretmonk.Reminders.Mailer` (Postmark in production) from
Oban jobs in a new `billing_email` queue: `DeliverPaymentConfirmation` (unique per payment id, so one
email per payment, US4-1) and `DeliverPixReminder`. A cron job `DispatchPixReminders` (hourly) enqueues a
reminder for Pix entitlements whose `paid_until` is within the next 7 days, with no active subscription,
`pix_reminder_for` different from the current `paid_until`, `pix_reminders_on_at` set (the buyer ticked the optional reminder box on the Pix summary, constitution IV opt-in) and `pix_reminders_off_at` null; it records
`pix_reminder_for = paid_until` so each end gets one reminder. The language is the account's
`locale` at send time, falling back to `en` (Gettext `with_locale`). Each message carries a personal
stop link `/pro/reminders/off/:token` (token stored as a SHA-256 hash, same pattern as spec 063's
`ReminderOffController`). Failures retry (max 20 attempts) and never touch the tier.

**Alternatives considered**: reusing the practice-reminder settings (spec: this reminder must not depend
on them).

## R-11 Visitor sign-in round trip (FR-002, FR-028)

**Decision**: a visitor asking for `/account/pro` while sales are open is redirected by the existing
`UserAuth` to `/sign-in?return_to=/account/pro?plan=yearly&brazil=1&method=pix` (the LiveView puts the
choice in the URL with `push_patch` on every change, so the return address carries it). The age box is
never in the URL. `FretmonkWeb.ReturnTo` already validates local return addresses.

## R-12 Not found while closed (FR-001, US6-1)

**Decision**: a router pipeline plug `FretmonkWeb.Plugs.RequireSalesOpen` runs before authentication for
`/account/pro*` and the return route; closed → `raise FretmonkWeb.SalesClosedError` (a `Plug.Exception`
with status 404) rendered by the existing `ErrorHTML` 404 page. The `on_mount` of `ProLive` repeats the
check for live navigation. The account menu entry and any other link render only when
`Billing.Sales.open?/0`. `Billing.start_purchase/2` also checks it (no other route can start one).

## R-13 Browser test placement (AGENTS.md E2E rules)

**Decision**: new specs are named `billing-*.spec.ts` and run in a new Playwright project and group
`billing` added to `e2e/groups.json` and `e2e/playwright.config.ts` (pattern `/\/billing-.*\.spec\.ts$/`),
so the `account` and `shell` groups do not grow. The simulated provider has test-support routes to send
signed confirmations (`POST /__test__/payments/confirm`), refuse, expire and simulate "company down".

## R-14 Data kept (FR-022, Principle IV)

**Decision**: purchases keep account, plan, currency, amount, method (`card`/`pix`), state, dates,
company references (session, PaymentIntent, subscription, invoice ids), `age_confirmed_at`. The Pix
copy-paste string and QR URL are kept only while `awaiting_payment` and cleared on any terminal state.
`payment_events` keep `event_id`, `type`, `received_at` and `processed_at` only, never the payload.
Logger metadata never includes request bodies for the webhook path (`Plug.Parsers` is skipped there;
the raw-body reader does not log).

# Implementation Plan: Subscribe to Pro

**Branch**: `feature/070-subscribe-to-pro` | **Date**: 2027-01-01 | **Spec**: [spec.md](./spec.md)

**Note**: This plan is the output of the `/speckit-plan` command for feature 070 (wave 013, item 003,
subscribe-to-pro).

## Summary

Let a signed-in person buy Pro, monthly or yearly, by card (renews by itself) or, when paying from
Brazil, by Pix (one period, no renewal), and grant Pro only from verified, de-duplicated payment
confirmations. Everything ships behind a sales state that is **closed by default** and cannot open
until prices are set and cancelling (004) exists, so nobody sees anything new today.

Technical approach (details in [research.md](./research.md)):

- **Company** (R-01, R-02): Stripe behind the behaviour `Fretmonk.Billing.Provider`, called with Req.
  Card: hosted Checkout Session in `subscription` mode (no card field in the product). Pix: a
  PaymentIntent whose copy-paste code and QR image the plans page shows, valid 30 minutes. A local
  `SimulatedProvider` (compiled only in dev/test/e2e, like `SimulatedGoogle`) drives every test; a
  production build has no simulator and never trusts it.
- **Sales state** (R-03): singleton `sales_state` row, closed by migration; `open?/0` also requires all
  four prices and `:cancel_in_product`. Closed → every plans route is the 404 page, no link, no price,
  `start_purchase/2` refuses (R-12).
- **One place for values** (R-04): prices and the minimum age live in `Fretmonk.Entitlements`, beside the
  tier values; the page's Free/Pro comparison reads `Entitlements.for_tier/1` and `locked_tools/1`.
- **Confirmations** (R-05, R-06): `POST /webhooks/payments/stripe` verifies the HMAC signature, records
  the event id (unique), enqueues an Oban job that locks the account's `pro_entitlements` row and
  applies it once; `payments` is unique on the company reference. Card periods use max-of-ends; Pix
  periods chain from the current paid end, so order never changes the result.
- **Tier** (R-07): `users.tier` becomes `:pro` when a payment is applied; a per-minute job moves expired
  paid accounts to Free only while sales are open and only if they ever paid. Practice is never
  pushed; the new tools appear on next mount (Principle I).
- **UI** (R-08, R-09, R-11): one LiveView `FretmonkWeb.ProLive` at `/account/pro` (offers, current
  plan, Pix code, confirming), updated live over PubSub; choice kept in the URL for the sign-in round
  trip; second purchases stopped under a row lock.
- **Emails** (R-10): confirmation and 7-day Pix reminder through the existing Swoosh mailer from Oban
  jobs with retry, in the account's language, with a stop link.

Assumptions recorded (spec ambiguity resolved here; rejected alternative in parentheses):

- Stripe is chosen by this plan because no operator choice is recorded; the adapter boundary keeps a
  change to one module (waiting for an operator answer, impossible in a headless run and blocking the
  whole wave).
- Pix codes are shown inside the product from the PaymentIntent's display data (using Stripe's hosted
  page for Pix, which would break US3-1 and US3-3).
- The sales state is a database row, not an environment variable (a variable needs a restart, US6-3).
- Free-move on expiry runs only while sales are open, so pre-sales Pro-for-everyone (PR-6) cannot be
  broken by a test payment in production (expiring regardless of sales state).
- New browser specs get their own `billing` group so `account`/`shell` stay under the group size limit
  (adding them to `account`, which would grow an already large group).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28, pinned in `mise.toml`; TypeScript only for one small
colocated hook (copy the Pix code, count down its remaining time); Node 24 from `mise.toml` for the
asset build and Playwright.

**Primary Dependencies**: Phoenix, Phoenix LiveView, Ecto/Postgrex, Gettext, Phoenix.PubSub, Req (Stripe
API), Oban (apply, expiry, emails, reminders), Swoosh via the existing `Fretmonk.Reminders.Mailer`
(Postmark in production), `Plug.Crypto` (signature compare), the existing `Fretmonk.Entitlements` (057,
068, 069) and `Fretmonk.Clock`. Playwright 1.65.2 (`@playwright/test` pinned to the image's version).
No new Hex or npm dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, port 5432 on localhost,
`pg_isready` healthcheck, `docker compose up --wait`; psql/pg_dump/pg_restore through
`docker compose exec db`). One migration adds `sales_state`, `purchases`, `subscriptions`, `payments`,
`pro_entitlements`, `payment_events`, `payment_issues` ([data-model.md](./data-model.md)).

**Testing**: ExUnit (context, period arithmetic, signature verification, idempotency and order,
LiveView, controllers, workers with `Oban.Testing`, `Swoosh.TestAssertions`); Playwright targeted runs
with `npm --prefix e2e run test:only -- billing-`; `scripts/check.sh fast` as the final gate.

**Target Platform**: one Linux application node (Fly) + managed PostgreSQL; browsers from 320 to 1920
points wide.

**Project Type**: web application (Phoenix monolith with LiveView).

**Performance Goals**: Pro within one minute of a confirmed payment (SC-001, SC-002): the webhook
answers in under 1 s and the `billing` queue applies within seconds; plans page mount under 300 ms.

**Constraints**: no card or bank data in the product (FR-008, SC-006); exactly-once application under
repeats and concurrency (SC-003); nothing visible while sales are closed (SC-007); no effect on
practice sessions (SC-009); no real Stripe credentials in the pipeline (simulated provider).

**Scale/Scope**: up to one thousand accounts and one hundred concurrent (Principle VI); 1 new screen
(`/account/pro`, 4 views), 1 new system page (Pix stop link), 7 tables, 8 Oban workers, 1 webhook, 1
mix task, 2 emails.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls**: payment, company and email failures only change the plans page;
  the tier change is read on the next mount, never pushed into `PracticeLive` (R-07); offline shows
  "a connection is needed to buy" and offline practice is untouched (US7).
- [x] **II. Durable data on the server**: purchases, payments and periods are server rows; every read
  goes through `scope` with an owner check (`get_purchase/2`); no timing or audio involved.
- [x] **III. Timing and audio accuracy**: N/A — the feature adds no metronome, timer, tuner, recorder
  or video behaviour, and the practice engine is not changed.
- [x] **IV. Privacy and untrusted content**: card data never reaches the product (hosted checkout, Pix
  display data only, R-02, R-14); webhook payloads are not stored or logged; the email is used only
  for the account's own messages; the Pix reminder is opt-in (an optional unticked box on the Pix summary) and carries a stop link; "paying from Brazil" is
  self-declared, never inferred from the address.
- [x] **V. Accessible and bilingual**: every string in Gettext PT/EN with plurals; prices and dates
  through one server formatter each (`FretmonkWeb.Format.money/2`, existing date formatter); status
  changes in `role="status"`; Pix QR has alt text and the code has a copy button; 44-point targets,
  320–1920 layout verified by a `billing-layout` spec.
- [x] **VI. Agnostic specs, decisions in the plan**: the vendor, tables and routes live here; design is
  the simplest at target scale (no cache, one node, DB row for the sales state).
- [x] **VII. Autonomous development**: all verification is automatable with the simulated provider; the
  real Stripe test purchase is a pre-merge/pre-sales manual step, listed under tasks.md "### Pre-merge manual verification", not as a task.
- [x] **VIII. Design system conformance**: the plans page has no picture; its composition (Free/Pro
  comparison cards 02 §5, segmented plan choice 02 §2.3, summary card with the page's single accent
  "Continue to payment" 02 §1.1, checkbox field 02 §3, notices 02 §8, Tag "Pro" 02 §8) is recorded in
  `06-screens.md` section 8 with a registry row for `/account/pro`, `/account/pro/return` and `/pro/reminders/off/:token`, and
  all three join the runtime conformance audit; the 1440/320 comparison is in tasks.md "### Pre-merge manual verification".
- [x] **IX. Free practice, fair Pro**: the daily loop stays free and is stated on the page; every value
  comes from `Entitlements`; no charge without the summary and explicit continue (FR-026); nothing is
  visible until sales open; sales cannot open before in-product cancelling (`:cancel_in_product`);
  moving to Free uses the 068 rules and deletes nothing.
- [ ] **Technology Stack**: Elixir/Phoenix context `Fretmonk.Billing`, PostgreSQL, LiveView, Oban with
  retry, Swoosh from Oban jobs, signature-verified idempotent webhooks via Req, Gettext. **Open — needs
  the operator** (see Complexity Tracking): the Payments row says the company is chosen by the operator
  before this feature, and no choice is recorded (Stripe is this plan's assumption); and the Pix code is
  shown in the product, not on the company's hosted page. Both need an operator decision or an amendment
  before `implement`.
- [x] **Repository language**: every artifact of this feature is en-US; Portuguese only in the
  Gettext catalog.
- [x] **Workflow gates**: quickstart lists targeted `test:only` runs and `scripts/check.sh fast` last;
  no full-suite run scheduled; the new `billing` group keeps groups under ~400 tests; tasks must add the
  routes to the screen registry and the conformance audit; the real test purchase per method and period
  (constitution, sales gate) belongs to 005's opening checklist and to tasks.md "### Pre-merge manual verification".

Post-design re-check (after Phase 1): every gate passes except Technology Stack (Payments row), which
stays open for the operator; the two deviations are recorded in Complexity Tracking.

## Project Structure

### Documentation (this feature)

```text
specs/070-subscribe-to-pro/
├── plan.md              # This file
├── research.md          # Phase 0: R-01 … R-14
├── data-model.md        # Phase 1: tables, states, configuration
├── quickstart.md        # Phase 1: validation guide and automated checks
├── contracts/
│   ├── http-routes.md   # plans page, return, webhook, stop link, test-support routes
│   ├── webhook.md       # signature, reduction, application rules, provider behaviour
│   └── billing-api.md   # Billing context, Entitlements additions, workers, mix task
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── entitlements.ex                      # + prices/0, price/2, prices_set?/0, minimum_purchase_age/0, comparison/0
├── billing.ex                           # new context: plan_view, summary, start_purchase, apply_event, …
└── billing/
    ├── sales.ex                         # sales state read/put
    ├── period.ex                        # calendar period arithmetic
    ├── provider.ex                      # behaviour
    ├── stripe.ex                        # Req adapter + signature verification
    ├── simulated_provider.ex            # compiled only with :simulated_payments
    ├── simulated_provider/store.ex
    ├── sales_state.ex purchase.ex subscription.ex payment.ex
    ├── pro_entitlement.ex payment_event.ex payment_issue.ex   # schemas
    ├── email.ex                         # confirmation and Pix reminder (Swoosh)
    └── workers/                         # apply_event, void_purchase, cancel_duplicate_subscription, end_paid_periods, expire_pix_codes,
                                         # deliver_payment_confirmation, dispatch_pix_reminders, deliver_pix_reminder
lib/fretmonk_web/
├── live/pro_live.ex                     # /account/pro (+ colocated .PixCode hook)
├── controllers/payment_webhook_controller.ex
├── controllers/pro_reminder_off_controller.ex (+ pro_reminder_off_html/)
├── controllers/simulated_payments_controller.ex (+ html/)   # compiled only with :simulated_payments
├── controllers/test_support_controller.ex                  # + sales, payments/* actions
├── plugs/require_sales_open.ex  plugs/raw_body.ex
├── components/account_menu.ex           # + #account-menu-pro when sales open
├── format.ex                            # + money/2
└── router.ex
lib/mix/tasks/billing.issues.ex
priv/repo/migrations/<ts>_create_billing.exs
priv/gettext/{default.pot,en/…,pt_BR/…}  # billing.* and email texts
config/{config,dev,test,runtime}.exs     # prices, provider, Oban queues/cron, :cancel_in_product, STRIPE_* env
docs/operations/production-config.md     # STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET, webhook URL
docs/system-design/06-screens.md         # registry rows + section 8 composition
test/fretmonk/billing_test.exs, test/fretmonk/billing/*_test.exs, test/fretmonk/entitlements_test.exs
test/fretmonk_web/live/pro_live_test.exs, test/fretmonk_web/controllers/payment_webhook_controller_test.exs,
test/fretmonk_web/controllers/pro_reminder_off_controller_test.exs
e2e/tests/billing-*.spec.ts              # new project + group `billing` in playwright.config.ts and groups.json
```

**Structure Decision**: the existing Phoenix monolith. Domain logic goes in a new context
`lib/fretmonk/billing.ex` with `lib/fretmonk/billing/` (the same layout as `lib/fretmonk/reminders/`
and `lib/fretmonk/accounts/`), web code in `lib/fretmonk_web/live/`, `lib/fretmonk_web/controllers/`
and `lib/fretmonk_web/plugs/`, tests in `test/fretmonk/` and `test/fretmonk_web/`, browser specs in
`e2e/tests/`. Tier values and prices stay in `lib/fretmonk/entitlements.ex`.

## Screens touched

| Screen | Picture | Builds from |
|---|---|---|
| Fretmonk Pro (`/account/pro`, new) | none — composition recorded in `06-screens.md` § 8 | 02 §1 Button (one accent: "Continue to payment"), §2.3 Segmented (monthly/yearly, card/Pix), §3 Text field (checkbox field and the read-only Pix code), §5 Card and well (Free/Pro columns, summary card), §7 Page header, §8 Notices (refused, company down, already Pro, offline) and Tag "Pro"; 04 §3.2 offline, §5.3 formats |
| Pix reminders off (`/pro/reminders/off/:token`, new) | none — same composition as "Reminders turned off" | 02 §1.1, §6.5, §7; 03 §26 |
| Account menu | existing | 02 §6 — one added item, only while sales are open |

## Complexity Tracking

Constitution deviations (Technology Stack, Payments row), open until the operator decides or amends:

| Violation | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Payment company (Stripe) picked by this plan, not by the operator | no operator choice is recorded (`specs/autonomous/breakdown/README.md`, prerequisite "Before 013-pro-subscription/003"), and the plan needs a concrete API to design against | waiting blocks the wave; this does not satisfy the rule — the operator must confirm Stripe or name another company (the `Provider` behaviour limits a change to one adapter) |
| Pix code and QR shown on `/account/pro` instead of the company's hosted page | US3-1 and US3-3 read as the product showing the code and updating by itself | the hosted page complies with the rule but changes how US3 is met; the operator chooses between amending the Payments row and accepting the hosted page for Pix |

Decisions that add moving parts, with the simpler option rejected:

| Decision | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Webhook → Oban job instead of applying in the request | retries and a row lock make SC-003 hold under concurrency | in-request apply fails loudly on a DB hiccup and leaves retries to the company |
| `payment_events` ledger plus unique `payments.provider_ref` | two layers: one per message, one per money movement | one layer misses "two events about the same invoice" or "same event twice" |
| New `billing` browser group | keeps `account` and `shell` under ~400 tests / ~8 min | adding specs to an existing group risks breaching the limit |
| Simulated provider compiled only in dev/test | no real credentials exist in the pipeline | mocking Req calls would not exercise the hosted-page round trip or signed webhooks |

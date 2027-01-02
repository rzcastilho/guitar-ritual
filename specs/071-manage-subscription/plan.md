# Implementation Plan: Manage, cancel and renew a subscription

**Branch**: `feature/071-manage-subscription` | **Date**: 2027-01-01 | **Spec**: [spec.md](./spec.md)

**Note**: This plan is the output of the `/speckit-plan` command for feature 071 (wave 013, item 004,
manage-subscription).

## Summary

Give every account that has ever paid a **Subscription** screen in the account menu that shows the
plan, price, payment method in short form, next charge or end date and every payment with a
receipt, and lets a card subscriber cancel in two presses (and undo it), switch monthly ↔ yearly at
the next renewal, and change the card on the company's page. A renewal the company cannot charge
opens a 7-day grace with retries, notices and emails; if unfixed, Pro ends fairly with the reason
shown. Deletion cancels the subscription at once without depending on the company; the data export
carries the subscription and payments with no card data. The screen survives closed sales and a
company outage.

Technical approach (details in [research.md](./research.md)):

- **Company calls** (R-01–R-03, R-09): eight new callbacks on 070's `Fretmonk.Billing.Provider`
  (cancel at period end, resume, schedule/unschedule switch via Stripe Subscription Schedules, card
  change via a Checkout Session in `setup` mode, attach card, retry open invoice, fetch subscription),
  implemented in `Fretmonk.Billing.Stripe` with Req and in the `SimulatedProvider`. Every screen call is
  bounded by `provider_wait_ms` (5 s); an unconfirmed action writes nothing and is reported **not
  done**, and a `ReconcileSubscription` job reads the real state later.
- **Grace** (R-05): `invoice.payment_failed` opens one `renewal_graces` row per due instant,
  extends `pro_entitlements.paid_until` to due + 7 days so 070's `EndPaidPeriods` keeps Pro exactly that
  long; a per-minute `ExpireRenewalGraces` cron ends the subscription (`renewal_failed`) and cancels it
  at the company. A fixing `invoice.paid` closes the grace; 070's period rule already counts from the
  original due date.
- **Exactly once** (R-06): account → subscription row locks, state re-check, unique
  `subscription_events (subscription_id, kind, dedupe_key)` and Oban email jobs unique per event.
- **UI** (R-07, R-08): `FretmonkWeb.SubscriptionLive` (`/account/subscription`, card return) renders
  at once from rows, then refreshes asynchronously; in-page confirmation panels; PubSub keeps tabs
  consistent. `FretmonkWeb.SubscriptionReceiptLive` prints through a colocated hook. The menu shows
  Subscription when ever paid, else 070's Pro link while sales are open.
- **Deletion and export** (R-10, R-11): `end_for_deleted_account!/1` inside the deletion transaction
  plus an Oban cancel job retried until confirmed; a `"billing"` section in the export.
- **Emails** (R-12): seven service messages from one Oban worker, locale at send time.
- **Values in one place**: grace days, minimum retries, provider wait and seller in
  `Fretmonk.Entitlements`; `:cancel_in_product` becomes `true` and `Sales.openable?/0` also requires
  the seller name (R-14). Sales stay closed.

Assumptions recorded (spec ambiguity resolved here; rejected alternative in parentheses):

- Stripe stays the company (070's choice, still awaiting the operator); the new callbacks keep the
  adapter boundary, so a change of company is one module (Stripe Billing Portal, which would bypass
  the product's confirmations, emails and texts).
- The plan switch uses a Subscription Schedule so nothing is charged today (changing the price in
  place, which Stripe invoices at once across intervals).
- The grace end is decided by the product's cron at due + 7 days, and the company's retry schedule is
  a documented dashboard setting (letting the company cancel after its last retry, whose instant is
  not due + 7 days).
- With sales closed the subscription ends at the company and on the screen, but the tier change to
  Free waits for sales to open, as 070's `EndPaidPeriods` already does (moving to Free while every
  account must be on Pro, constitution IX).
- Cancelling during a grace stops retries and keeps Pro to the grace end (spec clarification); the
  switch is refused during a grace and while cancelled.
- New browser specs are named `billing-subscription-*` and join the existing `billing` project and
  group (42 tests today, about 85 after; a new group, unnecessary under the 400-test limit). They
  never close sales: the sales-closed cases (never paid sees nothing, cancel still allowed) extend
  `billing-sales-closed`, the one spec that closes the shop and runs alone before `billing` (a
  sales-closed case inside a parallel `billing` spec, which would flake its neighbours).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28, pinned in `mise.toml`; TypeScript/JS only for
one colocated hook (`.PrintReceipt`); Node 24 from `mise.toml` for assets and Playwright.

**Primary Dependencies**: Phoenix, Phoenix LiveView, Ecto/Postgrex, Gettext, Phoenix.PubSub, Req
(Stripe API), Oban (grace sweep, company cancels, reconcile, emails), Swoosh through the existing
mailer, the existing `Fretmonk.Billing` (070), `Fretmonk.Entitlements`, `Fretmonk.Clock`,
`Fretmonk.DataExport`, `Fretmonk.Accounts`. Playwright 1.65.2 (`@playwright/test` pinned to the
image's version). No new Hex or npm dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, port 5432 on localhost,
`pg_isready` healthcheck, `docker compose up --wait`; psql/pg_dump/pg_restore through
`docker compose exec db`). One migration: columns on `subscriptions`, `payments`, `pro_entitlements`;
new tables `plan_switches`, `renewal_graces`, `subscription_events`; a new `payment_issues` kind
([data-model.md](./data-model.md)).

**Testing**: ExUnit (context actions and their locks, grace arithmetic at calendar edges, event
reduction, workers with `Oban.Testing`, `Swoosh.TestAssertions`, LiveViews with
`Phoenix.LiveViewTest`, export content); Playwright targeted runs `npm --prefix e2e run test:only --
billing-subscription-`; `scripts/check.sh fast` as the final gate. Google sign-in in tests uses the
existing local fake provider (no real credentials; production never trusts it by default); this
feature does not touch sign-in.

**Target Platform**: one Linux application node (Fly) + managed PostgreSQL; browsers 320–1920 points
wide.

**Project Type**: web application (Phoenix monolith with LiveView).

**Performance Goals**: the screen's first render from rows under 300 ms; refresh bounded by 5 s;
renewal-failed notice and email within 5 minutes of the failure (SC-004: the webhook job applies in
seconds, the email job runs at once); Free exactly at the grace end within the one-minute sweep.

**Constraints**: no card data beyond brand + last four, and none of it in the export (FR-016,
SC-009); exactly-once actions and emails (SC-008); nothing about subscriptions for never-paid
accounts while sales are closed (SC-013); no effect on practice sessions (FR-025, SC-012); no real
company credentials in the pipeline (simulated provider).

**Scale/Scope**: up to one thousand accounts and one hundred concurrent (Principle VI); 2 new screens
(`/account/subscription` with its card return, `/account/subscription/receipts/:id`), 3 changed
(account menu, account deletion, Fretmonk Pro current view), 3 tables + 3 altered, 5 workers, 7
emails, 8 provider callbacks, 9 browser specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls**: tier changes are read on next mount, never pushed into
  `PracticeLive`; company and email failures only change the Subscription screen (R-09, R-12); a
  browser spec runs a practice session with the company down (US7-3).
- [x] **II. Durable data on the server**: subscriptions, switches, graces, events and payments are
  server rows; every read and action takes the account from the scope; receipts are owner-checked
  and answer not-found otherwise.
- [x] **III. Timing and audio accuracy**: N/A — no metronome, timer, tuner, recorder or video
  behaviour is added or changed.
- [x] **IV. Privacy and untrusted content**: card entry only on the company's page; only brand and last
  four kept, never exported or logged (R-03, R-04); webhook payloads reduced, not stored; emails are
  service messages to the account's own address, no reminders or marketing (R-12).
- [x] **V. Accessible and bilingual**: all texts in Gettext PT/EN with plurals; money and dates
  through `FretmonkWeb.Format`; confirmations and results in `role="status"`/`role="alert"`; state
  tags carry text, not color alone; 44-point targets and 320–1920 checked by
  `billing-subscription-layout`.
- [x] **VI. Agnostic specs, decisions in the plan**: the company, tables and routes live here; no cache,
  no circuit breaker, one node; row locks instead of an idempotency store.
- [x] **VII. Autonomous development**: everything is automatable against the simulated provider; the
  real Stripe checks (schedule switch, setup-mode card change, retry schedule) are pre-merge manual
  steps in tasks.md "### Pre-merge manual verification".
- [x] **VIII. Design system conformance**: neither screen has a picture in `docs/system-design/screens/`;
  their compositions are recorded in `06-screens.md` section 8 with registry rows for
  `/account/subscription`, `/account/subscription/card/return` and `/account/subscription/receipts/:id`,
  all joining the runtime conformance audit. Built from `02-components.md` §1.1/§1.4 (buttons: one
  accent "Confirm …" per panel, secondary "Keep …"), §5 (cards: summary, payment list), §6.3 (account
  screen shell with back link), §7 (page header), §8 (notices and tags: grace
  alert, "last known", Refunded/Disputed tags) and `04-patterns.md` §5.3 formatters; no
  `03-domain-components.md` component is used. Changed screens, none with a picture in
  `docs/system-design/screens/`:
  - Delete account (`/account/delete`, `AccountDeleteLive`, + `#delete-subscription-notice`):
    registry row "Delete account" and its composition in `06-screens.md` section 8; the notice builds
    from `02-components.md` §8 (notices) inside the existing §1.4, §5, §6.3, §6.4, §7 composition; no
    03 component; `04-patterns.md` §5.3 for the period-end date.
  - Fretmonk Pro current view (`/account/pro`, `ProLive`, link to the Subscription screen): registry
    row "Fretmonk Pro" of `06-screens.md` section 2; the link is a secondary button of
    `02-components.md` §1.4 in the existing §5, §6.3, §7, §8 composition; no 03 component; no 04
    pattern beyond 070's.
  - Account menu (every signed-in page, + `#account-menu-subscription`): its composition in
    `06-screens.md` section 8 ("Account menu"), built from `02-components.md` §6.3 (an outline entry
    in the same list as "Reminders" and "Export my data"); no 03 component; no 04 pattern.
  The 1440/320 comparison of the new and the changed screens is pre-merge manual verification.
- [x] **IX. Free practice, fair Pro**: cancelling is in the product in two presses and works with sales
  closed; nothing happens without an explicit press (FR-017); moving to Free uses 068's read-only
  rules and deletes nothing; every value (grace, retries, wait, seller, prices) comes from
  `Fretmonk.Entitlements`; data export and deletion do not depend on the tier; sales stay closed.
- [x] **Technology Stack**: Elixir/Phoenix context `Fretmonk.Billing`, PostgreSQL, LiveView, Oban with
  retry, Swoosh from Oban jobs, the company's hosted page for card entry, signature-verified idempotent
  webhooks, Req, Gettext. The company choice remains 070's open operator item (Stripe assumed); this
  feature adds no new deviation — it only extends the same adapter (see Complexity Tracking).
- [x] **Repository language**: every artifact of this feature is en-US; Portuguese only in the
  Gettext catalog.
- [x] **Workflow gates**: quickstart lists targeted `test:only` runs and `scripts/check.sh fast` last;
  no full-suite run scheduled; new specs join the `billing` group (~85 tests, under 400); tasks must
  add the three routes to the screen registry and the conformance audit; the sales gate (final terms
  with cancellation, grace and refund rules, test purchases) stays with 005.

Post-design re-check (after Phase 1): all gates pass. The data model keeps card data to brand + last
four and excludes them from the export; the contracts keep the company behind the adapter; the access
table keeps never-paid accounts invisible while sales are closed.

## Project Structure

### Documentation (this feature)

```text
specs/071-manage-subscription/
├── plan.md              # This file
├── research.md          # Phase 0: R-01 … R-14
├── data-model.md        # Phase 1: tables, states, values
├── quickstart.md        # Phase 1: validation guide and automated checks
├── contracts/
│   ├── http-routes.md   # screens, ids, events, webhook additions, test-support routes
│   └── billing-api.md   # provider callbacks, context functions, event effects, workers, emails
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── entitlements.ex                      # + renewal_grace_days/0, minimum_renewal_retries/0, provider_wait_ms/0, seller/0
├── billing.ex                           # + subscription_access, subscription_view, refresh, cancel, undo_cancel,
│                                        #   switch_summary, confirm_switch, undo_switch, start_card_change,
│                                        #   get_receipt, delete_notice, export, end_for_deleted_account!, new apply types
├── billing/
│   ├── provider.ex                      # + 8 callbacks, call/2 with the bounded wait
│   ├── stripe.ex                        # + Req calls (subscriptions, subscription_schedules, checkout setup, invoices/pay)
│   ├── simulated_provider.ex            # + same callbacks, retry clock, delay injection
│   ├── simulated_provider/store.ex      # + subscription copies, schedules, setup sessions
│   ├── simulated_provider/webhook.ex    # + invoice.payment_failed, subscription.updated, setup sessions
│   ├── event.ex                         # + reduced types and fields (card_brand, card_last4, due_at, mode)
│   ├── sales.ex                         # openable?/0 also requires the seller name
│   ├── subscription.ex payment.ex pro_entitlement.ex payment_issue.ex   # new fields
│   ├── plan_switch.ex renewal_grace.ex subscription_event.ex            # new schemas
│   ├── subscription_email.ex            # seven service emails
│   └── workers/                         # + expire_renewal_graces, cancel_ended_subscription,
│                                        #   cancel_deleted_subscription, reconcile_subscription, deliver_subscription_email
├── accounts.ex                          # delete_own_account/1 calls Billing.end_for_deleted_account!/1
└── data_export.ex                       # + "billing" section, format_version bump
lib/fretmonk_web/
├── live/subscription_live.ex            # /account/subscription, /account/subscription/card/return
├── live/subscription_receipt_live.ex    # /account/subscription/receipts/:id (+ colocated .PrintReceipt)
├── live/account_delete_live.ex          # + #delete-subscription-notice
├── live/pro_live.ex                     # current view links to the Subscription screen
├── components/account_menu.ex          # + #account-menu-subscription
├── controllers/test_support_controller.ex   # + billing/* actions of contracts/http-routes.md
├── controllers/simulated_payments_controller.ex (+ simulated_payments_html/)   # setup mode
└── router.ex
assets/css/app.css                       # print styles for the receipt (tokens only)
priv/repo/migrations/<ts>_manage_subscriptions.exs
priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}
config/{config,dev,test,e2e,runtime}.exs # cancel_in_product true, grace/wait/seller values, cron entry
docs/operations/production-config.md     # Stripe retry schedule, webhook event types, seller config
docs/system-design/06-screens.md         # registry rows + section 8 compositions
test/fretmonk/billing/*_test.exs, test/fretmonk/billing/workers/*_test.exs, test/fretmonk/billing_test.exs,
test/fretmonk/data_export_test.exs, test/fretmonk/accounts_test.exs
test/fretmonk_web/live/subscription_live_test.exs, test/fretmonk_web/live/subscription_receipt_live_test.exs,
test/fretmonk_web/live/account_delete_live_test.exs, test/fretmonk_web/shell_components_test.exs
e2e/tests/billing-subscription-*.spec.ts # matched by the existing `billing` project; gallery-conformance-audit routes list
```

**Structure Decision**: the existing Phoenix monolith. Domain logic extends the `Fretmonk.Billing`
context in `lib/fretmonk/billing.ex` and `lib/fretmonk/billing/` (070's layout); web code goes in
`lib/fretmonk_web/live/`, `lib/fretmonk_web/components/` and `lib/fretmonk_web/controllers/`; tests in
`test/fretmonk/` and `test/fretmonk_web/`; browser specs in `e2e/tests/` under the existing `billing`
project and group of `e2e/groups.json`. Tier values stay in `lib/fretmonk/entitlements.ex`.

## Complexity Tracking

No new constitution violation. One item is inherited and recorded for the operator:

| Item | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Stripe assumed as the company (Payments row says the operator chooses it; 070 left it open) | Cancel-at-period-end, schedules, setup-mode card change and invoice retry must be designed against a real API | Waiting for the operator is impossible in a headless run; the adapter boundary confines a change of company to `stripe.ex` and the simulator |
| Product-side grace expiry cron alongside the company's retries | The spec fixes the end at due + 7 days to the instant; the company's last retry time does not | Letting the company cancel after its last retry would end Pro at a different instant than promised |

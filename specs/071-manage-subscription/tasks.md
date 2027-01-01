---

description: "Task list for feature 071 — Manage, cancel and renew a subscription"
---

# Tasks: Manage, cancel and renew a subscription

**Input**: Design documents from `/specs/071-manage-subscription/`

**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md) (R-01…R-14),
[data-model.md](./data-model.md), [contracts/http-routes.md](./contracts/http-routes.md),
[contracts/billing-api.md](./contracts/billing-api.md), [quickstart.md](./quickstart.md)

**Tests**: Included. The plan and quickstart require ExUnit, LiveView and Playwright checks for every story
(exactly-once, grace arithmetic, no card data, provider down), so each story phase carries its tests.

**Organization**: Tasks are grouped by user story (US1…US7 of spec.md) so each story can be implemented and
tested on its own. Every user story is built on 070's `Fretmonk.Billing` (`lib/fretmonk/billing.ex`).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: the user story of spec.md (US1…US7); none in Setup, Foundational and Polish
- Paths are repository-relative. `data-model.md` is cited as `data-model.md Entity.field` for every
  constrained field; the canonical rule lives there and is not repeated here.
- Run `mix precommit` at the end of each phase; e2e runs are **always** `npm --prefix e2e run test:only -- <pattern>`
  (never the full suite, AGENTS.md).

## Path Conventions

Phoenix monolith: domain in `lib/fretmonk/billing.ex` and `lib/fretmonk/billing/`; web in `lib/fretmonk_web/`;
tests in `test/fretmonk/` and `test/fretmonk_web/`; browser specs `e2e/tests/billing-subscription-*.spec.ts`
(matched by the existing `billing` project of `e2e/playwright.config.ts` and group of `e2e/groups.json`).

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Configuration values and the migration every story needs.

- [X] T001 Generate the migration with `mix ecto.gen.migration manage_subscriptions` and write `priv/repo/migrations/<ts>_manage_subscriptions.exs`: alter `subscriptions` (`data-model.md subscriptions.card_brand`, `subscriptions.card_last4`, `subscriptions.cancel_requested_at`, `subscriptions.cancel_effective_at`, `subscriptions.ended_at`, `subscriptions.ended_reason`, `subscriptions.provider_schedule_ref`), alter `payments` (`data-model.md payments.state`, `payments.plan`, `payments.card_brand`, `payments.card_last4`, with backfill of `payments.plan`), alter `pro_entitlements` (`data-model.md pro_entitlements.pro_ended_at`, `pro_entitlements.pro_ended_reason`), create `plan_switches`, `renewal_graces`, `subscription_events` with their unique and partial indexes, and extend the `payment_issues` kind check with `cancel_pending` (`data-model.md payment_issues` § 7)
- [X] T002 [P] Add the values in `config/config.exs`, `config/dev.exs`, `config/test.exs`, `config/e2e.exs` and `config/runtime.exs`: `:cancel_in_product` true, grace days, minimum retries, provider wait (`data-model.md` § 8 Values), seller name and identification in dev/e2e, and the `* * * * *` Oban cron entry for `Fretmonk.Billing.Workers.ExpireRenewalGraces`
- [X] T003 [P] Document the Stripe retry schedule (at least three retries, last within the final 24 hours of the 7 days), the new webhook event types (`invoice.payment_failed`, `customer.subscription.updated`, `checkout.session.completed`/`expired` in setup mode) and the seller configuration in `docs/operations/production-config.md`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Schemas, values, provider callbacks, event reduction and the exactly-once machinery used by every story.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 Run the migration (`mix ecto.migrate`, `MIX_ENV=test mix ecto.migrate`) and confirm `mix ecto.rollback` + migrate works for `priv/repo/migrations/<ts>_manage_subscriptions.exs`
- [X] T005 [P] Update the `Fretmonk.Billing.Subscription` schema in `lib/fretmonk/billing/subscription.ex` with the new fields of `data-model.md subscriptions.card_brand`, `subscriptions.card_last4` (display only, never exported), `subscriptions.cancel_requested_at`, `subscriptions.cancel_effective_at`, `subscriptions.ended_at`, `subscriptions.ended_reason`, `subscriptions.provider_schedule_ref`; none of them cast from params
- [X] T006 [P] Update `lib/fretmonk/billing/payment.ex` with `data-model.md payments.state`, `payments.plan`, `payments.card_brand`, `payments.card_last4`, and `lib/fretmonk/billing/pro_entitlement.ex` with `data-model.md pro_entitlements.pro_ended_at`, `pro_entitlements.pro_ended_reason`; add the `cancel_pending` kind to `lib/fretmonk/billing/payment_issue.ex` (`data-model.md payment_issues`)
- [X] T007 [P] Create `lib/fretmonk/billing/plan_switch.ex` (`data-model.md plan_switches.from_plan`, `plan_switches.to_plan`, `plan_switches.currency`, `plan_switches.amount`, `plan_switches.effective_at`, `plan_switches.state`; `subscription_id` set on the struct, never cast)
- [X] T008 [P] Create `lib/fretmonk/billing/renewal_grace.ex` (`data-model.md renewal_graces.due_at`, `renewal_graces.grace_ends_at`, `renewal_graces.attempts`, `renewal_graces.provider_invoice_ref`, `renewal_graces.outcome`, `renewal_graces.closed_at`)
- [X] T009 [P] Create `lib/fretmonk/billing/subscription_event.ex` (`data-model.md subscription_events.kind`, `subscription_events.dedupe_key`, `subscription_events.data` plain values only, `subscription_events.email_sent_at`) with an `insert_once/1` helper that relies on the unique `(subscription_id, kind, dedupe_key)` index and reports `:already`
- [X] T010 [P] Add `renewal_grace_days/0`, `minimum_renewal_retries/0`, `provider_wait_ms/0` and `seller/0` to `lib/fretmonk/entitlements.ex` reading the config of T002 (`data-model.md` § 8 Values); make `lib/fretmonk/billing/sales.ex` `openable?/0` also require the seller name (R-14) and update `test/fretmonk/billing/sales_test.exs`
- [X] T011 Extend `lib/fretmonk/billing/provider.ex` with the eight callbacks of `contracts/billing-api.md` (cancel_at_period_end, resume, schedule_switch, unschedule_switch, start_card_change, attach_card, retry_open_invoice, fetch_subscription) and `call/2` bounded by `Entitlements.provider_wait_ms/0`, mapping timeout or exception to `{:error, :provider_unavailable}` (FR-022)
- [X] T012 [P] Implement the eight callbacks in `lib/fretmonk/billing/stripe.ex` with Req (`receive_timeout` = the provider wait; Subscription Schedules for the switch; Checkout Session in `setup` mode for the card; invoice pay for the retry; R-01–R-03, R-09) and cover them in `test/fretmonk/billing/stripe_test.exs`
- [X] T013 [P] Implement the eight callbacks in `lib/fretmonk/billing/simulated_provider.ex` with state in `lib/fretmonk/billing/simulated_provider/store.ex` (subscription copies, schedules, setup sessions, retry clock, down switch and injected delay) and the new webhook events in `lib/fretmonk/billing/simulated_provider/webhook.ex`
- [X] T014 Extend `lib/fretmonk/billing/event.ex` reduction with the new types and fields of `contracts/billing-api.md` § Event application (`invoice.payment_failed`, `customer.subscription.updated`, `checkout.session.completed`/`expired` with `mode=setup`, `card_brand`, `card_last4`, `billing_reason`, `due_at`); reduced values never carry a raw payload or card data; cover in `test/fretmonk/billing/event_test.exs`
- [X] T015 Add to `lib/fretmonk/billing.ex` the shared internals: `lock_account_subscription/2` (account → subscription row locks, state re-check), the PubSub broadcast `{:subscription_changed, id}` on `billing:user:<id>` after commit, and `record_event/4` over `SubscriptionEvent.insert_once/1` with the Oban job unique per event (R-06, FR-018)
- [X] T016 [P] Create `lib/fretmonk/billing/workers/deliver_subscription_email.ex` (queue `billing`, unique per `event_id`, backoff, locale read at send time with fallback `en`, sets `subscription_events.email_sent_at` of `data-model.md`) and `lib/fretmonk/billing/subscription_email.ex` with the seven kinds of `contracts/billing-api.md` § Emails (plain text + HTML, no error codes, no card number, Gettext)
- [X] T017 [P] Create `lib/fretmonk/billing/workers/reconcile_subscription.ex` (`fetch_subscription/1`, writes the real state, unique per subscription for 60 s, mismatch `payment_issues` kind `mismatch`, FR-023, FR-030)
- [X] T018 [P] Add the test-support routes shell for `/test/billing/*` (renewal-failed, renewal-paid, advance, card-change, state-mismatch, emails) and the `delay_ms` option of provider-down in `lib/fretmonk_web/controllers/test_support_controller.ex` and `lib/fretmonk_web/router.ex` per `contracts/http-routes.md`, enabled only with `:simulated_payments`
- [X] T019 [P] Add the test-support factories and helpers (paid card account, Pix account, ended account, grace-open account) in `test/support/` reused by every story test, building on 070's billing fixtures
- [X] T020 [P] Add tests for the foundation in `test/fretmonk/billing/subscription_event_test.exs` (dedupe returns `:already`), `test/fretmonk/billing/workers/deliver_subscription_email_test.exs` (once per event, locale fallback, `Swoosh.TestAssertions`) and `test/fretmonk/billing/workers/reconcile_subscription_test.exs` (`Oban.Testing`)

**Checkpoint**: Foundation ready — user stories can start.

---

## Phase 3: User Story 1 - See my plan, price, next charge and payments at a glance (Priority: P1) 🎯 MVP

**Goal**: The Subscription screen and the receipt exist for every account that ever paid, with the access rule of FR-001.

**Independent Test**: With sales open and accounts in each state (card monthly, card yearly, Pix, never paid, ended), open the screen in both languages and check every item; open a receipt as owner and as another account.

### Tests for User Story 1

- [X] T021 [P] [US1] Context tests for `ever_paid?/1`, `subscription_access/1` (the FR-001 table: screen / plans_page / not_found), `subscription_view/2` (card, Pix, ended, `last_known: false`) and `get_receipt/2` (owner only) in `test/fretmonk/billing/subscription_management_test.exs`
- [X] T022 [P] [US1] LiveView tests in `test/fretmonk_web/live/subscription_live_test.exs` (`#subscription-summary`, `#subscription-method`, `#subscription-next-charge`, `#subscription-ends`, `#subscription-ended`, `#payments`, `#payment-<id>`, `#receipt-link-<id>`, `#buy-another-period`, `#subscription-terms`; never-paid redirect to `/account/pro` with sales open and not-found with sales closed) and `test/fretmonk_web/live/subscription_receipt_live_test.exs` (`#receipt` and its child ids, other owner and malformed id answer not-found)
- [X] T023 [P] [US1] Extend `test/fretmonk_web/shell_components_test.exs` for `#account-menu-subscription` (ever paid), `#account-menu-pro` (never paid, sales open) and neither (never paid, sales closed)
- [X] T024 [P] [US1] Browser spec `e2e/tests/billing-subscription-screen.spec.ts`: screen per state in PT and EN, Pix and ended variants, receipts; and `e2e/tests/billing-subscription-receipt.spec.ts`: receipt content, owner only, print hook; make sure `npm --prefix e2e run check:groups` places both in the `billing` group. Neither spec closes sales (only `billing-sales-closed` may, it runs alone first): the never-paid-with-sales-closed case (not found, no menu entry) is added to `e2e/tests/billing-sales-closed.spec.ts`

### Implementation for User Story 1

- [X] T025 [US1] Implement `ever_paid?/1`, `subscription_access/1`, `subscription_view/2` (`data-model.md` § 9, including `payments` rows with `payments.state`, `payments.plan`, `payments.card_brand`, `payments.card_last4` as display only) and `get_receipt/2` in `lib/fretmonk/billing.ex`
- [X] T026 [US1] Add the routes `/account/subscription`, `/account/subscription/card/return` and `/account/subscription/receipts/:id` to the `:require_authenticated_user` live session in `lib/fretmonk_web/router.ex`, outside 070's `RequireSalesOpen` plug (`contracts/http-routes.md`)
- [X] T027 [US1] Create `lib/fretmonk_web/live/subscription_live.ex` (`:index`): render at once from `subscription_view/2`, access per `subscription_access/1`, all stable ids of `contracts/http-routes.md` for the read-only part (summary, next charge, ends, ended, payments list, terms links), `Layouts.app` with `current_scope`, money/dates through `FretmonkWeb.Format`, PubSub subscription to `billing:user:<id>` re-reading the view
- [X] T028 [US1] Create `lib/fretmonk_web/live/subscription_receipt_live.ex` with `#receipt` and its ids, `#print-receipt` with the colocated hook `.PrintReceipt` calling `window.print()`, back link, not-found for any non-owner id; add print styles (tokens only, hides the shell) to `assets/css/app.css`
- [X] T029 [P] [US1] Add `#account-menu-subscription` to `lib/fretmonk_web/components/account_menu.ex` (ever paid → Subscription, else 070's Pro link while sales open, else neither) and link the 070 current view of `lib/fretmonk_web/live/pro_live.ex` to `/account/subscription`
- [X] T030 [P] [US1] Gettext strings `billing.subscription.*` (PT and EN, plurals) in `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`; run `mix gettext.extract --merge`
- [X] T031 [P] [US1] Record the compositions in `docs/system-design/06-screens.md` section 8 and the registry rows for `/account/subscription`, `/account/subscription/card/return`, `/account/subscription/receipts/:id`; add the routes to the route list of `e2e/tests/gallery-conformance-audit.spec.ts`
- [X] T032 [US1] Run T021–T024 (`mix test test/fretmonk/billing/subscription_management_test.exs test/fretmonk_web/live/subscription_live_test.exs test/fretmonk_web/live/subscription_receipt_live_test.exs test/fretmonk_web/shell_components_test.exs`; `npm --prefix e2e run test:only -- billing-subscription-screen`, `-- billing-subscription-receipt`, `-- billing-sales-closed`, `-- gallery-conformance-audit`) and fix

**Checkpoint**: US1 delivers a read-only screen with receipts — the MVP increment.

---

## Phase 4: User Story 2 - Cancel in two presses and change my mind (Priority: P1)

**Goal**: A card subscriber cancels with "Cancel subscription" + "Confirm cancellation", keeps Pro to the period end, and can undo; works with sales closed.

**Independent Test**: Cancel an active card subscription in two presses, check screen, one email, no charge at the next date; undo a second cancellation and check the next charge date is unchanged; double press gives one effect.

### Tests for User Story 2

- [X] T033 [P] [US2] Context tests in `test/fretmonk/billing/subscription_management_test.exs` for `cancel/1`, `undo_cancel/1` (`:already`, `:not_allowed` when ended, `:provider_unavailable` writes nothing and enqueues `ReconcileSubscription`), discard of a scheduled switch, 100 concurrent presses give one `subscription_events` row and one email job (SC-008), sales closed still allowed
- [X] T034 [P] [US2] Event tests for `customer.subscription.deleted` setting `subscriptions.ended_at` and `subscriptions.ended_reason` = `cancelled`, and `EndPaidPeriods` setting `pro_entitlements.pro_ended_at`/`pro_ended_reason` in `test/fretmonk/billing/apply_event_test.exs`
- [X] T035 [P] [US2] LiveView tests in `test/fretmonk_web/live/subscription_live_test.exs` for `#cancel-subscription`, `#cancel-confirm`, `#confirm-cancel`, `#keep-subscription`, `#undo-cancel`, `#subscription-result` and that mount/reload changes nothing (FR-017)
- [X] T036 [P] [US2] Browser spec `e2e/tests/billing-subscription-cancel.spec.ts`: two presses, undo, double press, end of period via `/test/billing/advance` `period_end`, email count once via `/test/billing/emails`; sales stay open in this spec — the cancel-with-sales-closed case is added to `e2e/tests/billing-sales-closed.spec.ts` (the only spec that may close sales)

### Implementation for User Story 2

- [X] T037 [US2] Implement `cancel/1` and `undo_cancel/1` in `lib/fretmonk/billing.ex` using the locks and `record_event/4` of T015, the provider call inside the lock and writing only on `:ok` (`data-model.md subscriptions.cancel_requested_at`, `subscriptions.cancel_effective_at`), discarding a scheduled switch (`data-model.md plan_switches.state` → `discarded`, event `switch_discarded`), enqueueing `cancellation_confirmed` / `cancellation_undone` emails (FR-005, FR-006, FR-018)
- [X] T038 [US2] Apply `customer.subscription.deleted` and `customer.subscription.updated` in `apply_event/1` (`lib/fretmonk/billing.ex`, `lib/fretmonk/billing/workers/apply_event.ex`): set `subscriptions.ended_at`, `subscriptions.ended_reason`, correct drift with a `mismatch` issue (R-09); in `lib/fretmonk/billing/workers/end_paid_periods.ex` record `pro_entitlements.pro_ended_at` and `pro_entitlements.pro_ended_reason` and keep the tier on Pro while sales are closed (R-13)
- [X] T039 [US2] Add to `lib/fretmonk_web/live/subscription_live.ex` the events `open_cancel`, `confirm_cancel`, `close_confirm`, `undo_cancel` with the in-page `#cancel-confirm` panel (last Pro day, nothing more charged, nothing deleted, terms link, one accent button), `#subscription-result` with `role="status"`/`role="alert"`
- [X] T040 [P] [US2] Gettext strings for cancellation and the two emails (PT/EN) in `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`
- [X] T041 [US2] Run T033–T036 (`mix test test/fretmonk/billing test/fretmonk_web/live/subscription_live_test.exs`; `npm --prefix e2e run test:only -- billing-subscription-cancel`, `-- billing-sales-closed`) and fix

**Checkpoint**: US1 + US2 — a subscriber can see and stop the subscription; sales can rely on cancel-in-product.

---

## Phase 5: User Story 3 - A failed renewal gives time to fix it, then ends fairly (Priority: P1)

**Goal**: A failed renewal opens a 7-day grace with retries, notices and emails; fixing it keeps Pro without a gap; not fixing it ends Pro at due + 7 days with the reason shown.

**Independent Test**: Fail a renewal, check notices and Pro; fix on day 3 (one charge, no gap); in a second run leave it for 7 days and check Free with reason, nothing deleted; a late payment after expiry is honored once.

### Tests for User Story 3

- [X] T042 [P] [US3] Grace tests in `test/fretmonk/billing/renewal_grace_test.exs`: open on `invoice.payment_failed` (unique per due instant), `paid_until` = grace end at calendar edges (month end, DST), fixed by retry and by new card, expired at the exact instant, cancel during grace keeps Pro to grace end, late `invoice.paid` honored once and stays `ended`, refund/dispute only set `payments.state`
- [X] T043 [P] [US3] Worker tests in `test/fretmonk/billing/workers/expire_renewal_graces_test.exs` (idempotent sweep, ends with `renewal_failed`, enqueues the cancel and the `renewal_not_fixed` email) and `test/fretmonk/billing/workers/cancel_ended_subscription_test.exs` (retried until `:ok`)
- [X] T044 [P] [US3] LiveView tests in `test/fretmonk_web/live/subscription_live_test.exs` for `#subscription-grace` (`role="alert"`, end date, `#change-card`), the ended reason sentence in `#subscription-ended`, `#switch-unavailable` during grace
- [X] T045 [P] [US3] Browser spec `e2e/tests/billing-subscription-renewal.spec.ts`: failed renewal notice appears live, fix by `/test/billing/renewal-paid`, expiry by `/test/billing/advance` `grace_end`, late payment, email once each

### Implementation for User Story 3

- [X] T046 [US3] Apply `invoice.payment_failed` and the extended `invoice.paid` in `apply_event/1` (`lib/fretmonk/billing.ex`): open/update the grace (`data-model.md renewal_graces.due_at`, `renewal_graces.grace_ends_at`, `renewal_graces.attempts`, `renewal_graces.provider_invoice_ref`), set the subscription `past_due`, extend `paid_until` to the grace end, events `renewal_failed`/`renewal_fixed`, close with `renewal_graces.outcome` and `renewal_graces.closed_at`, late-payment rule of FR-011; payment `plan` and short form from `payments.plan`, `payments.card_brand`, `payments.card_last4`
- [X] T047 [US3] Create `lib/fretmonk/billing/workers/expire_renewal_graces.ex` (cron every minute; re-add its `{"* * * * *", Fretmonk.Billing.Workers.ExpireRenewalGraces}` entry to the Oban crontab in `config/config.exs`, left out by phase 3 because Oban refuses to boot with a missing module; ends the subscription with `subscriptions.ended_reason` = `renewal_failed`, records `pro_entitlements.pro_ended_reason`, event `renewal_not_fixed`, enqueues the cancel) and `lib/fretmonk/billing/workers/cancel_ended_subscription.ex` (until `:ok`, max_attempts 20)
- [X] T048 [US3] Extend `cancel/1` in `lib/fretmonk/billing.ex` for a `past_due` subscription: `cancel_effective_at` = `renewal_graces.grace_ends_at`, stop retries at the company, grace outcome `cancelled` (FR-008)
- [X] T049 [US3] Render in `lib/fretmonk_web/live/subscription_live.ex` the `#subscription-grace` notice, the `renewal_failed` ended sentence and the "Pro until DATE — does not renew" state for a late payment; wire the `/test/billing/renewal-failed`, `/renewal-paid` and `/advance` actions of `lib/fretmonk_web/controllers/test_support_controller.ex`
- [X] T050 [P] [US3] Gettext strings for grace notices, ended reasons and the `renewal_failed`/`renewal_not_fixed` emails (PT/EN) in the three catalog files under `priv/gettext/`
- [X] T051 [US3] Run T042–T045 (`mix test test/fretmonk/billing/renewal_grace_test.exs test/fretmonk/billing/workers`; `npm --prefix e2e run test:only -- billing-subscription-renewal`) and fix

**Checkpoint**: US1–US3 — P1 scope complete.

---

## Phase 6: User Story 4 - Switch between monthly and yearly and see what I will pay (Priority: P2)

**Goal**: A card subscriber schedules a switch at the next renewal with the amount, currency and date shown first, and can undo it.

**Independent Test**: As a monthly subscriber, see the summary, confirm, check nothing is charged now and the next renewal is yearly; undo; price change before confirming re-shows the summary.

### Tests for User Story 4

- [X] T052 [P] [US4] Context tests in `test/fretmonk/billing/subscription_management_test.exs` for `switch_summary/1` (not allowed for Pix, cancelled, grace), `confirm_switch/2` (`{:price_changed, summary}`, `:already`, unique scheduled index), `undo_switch/1`, and `invoice.paid` at `effective_at` applying the switch (subscription `plan`/`amount` updated, state `applied`)
- [X] T053 [P] [US4] LiveView tests in `test/fretmonk_web/live/subscription_live_test.exs` for `#switch-plan`, `#switch-confirm`, `#confirm-switch`, `#keep-plan`, `#subscription-switch-scheduled`, `#undo-switch`, `#switch-unavailable`
- [X] T054 [P] [US4] Browser spec `e2e/tests/billing-subscription-switch.spec.ts`: monthly→yearly and back, undo, price change before confirm, unavailable cases (during a grace, while cancelled; never by closing sales — any sales-closed case goes to `e2e/tests/billing-sales-closed.spec.ts`), emails once

### Implementation for User Story 4

- [X] T055 [US4] Implement `switch_summary/1`, `confirm_switch/2` and `undo_switch/1` in `lib/fretmonk/billing.ex` (`data-model.md plan_switches.to_plan`, `plan_switches.amount`, `plan_switches.currency`, `plan_switches.effective_at`, `plan_switches.state`, `subscriptions.provider_schedule_ref`; amount captured at confirmation, FR-026; events `switch_scheduled`/`switch_undone` with emails) and the switch application inside the `invoice.paid` path
- [X] T056 [US4] Add to `lib/fretmonk_web/live/subscription_live.ex` the events `open_switch`, `confirm_switch` (param `amount`), `undo_switch` and the panels of `contracts/http-routes.md` (new plan, full amount + currency, "nothing charged today", charge date)
- [X] T057 [P] [US4] Gettext strings for the switch and its emails (PT/EN) in the three catalog files under `priv/gettext/`
- [X] T058 [US4] Run T052–T054 (`npm --prefix e2e run test:only -- billing-subscription-switch` and the ExUnit files) and fix

**Checkpoint**: US4 independently working.

---

## Phase 7: User Story 5 - Change the card without contacting anyone (Priority: P2)

**Goal**: The owner changes the card on the company's page; the result is applied from the company's confirmation even if the owner never returns; no card data reaches the product.

**Independent Test**: Change the card and check the short form, the next renewal's card, a grace retry after the change, abandon/refusal changing nothing, and no card data anywhere.

### Tests for User Story 5

- [X] T059 [P] [US5] Context tests in `test/fretmonk/billing/subscription_management_test.exs` for `start_card_change/2` (not allowed for Pix/ended) and the `checkout.session.completed` (`mode=setup`) path: short form stored (`data-model.md subscriptions.card_brand`, `subscriptions.card_last4`), event `card_changed` once with email, retry of the open invoice when `past_due`, `.expired` → `card_change_failed` without email; extend `test/fretmonk/billing/privacy_test.exs` that no card data beyond the short form is stored or logged (SC-009)
- [X] T060 [P] [US5] LiveView tests for `#change-card` and the `:card_return` result (`session_id`, `canceled=1`, "being confirmed" then "changed" without reload) in `test/fretmonk_web/live/subscription_live_test.exs`
- [X] T061 [P] [US5] Browser spec `e2e/tests/billing-subscription-card.spec.ts`: accepted, refused, abandoned, owner never returns (via `/test/billing/card-change`), change during grace

### Implementation for User Story 5

- [X] T062 [US5] Implement `start_card_change/2` and the setup-session event application (`attach_card/2`, `retry_open_invoice/1` during a grace, events `card_changed`/`card_change_failed`) in `lib/fretmonk/billing.ex`; never accept card data from params or query
- [X] T063 [US5] Add setup mode to the simulated checkout page in `lib/fretmonk_web/controllers/simulated_payments_controller.ex` and its templates in `lib/fretmonk_web/controllers/simulated_payments_html/`; wire `/test/billing/card-change` in `lib/fretmonk_web/controllers/test_support_controller.ex`
- [X] T064 [US5] Add `change_card` and the `:card_return` handling to `lib/fretmonk_web/live/subscription_live.ex` (redirect to the company page; result from PubSub, no reload)
- [X] T065 [P] [US5] Gettext strings for the card change and the `card_changed` email (PT/EN) in the three catalog files under `priv/gettext/`
- [X] T066 [US5] Run T059–T061 (`npm --prefix e2e run test:only -- billing-subscription-card`, `mix test test/fretmonk/billing/privacy_test.exs`) and fix

**Checkpoint**: US5 independently working.

---

## Phase 8: User Story 6 - Deleting the account or exporting data covers the subscription (Priority: P2)

**Goal**: Deletion states the consequences, cancels at the company at once without depending on it, and the export carries subscription and payments without card data.

**Independent Test**: Delete an account with an active subscription (notice shown, company cancelled, no later charge), with the company down (retried), and export a subscriber and a never-paid account.

### Tests for User Story 6

- [X] T067 [P] [US6] Tests in `test/fretmonk/accounts_test.exs` and `test/fretmonk/billing/subscription_management_test.exs` for `end_for_deleted_account!/1` (subscription `ended` with reason `account_deleted`, switch `discarded`, grace `deleted`, job inserted in the same transaction, no email) and `delete_notice/1`
- [X] T068 [P] [US6] Worker test `test/fretmonk/billing/workers/cancel_deleted_subscription_test.exs` (retried until `:ok`, `cancel_pending` issue once after the first failure, late charge recorded as `unknown_account`)
- [X] T069 [P] [US6] Tests in `test/fretmonk/data_export_test.exs` (`export/1` content, no card brand/last four/references, empty for never paid, format version) and `test/fretmonk_web/live/account_delete_live_test.exs` (`#delete-subscription-notice` present/absent)
- [X] T070 [P] [US6] Browser spec `e2e/tests/billing-subscription-account.spec.ts`: deletion notice, deletion with provider down, export download content

### Implementation for User Story 6

- [X] T071 [US6] Implement `delete_notice/1`, `export/1` and `end_for_deleted_account!/1` in `lib/fretmonk/billing.ex` (export never includes `subscriptions.card_brand`, `subscriptions.card_last4`, `payments.card_brand`, `payments.card_last4` or company references; FR-021, FR-016)
- [X] T072 [US6] Call `Billing.end_for_deleted_account!/1` inside the deletion transaction of `delete_own_account/1` in `lib/fretmonk/accounts.ex`; create `lib/fretmonk/billing/workers/cancel_deleted_subscription.ex` (until `:ok`, max_attempts 50, `cancel_pending` issue of `data-model.md payment_issues`)
- [X] T073 [US6] Add the `"billing"` section and bump the format version in `lib/fretmonk/data_export.ex`
- [X] T074 [US6] Add `#delete-subscription-notice` (subscription ends, nothing more charged, no refund in the product, terms link) to `lib/fretmonk_web/live/account_delete_live.ex`
- [X] T075 [P] [US6] Gettext strings for the deletion notice (PT/EN) in the three catalog files under `priv/gettext/`
- [X] T076 [US6] Run T067–T070 and fix

**Checkpoint**: US6 independently working.

---

## Phase 9: User Story 7 - When the payment company is down, nothing breaks (Priority: P2)

**Goal**: The screen renders at once, marks data "last known", reports unconfirmed actions as not done, and practice and tier stay untouched.

**Independent Test**: Make the company unavailable (with a delay above the wait), open the screen, try each action, check tier, messages and a practice session.

### Tests for User Story 7

- [X] T077 [P] [US7] Tests in `test/fretmonk/billing/subscription_management_test.exs` for `refresh/1` (`{:ok, view}`, drift correction with a `mismatch` issue, `{:error, :provider_unavailable}` on timeout within `provider_wait_ms`) and `ReconcileSubscription` after an unconfirmed action
- [X] T078 [P] [US7] LiveView tests in `test/fretmonk_web/live/subscription_live_test.exs` for the async refresh, `#subscription-last-known` (`role="status"`), not-done results with consequence in `#subscription-result` (`role="alert"`)
- [X] T079 [P] [US7] Browser spec `e2e/tests/billing-subscription-provider-down.spec.ts`: provider down with `delay_ms`, last known, each action not done, tier kept, a practice session runs uninterrupted (US7-3)

### Implementation for User Story 7

- [X] T080 [US7] Implement `refresh/1` in `lib/fretmonk/billing.ex` (read the company through `Provider.call/2`, correct drift, enqueue `ReconcileSubscription` on failure)
- [X] T081 [US7] Add `start_async(:refresh, …)` on connected mount, `last_known` handling and the not-done messages per action to `lib/fretmonk_web/live/subscription_live.ex`; wire `/test/billing/state-mismatch` and the provider-down `delay_ms` in `lib/fretmonk_web/controllers/test_support_controller.ex`
- [X] T082 [P] [US7] Gettext strings for "last known" and the not-done consequences (PT/EN) in the three catalog files under `priv/gettext/`
- [X] T083 [US7] Run T077–T079 (`npm --prefix e2e run test:only -- billing-subscription-provider-down`) and fix

**Checkpoint**: All user stories independently functional.

---

## Phase 10: Polish & Cross-Cutting Concerns

- [X] T084 [P] Browser spec `e2e/tests/billing-subscription-layout.spec.ts`: 320–1920 widths, 44-point targets, axe a11y on the screen, receipt and each panel
- [X] T085 [P] Confirm `e2e/groups.json` needs no change and run `npm --prefix e2e run check:groups -- --union` (all `billing-subscription-*` specs in the `billing` group, no group over 400 tests)
- [X] T086 [P] Re-run existing 070 billing specs affected by the menu and Pro-page changes: `npm --prefix e2e run test:only -- billing-current-plan`, `-- billing-sales-closed`, `-- billing-plans-page`
- [X] T087 Check that every command of `quickstart.md` names an existing spec, test file or route (no manual walkthrough; that is a person's step below) and fix gaps
- [X] T088 Run `mix precommit`, then `scripts/check.sh fast` (final gate; never the full browser suite) and fix everything pending

### Pre-merge manual verification

Not automatable in a headless run (plan Constitution VII, VIII); record the outcome in the pull request:

- Against Stripe test mode: schedule switch (nothing charged today), setup-mode card change, the documented retry schedule (three retries, last within the final 24 hours), webhook event types of `docs/operations/production-config.md`
- Compare `/account/subscription`, the receipt, `/account/delete` with `#delete-subscription-notice`, the `/account/pro` current view and the account menu with `#account-menu-subscription` at 1440 and 320 points with their compositions in `docs/system-design/06-screens.md` section 8 and registry rows of section 2
- Walk through `quickstart.md` against `mix phx.server`

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → **Foundational (2)** → user stories → **Polish (10)**.
- T004 needs T001; T005–T010 need T004; T011 before T012/T013; T014 before T015's event use; T015 before every story's owner actions.

### User Story Dependencies

- **US1** (P1): after Foundational; no story dependency — the MVP.
- **US2** (P1): after Foundational; UI builds on US1's `SubscriptionLive` (T027).
- **US3** (P1): after Foundational; UI builds on US1; T048 extends US2's `cancel/1` (T037).
- **US4** (P2): after US1; `cancel/1` of US2 discards its switch (T037 already handles the state).
- **US5** (P2): after US1; its grace retry path uses US3's grace (T046) — test that branch after US3.
- **US6** (P2): after Foundational; deletion of a grace uses US3's grace outcomes, independent otherwise.
- **US7** (P2): after US1; applies to the actions of US2, US4 and US5.
- `lib/fretmonk/billing.ex` and `lib/fretmonk_web/live/subscription_live.ex` are shared files: their tasks run in sequence, not in parallel.

### Within Each Story

Tests first (they fail), then context functions, then workers, then LiveView, then Gettext, then the run-and-fix task.

---

## Parallel Examples

```text
Foundational: T005, T006, T007, T008, T009, T010 (six different files) ; then T012 and T013 together.
US1 tests:    T021, T022, T023, T024 together.
US1 UI side:  T029 (menu, Pro page), T030 (Gettext), T031 (docs + audit list) together, after T027/T028.
US3 tests:    T042, T043, T044, T045 together.
US6 tests:    T067, T068, T069, T070 together.
Polish:       T084, T085, T086 together.
```

---

## Implementation Strategy

### MVP First (User Story 1)

1. Phase 1 and Phase 2, then Phase 3 (US1): a read-only Subscription screen and receipts, with the access rule.
2. Validate with T032, demo.

### Incremental Delivery

1. US2 (cancel) is the sales-gate item (`:cancel_in_product` true): ship with US1.
2. US3 (grace) completes the P1 set.
3. US4, US5, US6, US7 in any order (US7 last is cheapest, since it wraps the actions).
4. Each story ends with its own run-and-fix task; Polish runs the final gate.

---

## Notes

- Sales stay closed: this feature does not open them; `Sales.openable?/0` gains the seller-name condition (T010).
- No new Hex or npm dependency; no real company credentials in the pipeline (simulated provider).
- Commit after each task or logical group; stop at any checkpoint to validate the story.

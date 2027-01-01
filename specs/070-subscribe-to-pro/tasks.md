---

description: "Task list for 070-subscribe-to-pro"
---

# Tasks: Subscribe to Pro

**Input**: Design documents from `/specs/070-subscribe-to-pro/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-14), data-model.md, contracts/ (`http-routes.md`,
`webhook.md`, `billing-api.md`), quickstart.md

**Tests**: Included. The plan's Technical Context and quickstart require ExUnit, Oban.Testing, Swoosh and
Playwright checks, and the feature moves money (SC-003, SC-004), so each story carries its tests.

**Organization**: grouped by user story. The five P1/P2 stories are all independently testable; story phases
follow dependency order (US1 → US4 → US2 → US3 → US5 → US6 → US7) because US2 and US3 need the verified,
once-only apply path of US4. US4 is testable alone through `Billing.apply_event/1` and the webhook route.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: US1 … US7 from spec.md (story phases only)
- Constrained fields are cited as `data-model.md` `Entity.field`; the constraint is not restated unless a
  task narrows it.

## Path Conventions

Phoenix monolith (plan.md "Project Structure"): `lib/fretmonk/billing.ex` and `lib/fretmonk/billing/`, web in
`lib/fretmonk_web/`, ExUnit in `test/fretmonk/` and `test/fretmonk_web/`, browser specs in `e2e/tests/`,
migration in `priv/repo/migrations/`, Gettext in `priv/gettext/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: configuration and test-group scaffolding; no behaviour yet.

- [X] T001 Add billing configuration: in `config/config.exs` set `Fretmonk.Entitlements` `prices` (USD 500/3900, BRL `nil`/`nil`), `:cancel_in_product` `false`, `Fretmonk.Billing` `pix_code_ttl_s: 1800`, Oban queues `billing` and `billing_email`, and cron entries for `EndPaidPeriods` and `ExpirePixCodes` (`* * * * *`) and `DispatchPixReminders` (`0 * * * *`) per billing-api.md § Workers; in `config/dev.exs`, `config/test.exs` and `config/e2e.exs` set BRL placeholders 1990/14900, `:cancel_in_product` `true`, `:simulated_payments` `true` and provider `Fretmonk.Billing.SimulatedProvider`; in `config/runtime.exs` read `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, optional `STRIPE_API_BASE` and set provider `Fretmonk.Billing.Stripe` for prod (R-01, R-04)
- [X] T002 [P] Document `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, optional `STRIPE_API_BASE` and the webhook URL `/webhooks/payments/stripe` (events listed in webhook.md § 2) in `docs/operations/production-config.md`
- [X] T003 [P] Add the `billing` Playwright project (testMatch `/\/billing-.*\.spec\.ts$/`, desktop) in `e2e/playwright.config.ts`, exclude that pattern from the `shell` catch-all if it has one, and add `{ "name": "billing", "projects": ["billing"] }` to `e2e/groups.json`; confirm with `npm --prefix e2e run check:groups -- --union` (R-13)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: schema, values, provider boundary, sales gate and period arithmetic every story needs.

**⚠️ CRITICAL**: no user story work starts until this phase is complete.

- [X] T004 Generate the migration with `mix ecto.gen.migration create_billing` in `priv/repo/migrations/` creating the seven tables exactly as data-model.md §§ 1–7: `sales_state` (check `id = 1`, row inserted closed; see `data-model.md` `sales_state.id`, `sales_state.open`), `purchases` (`data-model.md` `purchases.method`, `purchases.currency`, `purchases.amount`, `purchases.age_confirmed_at`, `purchases.provider_payment_ref`, `purchases.provider_session_ref`, `purchases.provider_subscription_ref`, index `(user_id, state)`), `subscriptions` (`data-model.md` `subscriptions.user_id`, `subscriptions.purchase_id`, partial unique index on active/past_due per user), `payments` (`data-model.md` `payments.provider_ref` unique with `provider`, `payments.user_id`, `payments.purchase_id`, `payments.subscription_id`, `payments.paid_at`), `pro_entitlements` (`data-model.md` `pro_entitlements.paid_until`, `pro_entitlements.reminder_off_token_hash`), `payment_events` (`data-model.md` `payment_events.event_id` unique with `provider`), `payment_issues` (`data-model.md` `payment_issues.kind`); run `mix ecto.migrate`
- [X] T005 [P] Create `lib/fretmonk/billing/sales_state.ex` schema for `data-model.md` `sales_state.open`, `sales_state.changed_at`, `sales_state.changed_by`
- [X] T006 [P] Create `lib/fretmonk/billing/purchase.ex` schema and changeset: enums and transitions per data-model.md § 2 (`data-model.md` `purchases.plan`, `purchases.method`, `purchases.currency`, `purchases.state`), `data-model.md` `purchases.user_id` set programmatically and never cast, `data-model.md` `purchases.pix_reminder_opt_in` cast and forced `false` for card, Pix-only-with-BRL validation (`data-model.md` `purchases.method`), `data-model.md` `purchases.amount` > 0, `data-model.md` `purchases.provider_session_ref` (card Checkout Session id) and `purchases.provider_subscription_ref` (set by `checkout.session.completed`) set programmatically, never cast, clearing `pix_code`/`pix_qr_url` on terminal states (R-14; `data-model.md` `purchases.pix_code`, `purchases.pix_qr_url`)
- [X] T007 [P] Create `lib/fretmonk/billing/subscription.ex` schema (`data-model.md` `subscriptions.user_id` and `subscriptions.purchase_id` set programmatically, never cast, `data-model.md` `subscriptions.state`, `subscriptions.provider_subscription_ref`, `subscriptions.current_period_end`, `subscriptions.amount`, `subscriptions.currency`)
- [X] T008 [P] Create `lib/fretmonk/billing/payment.ex` schema (`data-model.md` `payments.user_id`, `payments.purchase_id` (renewals point at the subscription's purchase), `payments.subscription_id` (nullable, card only), all set programmatically and never cast, `data-model.md` `payments.paid_at` from the company's time, `data-model.md` `payments.method`, `payments.amount`, `payments.currency`, `payments.covers_from`, `payments.covers_until`, `payments.confirmation_email_sent_at`; unique constraint name on `(provider, provider_ref)` surfaced as a changeset error)
- [X] T009 [P] Create `lib/fretmonk/billing/pro_entitlement.ex` schema (`data-model.md` `pro_entitlements.user_id`, `pro_entitlements.source`, `pro_entitlements.pix_reminder_for`, `pro_entitlements.pix_reminders_on_at`, `pro_entitlements.pix_reminders_off_at`)
- [X] T010 [P] Create `lib/fretmonk/billing/payment_event.ex` (`data-model.md` `payment_events.type`, `payment_events.processed_at`) and `lib/fretmonk/billing/payment_issue.ex` (`data-model.md` `payment_issues.user_id`, `payment_issues.kind`, `payment_issues.provider_ref`, `payment_issues.amount`, `payment_issues.currency`) schemas
- [X] T011 [P] Write `test/fretmonk/billing/period_test.exs` then implement `lib/fretmonk/billing/period.ex` `add/2` (`:monthly | :yearly`, same instant of day, day clamped: 31 Jan → 28/29 Feb, 29 Feb + 1 year → 28 Feb) per billing-api.md § Period (R-06)
- [X] T012 Extend `lib/fretmonk/entitlements.ex` with `prices/0`, `price/2`, `prices_set?/0`, `minimum_purchase_age/0` (18) and `comparison/0` per billing-api.md § Entitlements (R-04); extend `test/fretmonk/entitlements_test.exs` (unset BRL → `:unset`, `prices_set?/0` false, comparison equals `for_tier/1` and `locked_tools(:free)`)
- [X] T013 Create `lib/fretmonk/billing/provider.ex` behaviour with the five callbacks of webhook.md § 4 (`start_card_checkout/2`, `start_pix/2`, `void/1`, `cancel_subscription/1`, `webhook_secret/0`)
- [X] T014 [P] Create `lib/fretmonk/billing/simulated_provider.ex` and `lib/fretmonk/billing/simulated_provider/store.ex`, compiled only when `:simulated_payments` is true (same pattern as `lib/fretmonk/accounts/simulated_google.ex` and its store): fake session/PaymentIntent refs, Pix code and QR URL, `void/1` and `cancel_subscription/1` recorded in the store, a "down" switch answering `{:error, :provider_unavailable}`, webhook secret for tests; register the store in `lib/fretmonk/application.ex` under the same condition (R-01)
- [X] T015 [P] Create `lib/fretmonk/billing/stripe.ex` Req adapter implementing `Provider`: Checkout Session (mode `subscription`, `price_data`, `client_reference_id`, `metadata.purchase_id`, `customer_email`, success/cancel URLs `/account/pro/return?purchase=<id>`, `trial_end` + `add_invoice_items` when `defer_until` is set per R-06), Pix PaymentIntent (`pix`, `expires_after_seconds`, `metadata.purchase_id`, `next_action.pix_display_qr_code`), `void/1` (cancel PaymentIntent / expire session), `cancel_subscription/1` (immediate cancel), 10 s timeout and no retry, `{:error, :not_configured}` without `STRIPE_SECRET_KEY`; test with `Req.Test` stubs in `test/fretmonk/billing/stripe_test.exs` (R-02)
- [X] T016 Create `lib/fretmonk/billing/sales.ex` (`open?/0` = stored `data-model.md` `sales_state.open` and `openable?/0`, `openable?/0` = `Entitlements.prices_set?/0` and `:cancel_in_product`, `put/2`) per billing-api.md § Sales; write `test/fretmonk/billing/sales_test.exs` (closed after migration, cannot open with a BRL price unset or `:cancel_in_product` false) (R-03)
- [X] T017 Create `lib/fretmonk_web/plugs/require_sales_open.ex` raising `FretmonkWeb.SalesClosedError` (`Plug.Exception`, status 404, rendered by the existing `ErrorHTML` 404 page, same body as an unknown address) and add a `:sales_open` router pipeline in `lib/fretmonk_web/router.ex` that runs before authentication (R-12); unit-test in `test/fretmonk_web/plugs/require_sales_open_test.exs`
- [X] T018 [P] Add `money/2` (minor units + currency → "US$39" / "R$ 19,90", locale-aware, the one formatter for prices) to `lib/fretmonk_web/format.ex` with cases in `test/fretmonk_web/format_test.exs`
- [X] T019 Create the `lib/fretmonk/billing.ex` context skeleton with `Phoenix.PubSub` topic helper `"billing:user:<id>"`, `get_purchase/2` (owner check via `scope`, Principle II), `list_issues/1` and a private `record_issue/1`, and the `Fretmonk.Billing.Email` module shell in `lib/fretmonk/billing/email.ex`; add `test/fretmonk/billing_test.exs` with owner-check cases (another account's purchase → `nil`)

**Checkpoint**: migration applied, schemas compile, sales closed by default, simulated provider available.

---

## Phase 3: User Story 1 - Compare Free and Pro and see the full price (Priority: P1) 🎯 MVP

**Goal**: a signed-in account (sales open) sees the Free/Pro comparison, the two offers, the Brazil and method
choices and the honest summary, in PT and EN, with the age box gating "Continue to payment".

**Independent Test**: open sales through the test route, sign in on Free, open `/account/pro` in both
languages; check comparison, summaries in USD, BRL card and BRL Pix, and the disabled button without the age box.

### Tests for User Story 1

- [X] T020 [P] [US1] Write `summary/3` cases in `test/fretmonk/billing_test.exs`: yearly USD shows 3900 and next charge one year out (US1-3); Pix shows `renews?: false` and `ends_at`; card inside the last 7 days of a Pix period shows both `starts_at` and `next_charge_at` (FR-019); unset price → `:price_unset`
- [X] T021 [P] [US1] Write `test/fretmonk_web/live/pro_live_test.exs` for the `:offers` view: `#pro-comparison` lists every number from `Entitlements.comparison/0`, the free-forever line, `#plan-choice`, `#brazil-choice` preselected for `pt-BR`, `#method-choice` only with Brazil, `#pro-summary` values, `#age-confirmed` unticked keeps `#continue-to-payment` disabled with the reason shown, choice kept in the URL after `push_patch`, terms and privacy links present (FR-028); with Pix chosen, `#pix-reminder-opt-in` is present, unticked, optional (continue stays usable without it) and its label states that Pix does not renew and the email comes 7 days before Pro ends (FR-019), and it is absent for card

### Implementation for User Story 1

- [X] T022 [US1] Implement `Billing.summary/3` and `Billing.plan_view/2` (`:offers` branch only for now) in `lib/fretmonk/billing.ex` per billing-api.md; the amount comes from `Entitlements.price/2` and `data-model.md` `purchases.amount` is copied from it, never recomputed
- [X] T023 [US1] Create `lib/fretmonk_web/live/pro_live.ex` (`:index`), template beginning with `<Layouts.app flash={@flash} current_scope={@current_scope}>`: comparison cards, segmented plan choice, Brazil checkbox, method choice, summary card with the single accent button `#continue-to-payment`, age box `#age-confirmed` (`data-model.md` `purchases.age_confirmed_at` is recorded only when the purchase starts, T038), terms/privacy notice, the optional unticked `#pix-reminder-opt-in` box shown only for Pix (label: email 7 days before Pro ends, nothing renews by itself; FR-019, constitution IV opt-in), `role="status"` region; `"choose"` event with `push_patch` validated against fixed values (R-11, R-08)
- [X] T024 [US1] Add `live "/account/pro", ProLive, :index` to the `:frame` live_session with `require_authenticated` inside the `:sales_open` pipeline in `lib/fretmonk_web/router.ex`, and an `on_mount` sales check in `ProLive` for live navigation (http-routes.md § 1, R-12)
- [X] T025 [P] [US1] Add Gettext msgids for the page (comparison, offers, summary, age box, optional Pix reminder box, terms notice, errors) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` with plurals and interpolation (FR-023); run `mix gettext.extract --merge` and keep `catalog_parity_test.exs` green
- [X] T026 [P] [US1] Add `e2e/tests/billing-plans-page.spec.ts` (comparison, summaries for USD/BRL/Pix, age gating, PT and EN, choice kept in URL) using the sales test route from T063

**Checkpoint**: plans page readable end to end; nothing can be bought yet.

---

## Phase 4: User Story 4 - A confirmation is trusted only when true and counted once (Priority: P1)

**Goal**: verified, de-duplicated, order-independent application of payment confirmations.

**Independent Test**: post signed and forged events to `/webhooks/payments/stripe`, run `ApplyEvent`
jobs; check tier, `payments`, `payment_events`, `payment_issues` and emails.

### Tests for User Story 4

- [X] T027 [P] [US4] Write `test/fretmonk/billing/signature_test.exs` for the verification steps of webhook.md § 1: valid, missing `t`, non-integer `t`, skew over 300 s, wrong HMAC, several `v1`, constant-time compare
- [X] T028 [P] [US4] Write `test/fretmonk_web/controllers/payment_webhook_controller_test.exs`: bad signature → `400` empty body plus one `forged` issue (`data-model.md` `payment_issues.kind`) and no payload stored; valid → `200 {}` and one job; same event twice → one `payment_events` row (`data-model.md` `payment_events.event_id`) and one job; no secret configured → `404`; works with sales closed (SC-004, FR-015)
- [X] T029 [P] [US4] Write apply-rule cases in `test/fretmonk/billing/apply_event_test.exs` covering every row of webhook.md § 3: unknown/deleted account → `unknown_account` issue; amount or currency mismatch → `mismatch` issue; same `(provider, provider_ref)` twice (`data-model.md` `payments.provider_ref`) → one payment; 100 concurrent and shuffled deliveries of the same payments → one grant, one payment, one email job each (SC-003); renewal before first payment → same final `data-model.md` `pro_entitlements.paid_until` in both orders (US4-4); Pix paid after `expired` and after `voided` (`duplicate_paid`) (US4-5); a second card purchase paid while a subscription is `active` → no second subscription row, `duplicate_paid`, one `CancelDuplicateSubscription` job, the job never retries on the partial unique index (US5-3); a paid purchase voids the account's other `awaiting_payment` purchases of both methods; applied with sales closed (US4-6); refund/dispute → issue only, tier and `paid_until` unchanged; renewal checked against the subscription amount, not the current price (FR-004)

### Implementation for User Story 4

- [X] T030 [US4] Create `lib/fretmonk_web/plugs/raw_body.ex` (raw-body reader for the webhook path only, no logging; `Plug.Parsers` `body_reader` wiring in `lib/fretmonk_web/endpoint.ex`) and `lib/fretmonk/billing/signature.ex` implementing webhook.md § 1 with `Plug.Crypto.secure_compare/2` (R-05, R-14)
- [X] T031 [US4] Create `lib/fretmonk_web/controllers/payment_webhook_controller.ex` and route `post "/webhooks/payments/stripe"` (no session, no CSRF, never reads sales state) in `lib/fretmonk_web/router.ex`: verify, reduce to the fields of webhook.md § 2 only, insert `payment_events`, enqueue `ApplyEvent` unique on `event_id`, answer per http-routes.md § 4
- [X] T032 [US4] Implement `Billing.apply_event/1` in `lib/fretmonk/billing.ex` in one transaction per webhook.md § 3: lock the `pro_entitlements` row `FOR UPDATE` (insert if missing), validate purchase/subscription, insert payment with `covers_from`/`covers_until` (card `max` of period ends; Pix `max(paid_at, paid_until)` + `Period.add/2`, R-06), check `data-model.md` `payments.amount` and `payments.currency` against the purchase or, for a renewal, `subscriptions.amount` and `subscriptions.currency`, set `users.tier` to `:pro` (write owned by `Billing`, R-07), on a Pix payment set `data-model.md` `pro_entitlements.pix_reminders_on_at` (clearing `pix_reminders_off_at`) when the purchase's `pix_reminder_opt_in` is true and clear it otherwise, purchase `paid`, subscription `active`, for a first card invoice when the account already has an `active` or `past_due` subscription insert no subscription row, cover `max(paid_at, paid_until)` + one period, record `duplicate_paid` and enqueue `CancelDuplicateSubscription` (webhook.md § 3), after any applied payment enqueue `VoidPurchase` for every other `awaiting_payment` purchase of the account whatever its method, record issues (`forged`, `unknown_account`, `mismatch`, `duplicate_paid`, `refund`, `chargeback`), broadcast `{:purchase_updated, id}` and `{:tier_changed, :pro}` after commit, set `data-model.md` `payment_events.processed_at`
- [X] T033 [US4] Create `lib/fretmonk/billing/workers/apply_event.ex` (queue `billing`, unique on `event_id`, args = reduced event map, retried by Oban) and `lib/fretmonk/billing/workers/void_purchase.ex` (queue `billing`, unique on `purchase_id`, retried company `void/1` after commit for a purchase of either method; R-09) and `lib/fretmonk/billing/workers/cancel_duplicate_subscription.ex` (queue `billing`, unique on the subscription ref, retried `provider.cancel_subscription/1` after commit; webhook.md § 3, US5-3)
- [X] T034 [P] [US4] Create `lib/mix/tasks/billing.issues.ex` (`--since YYYY-MM-DD`, `--kind`; prints kind, time, account id, provider ref, amount, currency; never card data or email addresses) with `test/mix/tasks/billing_issues_test.exs` (FR-027)

**Checkpoint**: US4 passes alone; money and entitlement stay consistent under repeats and disorder.

---

## Phase 5: User Story 2 - Pay by card and become Pro (Priority: P1)

**Goal**: continue → company's hosted page → back → Pro within a minute, with on-screen and email confirmation;
renewals extend Pro; refusals and abandonment change nothing.

**Independent Test**: with the simulated provider subscribe by card, return, check tier, confirmation, email and
records; repeat with refuse and leave.

### Tests for User Story 2

- [X] T035 [P] [US2] Extend `test/fretmonk/billing_test.exs` with `start_purchase/2` card cases: `:age_not_confirmed`, `:sales_closed`, `:price_unset`, `:already_pro`, `:provider_unavailable` leaves no purchase row (FR-021), success returns `redirect_url` and one `awaiting_payment` purchase with `age_confirmed_at` set, double call starts one purchase, a change of price mid-flow uses the price shown at confirmation (FR-004)
- [X] T036 [P] [US2] Extend `test/fretmonk_web/live/pro_live_test.exs`: `"continue"` redirects externally for card; `:return` view for `awaiting_payment` → `#payment-confirming` without purchase controls, updates on PubSub to `#payment-confirmation` (plan, amount, currency, next charge date); `refused` → `#payment-refused` with offers; `cancelled`/`expired` → offers; another account's purchase id behaves as `:index`
- [X] T037 [P] [US2] Write `test/fretmonk/billing/workers/deliver_payment_confirmation_test.exs` with `Swoosh.TestAssertions` and `Oban.Testing`: one email per payment, language from the account's `locale` with `en` fallback, email failure retried without touching tier (US7-2), uses the account email only (FR-012, FR-028)

### Implementation for User Story 2

- [X] T038 [US2] Implement `Billing.start_purchase/2` (card branch) in `lib/fretmonk/billing.ex`: check sales, age, price, lock entitlement row and refuse `:already_pro` (R-09), insert the purchase in a transaction, call `provider.start_card_checkout/2`, roll the transaction back (no half-made purchase) on `{:error, _}`, return `redirect_url`; void every earlier `awaiting_payment` purchase of the account, card or Pix, after commit through `VoidPurchase` (R-09); `data-model.md` `purchases.user_id` set from scope, not cast; `data-model.md` `purchases.provider` set from the configured provider; `data-model.md` `purchases.starts_at` set to `paid_until` when deferred inside a Pix tail (FR-019)
- [X] T039 [US2] Extend `ProLive` in `lib/fretmonk_web/live/pro_live.ex`: `"continue"` with `phx-disable-with` and an in-flight guard, error notices of http-routes.md § 1, PubSub subscription to `"billing:user:<id>"` when connected, `:return` live_action with view by purchase state; add `live "/account/pro/return", ProLive, :return` in `lib/fretmonk_web/router.ex` (route is inside `:sales_open`; never starts a purchase, FR-026)
- [X] T040 [P] [US2] Create `lib/fretmonk/billing/workers/deliver_payment_confirmation.ex` (queue `billing_email`, unique per `payment_id`, max 20 attempts) and the confirmation message in `lib/fretmonk/billing/email.ex` via `Fretmonk.Reminders.Mailer`, with `Gettext.with_locale`; set `data-model.md` `payments.confirmation_email_sent_at`; enqueue it from `apply_event/1` (R-10)
- [X] T041 [P] [US2] Create the simulator pages: `lib/fretmonk_web/controllers/simulated_payments_controller.ex` and `simulated_payments_html.ex` (+ template) for `GET /__simulated_payments/checkout/:session` and `POST …/decide` (pay / refuse / leave), compiled only with `:simulated_payments`, routes in `lib/fretmonk_web/router.ex` (model on `simulated_google_controller.ex`); "pay" sends a signed event to the webhook
- [X] T042 [P] [US2] Add Gettext msgids for confirming, confirmation, refusal and the confirmation email to the three catalog files in `priv/gettext/`
- [X] T043 [P] [US2] Add `e2e/tests/billing-card.spec.ts`: pay, refuse, leave without paying, return before confirmation (no second purchase offered), renewal extends Pro, new tools appear on next mount; relies on the simulator and test routes T063

**Checkpoint**: card purchase works end to end against the simulator.

---

## Phase 6: User Story 3 - Pay with Pix in Brazil, even with the page closed (Priority: P1)

**Goal**: Pix code and QR shown in the product, valid 30 minutes; payment with the page closed grants Pro; expiry,
reminder and renewal-before-end behave per FR-010, FR-011, FR-019, FR-020.

**Independent Test**: create a code, close the page, send a confirmed payment, reopen: Pro. Repeat with expiry and
with a purchase inside the last 7 days.

### Tests for User Story 3

- [X] T044 [P] [US3] Extend `test/fretmonk/billing_test.exs`: Pix `start_purchase/2` sets `expires_at` = start + 30 min (`data-model.md` `purchases.expires_at`) and stores code/QR only while awaiting (`data-model.md` `purchases.pix_code`, `purchases.pix_qr_url`); `new_pix_code/1` voids every earlier unpaid code so at most one is usable (FR-011); `pix_reminder_opt_in` is stored as given and defaults to `false` (`data-model.md` `purchases.pix_reminder_opt_in`); Pix with `usd` rejected; card inside the last 7 days of a Pix period passes `defer_until = paid_until` and the payment covers `paid_until → paid_until + period` (FR-019); Pix inside the tail starts at the current end (US3-7)
- [X] T045 [P] [US3] Write `test/fretmonk/billing/workers/pix_workers_test.exs`: `ExpirePixCodes` expires overdue codes, clears code/QR and broadcasts; `EndPaidPeriods` moves only expired paid accounts to Free, only while sales are open, never accounts without an entitlement row, keeps subscribers covering now (FR-020, R-07); `DispatchPixReminders` enqueues one reminder per `paid_until` (`data-model.md` `pro_entitlements.pix_reminder_for`), skips accounts without `pix_reminders_on_at` (never opted in), skips `pix_reminders_off_at` and active subscribers; `DeliverPixReminder` email has language, end date, no-renewal text and stop link
- [X] T046 [P] [US3] Write `test/fretmonk_web/controllers/pro_reminder_off_controller_test.exs`: `GET` shows the confirmation button, `POST` sets `pix_reminders_off_at`, unknown token → one neutral page, Pro unchanged, works with sales closed
- [X] T047 [P] [US3] Extend `test/fretmonk_web/live/pro_live_test.exs`: `:pix_pending` shows `#pix-code`, `#pix-copy`, `#pix-qr` (with alt text), amount, period, remaining time, end date; `"new_pix_code"` replaces the code; expiry broadcast shows `#pix-expired` with a new-code button; payment with the page open shows the confirmation without reload (US3-3)

### Implementation for User Story 3

- [X] T048 [US3] Implement the Pix branch of `Billing.start_purchase/2` and `Billing.new_pix_code/1` in `lib/fretmonk/billing.ex` (set `data-model.md` `purchases.expires_at` to start + `pix_code_ttl_s`, `data-model.md` `purchases.starts_at` to the current `paid_until` inside the tail, `data-model.md` `purchases.pix_reminder_opt_in` from the summary box; void every earlier `awaiting_payment` purchase of the account, Pix or card, after commit through `VoidPurchase`, R-09) and the `:pix_pending` branch of `plan_view/2`
- [X] T049 [US3] Create `lib/fretmonk/billing/workers/expire_pix_codes.ex` and `lib/fretmonk/billing/workers/end_paid_periods.ex` (period 60 s, broadcast `{:tier_changed, :free}`; implements `Billing.end_paid_periods/1` writing `users.tier` only while sales are open) per billing-api.md § Workers
- [X] T050 [P] [US3] Create `lib/fretmonk/billing/workers/dispatch_pix_reminders.ex` (hourly; only entitlements with `data-model.md` `pro_entitlements.pix_reminders_on_at` set and `pix_reminders_off_at` null, R-10) and `lib/fretmonk/billing/workers/deliver_pix_reminder.ex` (unique on `user_id` + `paid_until`) and the reminder email in `lib/fretmonk/billing/email.ex`, with a personal stop link whose token is stored as `data-model.md` `pro_entitlements.reminder_off_token_hash` (SHA-256, R-10); add the stop link to the confirmation email of an opted-in Pix payment too (edge case)
- [X] T051 [P] [US3] Create `lib/fretmonk_web/controllers/pro_reminder_off_controller.ex` and `pro_reminder_off_html.ex` with template, implement `Billing.turn_off_pix_reminders/1`, and add `get`/`post "/pro/reminders/off/:token"` outside the sales gate in `lib/fretmonk_web/router.ex` (same composition as `reminder_off_controller.ex`)
- [X] T052 [US3] Add the `.PixCode` colocated hook (copy button, remaining-time countdown formatted only by the existing client Timer formatter `formatClock` imported from `assets/js/practice/timer.ts` (Timer format, `04-patterns.md` § 5.3; Principle VIII rule 3, no inline formatting; the server passes only `expires_at` as a data attribute and renders no remaining time itself), `phx-update="ignore"` on its own DOM) and the Pix view to `lib/fretmonk_web/live/pro_live.ex`; add Gettext msgids (Pix texts, expiry, reminder emails, stop page) to the three catalog files in `priv/gettext/`
- [X] T053 [P] [US3] Add `e2e/tests/billing-pix.spec.ts`: code + QR + copy, pay ten minutes later with the tab closed, code expiry and new code, pay after expiry, reminder stop page, Pix tail purchase (uses `/__test__/billing/paid-until`)

**Checkpoint**: Pix works with the page closed; periods end cleanly under the 068 Free rules.

---

## Phase 7: User Story 5 - A subscriber sees the current plan, not a second purchase (Priority: P2)

**Goal**: active subscribers and Pix accounts with more than 7 days left see their plan, never purchase controls;
a second tab cannot pay again.

**Independent Test**: open the page as a card subscriber, a mid-period Pix buyer, a Free account and an expired Pro.

- [X] T054 [P] [US5] Extend `test/fretmonk_web/live/pro_live_test.exs`: `:current` view for an active subscription (plan, period, price, next charge) and for Pix with more than 7 days left (end date) with no `#continue-to-payment` (SC-010, FR-018); offers again after expiry; offers with `tail_of` inside the last 7 days; Pro-without-purchase account (trial) buys with no gap in `paid_until` (US5-4)
- [X] T055 [P] [US5] Extend `test/fretmonk/billing_test.exs`: two concurrent `start_purchase/2` calls under the entitlement row lock (second → `:already_pro` or voids the first per R-09); starting a card purchase voids an open Pix code and starting a Pix purchase voids an open card session, so at most one purchase is payable; a second payment that still succeeds (card or Pix) is recorded as `duplicate_paid` and never silently charged again: a second card subscription is cancelled at the company (US5-3)
- [X] T056 [US5] Implement the `:current` and tail branches of `Billing.plan_view/2` and the `:current` template in `lib/fretmonk_web/live/pro_live.ex` (plan, price from the subscription row, next charge from `data-model.md` `subscriptions.current_period_end`, end date, no purchase control); handle `{:error, :already_pro}` from `"continue"` by switching to `:current` with the notice
- [X] T057 [P] [US5] Add `e2e/tests/billing-current-plan.spec.ts` (subscriber, Pix mid-period, two tabs, expired) and Gettext msgids for the current-plan texts in `priv/gettext/`

**Checkpoint**: no double purchase path remains.

---

## Phase 8: User Story 6 - Nothing is visible until the team opens sales (Priority: P2)

**Goal**: closed by default, invisible to everyone, refused by every route; opens without a release; visitors return
with their choice.

**Independent Test**: with sales closed, search menu, landing and routes as visitor and member; open sales and reload.

- [X] T058 [P] [US6] Write closed-state tests: `test/fretmonk_web/live/pro_live_test.exs` (`/account/pro` and `/account/pro/return` answer the standard 404, before any sign-in redirect), `test/fretmonk/billing_test.exs` (`start_purchase/2` → `:sales_closed`, no provider call, nothing created, FR-001), and `test/fretmonk_web/honest_free_promise_test.exs` (no price on the landing while closed)
- [X] T059 [P] [US6] Extend `lib/fretmonk_web/components/account_menu.ex` with `#account-menu-pro` ("Fretmonk Pro") linking to `/account/pro`, rendered only when `Billing.Sales.open?/0`; extend its component test in `test/fretmonk_web/components/` (absent when closed, present when open, no other link, banner or price anywhere)
- [X] T060 [US6] Verify the visitor round trip in `test/fretmonk_web/live/pro_live_test.exs`: a visitor is redirected to `/sign-in?return_to=…` carrying `plan`, `brazil`, `method`, and returns with them selected and the age box unticked (FR-028, R-11); fix `lib/fretmonk_web/live/pro_live.ex` or `FretmonkWeb.ReturnTo` handling if the query is dropped
- [X] T061 [P] [US6] Add `e2e/tests/billing-sales-closed.spec.ts` (404 for member and visitor, menu unchanged, opens on reload after `POST /__test__/sales`, confirmations still honored after closing) and keep `npm --prefix e2e run test:only -- account-menu` green

**Checkpoint**: shipping with sales closed is a no-op for every account.

---

## Phase 9: User Story 7 - A payment problem never touches practice (Priority: P2)

**Goal**: company outage, refused card, failed email, tier change or offline never interrupt practice.

**Independent Test**: simulate each failure while a practice session runs; the session and tier are unchanged.

- [X] T062 [P] [US7] Write `test/fretmonk_web/live/pro_live_test.exs` cases for provider down (`#payment-not-started` notice "nothing was charged", no purchase row) and add offline handling in `lib/fretmonk_web/live/pro_live.ex` ("a connection is needed to buy", 04 §3.2); confirm by test that `PracticeLive` does not subscribe to `"billing:user:<id>"` (tier read on next mount only, Principle I, SC-009)
- [X] T063 [US7] Add the test-support actions to `lib/fretmonk_web/controllers/test_support_controller.ex` and their routes in `lib/fretmonk_web/router.ex` (compiled only with `:test_routes`; payments/* also `:simulated_payments`): `POST /__test__/sales`, `payments/confirm` (paid, refused, renewal, `repeat`, `delay_s`), `payments/forged`, `payments/down`, `payments/expire`, `billing/paid-until` per http-routes.md § 6; cover them in `test/fretmonk_web/controllers/test_support_controller_test.exs` (tasks T026, T043, T053, T057, T061 and T064 depend on this task)
- [X] T064 [P] [US7] Add `e2e/tests/billing-failures.spec.ts`: company down, refused card, failed email still Pro, Pro granted during a running practice session without stopping the timer or metronome, offline page message

**Checkpoint**: all seven stories pass independently.

---

## Phase 10: Polish & Cross-Cutting Concerns

- [X] T065 [P] Record the `/account/pro`, `/account/pro/return` and `/pro/reminders/off/:token` composition in `docs/system-design/06-screens.md` (section 8 composition, registry rows) and make `test/fretmonk_web/screen_registry_test.exs` pass; add all three routes to the runtime conformance audit inputs used by `e2e/tests/gallery-conformance-audit.spec.ts` (Principle VIII)
- [X] T066 [P] Add `e2e/tests/billing-layout.spec.ts` (320–1920 points: summary visible beside the confirming button, 44-point targets, keyboard path, `role="status"` announcements, contrast) and run it with `gallery-conformance-audit`
- [X] T067 [P] Audit logging and storage for FR-008/SC-006: add a test in `test/fretmonk/billing/privacy_test.exs` that the webhook path logs no body and no `payment_events` or `payment_issues` row holds payload, card data or an email; that `purchases.pix_code`/`pix_qr_url` are cleared on every terminal state
- [X] T068 Run `mix gettext.extract --merge`, confirm PT/EN parity in `test/fretmonk_web/catalog_parity_test.exs` and `pseudo_locale_test.exs`
- [X] T069 Run quickstart checks: the targeted ExUnit commands and `npm --prefix e2e run test:only -- billing-`, `… billing-layout gallery-conformance-audit`, `… account-menu`, `npm --prefix e2e run check:groups -- --union` (never the full suite)
- [X] T070 Run `mix precommit` and `scripts/check.sh fast`; fix every pending issue

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2** (blocks all stories) → stories.
- **US1** needs only Phase 2. **US4** needs Phase 2 (and T022 only for shared `Billing` file ordering). **US2** needs US4 (apply path) and US1 (page). **US3** needs US4, US1 and the purchase path of US2 (T038). **US5** needs US2/US3. **US6** needs US1; T059 is independent of the rest. **US7** needs US2; T063 is needed by every browser spec, so do it right after US1 if browser specs are run early.
- Within a story: tests, then schemas/services, then workers/controllers, then LiveView/templates, then e2e.
- `lib/fretmonk/billing.ex`, `lib/fretmonk_web/live/pro_live.ex`, `lib/fretmonk_web/router.ex` and the Gettext catalogs are shared files: tasks that touch them are not marked [P] against each other.

### Story completion order

`Setup → Foundational → US1 → US4 → US2 → US3 → US5 → US6 → US7 → Polish`

## Parallel Execution Examples

- **Foundational**: T005–T010 (schemas), T011, T014, T015, T018 run together after T004.
- **US1**: T020, T021, T025, T026 together (different files); then T022 → T023 → T024.
- **US4**: T027, T028, T029 together; T034 parallel to T030–T033.
- **US2**: T035, T036, T037 together; T040, T041, T042, T043 together after T038.
- **US3**: T044–T047 together; T050, T051, T053 together after T048.
- **Polish**: T065, T066, T067 together.

## Implementation Strategy

- **MVP = Setup + Foundational + US1 + US4 + US2** (card purchase through the simulator, behind the closed
  sales gate). It is shippable: while sales stay closed nobody sees anything new (US6 closed-state tests T058
  should land with it).
- Then US3 (Pix), US5, US6 remaining items, US7, Polish.
- Each checkpoint is a targeted `mix test` or `test:only` run; the final gate is `scripts/check.sh fast`.
  The real Stripe test purchase per method and period is listed under "Pre-merge manual verification" below,
  not as a task.

### Pre-merge manual verification

Steps that need a person or the real payment company. They are not checkbox tasks: the operator performs
them before merging this feature's pull request (a merge gate); sessions do not record them as pending.

- Real payment company test purchase (test mode, not the simulator): one card purchase monthly, one card
  purchase yearly, one Pix purchase monthly and one Pix purchase yearly, each reaching Pro through the real
  webhook at `/webhooks/payments/stripe`; record date, method, period, amount, currency and result in the
  pull request description.
- Principle VIII comparison of `/account/pro` (offers, summary for card and Pix, Pix code, current plan),
  `/account/pro/return` (confirming, confirmation, refused) and the Pix reminders stop page
  `/pro/reminders/off/:token`: compare with the composition recorded in `docs/system-design/06-screens.md`
  at 1440 points wide and check at 320 points wide, in both themes; record the result and any deviation
  in `06-screens.md` and in the pull request description before the registry status says "Conformant".

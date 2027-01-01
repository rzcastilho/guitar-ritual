---

description: "Task list for feature 072 — 14-day Pro trial and opening Pro to the public"
---

# Tasks: 14-day Pro trial and opening Pro to the public

**Input**: Design documents from `/specs/072-trial-and-launch/`

**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md) (R-01…R-17),
[data-model.md](./data-model.md), [contracts/launch-action.md](./contracts/launch-action.md),
[contracts/trial-api.md](./contracts/trial-api.md), [contracts/ui-and-routes.md](./contracts/ui-and-routes.md),
[quickstart.md](./quickstart.md)

**Tests**: Included. The plan and quickstart require ExUnit, LiveView and Playwright checks for every story
(idempotency, overlap, exactly-once email, session bound, figures against hand counts), so each story phase
carries its tests, written before the code they cover.

**Organization**: Tasks are grouped by user story (US1…US8 of spec.md) so each story can be implemented and
tested on its own. Every story is built on 070/071's `Fretmonk.Billing` (`lib/fretmonk/billing.ex`) and the
tier values of `Fretmonk.Entitlements`. Phase order follows priority: P1 (US1, US2, US3), P2 (US4, US5, US6,
US8), P3 (US7).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: the user story of spec.md (US1…US8); none in Setup, Foundational and Polish
- Paths are repository-relative. `data-model.md` is cited as `data-model.md Entity.field` for every
  constrained field; the canonical rule lives there and is not repeated here.
- Run `mix precommit` at the end of each phase; e2e runs are **always** `npm --prefix e2e run test:only -- <pattern>`
  (never the full suite, AGENTS.md).
- Every user-visible string is a Gettext key in `priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}`
  (PT and EN, `ngettext` for plurals); money and dates through `FretmonkWeb.Format`; styles only with `--fm-*` tokens.

## Path Conventions

Phoenix monolith: domain in `lib/fretmonk/billing.ex` and `lib/fretmonk/billing/`; tier values in
`lib/fretmonk/entitlements.ex`; team commands in `lib/fretmonk/release.ex` and `lib/mix/tasks/`; web in
`lib/fretmonk_web/`; tests in `test/fretmonk/` and `test/fretmonk_web/`; browser specs
`e2e/tests/billing-trial-*.spec.ts` (matched by the existing `billing` project of `e2e/playwright.config.ts`
and the `billing` group of `e2e/groups.json`) and `e2e/tests/billing-launch.spec.ts` (serial project).

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: The migration, the config values and the operations documentation every story needs.

- [X] T001 Generate the migration with `mix ecto.gen.migration trials_and_launch` and write `priv/repo/migrations/<ts>_trials_and_launch.exs`: alter `sales_state` (`data-model.md sales_state.first_opened_at`), create `trials` (`data-model.md trials.user_id` as primary key with `ON DELETE CASCADE` to `users`, `trials.origin`, `trials.starts_at`, `trials.ends_at`, `trials.state`, `trials.remaining_seconds`, `trials.converted_at`, `trials.announced_at`, `trials.announcement_email_state`, `trials.notice_dismissed_at`, `trials.ending_email_at`, `trials.ending_email_state`, with the three check constraints and the `(state, ends_at)` index of data-model § 2) and create `sales_openings` (`data-model.md sales_openings.kind`, `sales_openings.at`, `sales_openings.run_by`, `sales_openings.terms_published_statement`, `sales_openings.test_purchase_statement`, `sales_openings.trials_granted`, `sales_openings.trials_resumed`, `sales_openings.trials_paused`, `sales_openings.announcements_enqueued`)
- [X] T002 [P] Add the trial values to `config/config.exs`, `config/test.exs` and `config/runtime.exs` (`:trial_days`, `:trial_notice_hours`, `:session_bound_ms`, `:conversion_window_days`, `:email_retry_window_hours` under `config :fretmonk, Fretmonk.Entitlements`, defaults of data-model § 4, environment overrides in `runtime.exs`), the `* * * * *` Oban cron entry for `Fretmonk.Billing.Workers.TrialSweep` next to `EndPaidPeriods` in `config/config.exs` (cron stays off in `config/test.exs`), the `billing_email` queue if 071 did not add one, and `:cancel_in_product` `true` in `config/config.exs`, `config/dev.exs` and `config/e2e.exs` if not already set by 071
- [X] T003 [P] Document in `docs/operations/production-config.md` how the team runs `bin/fretmonk eval 'Fretmonk.Release.open_sales(by: "Name", terms_published: true, test_purchase_passed: true)'`, `close_sales/1` and `sales_status/0`, the refusal items, the order (prices, seller name, terms and privacy published in both languages, a test purchase of each period and payment method, then open), and the environment overrides of the five trial values (R-01, R-16)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Schemas, values, the one tier rule and the trial context skeleton used by every story.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 Run the migration (`mix ecto.migrate`, `MIX_ENV=test mix ecto.migrate`) and confirm `mix ecto.rollback` + migrate works for `priv/repo/migrations/<ts>_trials_and_launch.exs`
- [X] T005 [P] Create the schema `Fretmonk.Billing.Trial` in `lib/fretmonk/billing/trial.ex` (`data-model.md trials.user_id` as `@primary_key {:user_id, :binary_id, autogenerate: false}`, `trials.origin`, `trials.starts_at`, `trials.ends_at`, `trials.state`, `trials.remaining_seconds`, `trials.converted_at`, `trials.announced_at`, `trials.announcement_email_state`, `trials.notice_dismissed_at`, `trials.ending_email_at`, `trials.ending_email_state` as `Ecto.Enum`s; nothing cast from params, `user_id` set on the struct)
- [X] T006 [P] Create the schema `Fretmonk.Billing.SalesOpening` in `lib/fretmonk/billing/sales_opening.ex` (`data-model.md sales_openings.kind`, `sales_openings.at`, `sales_openings.run_by`, `sales_openings.terms_published_statement`, `sales_openings.test_purchase_statement`, `sales_openings.trials_granted`, `sales_openings.trials_resumed`, `sales_openings.trials_paused`, `sales_openings.announcements_enqueued`; read-only for the product) and add `data-model.md sales_state.first_opened_at` to `lib/fretmonk/billing/sales_state.ex`
- [X] T007 [P] Add `trial_days/0`, `trial_notice_hours/0`, `session_bound_ms/0`, `conversion_window_days/0` and `email_retry_window_hours/0` (data-model § 4) to `lib/fretmonk/entitlements.ex` through its existing `setting/2`, and test the defaults and the overrides in `test/fretmonk/entitlements_test.exs`
- [X] T008 [P] Add `Fretmonk.Billing.cancel_in_product?/0` (`Application.get_env(:fretmonk, :cancel_in_product, false) == true`) to `lib/fretmonk/billing.ex` and make `Sales.openable?/0` in `lib/fretmonk/billing/sales.ex` use it, so the capability has one reader (contracts/trial-api.md); update `test/fretmonk/billing/sales_test.exs`
- [X] T009 Write the failing tier-rule matrix in `test/fretmonk/billing/tier_test.exs` (sales closed → Pro; running or converted trial not yet ended → Pro; paid period or 071 grace covering now → Pro; the latest of trial end, paid end and grace end wins, no gap at equal instants; otherwise Free; `apply!/2` writes only on change and broadcasts `{:tier_changed, tier}` after commit) per data-model § 5 and R-05
- [X] T010 Implement `Fretmonk.Billing.Tier` in `lib/fretmonk/billing/tier.ex` (`desired/2`, `apply!/2` locking the user `FOR UPDATE`, broadcasting on 070's per-user topic) so T009 passes
- [X] T011 Make `Billing.end_period/2` in `lib/fretmonk/billing.ex` (070/071) write Free only when `Tier.desired(user_id, now) == :free` (FR-017), and extend `test/fretmonk/billing_test.exs` with a paid period ending inside a running trial and a trial ending inside a renewal grace
- [X] T012 Create the context `Fretmonk.Billing.Trials` in `lib/fretmonk/billing/trials.ex` with the read and write primitives every story shares: `get/1` (owner from the scope only), `grant_missing/1` (the one `INSERT … SELECT … ON CONFLICT (user_id) DO NOTHING` of R-03 step 5: no `trials` row and no row in `pro_entitlements`, `subscriptions` or applied `payments`; `trials.starts_at`, `trials.ends_at` = start + `Entitlements.trial_days/0` × 86 400 s, `trials.origin`), `days_left/2` (`ceil((ends_at − now)/86 400)` from `Fretmonk.Clock.utc_now/0`), and a test factory `trial_fixture/2` in `test/support/` (state, start instant, origin) used by every later test
- [X] T013 [P] Add test-support helpers in `test/support/` for opening sales with all preconditions met (`open_sales_fixture/1`: prices, seller name, `:cancel_in_product`, `Launch.open/1` at a given instant) and for counting emails with `Swoosh.TestAssertions` and `Oban.Testing`

**Checkpoint**: Foundation ready — the tier rule is decided in one place; user story phases can start.

---

## Phase 3: User Story 1 — A new account starts with 14 days of Pro and no card (Priority: P1) 🎯 MVP

**Goal**: With sales open, every account created (Google or email sign-in) gets a 14-day trial, and the account menu shows "Pro trial, N days left".

**Independent Test**: With sales open, sign up a new person by each sign-in method; check the menu line (days, PT plural, last-3-days date), the Pro tools, the link to the plans page and that no payment information is requested.

### Tests for User Story 1

- [X] T014 [P] [US1] Write `test/fretmonk/billing/trials_test.exs` cases for `grant_at_sign_up!/2` (returns `:granted | :closed | :exists`; `trials.origin` = `at_sign_up`, `trials.starts_at` = creation instant, `trials.ends_at` = start + 14 × 24 h, `trials.state` = `running`; nothing while sales are closed; reads `sales_state` `FOR SHARE`; linking a sign-in method never grants; two sign-ups never produce two rows) and for `menu_line/2` (`nil` unless open and running; `days_left` 14, 9 after 5 days, 1 on the last day; `show_end_date?` when ≤ 3) and `plans_note/1`
- [X] T015 [P] [US1] Write `test/fretmonk/accounts_test.exs` cases (written in `test/fretmonk/accounts/trial_grant_test.exs`, a serial file, because the sales switch is one shared row; both account-creation paths, `Accounts.create_google_user/4` and the email-method creation in `Accounts.EmailSignIn`, insert the trial in their own transaction; sign-in method linking does not) and a sandbox-allowance overlap case of a sign-up racing `Launch.open/1` (each account ends with exactly one trial)
- [X] T016 [P] [US1] Write `test/fretmonk_web/components/account_menu_test.exs` cases for `#account-menu-trial` (link to `/account/pro`, English and Portuguese `ngettext` text, end date only in the last 3 days, replaces `#account-menu-pro`, absent when sales are closed or the trial is not running) and `test/fretmonk_web/live/pro_live_test.exs` cases for `#pro-trial-note` (running trial only, shows the end date and that the paid period starts today)
- [X] T017 [P] [US1] Write `e2e/tests/billing-trial-menu.spec.ts` (new account by each sign-in method shows "Pro trial, 14 days left" with no payment step, trial put at 5 days shows 9, last 3 days show the end date, PT plural, focus announces text, follows to the plans page with the end date) using the test-support routes, and `e2e/tests/billing-trial-layout.spec.ts` checks for the menu line at 320 and 1440 points

### Implementation for User Story 1

- [X] T018 [US1] Add `Trials.grant_at_sign_up!/2` (reads `sales_state` `FOR SHARE`; open → insert the running trial with `trials.origin` = `at_sign_up`, `ON CONFLICT DO NOTHING`), `Trials.menu_line/2` and `Trials.plans_note/1` to `lib/fretmonk/billing/trials.ex` (contracts/trial-api.md)
- [X] T019 [US1] Call `Trials.grant_at_sign_up!/2` inside the account-creation transactions of `lib/fretmonk/accounts.ex` (`create_google_user/4`) and `lib/fretmonk/accounts/email_sign_in.ex`; do not call it from sign-in method linking (067) (R-03, FR-010)
- [X] T020 [P] [US1] Render `#account-menu-trial` in `lib/fretmonk_web/components/account_menu.ex` from `Trials.menu_line/2` (link `navigate={~p"/account/pro"}`, `ngettext` text, `FretmonkWeb.Format.short_date/2` for the last-3-days end date), placed where "Fretmonk Pro" sits and replacing it while on trial; pass the value from `lib/fretmonk_web/components/layouts.ex`; add the Gettext keys under `trial.menu.*` in the three catalog files and the menu-line styles in `assets/css/app.css` (tokens only)
- [X] T021 [P] [US1] Add `#pro-trial-note` before the buy buttons in `lib/fretmonk_web/live/pro_live.ex` from `Trials.plans_note/1` ("Your trial ends on DATE. Your paid period starts today."), Gettext keys under `trial.plans_note.*`; refresh on 070's `tier_changed` broadcast already handled by the LiveView
- [X] T022 [US1] Add the test-support routes `POST /test/billing/trial` (`{email, starts_at, state}` puts the signed-in test account's trial at an instant/state; `state: "none"` deletes the trial and recomputes the tier) to `lib/fretmonk_web/controllers/test_support_controller.ex` and `lib/fretmonk_web/router.ex`, inside the `:test_support` scope only, with a case in `test/fretmonk_web/controllers/test_support_controller_test.exs`
- [X] T073 [US1] Keep the 070/071 billing specs and tests trial-free (R-17): add `clearTrial(page)` to a new `e2e/support/billing.ts` (posts `POST /test/billing/trial` with `state: "none"`, T022) and call it right after the shop is opened in `e2e/tests/billing-plans-page.spec.ts`, `billing-current-plan`, `billing-card`, `billing-pix`, `billing-failures`, `billing-layout`, every `billing-subscription-*` spec and `openSales` of `e2e/support/conformance.ts`; make `Fretmonk.BillingFixtures.free!/1` in `test/support/billing_fixtures.ex` also delete the user's trial row; then run `mix test test/fretmonk/billing_test.exs test/fretmonk/billing test/fretmonk_web/live/pro_live_test.exs test/fretmonk_web/live/subscription_live_test.exs test/fretmonk_web/live/subscription_receipt_live_test.exs test/fretmonk_web/controllers/simulated_payments_controller_test.exs` and `npm --prefix e2e run test:only -- billing-plans-page billing-current-plan billing-card billing-pix billing-failures billing-layout billing-subscription`
- [X] T023 [US1] Record the account-menu composition (outline entry of `02-components.md` §6.3 in the place of "Fretmonk Pro", `04-patterns.md` §5.3 date formatter) in `docs/system-design/06-screens.md` section 8 ("Account menu") and the `#pro-trial-note` informational notice (§8) in the "Fretmonk Pro" registry row of section 2
- [X] T024 [US1] Run `mix test test/fretmonk/billing/trials_test.exs test/fretmonk/accounts_test.exs test/fretmonk_web/components/account_menu_test.exs test/fretmonk_web/live/pro_live_test.exs`, then `npm --prefix e2e run test:only -- billing-trial-menu billing-trial-layout`

**Checkpoint**: A new account on an open shop has a trial and sees it. Opening the shop itself is US2.

---

## Phase 4: User Story 2 — The team opens Pro with one deliberate action (Priority: P1)

**Goal**: One action run outside the product refuses with named reasons, or opens sales, grants every existing account a 14-day trial, records the statement, queues one announcement per account, shows one on-screen notice, and is idempotent, interruptible and re-runnable.

**Independent Test**: On an environment with many accounts and sales closed, run the action with a missing precondition (refused, nothing changed), with all present (opened), then again (nothing changes); check no route reaches it.

### Tests for User Story 2

- [X] T025 [P] [US2] Write `test/fretmonk/billing/launch_test.exs`: refusal lists every missing item in order (`:prices`, `:seller_name`, `:cancel_in_product` with the flag put `false`, `:terms_statement` for missing `terms_published: true` or blank `by`, `:test_purchase_statement` for missing `test_purchase_passed: true`) and writes nothing (SC-011); `:opened` records one `sales_openings` row (`data-model.md sales_openings.kind`, `sales_openings.at`, `sales_openings.run_by`, `sales_openings.terms_published_statement`, `sales_openings.test_purchase_statement`, `sales_openings.trials_granted`, `sales_openings.announcements_enqueued`) and sets `data-model.md sales_state.first_opened_at` once; accounts with a subscription, payment or `pro_entitlements` history get no trial; second run → `{:already_open, …}` with 0 changed start dates and 0 new emails; two overlapping runs (`Task` + sandbox allowance) yield one opening; a run interrupted after commit and re-run completes the missing announcements only (FR-005); a deleted account mid-run gets no email; 1,000 accounts twice in under 5 s (SC-002); an account with no reachable email still gets its trial and a recorded email failure
- [X] T026 [P] [US2] Write `test/fretmonk/release_test.exs` cases for `Release.open_sales/1`, `close_sales/1`, `sales_status/0` (printed texts and results of contracts/launch-action.md, non-zero outcome on refusal) and `test/fretmonk_web/router_test.exs` asserting no route reaches `Fretmonk.Billing.Launch` and every `TestSupportController` route sits under the compiled-only `/test` scope (US2-8)
- [X] T027 [P] [US2] Write `test/fretmonk/billing/workers/deliver_trial_email_test.exs` for the `announcement` kind: one email per account in the account's `locale` (English if unknown) with the FR-024 sentences, prices from `Entitlements.prices/0`, plans page link, no card or other person's data (FR-026); not repeated; re-checks that the account still exists; a failure retries until `first_attempt_at + email_retry_window_hours/0`, then `data-model.md trials.announcement_email_state` = `failed` and `{:cancel, :window_passed}` (FR-025)
- [X] T028 [P] [US2] Write `test/fretmonk_web/controllers/trial_announcement_controller_test.exs` (dismiss sets `data-model.md trials.notice_dismissed_at` once, idempotent, `return_to` local paths only, signed-out → sign-in redirect) and a `Layouts.app` case in `test/fretmonk_web/components/layouts_test.exs` for `#trial-announcement` (shown when open, `data-model.md trials.announced_at` set, not dismissed, trial running; `role="status"`; not shown for new accounts; shown even when the email failed; never in the practice session area)
- [X] T029 [P] [US2] Write `e2e/tests/billing-launch.spec.ts` (refusal with `cancel-in-product` toggled off and a missing statement, opening, re-run reports already open, announcement shown on the next reload without a new release, close → menu/plans gone) and add `billing-launch` to the `billingSalesClosedSpec` `specFile([...])` list in `e2e/playwright.config.ts`; write `e2e/tests/billing-trial-announcement.spec.ts` (notice on the first visit, keyboard dismiss, stays gone after reload, menu line stays)

### Implementation for User Story 2

- [X] T030 [US2] Implement `Fretmonk.Billing.Launch` in `lib/fretmonk/billing/launch.ex`: `open/1` (precondition checks of R-02, one transaction of R-03: lock `sales_state` `FOR UPDATE`, set open and `first_opened_at`, insert the `sales_openings` row with counts, resume paused trials, `Trials.grant_missing/1` with `trials.origin` = `at_opening`, recompute every tier through `Tier`; then the after-commit step that enqueues one `DeliverTrialEmail` per trial with `announced_at IS NULL` and sets `data-model.md trials.announced_at` and `trials.announcement_email_state` = `pending`; an already-open run still performs that second step and the missing-trial grant) and `status/0` (open/closed, `first_opened_at`, trials per state, announcement and ending email states)
- [X] T031 [P] [US2] Implement `Fretmonk.Billing.TrialEmail` in `lib/fretmonk/billing/trial_email.ex` with the `:announcement` message (plain text + HTML shaped like 071's `subscription_email.ex`; locale from `users.locale`; content per contracts/trial-api.md; link `url(~p"/account/pro")`) and the Gettext keys under `trial.email.announcement.*`
- [X] T032 [US2] Implement `Fretmonk.Billing.Workers.DeliverTrialEmail` in `lib/fretmonk/billing/workers/deliver_trial_email.ex` (queue `billing_email`, `unique: [keys: [:user_id, :kind], period: :infinity]`, args `user_id`, `kind`, `first_attempt_at`; re-checks conditions; sets `<kind>_email_state` to `sent`; bounded retry of `Entitlements.email_retry_window_hours/0` then `failed` and `{:cancel, :window_passed}`); this worker is shared with US3's `ending_soon` kind
- [X] T033 [US2] Add `Trials.announcement/1` and `Trials.dismiss_announcement/1` to `lib/fretmonk/billing/trials.ex`
- [X] T034 [P] [US2] Create `lib/fretmonk_web/components/trial_components.ex` (`trial_announcement/1`: `#trial-announcement`, `role="status"`, heading, FR-024 sentences, end date, link `#trial-announcement-plans`, form `#trial-announcement-dismiss` with a 44-point keyboard-operable button) rendered by `lib/fretmonk_web/components/layouts.ex` above the page content, with styles in `assets/css/app.css` and Gettext keys under `trial.announcement.*`
- [X] T035 [P] [US2] Create `lib/fretmonk_web/controllers/trial_announcement_controller.ex` (`dismiss/2`, `:browser` + `:require_authenticated`, `return_to` local path only) and route `POST /account/trial-announcement/dismiss` in `lib/fretmonk_web/router.ex`
- [X] T036 [US2] Expose the action in `lib/fretmonk/release.ex` (`open_sales/1`, `close_sales/1`, `sales_status/0` printing the texts of contracts/launch-action.md) and create `lib/mix/tasks/sales.open.ex`, `lib/mix/tasks/sales.close.ex`, `lib/mix/tasks/sales.status.ex` (`--by`, `--terms-published`, `--test-purchase-passed`; exit 1 on refusal)
- [X] T037 [US2] Add test-support routes `POST /test/billing/launch/open`, `POST /test/billing/launch/close` and `POST /test/billing/cancel-in-product` to `lib/fretmonk_web/controllers/test_support_controller.ex` and `lib/fretmonk_web/router.ex` under the `:test_support` scope only
- [X] T038 [US2] Record the shell announcement composition (informational notice `02-components.md` §8 with secondary button §1.4, `04-patterns.md` §4.4 and §5.3) in `docs/system-design/06-screens.md` section 8 and the dismiss action as a shell action note
- [X] T039 [US2] Run `mix test test/fretmonk/billing/launch_test.exs test/fretmonk/release_test.exs test/fretmonk_web/router_test.exs test/fretmonk/billing/workers/deliver_trial_email_test.exs test/fretmonk_web/controllers/trial_announcement_controller_test.exs test/fretmonk_web/components/layouts_test.exs`, then `npm --prefix e2e run test:only -- billing-launch billing-trial-announcement billing-plans-page billing-current-plan` (the trials `billing-launch` leaves behind must not reach the 070/071 specs, T073)

**Checkpoint**: Sales can be opened, safely and repeatedly; existing accounts have a trial, an email and a notice.

---

## Phase 5: User Story 3 — The trial ends and the account becomes Free, losing nothing (Priority: P1)

**Goal**: One email 72 hours before the end, at the end the account becomes Free with nothing deleted, and a session in progress finishes untouched.

**Independent Test**: With an account whose trial ends in 3 days check the email; move the clock to the end and check tier, data, daily loop and a session started before the end.

### Tests for User Story 3

- [X] T040 [P] [US3] Write `test/fretmonk/billing/workers/trial_sweep_test.exs`: at instants just before and after `ends_at − trial_notice_hours/0` one `ending_soon` job is enqueued once (`data-model.md trials.ending_email_at`, `trials.ending_email_state` = `pending`); none for a converted, deleted or paused trial; after a reopen with under 72 h left it fires at once; at `ends_at` the trial becomes `ended` (`data-model.md trials.state`), the tier follows `Tier.desired/2` (Free unless a payment or grace covers it), nothing deleted and over-limit items read-only; a missed account created while open gets a trial (grant-missing pass); nothing runs while sales are closed; the sweep is idempotent
- [X] T041 [P] [US3] Extend `test/fretmonk/billing/workers/deliver_trial_email_test.exs` for the `ending_soon` kind (what changes and what does not, plans link, account language, exactly one failure recorded after 24 h, nothing sent when the account subscribed, was deleted, or the trial is paused at send time; independent of the reminder opt-in)
- [X] T042 [P] [US3] Write the session bound cases in `test/fretmonk/entitlements_test.exs` (`for_session(scope, mounted_at)` returns the mount-time entry while `now − mounted_at < session_bound_ms/0`, else `for_scope/1`), `test/fretmonk_web/live/practice_live_test.exs` (a session mounted on Pro keeps every Pro tool across the end instant and receives no `tier_changed` push; past `session_bound_ms/0` the session stays open and only a new Pro-only server check sees Free, the recorded Principle I deviation of plan Complexity Tracking; a remount shows Free) and `test/fretmonk/practice_test.exs` (facts queued for a session started before the end are accepted on reconnect, none lost or duplicated)
- [X] T043 [P] [US3] Write `e2e/tests/billing-trial-end.spec.ts` (trial at 3 days, run the sweep through the test-support route, account Free, daily loop works, plans page offers Pro with no trial, a practice session open across the end instant keeps its tools and shows Free after reload)

### Implementation for User Story 3

- [X] T044 [US3] Implement `Fretmonk.Billing.Workers.TrialSweep` in `lib/fretmonk/billing/workers/trial_sweep.ex` (`billing` queue, `unique: [period: 60]`, only while `Sales.open?/0`; passes: grant missing, enqueue due ending emails and set `trials.ending_email_at`, end `running` trials with `ends_at ≤ now` through `Tier.apply!/2`; each pass idempotent)
- [X] T045 [US3] Add the `:ending_soon` message to `lib/fretmonk/billing/trial_email.ex` and its Gettext keys under `trial.email.ending_soon.*`; extend `DeliverTrialEmail` in `lib/fretmonk/billing/workers/deliver_trial_email.ex` to re-check "trial running, not converted, not paused" before sending this kind
- [X] T046 [US3] Add `Entitlements.for_session/2` to `lib/fretmonk/entitlements.ex` and make `lib/fretmonk_web/live/practice_live.ex` keep `mounted_at` and its entry in assigns and use `for_session/2` for any tier-dependent server check; confirm it does not subscribe to `tier_changed` and that fact recording in `lib/fretmonk/practice.ex` stays untiered (R-13)
- [X] T047 [US3] Add the test-support route `POST /test/billing/trial-sweep` (runs `TrialSweep` once at an optional `now`) to `lib/fretmonk_web/controllers/test_support_controller.ex` and `lib/fretmonk_web/router.ex` under the `:test_support` scope
- [X] T048 [US3] Run `mix test test/fretmonk/billing/workers test/fretmonk/entitlements_test.exs test/fretmonk/practice_test.exs test/fretmonk_web/live/practice_live_test.exs`, then `npm --prefix e2e run test:only -- billing-trial-end`

**Checkpoint**: The trial lifecycle is closed: start, announce, warn, end; a session is never touched.

---

## Phase 6: User Story 4 — Subscribing during the trial (Priority: P2)

**Goal**: A purchase on day 5 keeps Pro with no gap, converts the trial, removes the trial line at once and adds no days.

**Independent Test**: On day 5 of a trial complete a purchase and check tier, menu, notice and emails at every later date including the original end.

### Tests for User Story 4

- [X] T049 [P] [US4] Extend `test/fretmonk/billing/trials_test.exs` with `record_payment!/2` (`running → converted` with `data-model.md trials.converted_at` = payment instant; `ended → converted` only when `paid_at ≤ ends_at + conversion_window_days/0`; otherwise unchanged; trial days never added to `paid_until`; the same transaction as `Billing.extend_paid_until/2`) and extend `test/fretmonk/billing/workers/trial_sweep_test.exs` (no ending email and no end transition after conversion; the account stays Pro on the original end date)
- [X] T050 [P] [US4] Write `e2e/tests/billing-trial-subscribe.spec.ts` (subscribe on day 5 through the simulated provider: note on the plans page before paying, trial line gone within 1 s of confirmation, confirmation email of 070 only, original end date passes with no change, ended subscriber sees no trial offer)

### Implementation for User Story 4

- [X] T051 [US4] Add `Trials.record_payment!/2` to `lib/fretmonk/billing/trials.ex` and call it from `Billing.extend_paid_until/2` in `lib/fretmonk/billing.ex` inside the payment transaction; make `Tier.desired/2` count `converted` until `data-model.md trials.ends_at` (data-model § 5) and broadcast 070's `tier_changed` so the menu line re-renders
- [X] T052 [US4] Run `mix test test/fretmonk/billing/trials_test.exs test/fretmonk/billing/tier_test.exs test/fretmonk/billing_test.exs test/fretmonk/billing/workers/trial_sweep_test.exs`, then `npm --prefix e2e run test:only -- billing-trial-subscribe`

**Checkpoint**: Conversion works on top of 070/071 without a gap.

---

## Phase 7: User Story 5 — One trial per account, and deletion keeps nothing (Priority: P2)

**Goal**: At most one trial per account for life; export includes it; deletion erases it with no trace.

**Independent Test**: Let a trial end and check no second trial can start; export; delete the account; inspect what remains; sign up again with the same sign-in.

### Tests for User Story 5

- [X] T053 [P] [US5] Extend `test/fretmonk/billing/launch_test.exs` and `test/fretmonk/billing/trials_test.exs`: an account whose trial ended stays Free and trial-less through reopening, re-running the action and re-signing in; an account with past `subscriptions`, `pro_entitlements` or applied `payments` gets none (SC-007); `trials.user_id` is structurally unique
- [X] T054 [P] [US5] Extend `test/fretmonk/data_export_test.exs` (`"trial"` section with `origin`, `starts_at`, `ends_at`, `state` as the translated word in the account's language, `converted_at`; absent without a trial; no email markers or dismissal instant; `format_version` 3) and `test/fretmonk/accounts_test.exs` / `test/fretmonk_web/controllers/account_delete_controller_test.exs` (after `delete_own_account/1` no row references the deleted id in `trials`, no other table gains a trace, deletion wording unchanged, a re-signup while open gets exactly one new trial, a re-signup while closed gets none until the next opening)

### Implementation for User Story 5

- [X] T055 [US5] Add `Trials.export/1` to `lib/fretmonk/billing/trials.ex` and the `"trial"` section plus `format_version` 3 to `lib/fretmonk/data_export.ex` (state word via Gettext in the account's locale; fields per data-model § 7); leave `delete_own_account/1` and the deletion screen unchanged (R-15, FR-020)
- [X] T056 [US5] Run `mix test test/fretmonk/billing/trials_test.exs test/fretmonk/billing/launch_test.exs test/fretmonk/data_export_test.exs test/fretmonk/accounts_test.exs test/fretmonk_web/controllers/account_delete_controller_test.exs test/fretmonk_web/controllers/data_export_controller_test.exs`

**Checkpoint**: One trial per account; deletion erases it.

---

## Phase 8: User Story 6 — The landing page and FAQ tell the truth about Free and Pro (Priority: P2)

**Goal**: With sales open the landing page shows Free and Pro, four prices, the 14-day trial line and the terms and privacy links, and the FAQ price answer states them; with sales closed the wording of 056 is byte-for-byte unchanged.

**Independent Test**: View the landing page and FAQ in both languages with sales closed, then open, and compare text, prices and links.

### Tests for User Story 6

- [X] T057 [P] [US6] Extend `test/fretmonk_web/controllers/page_controller_test.exs`: closed → `#landing-tiers` absent and 056 wording unchanged (no price, plan, trial or "Pro"); open → `#landing-tiers`, `#landing-price-usd-monthly`, `#landing-price-usd-yearly`, `#landing-price-brl-monthly`, `#landing-price-brl-yearly` equal `Entitlements.prices/0` formatted, `#landing-trial-line`, "Start free" still present, `#landing-terms-link` and `#landing-privacy-link`, `#landing-faq-price` open wording without any "nothing is paid" claim; changing a configured price changes every surface (SC-009); both languages
- [X] T058 [P] [US6] Write `e2e/tests/billing-trial-landing.spec.ts` (landing and FAQ with sales open in EN and PT, prices equal those of the plans page, terms and privacy links reachable) and extend `e2e/tests/billing-trial-layout.spec.ts` with `#landing-tiers` and `#trial-announcement` at 320 and 1440 points

### Implementation for User Story 6

- [X] T059 [US6] Assign `sales_open?` (`Sales.open?/0`) and, when open, `prices` (`Entitlements.prices/0`) and `comparison` (`Entitlements.comparison/0`) in `lib/fretmonk_web/controllers/page_controller.ex`
- [X] T060 [US6] Branch `lib/fretmonk_web/controllers/page_html/landing.html.heex`: the `false` branch keeps 056's wording unchanged; the `true` branch renders `#landing-tiers` (Free and Pro side by side from `comparison`, four price ids through `FretmonkWeb.Format.money/2`, `#landing-trial-line`, unchanged "Start free", `#landing-terms-link`, `#landing-privacy-link`) and the open-sales FAQ answer `#landing-faq-price` under new Gettext keys `landing.tiers.*`; no number written in a template or catalog (FR-030); styles in `assets/css/app.css` with `--fm-*` tokens only
- [X] T061 [US6] Record the open-sales landing composition (cards §5, button §1.4, section header §7, tag §8 for the trial line, `04-patterns.md` §5 and §5.3) in the "Landing" registry row of `docs/system-design/06-screens.md`
- [X] T062 [US6] Run `mix test test/fretmonk_web/controllers/page_controller_test.exs`, then `npm --prefix e2e run test:only -- billing-trial-landing landing-honest-free`

**Checkpoint**: Public pages are honest in both states.

---

## Phase 9: User Story 8 — Until the team opens, nothing is visible (Priority: P2)

**Goal**: Closed sales (never opened or closed again): everyone on Pro, no trial record for new accounts, no trial, price or plan visible, trial days paused and restored on reopening.

**Independent Test**: With sales closed use the product as visitor, new account and old account and look for any sign of a trial, price or limit; close after opening, then reopen and compare days left.

### Tests for User Story 8

- [X] T063 [P] [US8] Extend `test/fretmonk/billing/launch_test.exs` for `Launch.close/1` (`{:closed, %{trials_paused: n}}` / `{:already_closed, %{}}`; `data-model.md sales_openings.kind` = `close`, `sales_openings.trials_paused`, `sales_openings.terms_published_statement`, `sales_openings.test_purchase_statement` = false; running trials become `paused` with `data-model.md trials.remaining_seconds`; every account `Pro`; subscriptions untouched; reopen sets `trials.ends_at` = now + `remaining_seconds` so days left are identical, `sales_openings.kind` = `reopen`, `sales_openings.trials_resumed`; no second announcement; accounts created while closed get a trial at reopening with `trials.origin` = `at_opening`; sign-up while closed creates no trial row) and add view cases for the visibility matrix of contracts/ui-and-routes.md (plans page 404, no menu line, no announcement, no tiers on the landing page while closed)
- [X] T064 [P] [US8] Extend `e2e/tests/billing-sales-closed.spec.ts` (new account while closed: Pro, no trial line, no plans entry, no price; after an open-then-close every account is Pro and nothing is visible) and `e2e/tests/billing-launch.spec.ts` (close and reopen keep the days left and send no second announcement)

### Implementation for User Story 8

- [X] T065 [US8] Implement `Launch.close/1` in `lib/fretmonk/billing/launch.ex` (lock `sales_state`, `open = false`, `sales_openings` row of kind `close`, running trials → `paused` with `data-model.md trials.remaining_seconds`, every `users.tier` → `:pro`, broadcast `{:tier_changed, :pro}` per changed account) and the reopen branch of `open/1` (resume paused trials, kind `reopen`); confirm `Trials.menu_line/2`, `announcement/1`, `plans_note/1` and the landing branch return nothing while sales are closed
- [X] T066 [US8] Run `mix test test/fretmonk/billing/launch_test.exs test/fretmonk/billing/trials_test.exs`, then `npm --prefix e2e run test:only -- billing-sales-closed billing-launch`

**Checkpoint**: Closing and reopening are exact and invisible.

---

## Phase 10: User Story 7 — The team sees trials, Free, Pro and conversion (Priority: P3)

**Goal**: `GET /team/metrics` carries a `tiers` key with counts that sum to all accounts and a conversion share computed from decided trials, split by origin, with no personal data.

**Independent Test**: With a known set of accounts and trials, request the figures with a team identity and compare with hand counts; request without identity and check refusal.

### Tests for User Story 7

- [X] T067 [P] [US7] Extend `test/fretmonk/metrics_test.exs` (40 on trial, 300 Free, 25 subscribed sum to `total`; `pro_other` counts accounts on Pro by neither and is 0 after opening; 10 decided trials of which 3 converted give `"30.0"`; no decided trials give `available: false, percent: nil`, never `"0.0"`; the undecided count separate; per-`trials.origin` split; decided = `converted` or `ended` with `ends_at` + 7 days ≤ now; only counts, no id, email or name) and `test/fretmonk_web/controllers/team_metrics_controller_test.exs` (JSON shape of contracts/trial-api.md, 401 without a team identity, a signed-in user's session grants nothing)

### Implementation for User Story 7

- [X] T068 [US7] Add the `tiers` figures to `Metrics.signals/1` in `lib/fretmonk/metrics.ex` (one SQL query over `users`, `trials` (`data-model.md trials.state`, `trials.origin`, `trials.ends_at`), `pro_entitlements`; definitions of data-model § 6; `Decimal` share with one decimal place) and render the `tiers` key in `lib/fretmonk_web/controllers/team_metrics_json.ex`
- [X] T069 [US7] Run `mix test test/fretmonk/metrics_test.exs test/fretmonk_web/controllers/team_metrics_controller_test.exs`

**Checkpoint**: The team can judge the launch from counts alone.

---

## Phase 11: Polish & Cross-Cutting Concerns

**Purpose**: Gates that span stories.

- [X] T070 [P] Fill every missing Portuguese and English Gettext entry: run `mix gettext.extract --merge`, complete `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` for all `trial.*` and `landing.tiers.*` keys with correct plurals, and confirm no hard-coded number (14, 3, 72, 7, prices) in any template, catalog or email (FR-030, FR-036)
- [X] T071 [P] Confirm the browser groups are consistent: `npm --prefix e2e run check:groups -- --union` (new `billing-trial-*` specs in the `billing` project, `billing-launch` in the serial `billing-sales-closed` project, `e2e/groups.json` unchanged, `billing` group under 400 tests)
- [X] T072 [P] Run the conformance and accessibility audits that already visit `/` and `/account/pro` with sales open and trial states via `npm --prefix e2e run test:only -- billing-trial-layout`, and check focus order and 44-point targets of `#trial-announcement-dismiss`
- [X] T074 Final gate: `mix precommit`, then `scripts/check.sh fast`; do not run the full browser suite (AGENTS.md)

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (Phase 1)** → **Foundational (Phase 2)** → user stories → **Polish (Phase 11)**.
- T004 (migration run) blocks every schema and test task. T010 (Tier) blocks every task that changes a tier.

### User story dependencies

- **US1 (P1)**: needs Phase 2 only. Delivers the trial on sign-up and the menu line; the first shop opening is US2.
- **US2 (P1)**: needs Phase 2 and `Trials.grant_missing/1`; independent of US1's UI. Introduces `DeliverTrialEmail` and the announcement used later.
- **US3 (P1)**: needs Phase 2, and `DeliverTrialEmail`/`TrialEmail` from US2 (T031, T032).
- **US4 (P2)**: needs US3's sweep tests and Phase 2's `Tier`; code touches `Billing.extend_paid_until/2` only.
- **US5 (P2)**: needs US1 (`grant_at_sign_up!/2`) and US2 (`Launch.open/1`) for its assertions; the export code is independent.
- **US6 (P2)**: needs only `Sales.open?/0` and `Entitlements`; independent of US1–US5 code.
- **US8 (P2)**: needs US2 (`Launch`); `close/1` and reopening extend `launch.ex`.
- **US7 (P3)**: needs Phase 2; its tests use trials made by US1/US2 fixtures.

### Within each story

Tests first (they fail), then schemas/context, then workers, controllers and views, then the story's run task. `mix precommit` at the end of each phase.

### Parallel opportunities

- Setup: T002, T003 together after T001 is drafted.
- Foundational: T005, T006, T007, T008 and T013 touch different files; T009 can be written while T010 waits.
- US1 tests T014–T017 together; T020 and T021 together.
- US2 tests T025–T029 together; T031, T034 and T035 together.
- US3 tests T040–T043 together.
- US6 is independent of US3/US4/US5 and can run beside them.

### Parallel example: User Story 2

```text
Tests:   T025 launch_test.exs   T026 release_test.exs + router_test.exs   T027 deliver_trial_email_test.exs
         T028 announcement controller + layouts tests   T029 billing-launch.spec.ts + billing-trial-announcement.spec.ts
Code:    T031 trial_email.ex    T034 trial_components.ex    T035 trial_announcement_controller.ex
Then:    T030 launch.ex → T032 deliver_trial_email.ex → T033 → T036 release/mix tasks → T037 test-support routes
```

---

## Implementation Strategy

### MVP first

Sales cannot open without US1 + US2 + US3 together (a trial that starts, an action that opens, a trial that ends
fairly), so the smallest shippable increment is Phases 1–5. Stop there and validate: run the action on a dev
copy, read the emails, let a trial end.

1. Phases 1–2 (migration, schemas, values, the tier rule).
2. US1 (sign-up trial and menu line) → validate independently.
3. US2 (the action, announcement, email worker) → validate with a refusal, an opening and a re-run.
4. US3 (sweep, 72-hour email, session bound) → validate the end of a trial.

### Incremental delivery after the MVP

5. US4 (conversion) and US5 (one trial, export, deletion) — either order.
6. US6 (landing and FAQ) — safe to build any time, invisible until the shop opens.
7. US8 (close and reopen) — needed before the team can back out of an opening.
8. US7 (team figures) — last; the launch works without it.
9. Polish, `scripts/check.sh fast`, manual pre-merge checks, then the team runs the opening action when the terms and privacy policy are published.

### Notes

- Nothing in this list opens sales in production: the action is run by the team only after merge, outside the product (FR-001).
- Tests use the simulated payment provider, the local fake Google provider and `Swoosh.TestAssertions`; no real credentials.
- Commit per task or logical group; stop at any checkpoint to validate the story alone.

### Pre-merge manual verification

The operator performs these before merging the pull request; results are recorded where each bullet
says. They are not tasks of an autonomous session.

- Walk through [quickstart.md](./quickstart.md) "Manual walk-through (dev)" steps 1–9 (refusal, opening,
  re-run, third sign-up, close/reopen, `mix sales.status`, `/team/metrics`) in a browser with two
  accounts; record discrepancies in the pull request description.
- Compare the landing page with sales open against `docs/system-design/screens/landing.png` at 1440
  and 320 points, both themes, and record the result in `docs/system-design/06-screens.md`.
- Compare the account menu with the trial line and the shell with `#trial-announcement` against the
  compositions recorded in `06-screens.md` section 8, at 1440 and 320 points; record the result in
  `docs/system-design/06-screens.md`.
- Read both emails (announcement and 72-hour ending) in Portuguese and English in a real mail client
  (wording, dates, prices); record the result in the pull request description.

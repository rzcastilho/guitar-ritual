# Research: 14-day Pro trial and opening Pro to the public

Phase 0 of [plan.md](./plan.md). Every decision below is grounded in the code delivered by features
057, 058, 068–071 (`lib/fretmonk/entitlements.ex`, `lib/fretmonk/billing.ex`,
`lib/fretmonk/billing/sales.ex`, `lib/fretmonk/metrics.ex`, `lib/fretmonk/release.ex`,
`lib/fretmonk_web/components/account_menu.ex`). No item of the Technical Context was left as
NEEDS CLARIFICATION; the open points of the spec are settled here with the rejected alternative.

---

## R-01 The opening action: a release function and a Mix task, never a route

**Decision**: `Fretmonk.Billing.Launch.open(opts)` is the only code that turns the stored sales switch
on for the first time. It is exposed to the team as `Fretmonk.Release.open_sales/1` (production, where
Mix is absent: `bin/fretmonk eval 'Fretmonk.Release.open_sales(by: "Name", terms_published: true, test_purchase_passed: true)'`)
and as `mix sales.open --by NAME --terms-published --test-purchase-passed` (dev). `close(opts)` is the symmetric
`Fretmonk.Release.close_sales/1` / `mix sales.close --by NAME`. No controller, LiveView or socket calls
`Launch`; the e2e/test-only `TestSupportController` (only compiled routes under `:test_support`, as
070/071 already do for `Sales.put/2`) gets `POST /test/billing/launch/open|close` so browser specs can
drive it.

**Rationale**: FR-001 and US2-8 require that no screen, request or user can run it. 070 already puts
sales writes behind `Sales.put/2` with "no product route writes it"; `Release` is the existing place
for team commands run from the release (`grant_team_identity/2`). A test asserts the router has no
route reaching `Launch` outside `/test` (route table scan).

**Alternatives considered**: a team-API endpoint with the 058 team token (rejected: it is a request,
FR-001 forbids it, and a leaked token would open sales); an Oban job scheduled by config (rejected:
not a deliberate act with a statement).

## R-02 Preconditions and the publication statement

**Decision**: `open/1` checks, in order, and returns `{:refused, [missing]}` listing every failed item
without writing anything: `:prices` (`Entitlements.prices_set?/0`), `:seller_name` (same check as
`Sales.openable?/0`), `:cancel_in_product` (new `Billing.cancel_in_product?/0`, reading
`:cancel_in_product`, the capability flag 071 turned on; a test puts it `false`), `:terms_statement`
(`terms_published: true` **and** a non-blank `by:`), `:test_purchase_statement` (`test_purchase_passed:
true`: the team states that a test purchase of each period and payment method has worked, constitution
"Development Workflow"). On success both statements (`by`, instant) are
stored in the new `sales_openings` row. The Mix task and the release function print the missing items
by name and exit non-zero.

**Rationale**: spec Clarifications ("asks the running release whether in-product cancelling is
available"), FR-002, SC-011. `Sales.openable?/0` already combines the first three; `Launch` reuses
the pieces so the refusal can name each one.

**Alternatives considered**: reading a terms document version from the repo (rejected: the product
cannot verify publication; the spec asks for a recorded human statement).

## R-03 Idempotency and the race with sign-ups

**Decision**: one transaction does the state change:

1. `SELECT … FROM sales_state WHERE id = 1 FOR UPDATE` (serialises overlapping runs and sign-ups);
2. if already open → no write, result `{:already_open, first_opened_at}`;
3. set `open = true`, set `first_opened_at` if null, insert a `sales_openings` row (`kind: :open` or
   `:reopen`);
4. resume paused trials (`ends_at = now + remaining_seconds`, state `running`);
5. `INSERT INTO trials … SELECT` every user with no trial row and no billing history (no
   `pro_entitlements`, `subscriptions` or applied `payments` row), origin `at_opening`,
   `starts_at = now`, `ends_at = now + 14 × 24 h`, `ON CONFLICT (user_id) DO NOTHING`;
6. recompute the stored tier of every account from its records (R-05).

After commit, a second step enqueues announcement emails (R-08) for trials whose
`announced_at IS NULL`, marking `announced_at` as they are enqueued (Oban unique per user and kind).
A run that finds sales already open still performs this second step and the `GrantMissingTrials`
part of the sweep (R-06), so an interrupted run is completed (FR-005) while nothing already done is
touched; it reports "already open since DATE" (FR-003).

Sign-up (`create_google_user/4` in `Accounts` and the email-method creation in
`Accounts.EmailSignIn`) calls `Billing.Trials.grant_at_sign_up!/2` inside its own transaction; that
function reads `sales_state` with `FOR SHARE`, so a sign-up and an opening never miss each other: the
sign-up either commits before the opening's lock (and the opening's `INSERT … SELECT` sees it) or
waits and sees sales open (and inserts its own trial, origin `at_sign_up`). The unique key on
`trials.user_id` makes "exactly one" structural.

**Rationale**: spec edge cases "two people sign up at the very moment", "interrupted halfway";
SC-002 (1,000 accounts, twice, 0 changed start dates). 1,000 rows in one statement is milliseconds at
the target scale (Principle VI).

**Alternatives considered**: an Oban job per account (rejected: 1,000 jobs for a single SQL
statement, and partial states visible); advisory locks (rejected: the singleton row lock already
exists and is visible in tests).

## R-04 The trial record and its four states

**Decision**: a `trials` table, one row per user (`user_id` primary key, `ON DELETE CASCADE`), with
`origin` (`at_opening | at_sign_up`), `starts_at`, `ends_at`, `state`
(`running | paused | ended | converted`), `remaining_seconds` (only while paused), `converted_at`,
the two email markers and `notice_dismissed_at`. See [data-model.md](./data-model.md) § 2. Days left
are `ceil((ends_at − now) / 86 400 s)` from `Fretmonk.Clock.utc_now/0`, never the device's clock.

**Rationale**: FR-018, Key Entities. The cascade gives FR-019 (deletion erases it) with no change to
`delete_own_account/1`; nothing about the trial survives deletion (operator answer Q1 = B).

**Alternatives considered**: storing the trial as a `pro_entitlements` row with `source: :trial`
(rejected: `EndPaidPeriods`, the Subscription screen and `ever_paid?/1` read that table as "ever paid",
and conversion needs the trial's own dates).

## R-05 One rule for the tier, applied by writers, read as today

**Decision**: the stored `users.tier` stays what every request reads (057's design, one read per
mount). A single function `Fretmonk.Billing.Tier.desired(user_id, now)` decides what it must be:

- sales closed → `:pro` (constitution IX, FR-031);
- otherwise `:pro` if a trial is `running` or `converted` with `ends_at > now`, or the paid period/renewal grace of
  070/071 covers `now` (`paid_until > now` or a live subscription covering it); else `:free`.

Every writer uses it: the opening action (all accounts), the closing action (all accounts become
`:pro`, with running trials paused), the trial sweep at each end instant, and 070's
`end_period/2`, which gains the trial condition so a paid period ending inside a trial does not make
the account Free (FR-017, and the refund case of the second clarify pass: Pro lasts to the latest of
the trial end, the paid end and the grace end). Tier changes broadcast `{:tier_changed, tier}` on
070's per-user topic.

**Rationale**: no per-request query is added; "the latest of them" is expressed once; closing and
reopening are exact because the desired tier is recomputed from records, not remembered.

**Alternatives considered**: making `Entitlements.for_user/1` consult `Sales.open?/0` on every call
(rejected: a DB read on every tier check, and 057 states that module never writes nor reads sales);
a `:persistent_term` cache of the sales state (rejected: the ExUnit sandbox gives each test its own
sales state, and 070's browser specs toggle it).

## R-06 Time-driven work: one per-minute sweep

**Decision**: `Fretmonk.Billing.Workers.TrialSweep` (Oban cron `* * * * *`, queue `billing`,
`unique: [period: 60]`) does three idempotent passes, only while `Sales.open?/0`:

1. **grant missing** — accounts with no trial and no billing history created while open but missed
   (only possible after a crash between sign-up steps) get one, origin `at_sign_up`;
2. **ending email** — trials `running`, `ending_email_at IS NULL`, `ends_at − 72 h ≤ now < ends_at`,
   account not covered by a payment → mark `ending_email_at = now` and enqueue one job (R-08). After a
   reopen with less than 72 h left this fires at once (spec Clarifications);
3. **end** — trials `running` with `ends_at ≤ now` → `state = ended`, tier from R-05 (Free unless a
   payment covers it), broadcast.

**Rationale**: the same pattern as `EndPaidPeriods` and `ExpireRenewalGraces`; at most one minute
late, acceptable for a day count (SC-003/SC-005 are counts, not latency).

**Alternatives considered**: an Oban job scheduled per trial at `ends_at` (rejected: pausing and
reopening would require cancelling and rescheduling 1,000 jobs).

## R-07 Pause and resume when sales close again

**Decision**: `Launch.close(by:)` locks `sales_state`, sets `open = false`, writes a
`sales_openings` row (`kind: :close`), turns running trials into `paused` with
`remaining_seconds = ends_at − now` (and `ends_at` kept for the record), and sets every account
`tier = :pro`. Reopening is `open/1` again (R-03 step 4): `ends_at = now + remaining_seconds`.
Announcement markers are kept, so no account is announced twice (FR-032). Accounts created while
closed hold no trial until reopening, when step 5 gives them one (origin `at_opening`, they are
"existing at opening").

**Rationale**: FR-032, US8-4/5. Paused is a stored state so the export and the figures show it.

**Alternatives considered**: keeping `ends_at` running and adding back the closed time at reopen
(rejected: two sources of truth for the end instant).

## R-08 Emails: two service messages, one worker, bounded retry

**Decision**: `Fretmonk.Billing.TrialEmail` builds `:announcement` and `:ending_soon` (Swoosh through
the existing mailer; locale read at send time from `users.locale`, English if unknown; prices and
dates through `FretmonkWeb.Format`, prices from `Entitlements.prices/0`). `Workers.DeliverTrialEmail`
(queue `billing_email`, `unique: [keys: [:user_id, :kind], period: :infinity]`, `max_attempts: 20`
with backoff capped so attempts spread over the window) carries `first_attempt_at`; when an attempt
fails and `now ≥ first_attempt_at + email_retry_window` (24 h), it records
`<kind>_email_state = :failed` and returns `{:cancel, :window_passed}`. On perform it re-checks the
conditions (account exists, trial not converted, not paused for `:ending_soon`) and does nothing if
they no longer hold. Neither email depends on the reminders opt-in (spec: service notice).

**Rationale**: FR-023, FR-025, spec second clarify pass (24 h, exactly one failure recorded). The
071 `DeliverSubscriptionEmail` worker uses the same shape.

**Alternatives considered**: sending from the opening transaction (rejected: an email outage would
block or roll back the opening, FR-025).

## R-09 The on-screen announcement and its dismissal

**Decision**: `FretmonkWeb.Layouts.app/1` renders a `<.trial_announcement>` notice (component in
`lib/fretmonk_web/components/trial_components.ex`) when the signed-in account's trial has
`announced_at` set, `notice_dismissed_at` null, and sales are open. Dismiss is a plain form `POST
/account/trial-announcement/dismiss` (`TrialAnnouncementController`, `:require_authenticated`, CSRF,
`return_to` accepted only as a local path) that sets `notice_dismissed_at` and redirects back; it
works from LiveView and controller pages alike. The notice is shown whether or not the email was
sent (FR-024).

**Rationale**: one dismissal per account, server-stored, shown on every device until dismissed;
adding a `handle_event` to each LiveView would be broader.

**Alternatives considered**: a `localStorage` flag (rejected: per device, and the server must know it
for "shows on the next visit").

## R-10 The account menu line and the plans page

**Decision**: `Billing.Trials.menu_line(scope)` returns `nil` or
`%{days_left: n, ends_at: dt, show_end_date?: n <= 3}` for an account whose trial is running while
sales are open. `AccountMenu` renders it as a `<.link navigate={~p"/account/pro"}
id="account-menu-trial">` with `ngettext` plurals ("Pro trial, %{count} day left / days left", PT
"Teste do Pro, %{count} dia restante / dias restantes"), plus "(ends %{date})" in the last 3 days via
`FretmonkWeb.Format.short_date/2`. It sits where the "Fretmonk Pro" entry sits and replaces it while on
trial. `ProLive` (`/account/pro`) gains `#pro-trial-note` before the buy buttons: "Your trial ends on
DATE. Your paid period starts today." Nothing changes for Free accounts beyond 070.

**Rationale**: FR-009, FR-014, US1-4/6; text-only (not colour) meaning.

## R-11 Conversion

**Decision**: in `Billing`, the code path that extends `paid_until` for an applied payment
(`extend_paid_until/2`) calls `Trials.record_payment!(user_id, paid_at)` inside the same transaction:
a `running` trial becomes `converted` (`converted_at = paid_at`); an `ended` trial whose
`ends_at + conversion_window ≥ paid_at` becomes `converted`. A paused trial that gets a payment is
impossible (no purchases while closed; a late confirmation of 070 FR-017 is treated as running).
The remaining trial days are not added (FR-015): `paid_until` is computed by 070 exactly as today.

**Rationale**: FR-015, FR-033; the state is computed once at payment, the figures read it.

## R-12 Team figures

**Decision**: `Metrics.signals/1` gains a `tiers` key served by the existing `GET /team/metrics`
(058's team identity pipeline `:team_api`). Computed by one SQL query from `users`, `trials`,
`pro_entitlements`: `on_trial`, `free`, `pro_subscribed`, `pro_other` (accounts on Pro by neither,
i.e. sales closed or created while closed; 0 after opening), `total`; `trials.decided`,
`trials.undecided`, `trials.converted`, `trials.conversion_share` (Decimal, one decimal place, `nil`
when `decided = 0`), each also split by `origin`. Decided = `converted`, or `ended` with
`ends_at + 7 d ≤ now`. No ids, emails or names.

**Rationale**: FR-033–FR-035, US7; 058's contract shape (`nil` for an undefined ratio, rendered as
`null` with `"available": false`).

**Alternatives considered**: a new `/team/metrics/tiers` endpoint (rejected: same auth, same client,
one more route to register).

## R-13 A session in progress and offline facts at the trial's end

**Decision**: `PracticeLive` already reads entitlements once per mount and does not subscribe to
`tier_changed` (069 R-06/R-07); `Practice.record_fact/2` is not tier-gated (068 FR-017). This feature
makes the bound explicit: `Entitlements.session_bound_ms/0` (default 4 h) and
`Entitlements.for_session(scope, mounted_at)`, which returns the mount-time entry while
`now − mounted_at < bound` and the current one after; `PracticeLive` keeps `mounted_at` and its
entry in assigns, and any tier-dependent server check made from the session uses `for_session/2`.
Offline facts queued on the device are accepted as today (no tier check on facts).

**Rationale**: FR-012, FR-013, FR-037, SC-004; constitution I. The bound is a recorded deviation
from Principle I (plan Complexity Tracking): past it the session is not closed, no tier is pushed and
facts are still accepted, but a new Pro-only server check runs on the current tier.

**Alternatives considered**: pushing the new tier into the open session (rejected by FR-012).

## R-14 Landing page and FAQ

**Decision**: `PageController.landing/2` assigns `sales_open?` (`Sales.open?/0`) and, when open,
`prices` from `Entitlements.prices/0`. `landing.html.heex` keeps 056's closed wording byte for byte
in the `false` branch and, in the `true` branch, renders a Free/Pro side-by-side section
(`#landing-tiers`, built from `Entitlements.comparison/0` like the plans page), both prices for both
periods and currencies through `FretmonkWeb.Format.money/2`, "14 days of Pro, no card asked", "Start
free" unchanged, and links to `/terms` and `/privacy`. The FAQ price answer switches to a new Gettext
key with the prices and the trial. No number is written in a template or catalog (FR-030).

**Rationale**: FR-027–FR-030; single source of prices already used by `ProLive`.

## R-15 Data export and deletion

**Decision**: `DataExport` adds a `"trial"` section (origin, start, end, state as a translated word,
converted_at) and bumps `format_version` to 3; absent when the account has no trial. Deletion needs
no change (cascade); a test asserts no row referencing the deleted id remains in `trials` and that
`delete_own_account/1` ran unchanged; the deletion screen gets no new wording (FR-020).

## R-16 Values in one place

**Decision**: `Fretmonk.Entitlements` gains `trial_days/0` (14), `trial_notice_hours/0` (72),
`session_bound_ms/0` (4 h), `conversion_window_days/0` (7), `email_retry_window_hours/0` (24), read
with its existing `setting/2` from `config :fretmonk, Fretmonk.Entitlements`; `config/runtime.exs`
lets production override them by environment variable (changed by the team with a restart, no
release).

## R-17 Browser tests and groups

**Decision**: new specs are named `billing-trial-*` (matched by the existing `billing` project,
parallel, each opens the shop and creates accounts with a trial through test support) and
`billing-launch` (closes, refuses, opens, re-runs, closes again; it needs the global switch, so it
joins `specFile([...])` of the serial `billing-sales-closed` project in `e2e/playwright.config.ts`).
The landing page with sales open is `billing-trial-landing` (the `shell` group's `landing-honest-free`
keeps asserting the closed wording and never opens sales). The `billing` group grows from ~85 to
~115 tests, under the 400 limit; `e2e/groups.json` needs no change.

The 070/071 specs open the shop with the bare `POST /__test__/sales` switch (no `Launch`), but from
this feature every account created while the shop is open gets a trial at sign-up (R-03), and
`billing-launch`, which runs first in the serial `billing-sales-closed` project, leaves trials on the
accounts it saw. Those specs (`billing-plans-page`, `billing-current-plan`, `billing-card`,
`billing-pix`, `billing-failures`, `billing-layout`, every `billing-subscription-*` spec) and the
`subscribeByCard` path of `e2e/support/conformance.ts` would then see `#account-menu-trial` instead of
`#account-menu-pro` and `#pro-trial-note` on the plans page. They keep asserting a trial-free account:
a shared helper `clearTrial(page)` in `e2e/support/billing.ts` posts `POST /test/billing/trial` with
`state: "none"` right after each spec's `setSales(page, true)` / `openSales(page)`. In ExUnit,
`Fretmonk.BillingFixtures.free!/1` also deletes the user's trial row, so the 070/071 tests that start
from an unpaid account stay trial-free whether the account was created before or after the shop
opened.

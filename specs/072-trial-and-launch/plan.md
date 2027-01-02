# Implementation Plan: 14-day Pro trial and opening Pro to the public

**Branch**: `feature/072-trial-and-launch` | **Date**: 2027-01-01 | **Spec**: [spec.md](./spec.md)

**Note**: This plan is the output of the `/speckit-plan` command for feature 072 (wave 013, item 005,
trial-and-launch).

## Summary

Give the team one deliberate action, run outside the product, that opens sales for the first time
(and can close and reopen them), refusing with a named reason unless the four prices, the seller's
name, in-product cancelling, a recorded statement that the final terms and privacy policy are
published and a recorded statement that a test purchase of each period and payment method has worked
are all present. Opening gives every existing account 14 days of Pro with one email and one
on-screen announcement; every account created while sales are open starts a 14-day trial at sign-up
with no card. The account menu shows "Pro trial, N days left"; 72 hours before the end one service
email says what will and will not change; at the end the account becomes Free under 068/069 with
nothing deleted, while a session in progress finishes untouched. Subscribing during the trial
continues Pro with no gap and no added days. Closing sales again pauses trials. The landing page and
FAQ show Free, Pro and prices only while open. The team reads trial, Free, Pro and conversion counts
through 058's protected metrics. Deletion erases the trial with everything else (operator answer
Q1 = B).

Technical approach (details in [research.md](./research.md)):

- **Action** (R-01–R-03, R-07): `Fretmonk.Billing.Launch.open/1` and `close/1`, exposed only as
  `Fretmonk.Release.open_sales/1`, `close_sales/1`, `sales_status/0` and `mix sales.open|close|status`.
  One transaction locks the `sales_state` row, records a `sales_openings` row, resumes paused trials,
  inserts missing trials with one `INSERT … SELECT … ON CONFLICT DO NOTHING`, and recomputes tiers;
  announcement emails are enqueued after commit, so a rerun completes anything left undone.
- **Trial** (R-04, R-05): a `trials` table (one row per account, cascade on deletion) with states
  `running | paused | ended | converted`. A single `Billing.Tier.desired/2` decides the stored tier
  (sales closed → Pro; running or converted trial not yet ended → Pro; paid period or grace → Pro;
  else Free), used by the action, the sweep and 070's `end_period/2`.
- **Time** (R-06, R-08): one per-minute `TrialSweep` (grant missing, 72-hour email, end trials) and one
  `DeliverTrialEmail` worker with a 24-hour retry window.
- **Sign-up** (R-03): `Trials.grant_at_sign_up!/2` inside both account-creation transactions, reading
  the sales row `FOR SHARE` so a sign-up and an opening never miss each other.
- **UI** (R-09, R-10, R-14): menu line in `AccountMenu`, announcement in `Layouts.app` with a POST
  dismiss, trial note on `ProLive`, landing/FAQ branches on `Sales.open?/0`, prices only from
  `Entitlements.prices/0`.
- **Session** (R-13): `Entitlements.for_session/2` with a 4-hour bound; practice facts stay untiered.
- **Figures, export** (R-12, R-15): a `tiers` key in `GET /team/metrics`; a `"trial"` export section.
- **Values in one place** (R-16): trial days, notice hours, session bound, conversion window and email
  retry window in `Fretmonk.Entitlements`.

Assumptions recorded (spec ambiguity resolved here; rejected alternative in parentheses):

- The action is a release `eval` function and a Mix task, with a browser-test route only under the
  test-support scope (a team-API endpoint, which is a request and which FR-001 forbids).
- "The running release reports in-product cancelling" is the `:cancel_in_product` flag that 071 set
  to `true`, read by `Billing.cancel_in_product?/0` (probing the Subscription screen at run time,
  which needs a subscriber).
- Closing sales stores every account's tier as Pro and reopening recomputes it from records (reading
  the sales switch on every entitlement check, which adds a query to every request; or a
  `:persistent_term` cache, which breaks the per-test sandbox).
- The opening action's email counts are final only after the jobs run; the action reports the
  number queued, and `sales_status` reports sent/failed (waiting for every email inside the action,
  which would make an email outage block the opening, FR-025).
- A converted trial whose paid Pro stops before the original trial end keeps Pro to that end
  (second clarify pass), so `converted` counts in `Tier.desired/2` until `ends_at`.
- The team figures add a `pro_other` bucket (accounts on Pro by neither a trial nor a payment: sales
  closed, or created while closed) so the four counts always sum to the accounts; it is 0 once sales
  are open and the action has run (forcing such accounts into one of the three spec buckets, which
  would misreport them).
- New browser specs are `billing-trial-*` in the existing `billing` project; `billing-launch` toggles
  the global switch and joins the serial `billing-sales-closed` project (`e2e/groups.json` unchanged;
  the `billing` group grows to about 115 tests, under 400).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28, pinned in `mise.toml`; no new TypeScript (the
practice engine hook is unchanged); Node 24 from `mise.toml` for assets and Playwright.

**Primary Dependencies**: Phoenix, Phoenix LiveView, Ecto/Postgrex, Gettext, Phoenix.PubSub, Oban
(cron sweep, email worker), Swoosh through the existing mailer, the existing `Fretmonk.Billing`
(070/071), `Fretmonk.Entitlements`, `Fretmonk.Clock`, `Fretmonk.Metrics` (058), `Fretmonk.DataExport`,
`Fretmonk.Accounts`, `Fretmonk.Release`. Playwright 1.65.2 (`@playwright/test` pinned to the image's
version). No new Hex or npm dependency; no new external company.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, port 5432 on localhost,
`pg_isready` healthcheck, `docker compose up --wait`; psql/pg_dump/pg_restore through
`docker compose exec db`). One migration: `trials`, `sales_openings`, `sales_state.first_opened_at`
([data-model.md](./data-model.md)).

**Testing**: ExUnit (launch preconditions, idempotency, overlap with `Task` + sandbox allowance,
1,000-account run, sweep at instants around 72 h and the end, tier rule matrix, email retry window
with `Oban.Testing` and `Swoosh.TestAssertions`, figures against hand counts, export and deletion,
LiveView/controller rendering with `Phoenix.LiveViewTest` and `LazyHTML`); Playwright targeted runs
`npm --prefix e2e run test:only -- billing-trial-` and `-- billing-launch`; `scripts/check.sh fast`
as the final gate. Google sign-in in tests uses the existing local fake provider (no real
credentials; production never trusts it by default); sign-up paths get one added call, the OIDC flow
is unchanged.

**Target Platform**: one Linux application node (Fly) + managed PostgreSQL; browsers 320–1920 points
wide.

**Project Type**: web application (Phoenix monolith with LiveView).

**Performance Goals**: the opening transaction for 1,000 accounts in under 5 s (one set-based
insert); menu line adds one primary-key read per render; trial end and 72-hour email within the
one-minute sweep; trial line gone within 1 s of a confirmed payment (the payment transaction converts
the trial and 070's `tier_changed` broadcast re-renders).

**Constraints**: no route can run the action (FR-001); no card asked, no charge without a purchase
(PR-7); nothing deleted at the end (FR-011); no effect on a session in progress (FR-012, FR-037); no
trace after deletion (FR-019); nothing about trials, plans or prices visible while closed (SC-008);
every number from `Fretmonk.Entitlements` (FR-016, FR-030).

**Scale/Scope**: up to one thousand accounts and one hundred concurrent (Principle VI); 0 new
screens, 4 changed (landing page, account menu, shell layout with the announcement, Fretmonk Pro
plans page) plus the export content, 2 new tables + 1 altered, 2 workers, 2 emails, 1 new product
route (dismiss), 5 test-support routes, 3 Mix tasks + 3 release functions, 8 browser specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls**: `PracticeLive` keeps its mount-time entitlements for up to the
  4-hour session bound and never receives tier pushes; practice facts are not tier-gated, so queued
  offline facts are accepted; the announcement renders in the shell, not in the session area; email
  failures touch nothing else (R-08, R-13). One recorded deviation: past the 4-hour bound a Pro-only
  server check from a session still open runs on the current tier (Complexity Tracking).
- [x] **II. Durable data on the server**: trials, openings and dismissals are server rows; days left
  come from `Clock.utc_now/0`; every read takes the account from the scope; the device cannot extend or
  shorten a trial (FR-016).
- [x] **III. Timing and audio accuracy**: N/A — no metronome, timer, tuner, recorder or video
  behaviour is added or changed.
- [x] **IV. Privacy and untrusted content**: no new personal data (a trial is dates and a state on the
  account's own row); cascade deletion keeps nothing (operator Q1 = B, no amendment); emails are
  service notices to the account's own address, not reminders, no marketing; team figures are counts
  only; the statement stores the team member's name, not a user's.
- [x] **V. Accessible and bilingual**: every text in Gettext PT/EN with `ngettext` plurals; dates and
  money through `FretmonkWeb.Format`; the menu line is text; the announcement is `role="status"` with a
  keyboard-operable dismiss; `billing-trial-layout` checks 320–1440.
- [x] **VI. Agnostic specs, decisions in the plan**: tables, workers, locks and routes live here; one
  node; a row lock and a unique key instead of a lock service; one sweep instead of per-trial jobs.
- [x] **VII. Autonomous development**: everything is automatable against the simulated payment
  provider and the local mailbox; the screen comparisons and real mail-client reading are listed under
  "Pre-merge manual verification" in [quickstart.md](./quickstart.md).
- [x] **VIII. Design system conformance**: no new screen. Changed screens:
  - Landing page (`/`, `PageController.landing`, + `#landing-tiers`, open-sales FAQ answer): picture
    `docs/system-design/screens/landing.png`; builds from `02-components.md` §5 (cards for Free and
    Pro), §1.4 (the unchanged "Start free" button), §7 (section header), §8 (tag for the trial line);
    no `03-domain-components.md` component; `04-patterns.md` §5 (copy) and §5.3 (money formatter).
    The open-sales tiers section has no picture; its composition is recorded in `06-screens.md` under
    the "Landing" registry row.
  - Account menu (every signed-in page, + `#account-menu-trial`): no picture; composition in
    `06-screens.md` section 8 ("Account menu"), an outline entry of `02-components.md` §6.3 in the
    place of "Fretmonk Pro"; no 03 component; `04-patterns.md` §5.3 (date formatter).
  - Shell (`Layouts.app`, + `#trial-announcement`): no picture; composition added to `06-screens.md`
    section 8; informational notice of `02-components.md` §8 with a secondary button §1.4; no 03
    component; `04-patterns.md` §4.4 (announcements) and §5.3.
  - Fretmonk Pro plans page (`/account/pro`, `ProLive`, + `#pro-trial-note`): registry row "Fretmonk
    Pro" of `06-screens.md` section 2; informational notice §8 inside the existing composition; no 03
    component; `04-patterns.md` §5.3.
  Styles use only `--fm-*` tokens; the 1440/320 comparison is pre-merge manual verification; the
  runtime conformance audit already visits `/` and `/account/pro`.
- [x] **IX. Free practice, fair Pro**: every account stays Pro until the team's deliberate action;
  no card and no charge without an explicit purchase; moving to Free uses 068's read-only rules and
  deletes nothing; export and deletion do not depend on the tier; every trial value comes from
  `Fretmonk.Entitlements`; in-product cancelling (071) is a precondition of opening.
- [x] **Technology Stack**: Elixir/Phoenix contexts, PostgreSQL, LiveView, Oban with retry, Swoosh from
  Oban jobs, Gettext, Req untouched; identity unchanged and no matching by email (one trial per
  account, not per address).
- [x] **Repository language**: every artifact of this feature is en-US; Portuguese only in the
  Gettext catalog.
- [x] **Workflow gates**: the sales gate of the Development Workflow ("MUST NOT open before the final
  terms and privacy policy are published in both languages ... and a test purchase of each period and
  payment method has worked") is enforced by the two recorded statements (`terms_published: true`,
  `test_purchase_passed: true`), each a named refusal item;
  quickstart lists targeted `test:only` runs and `scripts/check.sh fast` last; no full-suite run is
  scheduled; new specs fit the `billing` group under 400 tests; tasks must add the dismiss action and
  the open-sales landing composition to `06-screens.md`.

Post-design re-check (after Phase 1): all gates pass. The data model adds no personal field and
cascades on deletion; the contracts keep the action off every product route; the visibility matrix
shows nothing while sales are closed; the tier rule has one definition.

## Project Structure

### Documentation (this feature)

```text
specs/072-trial-and-launch/
├── plan.md              # This file
├── research.md          # Phase 0: R-01 … R-17
├── data-model.md        # Phase 1: tables, states, values, derived rules
├── quickstart.md        # Phase 1: validation guide and automated checks
├── contracts/
│   ├── launch-action.md # the team's open/close/status action and its output
│   ├── trial-api.md     # context functions, tier rule, workers, emails, team figures JSON
│   └── ui-and-routes.md # element ids, routes, test support, visibility matrix
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── entitlements.ex                      # + trial_days/0, trial_notice_hours/0, session_bound_ms/0,
│                                        #   conversion_window_days/0, email_retry_window_hours/0, for_session/2
├── billing.ex                           # + cancel_in_product?/0; end_period/2 checks Tier.desired/2;
│                                        #   extend_paid_until/2 calls Trials.record_payment!/2
├── billing/
│   ├── launch.ex                        # new: open/1, close/1, status/0
│   ├── trials.ex                        # new: grant_at_sign_up!/2, menu_line/2, plans_note/1, announcement/1, …
│   ├── tier.ex                          # new: desired/2, apply!/2
│   ├── trial.ex sales_opening.ex        # new schemas
│   ├── sales.ex sales_state.ex          # openable?/0 uses cancel_in_product?/0; + first_opened_at
│   ├── trial_email.ex                   # new: announcement, ending_soon
│   └── workers/trial_sweep.ex, workers/deliver_trial_email.ex   # new
├── accounts.ex, accounts/email_sign_in.ex   # account creation calls Trials.grant_at_sign_up!/2
├── metrics.ex                           # + tiers figures in signals/1
├── data_export.ex                       # + "trial" section, format_version 3
└── release.ex                           # + open_sales/1, close_sales/1, sales_status/0
lib/mix/tasks/sales.open.ex, sales.close.ex, sales.status.ex    # new
lib/fretmonk_web/
├── components/account_menu.ex           # + #account-menu-trial
├── components/trial_components.ex       # new: trial_announcement/1
├── components/layouts.ex                # renders the announcement
├── controllers/trial_announcement_controller.ex   # new: POST dismiss
├── controllers/page_controller.ex, page_html/landing.html.heex   # open-sales tiers, prices, FAQ
├── controllers/team_metrics_json.ex     # + tiers
├── controllers/test_support_controller.ex   # + billing/launch, trial, trial-sweep, cancel-in-product
├── live/pro_live.ex                     # + #pro-trial-note
├── live/practice_live.ex                # keeps mounted_at, uses Entitlements.for_session/2
└── router.ex
assets/css/app.css                       # notice, menu line and landing tiers styles (tokens only)
priv/repo/migrations/<ts>_trials_and_launch.exs
priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}
config/{config,runtime}.exs              # cron entry, trial values, env overrides
docs/operations/production-config.md     # how to run open/close/status, env overrides of trial values
docs/system-design/06-screens.md         # account menu, shell notice, landing open-sales compositions
test/fretmonk/billing/{launch,trials,tier}_test.exs, test/fretmonk/billing/workers/*_test.exs,
test/fretmonk/{metrics,data_export,accounts,entitlements}_test.exs
test/fretmonk_web/controllers/*_test.exs, test/fretmonk_web/live/{pro_live,practice_live}_test.exs,
test/fretmonk_web/components/account_menu_test.exs
e2e/tests/billing-trial-*.spec.ts, e2e/tests/billing-launch.spec.ts   # billing project; billing-launch
e2e/playwright.config.ts                 #   added to the serial billing-sales-closed specFile list
```

**Structure Decision**: the existing Phoenix monolith. Domain logic extends the `Fretmonk.Billing`
context in `lib/fretmonk/billing.ex` and `lib/fretmonk/billing/` (070/071's layout), tier values stay
in `lib/fretmonk/entitlements.ex`, team commands in `lib/fretmonk/release.ex` and `lib/mix/tasks/`;
web code in `lib/fretmonk_web/components/`, `lib/fretmonk_web/controllers/` and
`lib/fretmonk_web/live/`; tests in `test/fretmonk/` and `test/fretmonk_web/`; browser specs in
`e2e/tests/` under the existing `billing` group of `e2e/groups.json`.

## Complexity Tracking

One constitution deviation (Principle I, the session bound), recorded in the first row. Inherited and design items recorded for review:

| Item | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Principle I deviation: `Entitlements.for_session/2` falls back to the current tier once `now − mounted_at ≥ session_bound_ms/0` (default 4 h), so a Pro-only server check from a session still open after 4 h runs on Free (FR-012, R-13) | The spec's clarify answer and FR-012 require an upper bound so a tab left open cannot keep Pro forever; the bound is long enough that a real practice session finishes inside it. The bound never closes the session, never pushes a tier, and never refuses a fact: tools already loaded on the device keep working and facts stay untiered, so only a new Pro-only server check after 4 h sees the change | No bound (pure Principle I) lets one tab opened before the end keep Pro tools indefinitely, contradicting FR-012; ending the session at the bound interrupts practice, which Principle I forbids outright |
| Stripe assumed as the company (070's open operator item) | Conversion reads 070's applied payments | Unchanged by this feature; the adapter boundary still confines a change of company |
| `sales_state` row lock shared by the action and every sign-up (`FOR SHARE`) | Guarantees exactly one trial for a sign-up racing the opening (edge case) | Without it a sign-up committing during the opening's insert can end with no trial; the sweep would repair it only a minute later, visibly |
| Stored tier rewritten on close/reopen instead of read through the sales switch | Keeps 057's one-read-per-request design and makes "everyone Pro while closed" exact | Reading the switch in `Entitlements` adds a query per check; a process cache breaks test isolation |
| `pro_other` bucket in the team figures | The counts must sum to all accounts even while closed or before the action ran | Three buckets alone cannot classify an account on Pro by neither trial nor payment |

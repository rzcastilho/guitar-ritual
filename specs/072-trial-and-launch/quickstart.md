# Quickstart: validating the trial and the launch

Validation guide for [plan.md](./plan.md). Contracts: [launch-action.md](./contracts/launch-action.md),
[trial-api.md](./contracts/trial-api.md), [ui-and-routes.md](./contracts/ui-and-routes.md). Data:
[data-model.md](./data-model.md).

## Prerequisites

```bash
mise install                       # Elixir 1.20 / OTP 28, Node 24 from mise.toml
docker compose up --wait db        # PostgreSQL 18, pg_isready healthcheck
mix setup                          # deps, migrations (adds trials, sales_openings, sales_state.first_opened_at)
npm --prefix e2e ci                # Playwright 1.65.2, only for browser checks
```

Dev config needs the BRL prices and a seller name for the opening to succeed
(`config/dev.exs` or env vars read by `config/runtime.exs`, see `docs/operations/production-config.md`).
Google sign-in in dev/test uses the existing local fake provider; no real credentials.

## Manual walk-through (dev)

1. `mix phx.server`; sign in as two accounts (fake Google and email link). Both are Pro; no trial
   line, no "Fretmonk Pro" link, landing shows 056's "Free to start" wording; `/account/pro` is 404.
2. `mix sales.open --by "Dev"` (no `--terms-published`, no `--test-purchase-passed`) → `Refused, nothing
   changed. Missing: terms_statement, test_purchase_statement.`, exit 1. Unset the seller name and retry → `seller_name` also listed.
3. `mix sales.open --by "Dev" --terms-published --test-purchase-passed` → `Sales opened … Trials granted: 2 …`.
4. Reload: the announcement `#trial-announcement` shows; the menu shows "Pro trial, 14 days left";
   the landing page shows Free/Pro and four prices; the FAQ price answer mentions the trial. Dismiss
   the notice; reload; it stays gone, the menu line remains.
5. Run `mix sales.open --by "Dev" --terms-published --test-purchase-passed` again → `Sales already open since …`; no new email
   in `/dev/mailbox`.
6. Sign up a third account → "Pro trial, 14 days left", no announcement, no email.
7. `mix sales.close --by "Dev"` → plans page 404, no menu line; `mix sales.open … --terms-published --test-purchase-passed` →
   same days left as before closing; no second announcement.
8. `mix sales.status` → trials per state and email states.
9. `curl -H "authorization: Bearer $TEAM_TOKEN" localhost:4000/team/metrics | jq .tiers` → counts sum
   to `total`; `conversion_share.available` is `false` (no decided trials yet).

## Automated checks

| Scenario (spec) | Command |
|---|---|
| Opening preconditions, refusal names each item, idempotency, overlap, interruption/completion, 1,000 accounts twice (US2, SC-002, SC-011) | `mix test test/fretmonk/billing/launch_test.exs` |
| Sign-up grant, race with opening, linking does not grant, one trial per account, deletion erases, re-signup gets one (US1-1/5, US5, SC-007) | `mix test test/fretmonk/billing/trials_test.exs test/fretmonk/accounts_test.exs` |
| Desired tier incl. paid/grace/trial overlap and refund case (FR-017) | `mix test test/fretmonk/billing/tier_test.exs test/fretmonk/billing_test.exs` |
| Sweep: 72-hour email once, not when paid/paused/deleted, reopen with < 72 h left, end → Free with nothing deleted (US3, SC-003, SC-005) | `mix test test/fretmonk/billing/workers/trial_sweep_test.exs` |
| Email retry window: exactly one failure after 24 h, nothing later (FR-025) | `mix test test/fretmonk/billing/workers/deliver_trial_email_test.exs` |
| Conversion during trial and within 7 days; no days added (US4, FR-015) | `mix test test/fretmonk/billing/trials_test.exs` |
| Session bound and queued facts across the end instant (FR-012/013, SC-004) | `mix test test/fretmonk/entitlements_test.exs test/fretmonk/practice_test.exs test/fretmonk_web/live/practice_live_test.exs` |
| Team figures incl. 30.0 %, not available, split by origin, refusal without identity (US7, SC-010) | `mix test test/fretmonk/metrics_test.exs test/fretmonk_web/controllers/team_metrics_controller_test.exs` |
| Export has the trial; deletion leaves no trial row (FR-019, FR-022) | `mix test test/fretmonk/data_export_test.exs` |
| Menu line, announcement, dismiss, plans note, landing branches (US1, US6, US8) | `mix test test/fretmonk_web/components/account_menu_test.exs test/fretmonk_web/controllers/page_controller_test.exs test/fretmonk_web/controllers/trial_announcement_controller_test.exs test/fretmonk_web/live/pro_live_test.exs` |
| No route reaches `Launch` (US2-8) | `mix test test/fretmonk_web/router_test.exs` |
| Browser: opening action end to end, refusal, rerun, close/reopen pause | `npm --prefix e2e run test:only -- billing-launch` |
| Browser: new account trial line, days left, last 3 days, PT plural, screen reader text | `npm --prefix e2e run test:only -- billing-trial-menu` |
| Browser: announcement shown and dismissed, keyboard | `npm --prefix e2e run test:only -- billing-trial-announcement` |
| Browser: trial end → Free, daily loop works, session open across the end | `npm --prefix e2e run test:only -- billing-trial-end` |
| Browser: subscribe on day 5, note on plans page, line disappears | `npm --prefix e2e run test:only -- billing-trial-subscribe` |
| Browser: landing and FAQ with sales open in both languages | `npm --prefix e2e run test:only -- billing-trial-landing` |
| Browser: layout 320/1440 of the notice, menu line and landing tiers | `npm --prefix e2e run test:only -- billing-trial-layout` |
| Closed wording unchanged (regression) | `npm --prefix e2e run test:only -- landing-honest-free billing-sales-closed` |
| Groups still consistent | `npm --prefix e2e run check:groups -- --union` |
| **Final gate** | `scripts/check.sh fast` |

The full browser suite is not run here; CI runs it when the `e2e` label is added.

### Pre-merge manual verification

- Compare the landing page with sales open against `docs/system-design/screens/landing.png` at 1440
  and 320 points, both themes, and record the result in `docs/system-design/06-screens.md`.
- Compare the account menu with the trial line and the shell with `#trial-announcement` against the
  compositions recorded in `06-screens.md` section 8, at 1440 and 320 points.
- Read both emails in Portuguese and English in a real mail client (wording, dates, prices).

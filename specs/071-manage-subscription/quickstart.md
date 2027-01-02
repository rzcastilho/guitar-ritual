# Quickstart: validate manage, cancel and renew a subscription

Validation guide for feature 071. Contracts: [http-routes.md](./contracts/http-routes.md),
[billing-api.md](./contracts/billing-api.md); tables: [data-model.md](./data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (Elixir 1.20 / OTP 28, Node 24): `mise install`.
- PostgreSQL 18: `docker compose up --wait` (service `db`, port 5432, `pg_isready` healthcheck).
- `mix setup` (deps, `mix ecto.migrate` with the new `manage_subscriptions` migration, assets).
- Payments are simulated (`:simulated_payments` in dev/test/e2e); no real company credentials.
- Sales open for the session: `POST /__test__/sales {open: true}` (e2e server; the `/__test__` routes exist only where `:test_routes` is on: test and e2e) or
  `Fretmonk.Billing.Sales.put(true, "dev")` in `iex -S mix phx.server`; prices and seller name are set
  in `config/dev.exs` and `config/e2e.exs`.

## Manual walkthrough (dev server, `mix phx.server`)

1. Sign in with the fake Google provider, buy monthly by card on `/account/pro` through the simulator.
   The account menu now shows **Subscription**; `/account/subscription` shows plan, price, "Visa
   ending 4242", next charge date and one payment with a receipt (US1-1, US1-3).
2. Press **Cancel subscription** → the panel states the last Pro day, nothing more charged, nothing
   deleted → **Confirm cancellation**. Screen: "Pro until DATE", no next charge (US2-1, US2-2).
   **Keep my subscription** restores the next charge date (US2-4).
3. **Switch to yearly** → summary with full yearly price, currency, "nothing charged today", date =
   current period end → **Confirm switch**; **Keep my plan** undoes it (US4-1, US4-2, US4-4).
4. `POST /__test__/billing/renewal-failed` (e2e server) → the grace notice with end date and **Change card** appears
   live; tier stays Pro (US3-1). **Change card** → simulator setup page → accept → the failed charge
   is retried, the notice disappears, one new payment (US3-2, US5-2).
5. Close sales (`Sales.put(false, "dev")`): the screen still opens and cancelling still works
   (US1-5, US2-9). A never-paid account gets the not-found page at `/account/subscription` (US1-4).
6. Start `/account/delete` on a subscribed account: the subscription paragraph is shown (US6-1).
7. Switch the simulator down with a 6 s delay (`POST /__test__/payments/down {on: true, delay_ms: 6000}`, e2e server): the screen renders at once, then shows "last known";
   **Confirm cancellation** reports **not done** and "still active and will be charged on DATE"
   (US7-1, US7-2).

## Automated checks

| What | Command |
|---|---|
| Context: access rule, view, cancel/undo, switch, grace open/fix/expire, late payment, deletion, export, exactly-once | `mix test test/fretmonk/billing/subscription_management_test.exs test/fretmonk/billing/renewal_grace_test.exs` |
| Event reduction and application (new types) | `mix test test/fretmonk/billing/event_test.exs test/fretmonk/billing_test.exs` |
| Workers (expire graces, cancel ended/deleted, reconcile, emails once per event, locale fallback) | `mix test test/fretmonk/billing/workers` |
| Subscription and receipt LiveViews, menu, deletion notice | `mix test test/fretmonk_web/live/subscription_live_test.exs test/fretmonk_web/live/subscription_receipt_live_test.exs test/fretmonk_web/live/account_delete_live_test.exs test/fretmonk_web/shell_components_test.exs` |
| Data export (no card data, empty for never paid) | `mix test test/fretmonk/data_export_test.exs` |
| Browser: screen in both languages and per state | `npm --prefix e2e run test:only -- billing-subscription-screen` |
| Browser: cancel, undo, double press | `npm --prefix e2e run test:only -- billing-subscription-cancel` |
| Browser: failed renewal, grace, fix, expiry | `npm --prefix e2e run test:only -- billing-subscription-renewal` |
| Browser: switch plan | `npm --prefix e2e run test:only -- billing-subscription-switch` |
| Browser: change card | `npm --prefix e2e run test:only -- billing-subscription-card` |
| Browser: receipts (owner only, print) | `npm --prefix e2e run test:only -- billing-subscription-receipt` |
| Browser: company unavailable, practice unaffected | `npm --prefix e2e run test:only -- billing-subscription-provider-down` |
| Browser: deletion notice and export | `npm --prefix e2e run test:only -- billing-subscription-account` |
| Browser: layout 320–1920, 44-point targets, a11y | `npm --prefix e2e run test:only -- billing-subscription-layout` |
| Browser: sales closed (existing spec, affected by the menu change) | `npm --prefix e2e run test:only -- billing-sales-closed` |
| Conformance audit of the new routes | `npm --prefix e2e run test:only -- gallery-conformance-audit` |
| Group membership and size | `npm --prefix e2e run check:groups -- --union` |
| Final gate | `scripts/check.sh fast` |

Expected outcomes: all green; `check:groups` reports every new spec in the `billing` group and no
group over 400 tests.

# Quickstart: Subscribe to Pro (070)

Validation guide. Routes are in [contracts/http-routes.md](./contracts/http-routes.md), confirmation
rules in [contracts/webhook.md](./contracts/webhook.md), tables in [data-model.md](./data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (Elixir 1.20 / OTP 28, Node 24); `mise install` already done by the image.
- Database: `docker compose up --wait db` (PostgreSQL 18, port 5432, `pg_isready` healthcheck).
- `mix setup` (runs the new migration; `sales_state` is created **closed**).
- Dev and test use the simulated provider (`config :fretmonk, :simulated_payments, true`) and the
  placeholder BRL prices; no Stripe credentials are needed or present.

## Manual walk in dev

1. `mix phx.server`, sign in with the simulated Google.
2. Sales closed (default): the account menu has no Pro entry; `GET /account/pro` shows the 404 page.
3. Open sales for dev from IEx: `Fretmonk.Billing.Sales.put(true, "dev")` (dev config sets
   `cancel_in_product: true` only for local walks, like test). Reload: the menu gains "Fretmonk Pro".
4. Place the account on Free from IEx:
   `Fretmonk.Repo.update_all(Fretmonk.Accounts.User, set: [tier: :free])`.
5. On `/account/pro` choose yearly, USD: summary shows US$39, one year, next charge one year from today.
   Tick the age box, continue: the simulated company page opens; choose "Pay". Back on the product the
   page shows "being confirmed", then the confirmation without reload; tier is Pro.
6. Sign in as a second account on Free; choose "I am paying from Brazil", Pix, monthly: code, copy button, QR, R$ 19,90, 30-minute timer,
   the date Pro ends. Close the tab; from IEx trigger the simulated confirmation; reopen: Pro.
7. `mix billing.issues` lists nothing; send a forged confirmation through the simulator's test route
   and list again: one `forged` entry.

## Expected outcomes

| Scenario | Outcome |
|---|---|
| Sales closed | 404 on every `/account/pro*` route, no link or price anywhere (SC-007) |
| Same confirmation twice | one payment row, one email job, tier Pro once (SC-003) |
| Bad signature | `400`, no account change, one `forged` issue (SC-004) |
| Company down at continue | notice "nothing was charged", no purchase row |
| Pix code expired unpaid | purchase `expired`, offer "Make a new code" |
| Pix paid after expiry | Pro granted |
| Card subscriber opens page | "Your plan: Pro", no purchase button (SC-010) |

## Automated checks

| Check | Command |
|---|---|
| Billing context, period arithmetic, webhook verification, workers | `mix test test/fretmonk/billing_test.exs test/fretmonk/billing` |
| Webhook controller and test-support routes | `mix test test/fretmonk_web/controllers/payment_webhook_controller_test.exs` |
| Plans page LiveView (views, closed = 404, summary, age box, second purchase) | `mix test test/fretmonk_web/live/pro_live_test.exs` |
| Stop link | `mix test test/fretmonk_web/controllers/pro_reminder_off_controller_test.exs` |
| Entitlements prices and comparison | `mix test test/fretmonk/entitlements_test.exs` |
| Screen registry covers `/account/pro` | `mix test test/fretmonk_web/screen_registry_test.exs` |
| Browser: plans page, card, Pix, closed sales | `npm --prefix e2e run test:only -- billing-` |
| Browser: layout 320–1920 and conformance audit of `/account/pro` | `npm --prefix e2e run test:only -- billing-layout gallery-conformance-audit` |
| Landing keeps the free promise, no price while closed | `mix test test/fretmonk_web/honest_free_promise_test.exs` |
| Browser: account menu unchanged while closed | `npm --prefix e2e run test:only -- account-menu` |
| Groups stay valid with the new `billing` group | `npm --prefix e2e run check:groups -- --union` |
| Final gate | `scripts/check.sh fast` |

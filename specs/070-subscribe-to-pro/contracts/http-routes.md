# Contract: HTTP and LiveView routes (070)

All routes below exist in the router at all times but answer as a missing page (the standard 404 page,
same status and body as any unknown address) while `Billing.Sales.open?/0` is false, except the
webhook (§ 4) and the stop link (§ 5), which work whatever the sales state (FR-017).

## 1. `GET /account/pro` — plans page (`FretmonkWeb.ProLive`, live_action `:index`)

- Pipeline: `:browser`, then `RequireSalesOpen` (404 when closed, before any auth check), then the
  `:frame` live_session with `require_authenticated`. A visitor is redirected to
  `/sign-in?return_to=<this address with query>`.
- Query (all optional, validated against fixed values; anything else is ignored):
  `plan=monthly|yearly`, `brazil=1|0` (default `1` when the interface locale is `pt-BR`), `method=card|pix`
  (`pix` only with `brazil=1`). Kept in the URL by `push_patch` on every change (R-11). The age box is
  never in the URL.
- Views, chosen by `Billing.plan_view(scope)`:
  - `:offers` — comparison, offers, country choice, method choice, summary, age box, continue.
  - `:current` — "Your plan: Pro", plan, price, next charge date or end date; no purchase control (FR-018).
  - `:pix_pending` — the running Pix code (code, copy button, QR, amount, period, remaining time, end date).
  - `:confirming` — "Your payment is being confirmed" (no purchase control).
- Events:
  - `"choose"` `%{"plan", "brazil", "method"}` → recalculates the summary, `push_patch`.
  - `"continue"` `%{"age_confirmed" => "true", "pix_reminder_opt_in" => "true" | absent}` (the optional, unticked Pix reminder box; never kept in the URL) → `Billing.start_purchase(scope, choice)`:
    - card `{:ok, %{redirect_url: url}}` → `redirect(external: url)` to the company page;
    - pix `{:ok, purchase}` → view `:pix_pending`;
    - `{:error, :age_not_confirmed}` → field error, nothing started;
    - `{:error, :already_pro}` → notice "Your account is already on Pro" and view `:current`;
    - `{:error, :provider_unavailable}` / `:not_configured` → notice "Payment could not be started.
      Nothing was charged and nothing changed. Try again later.";
    - `{:error, :sales_closed}` → 404 on next navigation; notice-free refusal now.
  - `"new_pix_code"` → voids the current code and starts a new Pix purchase (same choice).
- PubSub `"billing:user:<id>"`: `{:purchase_updated, id}`, `{:tier_changed, tier}` → reload view.

## 2. `GET /account/pro/return?purchase=<id>` — back from the company page (live_action `:return`)

The purchase must belong to the signed-in account, else the page behaves as `:index`. Shows, by state:
`awaiting_payment` → `:confirming`; `paid` → the confirmation (plan, amount, currency, next charge or end
date); `refused` → "The payment did not go through. Try again or use another card." with the offers;
`cancelled` / `expired` → the offers as before (US2-6). Never starts a purchase by itself (FR-026).

## 3. Account menu entry

`FretmonkWeb.Components.AccountMenu` renders the link `#account-menu-pro` ("Fretmonk Pro" / "Fretmonk
Pro") to `/account/pro` only when sales are open. No banner, footer link or price anywhere else.

## 4. `POST /webhooks/payments/stripe` — payment confirmations

- Pipeline: no session, no CSRF, raw body kept (`FretmonkWeb.Plugs.RawBody` for this path only).
- Header `Stripe-Signature: t=<unix>,v1=<hex>[,v1=…]`. Verified per [webhook.md](./webhook.md).
- Answers: unverifiable → `400` empty body (+ `forged` issue); verified, new or repeated → `200 {}`.
  With no `STRIPE_WEBHOOK_SECRET` configured the route answers `404` (same as 063's email webhook).
- Never reads the sales state.

## 5. `GET /pro/reminders/off/:token` and `POST /pro/reminders/off/:token`

Same shape as spec 063 `ReminderOffController`: `GET` shows a confirmation with a button, `POST` sets
`pro_entitlements.pix_reminders_off_at`. No session needed, names no account data, one neutral page for
a token that matches nothing. Never changes Pro. Works whatever the sales state.

## 6. Test-support routes (compiled only with `:test_routes`; `:simulated_payments` for 6.2–6.4)

| Route | Effect |
|---|---|
| `POST /__test__/sales` `{open: bool}` | writes the `sales_state` row |
| `POST /__test__/payments/confirm` `{purchase_id, kind: "paid"\|"refused"\|"renewal", repeat?: n, delay_s?}` | the simulator sends a correctly signed event to § 4 |
| `POST /__test__/payments/forged` `{purchase_id}` | sends an event with a bad signature |
| `POST /__test__/payments/down` `{on: bool}` | the simulator answers every start with `:provider_unavailable` |
| `POST /__test__/payments/expire` `{purchase_id}` | expires the Pix code now |
| `POST /__test__/billing/paid-until` `{paid_until}` | sets the signed-in account's `pro_entitlements.paid_until` (Pix tail scenarios) |
| `GET /__simulated_payments/checkout/:session` and `POST …/decide` | the simulator's hosted card page (pay / refuse / leave), the stand-in for the company page |

The existing `POST /__test__/tier` places accounts on Free.

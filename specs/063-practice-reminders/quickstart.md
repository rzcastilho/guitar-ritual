# Quickstart: Practice reminders (063)

Validation guide. Contracts: [http-routes](./contracts/http-routes.md),
[ui-reminders](./contracts/ui-reminders.md), [email](./contracts/email.md),
[contexts](./contracts/contexts.md). Data: [data-model](./data-model.md).

## Prerequisites

```bash
mise install                       # Elixir 1.20 / OTP 28 / Node 24 from mise.toml
docker compose up --wait db        # PostgreSQL 18 on localhost:5432
mix deps.get                       # pulls swoosh and tz (new)
mix ecto.migrate                   # creates reminder_settings and reminder_days
npm --prefix e2e ci                # Playwright 1.65.2
```

No email credential is needed: dev and e2e use `Fretmonk.Reminders.FakeMailbox`, tests use
`Swoosh.Adapters.Test`.

## Manual walk (dev server)

1. `iex -S mix phx.server`, sign in with the simulated Google, create an active plan with 3 blocks
   (45 min) on today's weekday.
2. Open the account menu → **Reminders** (between the session-end animation control and "Export my
   data"). Expected: switch off, no time, no promise of email.
3. Turn on, keep 19:00 (or pick a time 15 minutes ahead), Save. Expected: status "Reminders on, at
   HH:MM (America/Sao Paulo)" announced; zone is the browser's.
4. At the chosen time (or `POST /__test__/reminders/clock` + `POST /__test__/reminders/dispatch` in
   e2e), `GET /__test__/reminders/mailbox` lists one email: plan name, "3 blocks", "45 min", the
   practice button and the turn-off link; headers carry `List-Unsubscribe` and
   `List-Unsubscribe-Post`.
5. Open the turn-off link in a private window. Expected: "Reminders are off", no name or address; open
   it again → same page. `/account/reminders` shows off with the time remembered.
6. Change the browser zone (DevTools → Sensors → Location → Tokyo) and reload `/account/reminders`.
   Expected: saved zone shown as in use and a "Use Asia/Tokyo" button.

## Automated checks

| Check | Command | Expected |
|---|---|---|
| Schedule (due instant, gap, ambiguous, local date) | `mix test test/fretmonk/reminders/schedule_test.exs` | pass |
| Eligibility (rest day, no plan, complete, partial, added block, other weekday, several plans) | `mix test test/fretmonk/reminders/eligibility_test.exs` | pass |
| Settings and context (defaults, step rule, armed_at, zone kept, use_zone, token stable, export, deletion cascade) | `mix test test/fretmonk/reminders_test.exs` | pass |
| Workers (dispatch window, one per day, retry, 2 h drop, time change while pending, deleted account, turned off, rejection count and stop, delivery reset, prune 30 days, tier independence) | `mix test test/fretmonk/reminders/workers` | pass |
| Email (both languages, plurals, escaping, truncation, headers, no forbidden content) | `mix test test/fretmonk/reminders/email_test.exs` | pass |
| Reminders screen LiveView (states, save, zone offer, menu link order) | `mix test test/fretmonk_web/live/reminders_live_test.exs` | pass |
| Turn-off routes and webhook (GET page, repeat, invalid, one-click POST, no session written, basic auth, 404 without secret) | `mix test test/fretmonk_web/controllers/reminder_off_controller_test.exs test/fretmonk_web/controllers/email_webhook_controller_test.exs` | pass |
| Screen registry and catalog parity | `mix test test/fretmonk_web/screen_registry_test.exs test/fretmonk_web/catalog_parity_test.exs` | pass |
| Data export includes reminders | `mix test test/fretmonk/data_export_test.exs` | pass |
| Browser: Reminders screen flow and zone offer | `npm --prefix e2e run test:only -- account-reminders.spec` | pass |
| Browser: email via fake mailbox and practice button through sign-in | `npm --prefix e2e run test:only -- account-reminders-email` | pass |
| Browser: turn-off link pages | `npm --prefix e2e run test:only -- account-reminders-off` | pass |
| Browser: layout at 320/1440, 44-point targets, a11y | `npm --prefix e2e run test:only -- account-reminders-layout` | pass |
| Browser: account menu still works | `npm --prefix e2e run test:only -- account-menu` | pass |
| Browser: conformance audit visits the new routes | `npm --prefix e2e run test:only -- gallery-conformance-audit` | pass |
| Groups | `npm --prefix e2e run check:groups -- --union` | pass, `account` under 400 |
| Final gate | `scripts/check.sh fast` | pass |

The full browser suite is not run in a session; CI runs it on the pull request with the `e2e` label.

import Config

# Production-like build for the Playwright suite (R-13): everything from prod,
# plus the simulated Google and the test-only routes.
import_config "prod.exs"

config :fretmonk,
  simulated_google: true,
  identity_provider: Fretmonk.Accounts.SimulatedGoogle,
  test_routes: true,
  # The Practice specs pin the browser clock to fixed days in December 2026, so the device
  # date check must accept them whatever the real date is.
  practice_date_window_days: 36_500

# Payments (spec 070): working BRL placeholders (R$ 19,90 and R$ 149), cancelling counted as present
# and the simulated company instead of Stripe
config :fretmonk, Fretmonk.Entitlements,
  prices: %{
    {:usd, :monthly} => 500,
    {:usd, :yearly} => 3900,
    {:brl, :monthly} => 1990,
    {:brl, :yearly} => 14900
  },
  # Spec 071: the seller named on receipts (a placeholder company)
  seller: %{name: "Fretmonk E2E Ltda", identification: "CNPJ 00.000.000/0001-00"}

config :fretmonk,
  cancel_in_product: true,
  simulated_payments: true

config :fretmonk, Fretmonk.Billing, provider: Fretmonk.Billing.SimulatedProvider

# Every Playwright request comes from 127.0.0.1: the existing specs must never get a 429. The
# limit specs use their own addresses (`x-e2e-client-ip`) and the test-only exhaust route.
config :fretmonk, FretmonkWeb.PublicPlanLimiter, limit: 100_000, window_s: 60

# YouTube lookups are served by the test-only routes of the e2e endpoint. The plain HTTP
# listener only redirects, so the lookup goes to the HTTPS one (self-signed certificate).
config :fretmonk, :youtube,
  oembed_url: "https://localhost:#{System.get_env("HTTPS_PORT", "443")}/__test__/youtube/oembed",
  thumbnail_base: "/__test__/youtube/thumb",
  req_options: [connect_options: [transport_opts: [verify: :verify_none]]]

# Reports are served by the test-only routes of the e2e endpoint (self-signed certificate)
config :fretmonk, Fretmonk.Reports,
  channel_url:
    "https://localhost:#{System.get_env("HTTPS_PORT", "443")}/__test__/reports/channel",
  req_options: [connect_options: [transport_opts: [verify: :verify_none]]]

# The browser suite runs the reminder jobs itself through `POST /__test__/reminders/dispatch`
# (spec 063, R-14): the reminders queue stays paused so a background worker never races it.
config :fretmonk, Oban,
  queues: [default: 10, metrics: 5, reports: 1, reminders: [limit: 5, paused: true]]

import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :fretmonk, Fretmonk.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "fretmonk_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :fretmonk, FretmonkWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "V5UlRoKP2vczczi/5evDDiBOHxY+8xY+B3cJOqmaV/0R4fXu9KLHSbtVrWJ6scjs",
  server: false

# Routes that raise on purpose, for the blocking-error log tests, plus the
# simulated Google
config :fretmonk,
  test_routes: true,
  simulated_google: true,
  identity_provider: Fretmonk.Accounts.SimulatedGoogle

# Back-channel calls of the real Google adapter go to Req.Test stubs
config :fretmonk,
  google_req_options: [plug: {Req.Test, Fretmonk.Accounts.Google}]

# The team push Mix tasks talk to Req.Test stubs
config :fretmonk, team_push_req_options: [plug: {Req.Test, Fretmonk.TeamPush}]

# Oban never runs jobs on its own in tests
# The daily PruneSessions cron entry is left out until that worker exists (T070),
# since Oban refuses to start with a crontab worker it cannot load.
config :fretmonk, Oban, testing: :manual, plugins: [Oban.Plugins.Pruner]

# Reminder emails are collected by Swoosh's test adapter
config :fretmonk, Fretmonk.Reminders.Mailer, adapter: Swoosh.Adapters.Test

# Sign-in links (spec 066): the production defaults, with a fixed sender and the Oban `sign_in`
# queue left to `Oban.Testing`
config :fretmonk, Fretmonk.Accounts.EmailSignIn,
  link_ttl: {15, :minute},
  resend_after: {60, :second},
  per_address_per_hour: 5,
  per_place_per_hour: 20,
  message_stream: "outbound",
  from_email: "no-reply@localhost"

# Linked sign-in methods (spec 067): the production defaults. A test that needs a shorter lifetime
# overrides it for its own run with `Application.put_env/3` (restored in `on_exit`) rather than
# changing them here, so the other tests keep the real windows.
config :fretmonk, Fretmonk.Accounts.SignInMethods,
  proof_ttl: {15, :minute},
  notice_ttl: {15, :minute}

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# YouTube lookups go to Req.Test stubs, with a short ceiling
config :fretmonk, :youtube,
  req_options: [plug: {Req.Test, Fretmonk.YouTube}],
  lookup_timeout: 800

# Team channel calls go to Req.Test stubs
config :fretmonk, Fretmonk.Reports,
  channel_url: "https://channel.test/reports",
  req_options: [plug: {Req.Test, Fretmonk.Reports.Channel}]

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
  seller: %{name: "Fretmonk Test Ltda", identification: "CNPJ 00.000.000/0001-00"},
  # Spec 072: the production trial values, fixed here so a test never depends on the environment
  trial_days: 14,
  trial_notice_hours: 72,
  session_bound_ms: 14_400_000,
  conversion_window_days: 7,
  email_retry_window_hours: 24

config :fretmonk,
  cancel_in_product: true,
  simulated_payments: true

config :fretmonk, Fretmonk.Billing, provider: Fretmonk.Billing.SimulatedProvider

# The real Stripe adapter talks to Req.Test stubs
config :fretmonk, Fretmonk.Billing.Stripe,
  secret_key: "sk_test_fretmonk",
  webhook_secret: "whsec_test_fretmonk",
  req_options: [plug: {Req.Test, Fretmonk.Billing.Stripe}]

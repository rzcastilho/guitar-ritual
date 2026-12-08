import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :guitar_ritual, GuitarRitual.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "guitar_ritual_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :guitar_ritual, GuitarRitualWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "V5UlRoKP2vczczi/5evDDiBOHxY+8xY+B3cJOqmaV/0R4fXu9KLHSbtVrWJ6scjs",
  server: false

# Routes that raise on purpose, for the blocking-error log tests, plus the
# simulated Google
config :guitar_ritual,
  test_routes: true,
  simulated_google: true,
  identity_provider: GuitarRitual.Accounts.SimulatedGoogle

# Back-channel calls of the real Google adapter go to Req.Test stubs
config :guitar_ritual,
  google_req_options: [plug: {Req.Test, GuitarRitual.Accounts.Google}]

# Oban never runs jobs on its own in tests
# The daily PruneSessions cron entry is left out until that worker exists (T070),
# since Oban refuses to start with a crontab worker it cannot load.
config :guitar_ritual, Oban, testing: :manual, plugins: [Oban.Plugins.Pruner]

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
config :guitar_ritual, :youtube,
  req_options: [plug: {Req.Test, GuitarRitual.YouTube}],
  lookup_timeout: 500

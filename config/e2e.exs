import Config

# Production-like build for the Playwright suite (R-13): everything from prod,
# plus the simulated Google and the test-only routes.
import_config "prod.exs"

config :guitar_ritual,
  simulated_google: true,
  identity_provider: GuitarRitual.Accounts.SimulatedGoogle,
  test_routes: true

import Config

# Production-like build for the Playwright suite (R-13): everything from prod,
# plus the simulated Google and the test-only routes.
import_config "prod.exs"

config :guitar_ritual,
  simulated_google: true,
  identity_provider: GuitarRitual.Accounts.SimulatedGoogle,
  test_routes: true

# YouTube lookups are served by the test-only routes of the e2e endpoint. The plain HTTP
# listener only redirects, so the lookup goes to the HTTPS one (self-signed certificate).
config :guitar_ritual, :youtube,
  oembed_url: "https://localhost:#{System.get_env("HTTPS_PORT", "443")}/__test__/youtube/oembed",
  thumbnail_base: "/__test__/youtube/thumb",
  req_options: [connect_options: [transport_opts: [verify: :verify_none]]]

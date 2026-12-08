# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :guitar_ritual,
  ecto_repos: [GuitarRitual.Repo],
  generators: [timestamp_type: :utc_datetime, binary_id: true]

# Configure the endpoint
config :guitar_ritual, GuitarRitualWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [
      html: GuitarRitualWeb.ErrorHTML,
      json: GuitarRitualWeb.ErrorJSON,
      text: GuitarRitualWeb.ErrorText
    ],
    layout: false
  ],
  pubsub_server: GuitarRitual.PubSub,
  live_view: [signing_salt: "DNDCATnE"]

# Background jobs
config :guitar_ritual, Oban,
  repo: GuitarRitual.Repo,
  queues: [default: 10],
  plugins: [
    Oban.Plugins.Pruner,
    # Expired sessions and old plan changes are pruned once a day
    {Oban.Plugins.Cron,
     crontab: [
       {"0 3 * * *", GuitarRitual.Accounts.Workers.PruneSessions},
       {"30 3 * * *", GuitarRitual.Plans.Workers.PruneChanges},
       {"45 3 * * *", GuitarRitual.Practice.Workers.PruneDayStates}
     ]}
  ]

# Sign-in and session lifetimes (data-model.md section 6)
config :guitar_ritual, GuitarRitual.Accounts,
  session_inactivity: {14, :day},
  session_renew_after: {1, :hour},
  attempt_ttl: {10, :minute}

# Alert when sign-in failures exceed the threshold within the window
config :guitar_ritual, GuitarRitual.Accounts.SignInMonitor,
  threshold: 10,
  window: {15, :minute}

# Identity provider (injectable); the simulated Google is off unless enabled per env
config :guitar_ritual, :identity_provider, GuitarRitual.Accounts.Google
config :guitar_ritual, :simulated_google, false

# Health check implementation (injectable so tests can simulate failures)
config :guitar_ritual, :health_checker, GuitarRitual.Health

# Test-only routes (blocking-error and simulated-Google support); enabled in test/e2e
config :guitar_ritual, :test_routes, false

# Encrypted-transport options are only set in production (config/runtime.exs)
config :guitar_ritual, :force_ssl, nil

# Session cookie `secure` flag, enabled in production
config :guitar_ritual, :secure_cookie, false

# Text catalog: pt-BR is the only locale of the product
config :gettext, :default_locale, "pt_BR"

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  guitar_ritual: [
    args:
      ~w(js/app.ts --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ],
  # Service worker: undigested and at the root so its scope can be "/"
  service_worker: [
    args: ~w(js/sw.ts --bundle --target=es2022 --outdir=../priv/static),
    cd: Path.expand("../assets", __DIR__)
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.3",
  guitar_ritual: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Never log credentials, exercise content or search text (research R-14)
config :phoenix, :filter_parameters, [
  "password",
  "secret",
  "token",
  "name",
  "instructions",
  "q",
  "exercise",
  "clip",
  "clips",
  "url",
  "notes",
  # plan changes carry the typed value (notes, durations) under this key
  "value",
  # practice facts carry the day's timers and block list (research R-16)
  "state",
  "blocks",
  # tempo facts carry the logged exercise name and tempo (008)
  "entry"
]

# YouTube oEmbed lookup for video clips (contracts/youtube-lookup.md)
config :guitar_ritual, :youtube,
  oembed_url: "https://www.youtube.com/oembed",
  thumbnail_base: "https://i.ytimg.com/vi",
  lookup_timeout: 3000,
  req_options: []

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"

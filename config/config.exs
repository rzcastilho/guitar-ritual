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
    formats: [html: GuitarRitualWeb.ErrorHTML, text: GuitarRitualWeb.ErrorText],
    layout: false
  ],
  pubsub_server: GuitarRitual.PubSub,
  live_view: [signing_salt: "DNDCATnE"]

# Background jobs (no workers ship in the skeleton)
config :guitar_ritual, Oban,
  repo: GuitarRitual.Repo,
  queues: [default: 10],
  plugins: [Oban.Plugins.Pruner]

# Health check implementation (injectable so tests can simulate failures)
config :guitar_ritual, :health_checker, GuitarRitual.Health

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

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"

# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :fretmonk,
  ecto_repos: [Fretmonk.Repo],
  generators: [timestamp_type: :utc_datetime, binary_id: true]

# Supported interface languages. The first entry is the source language and the runtime
# fallback; `default_language` is used when the browser lists no supported language.
config :fretmonk,
  languages: [
    %{code: "pt-BR", gettext: "pt_BR", content: "pt", native_name: "Português"},
    %{code: "en-US", gettext: "en", content: "en", native_name: "English"}
  ],
  default_language: "en-US"

# Configure the endpoint
config :fretmonk, FretmonkWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [
      html: FretmonkWeb.ErrorHTML,
      json: FretmonkWeb.ErrorJSON,
      text: FretmonkWeb.ErrorText
    ],
    layout: false
  ],
  pubsub_server: Fretmonk.PubSub,
  live_view: [signing_salt: "DNDCATnE"]

# Background jobs
config :fretmonk, Oban,
  repo: Fretmonk.Repo,
  queues: [
    default: 10,
    metrics: 5,
    reports: 1,
    reminders: 5,
    sign_in: 5,
    billing: 5,
    billing_email: 5
  ],
  plugins: [
    Oban.Plugins.Pruner,
    # Expired sessions and old plan changes are pruned once a day
    {Oban.Plugins.Cron,
     crontab: [
       {"0 3 * * *", Fretmonk.Accounts.Workers.PruneSessions},
       {"30 3 * * *", Fretmonk.Plans.Workers.PruneChanges},
       {"45 3 * * *", Fretmonk.Practice.Workers.PruneDayStates},
       # Alerts the team when reports wait too long in the outbox
       {"* * * * *", Fretmonk.Reports.Workers.CheckBacklog},
       # Practice reminders: the per-minute scan for due accounts, and the 30-day day-record prune
       {"* * * * *", Fretmonk.Reminders.Workers.Dispatch},
       {"0 4 * * *", Fretmonk.Reminders.Workers.PruneDays},
       # Sign-in links past their expiry and limit records older than an hour (spec 066, R-07)
       {"*/15 * * * *", Fretmonk.Accounts.Workers.PruneSignInRecords},
       # Paid periods that ran out and Pix codes past their time, each minute; Pix reminders hourly
       # (spec 070, billing-api.md "Workers")
       {"* * * * *", Fretmonk.Billing.Workers.EndPaidPeriods},
       {"* * * * *", Fretmonk.Billing.Workers.ExpirePixCodes},
       {"0 * * * *", Fretmonk.Billing.Workers.DispatchPixReminders},
       # Renewal graces whose last day passed without a payment (spec 071, R-05)
       {"* * * * *", Fretmonk.Billing.Workers.ExpireRenewalGraces},
       # Trials that reached their end, the 72-hour notice, emails to retry and trials missed at
       # sign-up (spec 072, R-04)
       {"* * * * *", Fretmonk.Billing.Workers.TrialSweep}
     ]}
  ]

# Time zone database, for the reminders' due instant in the account's saved zone (spec 063, R-03)
config :elixir, :time_zone_database, Tz.TimeZoneDatabase

# Reminder emails: the local fake mailbox by default; config/test.exs and config/runtime.exs
# select the test and Postmark adapters (spec 063, R-01, R-02)
config :fretmonk, Fretmonk.Reminders.Mailer, adapter: Fretmonk.Reminders.FakeMailbox
config :swoosh, :api_client, Swoosh.ApiClient.Req

# Sign in with email (spec 066, contracts/contexts.md "Configuration"): the message is sent through
# the reminders mailer. `from_email` and `message_stream` are set at runtime in production
# (SIGN_IN_FROM_EMAIL, SIGN_IN_MESSAGE_STREAM). `PruneSignInRecords` runs every 15 minutes.
config :fretmonk, Fretmonk.Accounts.EmailSignIn,
  link_ttl: {15, :minute},
  resend_after: {60, :second},
  per_address_per_hour: 5,
  per_place_per_hour: 20,
  message_stream: "outbound",
  from_email: nil

# Linked sign-in methods (spec 067, contracts/contexts.md "Configuration"): how long a fresh proof of
# identity lets a person add or remove a method, and how long a change notice may wait for delivery
# before it is dropped. No new environment variable or secret.
config :fretmonk, Fretmonk.Accounts.SignInMethods,
  proof_ttl: {15, :minute},
  notice_ttl: {15, :minute}

# Prices in minor units (spec 070, R-04): the only place the numbers live, read by
# `Fretmonk.Entitlements`. BRL is unset here, so sales cannot open until the team sets it.
config :fretmonk, Fretmonk.Entitlements,
  prices: %{
    {:usd, :monthly} => 500,
    {:usd, :yearly} => 3900,
    {:brl, :monthly} => nil,
    {:brl, :yearly} => nil
  },
  # Spec 071 (data-model.md § 8): a failed renewal keeps Pro for 7 days and the company retries at
  # least 3 times, the last within the final 24 hours; a screen waits 5 s for the company before it
  # says "not done". The seller named on receipts is unset here, so sales cannot open until the
  # team sets it (config/runtime.exs reads it from the environment in production).
  renewal_grace_days: 7,
  minimum_renewal_retries: 3,
  provider_wait_ms: 5_000,
  seller: %{name: nil, identification: nil},
  # Spec 072 (data-model.md § 4): a trial lasts 14 days and its ending is announced 72 hours ahead;
  # a session outlives a tier change for at most 4 hours; a payment up to 7 days after a trial
  # ended still counts as its conversion; a failed email is retried for 24 hours. config/runtime.exs
  # lets production override them by environment.
  trial_days: 14,
  trial_notice_hours: 72,
  session_bound_ms: 14_400_000,
  conversion_window_days: 7,
  email_retry_window_hours: 24

# Sales open only when in-product cancelling exists (spec 070, R-03); feature 071 delivers it
# (R-14). Sales still stay closed until the team opens them, sets the prices and the seller name.
config :fretmonk, :cancel_in_product, true

# Payments (spec 070, R-01, R-02): the company adapter is chosen per env (config/runtime.exs for
# prod, the simulator in dev/test/e2e); a Pix code is valid for 30 minutes.
config :fretmonk, Fretmonk.Billing,
  provider: Fretmonk.Billing.Stripe,
  pix_code_ttl_s: 1800

# The simulated payment company and its routes are compiled only where this is true
config :fretmonk, :simulated_payments, false

# Sign-in and session lifetimes (data-model.md section 6)
config :fretmonk, Fretmonk.Accounts,
  session_inactivity: {14, :day},
  session_renew_after: {1, :hour},
  attempt_ttl: {10, :minute}

# Alert when sign-in failures exceed the threshold within the window
config :fretmonk, Fretmonk.Accounts.SignInMonitor,
  threshold: 10,
  window: {15, :minute}

# Identity provider (injectable); the simulated Google is off unless enabled per env
config :fretmonk, :identity_provider, Fretmonk.Accounts.Google
config :fretmonk, :simulated_google, false

# Health check implementation (injectable so tests can simulate failures)
config :fretmonk, :health_checker, Fretmonk.Health

# Test-only routes (blocking-error and simulated-Google support); enabled in test/e2e
config :fretmonk, :test_routes, false

# Encrypted-transport options are only set in production (config/runtime.exs)
config :fretmonk, :force_ssl, nil

# Session cookie `secure` flag, enabled in production
config :fretmonk, :secure_cookie, false

# Text catalog: pt-BR is the only locale of the product
config :gettext, :default_locale, "pt_BR"

# File references without line numbers, so unrelated edits do not make the .pot stale
config :gettext, :write_reference_line_numbers, false

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  fretmonk: [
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
  fretmonk: [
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
  "email",
  "name",
  "instructions",
  "q",
  "exercise",
  "clip",
  "clips",
  "audio_items",
  "audio",
  "url",
  "notes",
  "tablature",
  "fretboard",
  # plan changes carry the typed value (notes, durations) under this key
  "value",
  # practice facts carry the day's timers and block list (research R-16)
  "state",
  "blocks",
  # tempo facts carry the logged exercise name and tempo (008)
  "entry"
]

# Publication reports forwarded to the team channel (data-model.md section 7)
config :fretmonk, Fretmonk.Reports,
  channel: Fretmonk.Reports.Channel.Http,
  channel_url: nil,
  channel_token: nil,
  req_options: [],
  simulate: :succeed,
  rate_max: 10,
  rate_window_s: 86_400,
  alert_count: 10,
  alert_age_s: 3_600

# YouTube oEmbed lookup for video clips (contracts/youtube-lookup.md)
config :fretmonk, :youtube,
  oembed_url: "https://www.youtube.com/oembed",
  thumbnail_base: "https://i.ytimg.com/vi",
  lookup_timeout: 3000,
  req_options: []

# Plan pages a visitor may read: openings allowed per client address in a sliding window (spec 059,
# FR-023). The one place the numbers live; config/e2e.exs raises the limit for the browser suite.
config :fretmonk, FretmonkWeb.PublicPlanLimiter, limit: 60, window_s: 60

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"

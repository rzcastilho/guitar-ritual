import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/fretmonk start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :fretmonk, FretmonkWeb.Endpoint, server: true
end

# The test endpoint keeps the port from config/test.exs
if config_env() != :test do
  config :fretmonk, FretmonkWeb.Endpoint,
    http: [port: String.to_integer(System.get_env("PORT", "4000"))]
end

# Header that carries the client address behind a trusted proxy (Fly.io: `fly-client-ip`); unset,
# the peer address is used. `X-Forwarded-For` is never read (spec 059, FR-023).
config :fretmonk, :client_ip_header, System.get_env("CLIENT_IP_HEADER")

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :fretmonk, FretmonkWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        # Gettext translations
        ~r"priv/gettext/.*\.po$"E,
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/fretmonk_web/router\.ex$"E,
        ~r"lib/fretmonk_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() in [:prod, :e2e] do
  truthy? = fn name, default -> System.get_env(name, default) in ~w(true 1) end

  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host =
    System.get_env("PHX_HOST") ||
      raise "environment variable PHX_HOST is missing (the public host name)."

  maybe_ipv6 = if truthy?.("ECTO_IPV6", "false"), do: [:inet6], else: []

  config :fretmonk, Fretmonk.Repo,
    ssl: truthy?.("DATABASE_SSL", "true"),
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    socket_options: maybe_ipv6

  # Optional: the simulated Google is used when these are unset
  config :fretmonk, Fretmonk.Accounts.Google,
    client_id: System.get_env("GOOGLE_CLIENT_ID"),
    client_secret: System.get_env("GOOGLE_CLIENT_SECRET")

  # Team channel for publication reports; e2e keeps the test route unless a URL is given
  report_channel =
    [
      channel_url: System.get_env("REPORT_CHANNEL_URL"),
      channel_token: System.get_env("REPORT_CHANNEL_TOKEN")
    ]
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)

  config :fretmonk, Fretmonk.Reports, report_channel

  # Reminder emails (spec 063, R-01): Postmark when a server token is set. Without one, prod gets
  # the NotConfigured adapter (every send is a temporary error, so reminders are dropped at 2 h)
  # and a boot warning (reminders and sign-in links); FakeMailbox is never selected in prod. e2e keeps the FakeMailbox default.
  postmark_token = System.get_env("POSTMARK_SERVER_TOKEN")
  reminder_from_email = System.get_env("REMINDER_FROM_EMAIL")

  if postmark_token && is_nil(reminder_from_email) do
    raise """
    environment variable REMINDER_FROM_EMAIL is missing.
    It is the sender address of reminder emails and is required when POSTMARK_SERVER_TOKEN is set.
    """
  end

  config :fretmonk, Fretmonk.Reminders,
    from_email: reminder_from_email || "reminders@#{host}",
    message_stream: System.get_env("POSTMARK_MESSAGE_STREAM", "reminders"),
    webhook_secret: System.get_env("POSTMARK_WEBHOOK_SECRET")

  # Sign-in links (spec 066): same mailer, own sender and a transactional stream
  config :fretmonk, Fretmonk.Accounts.EmailSignIn,
    from_email: System.get_env("SIGN_IN_FROM_EMAIL") || reminder_from_email || "no-reply@#{host}",
    message_stream: System.get_env("SIGN_IN_MESSAGE_STREAM", "outbound")

  # Payments (spec 070, R-01): Stripe in prod; unset keys leave the company "not configured", which
  # refuses to start a purchase. e2e keeps the simulated company from config/e2e.exs. The API base
  # is optional, for a stand-in server.
  stripe_settings =
    [
      secret_key: System.get_env("STRIPE_SECRET_KEY"),
      webhook_secret: System.get_env("STRIPE_WEBHOOK_SECRET"),
      api_base: System.get_env("STRIPE_API_BASE")
    ]
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)

  config :fretmonk, Fretmonk.Billing.Stripe, stripe_settings

  if config_env() == :prod do
    config :fretmonk, Fretmonk.Billing, provider: Fretmonk.Billing.Stripe
  end

  # Seller named on receipts (spec 071, FR-004). Unset, the seller name stays nil and sales cannot
  # open; the grace, retry and wait values are in config/config.exs.
  seller_name = System.get_env("SELLER_NAME")

  if seller_name do
    config :fretmonk, Fretmonk.Entitlements,
      seller: %{name: seller_name, identification: System.get_env("SELLER_IDENTIFICATION")}
  end

  # Trial values (spec 072, R-16): the defaults are in config/config.exs; the team changes one with
  # an environment variable and a restart. An unset variable leaves the default; a value that is
  # not a positive integer stops the start rather than silently changing a promise made to users.
  trial_overrides =
    [
      trial_days: "TRIAL_DAYS",
      trial_notice_hours: "TRIAL_NOTICE_HOURS",
      session_bound_ms: "SESSION_BOUND_MS",
      conversion_window_days: "TRIAL_CONVERSION_WINDOW_DAYS",
      email_retry_window_hours: "EMAIL_RETRY_WINDOW_HOURS"
    ]
    |> Enum.flat_map(fn {key, variable} ->
      case System.get_env(variable) do
        nil ->
          []

        raw ->
          case Integer.parse(raw) do
            {value, ""} when value > 0 ->
              [{key, value}]

            _ ->
              raise "environment variable #{variable} must be a positive integer, got #{inspect(raw)}"
          end
      end
    end)

  if trial_overrides != [] do
    config :fretmonk, Fretmonk.Entitlements, trial_overrides
  end

  cond do
    postmark_token ->
      config :fretmonk, Fretmonk.Reminders.Mailer,
        adapter: Swoosh.Adapters.Postmark,
        api_key: postmark_token

    config_env() == :prod ->
      config :fretmonk, Fretmonk.Reminders.Mailer, adapter: Fretmonk.Reminders.NotConfigured

      IO.warn(
        "POSTMARK_SERVER_TOKEN is not set: reminder emails and sign-in links will not be sent",
        []
      )

    true ->
      :ok
  end

  # In-app TLS: when a certificate is configured the endpoint also listens on
  # HTTPS_PORT, while the plain `http` listener (PORT) only redirects (R-06).
  tls_cert = System.get_env("TLS_CERT_PATH")
  tls_key = System.get_env("TLS_KEY_PATH")
  https_port = String.to_integer(System.get_env("HTTPS_PORT", "443"))
  in_app_tls? = tls_cert != nil and tls_key != nil

  # Public port of the HTTPS address, used for generated URLs and redirects.
  public_port = if in_app_tls?, do: https_port, else: 443
  redirect_host = if public_port == 443, do: host, else: "#{host}:#{public_port}"

  endpoint_https =
    if in_app_tls? do
      [
        https: [
          ip: {0, 0, 0, 0, 0, 0, 0, 0},
          port: https_port,
          cipher_suite: :strong,
          certfile: tls_cert,
          keyfile: tls_key
        ]
      ]
    else
      []
    end

  config :fretmonk,
         FretmonkWeb.Endpoint,
         [
           url: [host: host, port: public_port, scheme: "https"],
           http: [
             # IPv6 and all interfaces; PORT was applied above.
             ip: {0, 0, 0, 0, 0, 0, 0, 0},
             port: String.to_integer(System.get_env("PORT", "4000"))
           ],
           check_origin: ["//#{host}"],
           secret_key_base: secret_key_base
         ] ++ endpoint_https

  # Opt-in: requests for any other host (alternate domains) get a redirect to PHX_HOST.
  config :fretmonk,
         :canonical_host,
         if(truthy?.("CANONICAL_HOST_REDIRECT", "false"), do: host, else: nil)

  # X-Forwarded-Proto is spoofable, so it is trusted only when a proxy in front
  # terminates TLS and the operator says so.
  config :fretmonk, :force_ssl,
    hsts: true,
    host: redirect_host,
    rewrite_on: if(truthy?.("TRUST_FORWARDED_PROTO", "false"), do: [:x_forwarded_proto], else: [])
end

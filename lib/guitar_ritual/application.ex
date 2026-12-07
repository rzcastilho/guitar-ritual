defmodule GuitarRitual.Application do
  @moduledoc false

  use Application

  require Logger

  @simulated_google Application.compile_env(:guitar_ritual, :simulated_google, false)

  @impl true
  def start(_type, _args) do
    GuitarRitual.Observability.ErrorReporter.attach()
    log_missing_credentials(simulated_build?())

    children =
      [
        GuitarRitualWeb.Telemetry,
        GuitarRitual.Repo,
        {Phoenix.PubSub, name: GuitarRitual.PubSub},
        {Oban, Application.fetch_env!(:guitar_ritual, Oban)},
        GuitarRitual.Accounts.SignInMonitor
      ] ++
        simulated_google_children() ++
        [
          # Start to serve requests, typically the last entry
          GuitarRitualWeb.Endpoint
        ]

    opts = [strategy: :one_for_one, name: GuitarRitual.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @doc """
  Logs `google_credentials_missing` once when this build talks to the real Google
  and its credentials are unset; the app still boots and serves (R-14, FR-020).
  """
  def log_missing_credentials(simulated?) do
    if not simulated? and not GuitarRitual.Accounts.Google.configured?() do
      Logger.error("google_credentials_missing", event: "google_credentials_missing")
    end

    :ok
  end

  # Behind a call so the type checker does not narrow to this build's value.
  defp simulated_build?, do: Enum.fetch!([@simulated_google], 0)

  # The simulated Google exists only in builds compiled with it (R-02).
  if @simulated_google do
    defp simulated_google_children, do: [GuitarRitual.Accounts.SimulatedGoogle.Store]
  else
    defp simulated_google_children, do: []
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    GuitarRitualWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end

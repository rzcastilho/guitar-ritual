defmodule GuitarRitual.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    GuitarRitual.Observability.ErrorReporter.attach()

    children = [
      GuitarRitualWeb.Telemetry,
      GuitarRitual.Repo,
      {Phoenix.PubSub, name: GuitarRitual.PubSub},
      {Oban, Application.fetch_env!(:guitar_ritual, Oban)},
      # Start to serve requests, typically the last entry
      GuitarRitualWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: GuitarRitual.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    GuitarRitualWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end

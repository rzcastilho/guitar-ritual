defmodule Fretmonk.Application do
  @moduledoc false

  use Application

  require Logger

  @simulated_google Application.compile_env(:fretmonk, :simulated_google, false)
  @simulated_payments Application.compile_env(:fretmonk, :simulated_payments, false)

  @impl true
  def start(_type, _args) do
    Fretmonk.Observability.ErrorReporter.attach()
    log_missing_credentials(simulated_build?())

    children =
      [
        FretmonkWeb.Telemetry,
        Fretmonk.Repo,
        {Phoenix.PubSub, name: Fretmonk.PubSub},
        {Oban, Application.fetch_env!(:fretmonk, Oban)},
        Fretmonk.Accounts.SignInMonitor
      ] ++
        simulated_google_children() ++
        simulated_payments_children() ++
        report_channel_children() ++
        reminder_mailbox_children() ++
        [
          FretmonkWeb.PublicPlanLimiter,
          # Start to serve requests, typically the last entry
          FretmonkWeb.Endpoint
        ]

    opts = [strategy: :one_for_one, name: Fretmonk.Supervisor]

    with {:ok, _pid} = started <- Supervisor.start_link(children, opts) do
      Fretmonk.Reports.log_channel_config()
      started
    end
  end

  @doc """
  Logs `google_credentials_missing` once when this build talks to the real Google
  and its credentials are unset; the app still boots and serves (R-14, FR-020).
  """
  def log_missing_credentials(simulated?) do
    if not simulated? and not Fretmonk.Accounts.Google.configured?() do
      Logger.error("google_credentials_missing", event: "google_credentials_missing")
    end

    :ok
  end

  # Behind a call so the type checker does not narrow to this build's value.
  defp simulated_build?, do: Enum.fetch!([@simulated_google], 0)

  # The simulated Google exists only in builds compiled with it (R-02).
  if @simulated_google do
    defp simulated_google_children, do: [Fretmonk.Accounts.SimulatedGoogle.Store]
  else
    defp simulated_google_children, do: []
  end

  # The simulated payment company exists only in builds compiled with it (spec 070, R-01).
  if @simulated_payments do
    defp simulated_payments_children, do: [Fretmonk.Billing.SimulatedProvider.Store]
  else
    defp simulated_payments_children, do: []
  end

  # The recording team endpoint exists only where the test-only routes are compiled in.
  if Application.compile_env(:fretmonk, :test_routes, false) do
    defp report_channel_children, do: [FretmonkWeb.TestSupport.ReportChannel]
  else
    defp report_channel_children, do: []
  end

  # The in-memory mailbox runs only where it is the configured reminder mail adapter (dev, e2e).
  defp reminder_mailbox_children do
    if Fretmonk.Reminders.FakeMailbox.configured?(),
      do: [Fretmonk.Reminders.FakeMailbox],
      else: []
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    FretmonkWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end

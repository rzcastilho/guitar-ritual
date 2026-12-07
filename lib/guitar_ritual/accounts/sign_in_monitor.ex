defmodule GuitarRitual.Accounts.SignInMonitor do
  @moduledoc """
  Counts failed sign-ins in a rolling window and raises one alert per spike
  (FR-018, SC-008, R-10, data-model.md § 5).

  Only `provider_error`, `rejected` and `account_error` failures are recorded;
  cancellations never reach the monitor. The alert is an error-level log entry
  with `alert: true`. After alerting the monitor stays quiet until the count has
  stayed at or under the threshold for one full window.
  """
  use GenServer

  require Logger

  alias GuitarRitual.Clock

  @counted ~w(provider_error rejected account_error)a

  @type category :: :provider_error | :rejected | :account_error

  ## Client

  @doc """
  Starts the monitor. Options: `:name` (default the module, `nil` for none),
  `:threshold` and `:window` (`{amount, unit}` or seconds), which default to the
  application configuration.
  """
  def start_link(opts \\ []) do
    {name, opts} = Keyword.pop(opts, :name, __MODULE__)
    gen_opts = if name, do: [name: name], else: []
    GenServer.start_link(__MODULE__, opts, gen_opts)
  end

  @doc "Records a counted failure of `category`; `at` is a `DateTime` (default now)."
  @spec record_failure(GenServer.server(), category, DateTime.t()) :: :ok
  def record_failure(server \\ __MODULE__, category, at \\ Clock.utc_now())
      when category in @counted do
    GenServer.call(server, {:failure, at})
  end

  ## Server

  @impl true
  def init(opts) do
    config = Application.get_env(:guitar_ritual, __MODULE__, [])

    {:ok,
     %{
       failures: :queue.new(),
       armed?: true,
       last_above_at: nil,
       threshold: Keyword.get(opts, :threshold, Keyword.get(config, :threshold, 10)),
       window:
         opts |> Keyword.get(:window, Keyword.get(config, :window, {15, :minute})) |> seconds()
     }}
  end

  @impl true
  def handle_call({:failure, at}, _from, state) do
    failures = state.failures |> prune(at, state.window) |> then(&:queue.in(at, &1))
    count = :queue.len(failures)
    state = state |> Map.put(:failures, failures) |> rearm(count, at)

    {:reply, :ok, if(count > state.threshold, do: alert(state, count, at), else: state)}
  end

  defp prune(queue, now, window) do
    case :queue.peek(queue) do
      {:value, oldest} ->
        if DateTime.diff(now, oldest) >= window,
          do: queue |> :queue.drop() |> prune(now, window),
          else: queue

      :empty ->
        queue
    end
  end

  defp rearm(%{armed?: false} = state, count, now) do
    if count <= state.threshold and DateTime.diff(now, state.last_above_at) >= state.window,
      do: %{state | armed?: true},
      else: state
  end

  defp rearm(state, _count, _now), do: state

  defp alert(state, count, now) do
    if state.armed? do
      Logger.error("sign_in_failure_spike",
        event: "sign_in_failure_spike",
        alert: true,
        count: count,
        window_seconds: state.window
      )
    end

    %{state | armed?: false, last_above_at: now}
  end

  defp seconds({amount, :minute}), do: amount * 60
  defp seconds({amount, :second}), do: amount
  defp seconds(seconds) when is_integer(seconds), do: seconds
end

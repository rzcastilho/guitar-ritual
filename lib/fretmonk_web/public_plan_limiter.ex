defmodule FretmonkWeb.PublicPlanLimiter do
  @moduledoc """
  Sliding-window limit on how many pages one client address may open (spec 059, FR-023,
  data-model.md § 4; spec 060, FR-021, data-model.md § 3).

  There are two buckets, `:plan_page` (the plan pages) and `:gallery_list` (the public gallery
  list); the same limit and window apply to each `{bucket, address}` on its own, so one bucket
  being exhausted never refuses the other.

  The hits live in a public `:ordered_set` ETS table keyed by
  `{{bucket, address}, monotonic_us, unique}`; they are never persisted and never logged, and a
  sweep every 10 seconds deletes the ones older than the window (FR-022). Reads and writes of a
  hit go through this process, so the count and the insert are one step.

  The limit and the window are read from `config :fretmonk, #{inspect(__MODULE__)}` on each call.
  """
  use GenServer

  @table :public_plan_hits
  @sweep_every_ms 10_000
  @buckets [:plan_page, :gallery_list]

  @type address :: :inet.ip_address()
  @type bucket :: :plan_page | :gallery_list

  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @doc """
  Records one opening in `bucket` from `address`: `:ok` while the address is below the limit,
  `{:limited, retry_after_s}` (1..window) when it is not; a refused opening is not recorded.
  `hit/1` is `hit(:plan_page, address)`.
  """
  @spec hit(bucket(), address()) :: :ok | {:limited, pos_integer()}
  def hit(bucket, address) when bucket in @buckets,
    do: GenServer.call(__MODULE__, {:hit, {bucket, address}, now_us()})

  @spec hit(address()) :: :ok | {:limited, pos_integer()}
  def hit(address), do: hit(:plan_page, address)

  @doc false
  def hit(bucket, address, now_us) when bucket in @buckets,
    do: GenServer.call(__MODULE__, {:hit, {bucket, address}, now_us})

  @doc "Test-only: forgets every hit."
  def reset, do: GenServer.call(__MODULE__, :reset)

  @doc "Test-only: records `limit` hits in `bucket` for `address`, so its next opening there is refused."
  @spec exhaust(bucket(), address()) :: :ok
  def exhaust(bucket, address) when bucket in @buckets,
    do: GenServer.call(__MODULE__, {:exhaust, {bucket, address}, now_us()})

  @doc "Test-only: `exhaust(:plan_page, address)`."
  @spec exhaust(address()) :: :ok
  def exhaust(address), do: exhaust(:plan_page, address)

  @doc false
  def sweep(now_us), do: GenServer.call(__MODULE__, {:sweep, now_us})

  @doc false
  def table, do: @table

  @impl true
  def init(_opts) do
    :ets.new(@table, [:ordered_set, :public, :named_table])
    schedule_sweep()
    {:ok, nil}
  end

  @impl true
  def handle_call({:hit, key, now}, _from, state),
    do: {:reply, record(key, now), state}

  def handle_call({:exhaust, key, now}, _from, state) do
    for _ <- 1..limit(), do: insert(key, now)
    {:reply, :ok, state}
  end

  def handle_call({:sweep, now}, _from, state), do: {:reply, delete_older(now), state}

  def handle_call(:reset, _from, state) do
    :ets.delete_all_objects(@table)
    {:reply, :ok, state}
  end

  @impl true
  def handle_info(:sweep, state) do
    delete_older(now_us())
    schedule_sweep()
    {:noreply, state}
  end

  # `key` is `{bucket, address}`.
  defp record(key, now) do
    times = in_window(key, now)

    if length(times) < limit() do
      insert(key, now)
      :ok
    else
      oldest = hd(times)
      {:limited, max(1, ceil((oldest + window_us() - now) / 1_000_000))}
    end
  end

  # Timestamps of the hits of `key` inside the window, oldest first (key order).
  defp in_window(key, now) do
    cutoff = now - window_us()
    :ets.select(@table, [{{{key, :"$1", :_}}, [{:>, :"$1", cutoff}], [:"$1"]}])
  end

  defp insert(key, now),
    do: :ets.insert(@table, {{key, now, System.unique_integer([:monotonic])}})

  defp delete_older(now) do
    cutoff = now - window_us()
    :ets.select_delete(@table, [{{{:_, :"$1", :_}}, [{:"=<", :"$1", cutoff}], [true]}])
    :ok
  end

  defp schedule_sweep, do: Process.send_after(self(), :sweep, @sweep_every_ms)

  defp now_us, do: System.monotonic_time(:microsecond)
  defp limit, do: Keyword.fetch!(config(), :limit)
  defp window_us, do: Keyword.fetch!(config(), :window_s) * 1_000_000
  defp config, do: Application.fetch_env!(:fretmonk, __MODULE__)
end

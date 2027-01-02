# Compiled only with the simulated payments (see `SimulatedProvider`).
if Application.compile_env(:fretmonk, :simulated_payments, false) do
  defmodule Fretmonk.Billing.SimulatedProvider.Store do
    @moduledoc """
    What the simulated payment company remembers: the sessions and payments it made up, the calls
    it received (`void`, `cancel_subscription`, and the subscription management calls of spec 071),
    its own copy of each subscription (status, cancel flag, period end, schedule, card short form),
    the "down" switch and an injected delay. Tests and the e2e routes read and reset it.
    """
    use Agent

    @empty %{sessions: %{}, calls: [], down?: false, delay_ms: 0, subscriptions: %{}}

    def start_link(_opts), do: Agent.start_link(fn -> @empty end, name: __MODULE__)

    @doc "Forgets everything and switches the company back up."
    def reset, do: Agent.update(__MODULE__, fn _ -> @empty end)

    @doc "Remembers the session or payment made up under `ref`."
    def put_session(ref, data), do: Agent.update(__MODULE__, &put_in(&1.sessions[ref], data))

    @doc "The session or payment made up under `ref`, or `nil`."
    def get_session(ref), do: Agent.get(__MODULE__, & &1.sessions[ref])

    @doc "Records a call (`:void` with a purchase id, `:cancel_subscription` with a reference)."
    def record(kind, value),
      do: Agent.update(__MODULE__, &%{&1 | calls: &1.calls ++ [{kind, value}]})

    @doc "The recorded calls, oldest first."
    def calls, do: Agent.get(__MODULE__, & &1.calls)

    @doc "The recorded calls of one `kind`, values only."
    def calls(kind), do: for({^kind, value} <- calls(), do: value)

    @doc "Switches the company down (`true`) or up (`false`)."
    def set_down(down?) when is_boolean(down?),
      do: Agent.update(__MODULE__, &%{&1 | down?: down?})

    @doc "Whether the company answers `{:error, :provider_unavailable}`."
    def down?, do: Agent.get(__MODULE__, & &1.down?)

    @doc "Makes every call wait `ms` before it answers, to test the bounded wait (FR-022)."
    def set_delay(ms) when is_integer(ms) and ms >= 0,
      do: Agent.update(__MODULE__, &%{&1 | delay_ms: ms})

    @doc "The injected delay in milliseconds."
    def delay_ms, do: Agent.get(__MODULE__, & &1.delay_ms)

    @doc """
    The company's copy of the subscription under `ref`, or `nil` when it never heard of it. The
    copy is what `fetch_subscription/1` answers and what the management calls change.
    """
    def get_subscription(ref), do: Agent.get(__MODULE__, & &1.subscriptions[ref])

    @doc "Creates or changes the company's copy of a subscription; `attrs` are merged in."
    def put_subscription(ref, attrs) when is_map(attrs) do
      Agent.update(__MODULE__, fn state ->
        update_in(
          state.subscriptions,
          &Map.update(&1, ref, attrs, fn copy -> Map.merge(copy, attrs) end)
        )
      end)
    end

    @doc "Every copy, keyed by subscription reference."
    def subscriptions, do: Agent.get(__MODULE__, & &1.subscriptions)
  end
end

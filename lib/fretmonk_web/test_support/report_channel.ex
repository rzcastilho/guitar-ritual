# Compiled only where the test-only routes exist (test, e2e).
if Application.compile_env(:fretmonk, :test_routes, false) do
  defmodule FretmonkWeb.TestSupport.ReportChannel do
    @moduledoc """
    Records the bodies the simulated team endpoint receives and whether it is failing
    (contracts/contexts.md § 5).
    """
    use Agent

    def start_link(_opts),
      do: Agent.start_link(fn -> %{failing: false, deliveries: []} end, name: __MODULE__)

    @doc "Records a delivery; `:ok` when the endpoint is up, `:error` while failing."
    def record(body) do
      Agent.get_and_update(__MODULE__, fn
        %{failing: true} = state -> {:error, state}
        state -> {:ok, %{state | deliveries: state.deliveries ++ [body]}}
      end)
    end

    def set_failing(failing?), do: Agent.update(__MODULE__, &%{&1 | failing: failing?})

    def deliveries(publication_id \\ nil) do
      Agent.get(__MODULE__, fn %{deliveries: deliveries} ->
        if publication_id,
          do: Enum.filter(deliveries, &(&1["publication"]["id"] == publication_id)),
          else: deliveries
      end)
    end

    def clear, do: Agent.update(__MODULE__, &%{&1 | deliveries: []})
  end
end

# Compiled only with the simulated Google (see `SimulatedGoogle`).
if Application.compile_env(:guitar_ritual, :simulated_google, false) do
  defmodule GuitarRitual.Accounts.SimulatedGoogle.Store do
    @moduledoc """
    One-time authorization codes issued by the simulated Google. A code can be
    redeemed once; unknown and already redeemed codes are indistinguishable.
    """
    use Agent

    def start_link(_opts), do: Agent.start_link(fn -> %{} end, name: __MODULE__)

    @doc "Issues a code for `grant` (`identity`, `nonce`, `code_challenge`)."
    def issue(grant) do
      code = Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false)
      Agent.update(__MODULE__, &Map.put(&1, code, grant))
      code
    end

    @doc "Redeems `code` exactly once."
    def redeem(code) do
      Agent.get_and_update(__MODULE__, fn codes ->
        case Map.pop(codes, code) do
          {nil, codes} -> {:error, codes}
          {grant, codes} -> {{:ok, grant}, codes}
        end
      end)
    end
  end
end

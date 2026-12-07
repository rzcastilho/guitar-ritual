defmodule GuitarRitual.Exercises.FaultInjection do
  @moduledoc """
  Test seam that makes the next exercise save fail once (R-06).

  Only builds with `:test_routes` carry the real seam; elsewhere `maybe_fail!/0`
  is a no-op.
  """

  if Application.compile_env(:guitar_ritual, :test_routes, false) do
    @key {__MODULE__, :armed}

    @doc "Arms the seam: the next `maybe_fail!/0` raises once."
    def fail_next_save!, do: :persistent_term.put(@key, true)

    @doc "Raises `DBConnection.ConnectionError` once after `fail_next_save!/0`."
    def maybe_fail! do
      if :persistent_term.get(@key, false) do
        :persistent_term.put(@key, false)
        raise DBConnection.ConnectionError, "injected save failure"
      end

      :ok
    end
  else
    @doc false
    def fail_next_save!, do: :ok

    @doc false
    def maybe_fail!, do: :ok
  end
end

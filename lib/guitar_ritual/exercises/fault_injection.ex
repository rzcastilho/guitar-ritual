defmodule GuitarRitual.Exercises.FaultInjection do
  @moduledoc """
  Test seam that makes the next save fail once (R-06).

  Keys name the seam: `:exercise_save` (the default), `:plan_change`, `:practice_fact`
  and `:theme_save` (the account theme preference). Only builds with
  `:test_routes` carry the real seam; elsewhere the functions are no-ops.
  """

  if Application.compile_env(:guitar_ritual, :test_routes, false) do
    @doc "Arms the exercise-save seam: the next `maybe_fail!/0` raises once."
    def fail_next_save!, do: fail_next!(:exercise_save)

    @doc "Raises `DBConnection.ConnectionError` once after `fail_next_save!/0`."
    def maybe_fail!, do: maybe_fail!(:exercise_save)

    @doc "Arms the seam `key`: the next `maybe_fail!(key)` raises once."
    def fail_next!(key), do: :persistent_term.put({__MODULE__, key}, true)

    @doc "Raises `DBConnection.ConnectionError` once after `fail_next!(key)`."
    def maybe_fail!(key) do
      if :persistent_term.get({__MODULE__, key}, false) do
        :persistent_term.put({__MODULE__, key}, false)
        raise DBConnection.ConnectionError, "injected #{key} failure"
      end

      :ok
    end
  else
    @doc false
    def fail_next_save!, do: :ok

    @doc false
    def maybe_fail!, do: :ok

    @doc false
    def fail_next!(_key), do: :ok

    @doc false
    def maybe_fail!(_key), do: :ok
  end
end

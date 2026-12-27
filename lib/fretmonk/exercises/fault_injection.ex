defmodule Fretmonk.Exercises.FaultInjection do
  @moduledoc """
  Test seam that makes the next save fail once (R-06).

  Keys name the seam: `:exercise_save` (the default), `:exercise_delete` (the next exercise
  deletion from the list or the editor), `:plan_change`, `:practice_fact`, `:theme_save`
  (the account theme preference), and the plan-copy seams `:plan_copy_exercises` (after the
  exercise copies), `:plan_copy_plan` (after the plan row) and `:plan_copy_blocks` (after the
  blocks). The data-export seam `:data_export` is armed per user (`fail_next!/2`,
  `delay_next!/3`) and read by the export builder and controller. The usage-measurement seams are `:metrics_enqueue` (the next `Metrics.record/3`
  fails before scheduling) and `:metrics_write` (the next `RecordEvent.perform/1` fails); the feature-use seam `:feature_use_write` makes the next
  `POST /metrics/feature-use` of the armed user answer `503` once. Load seams use the key `{:load, screen}` with
  `screen` one of `"exercises"`, `"plan"`, `"practice"`: `fail_next!/1` makes the next load fail once
  and `delay_next!/2` makes it sleep once (`maybe_delay!/1`). Only builds with
  `:test_routes` carry the real seam; elsewhere the functions are no-ops.

  `fail_next!/2` arms a seam for one user only, so that parallel e2e specs do not consume
  each other's fault; `maybe_fail!/2` honours both that and the global arm of `fail_next!/1`.
  """

  if Application.compile_env(:fretmonk, :test_routes, false) do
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
        raise DBConnection.ConnectionError, "injected #{inspect(key)} failure"
      end

      :ok
    end

    @doc "Arms the seam `key` for `user_id` only: their next `maybe_fail!(key, user_id)` raises once."
    def fail_next!(key, user_id), do: fail_next!({key, user_id})

    @doc "Raises once after `fail_next!(key)` or `fail_next!(key, user_id)`."
    def maybe_fail!(key, user_id) do
      maybe_fail!(key)
      maybe_fail!({key, user_id})
    end

    @doc "Arms the delay of seam `key`: the next `maybe_delay!(key)` sleeps `ms` once."
    def delay_next!(key, ms) when is_integer(ms) and ms >= 0,
      do: :persistent_term.put({__MODULE__, :delay, key}, ms)

    @doc "Arms the delay of seam `key` for `user_id` only."
    def delay_next!(key, user_id, ms), do: delay_next!({key, user_id}, ms)

    @doc "Sleeps once for a delay armed by `delay_next!/2` or `delay_next!/3`."
    def maybe_delay!(key, user_id) do
      maybe_delay!(key)
      maybe_delay!({key, user_id})
    end

    @doc "Sleeps once for the delay armed by `delay_next!(key, ms)`, then disarms it."
    def maybe_delay!(key) do
      case :persistent_term.get({__MODULE__, :delay, key}, nil) do
        nil ->
          :ok

        ms ->
          :persistent_term.put({__MODULE__, :delay, key}, nil)
          Process.sleep(ms)
      end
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

    @doc false
    def fail_next!(_key, _user_id), do: :ok

    @doc false
    def maybe_fail!(_key, _user_id), do: :ok

    @doc false
    def delay_next!(_key, _ms), do: :ok

    @doc false
    def maybe_delay!(_key), do: :ok

    @doc false
    def delay_next!(_key, _user_id, _ms), do: :ok

    @doc false
    def maybe_delay!(_key, _user_id), do: :ok
  end
end

defmodule GuitarRitual.Health do
  @moduledoc """
  Health check behind `GET /health` (contracts/observability.md).

  `check/0` answers `:up` only when the configured checker (`:health_checker`,
  injectable in tests) succeeds within a 3 s budget; a failing, raising or
  slow checker answers `:down`.
  """

  @budget_ms 3_000
  @query_timeout_ms 2_000

  @doc "Default checker: a trivial query bounded by its own 2 s timeout."
  def ping do
    case GuitarRitual.Repo.query("SELECT 1", [], timeout: @query_timeout_ms) do
      {:ok, _} -> :ok
      _ -> :error
    end
  end

  @spec check() :: :up | :down
  def check do
    checker = Application.get_env(:guitar_ritual, :health_checker, __MODULE__)

    task =
      Task.async(fn ->
        try do
          checker.ping()
        catch
          _kind, _reason -> :error
        end
      end)

    case Task.yield(task, @budget_ms) || Task.shutdown(task, :brutal_kill) do
      {:ok, :ok} -> :up
      _ -> :down
    end
  end
end

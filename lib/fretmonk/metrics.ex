defmodule Fretmonk.Metrics do
  @moduledoc """
  Anonymous usage events for the team (feature 029).

  `record/3` schedules the write in a background job after the caller's action has committed;
  a failure to measure never reaches the user.
  """

  require Logger

  alias Fretmonk.Clock
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Metrics.Workers.RecordEvent
  alias Fretmonk.Repo

  @event_types [:account_created, :session_completed, :tempo_logged, :plan_copied]

  @doc "The allowed event types."
  @spec event_types() :: [atom()]
  def event_types, do: @event_types

  @doc """
  Schedules one event. Always returns `:ok`: any failure is logged without identifiers and
  the event is lost.
  """
  @spec record(Ecto.UUID.t(), atom(), Date.t()) :: :ok
  def record(account_id, type, %Date{} = date) when type in @event_types do
    FaultInjection.maybe_fail!(:metrics_enqueue)

    %{
      "id" => Ecto.UUID.generate(),
      "account_id" => account_id,
      "type" => Atom.to_string(type),
      "date" => Date.to_iso8601(date)
    }
    |> RecordEvent.new()
    |> Oban.insert()
    |> case do
      {:ok, _job} -> :ok
      _error -> Logger.warning("usage event could not be scheduled")
    end

    :ok
  rescue
    _ -> warn_lost()
  catch
    _, _ -> warn_lost()
  end

  defp warn_lost do
    Logger.warning("usage event could not be scheduled")
    :ok
  end

  @periods 12

  @doc """
  The four signals for the team, computed from stored rows (data-model.md § 5).

  `today` (a UTC `Date`) defaults to the current UTC date; tests pin it. Ratios and percents are
  `Decimal` (or `nil` when there is nothing to divide by); the JSON view converts them.
  """
  @spec signals(Date.t()) :: map()
  def signals(today \\ nil) do
    today = today || DateTime.to_date(Clock.utc_now())

    %{
      as_of: today,
      consistency: %{weeks: consistency(today)},
      tempo_progress: tempo_progress(),
      retention: %{cohorts: retention(today)},
      growth: %{months: growth(today)}
    }
  end

  defp consistency(today) do
    """
    SELECT w.week_start,
           count(e.id),
           count(DISTINCT e.account_id),
           round(count(e.id)::numeric / NULLIF(count(DISTINCT e.account_id), 0), 2)
      FROM (SELECT date_trunc('week', $1::date)::date - n * 7 AS week_start
              FROM generate_series(0, #{@periods - 1}) AS n) w
      LEFT JOIN usage_events e
        ON e.type = 'session_completed' AND e.date >= w.week_start AND e.date < w.week_start + 7
     GROUP BY w.week_start
     ORDER BY w.week_start DESC
    """
    |> query!([today])
    |> Enum.map(fn [week_start, sessions, active, ratio] ->
      %{
        week_start: week_start,
        sessions: sessions,
        active_users: active,
        sessions_per_active_user: ratio
      }
    end)
  end

  defp tempo_progress do
    """
    WITH pairs AS (
      SELECT (array_agg(t.bpm ORDER BY t.logged_at, t.id))[1] AS first_bpm,
             (array_agg(t.bpm ORDER BY t.logged_at DESC, t.id DESC))[1] AS last_bpm,
             max(x.default_target_bpm) AS target
        FROM practice_tempo_entries t
        JOIN exercises x ON x.id = t.exercise_id
       WHERE t.deleted_at IS NULL AND x.default_target_bpm > 0
       GROUP BY t.user_id, t.exercise_id
      HAVING count(*) >= 2
    ), progress AS (
      SELECT (last_bpm - first_bpm) * 100.0 / target AS percent FROM pairs
    )
    SELECT count(*),
           round(avg(percent), 1),
           round((percentile_cont(0.5) WITHIN GROUP (ORDER BY percent::float8))::numeric, 1)
      FROM progress
    """
    |> query!([])
    |> case do
      [[pairs, mean, median]] -> %{pairs: pairs, mean_percent: mean, median_percent: median}
    end
  end

  defp retention(today) do
    """
    SELECT m.month,
           count(s.id),
           count(s.id) FILTER (WHERE s.date + 37 < $1::date),
           count(s.id) FILTER (
             WHERE s.date + 37 < $1::date
               AND EXISTS (SELECT 1 FROM usage_events x
                            WHERE x.account_id = s.account_id AND x.type = 'session_completed'
                              AND x.date BETWEEN s.date + 30 AND s.date + 37))
      FROM (SELECT (date_trunc('month', $1::date) - n * interval '1 month')::date AS month
              FROM generate_series(0, #{@periods - 1}) AS n) m
      LEFT JOIN usage_events s
        ON s.type = 'account_created' AND s.date >= m.month
       AND s.date < m.month + interval '1 month'
     GROUP BY m.month
     ORDER BY m.month DESC
    """
    |> query!([today])
    |> Enum.map(fn [month, size, matured, retained] ->
      %{
        month: month,
        cohort_size: size,
        matured: matured,
        retained: retained,
        retention_percent: percent(retained, matured)
      }
    end)
  end

  defp growth(today) do
    """
    SELECT m.month, count(e.id)
      FROM (SELECT (date_trunc('month', $1::date) - n * interval '1 month')::date AS month
              FROM generate_series(0, #{@periods - 1}) AS n) m
      LEFT JOIN usage_events e
        ON e.type = 'account_created' AND e.date >= m.month
       AND e.date < m.month + interval '1 month'
     GROUP BY m.month
     ORDER BY m.month DESC
    """
    |> query!([today])
    |> Enum.map(fn [month, accounts] -> %{month: month, accounts: accounts} end)
  end

  defp percent(_retained, 0), do: nil

  defp percent(retained, matured) do
    retained
    |> Decimal.new()
    |> Decimal.mult(100)
    |> Decimal.div(matured)
    |> Decimal.round(1, :half_up)
  end

  defp query!(sql, params), do: Repo.query!(sql, params, log: false).rows
end

defmodule Fretmonk.Metrics do
  @moduledoc """
  Anonymous usage events for the team (feature 029).

  `record/3` schedules the write in a background job after the caller's action has committed;
  a failure to measure never reaches the user.
  """

  require Logger

  alias Fretmonk.Clock
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Metrics.FeatureUse
  alias Fretmonk.Metrics.Workers.RecordEvent
  alias Fretmonk.Metrics.Workers.RecordFeatureUse
  alias Fretmonk.Repo

  @event_types [:account_created, :session_completed, :tempo_logged, :plan_copied]

  # Closed list of advanced features (data-model.md § 2). Order = order of the metrics answer.
  # Adding a name: append here and to the TypeScript `FeatureName` union; no migration.
  @features [
    :speed_trainer,
    :note_reader,
    :recorder,
    :backing_audio,
    :speed_control,
    :tab_variation_switching,
    :fretboard_editing,
    :multiple_active_plans,
    :older_history
  ]
  @feature_names Map.new(@features, &{Atom.to_string(&1), &1})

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

  @doc "The closed list of feature names, in the order of the metrics answer."
  @spec features() :: [atom()]
  def features, do: @features

  @doc """
  Stores "this account used this feature on this day" (data-model.md § Validation rules).

  `feature` and `date` come from the device, so they are validated here: `feature` must be one
  of `features/0` (name or atom), `date` an ISO 8601 date (or `Date`) within
  `today - 30 .. today + 1`, and the account must still exist. `today` is the server UTC date.
  Returns `:stored`, `:duplicate` (the same account, feature and day is already stored) or
  `:ignored`; a database failure raises.
  """
  @spec record_feature_use(term(), term(), term(), Date.t() | nil) ::
          :stored | :duplicate | :ignored
  def record_feature_use(account_id, feature, date, today \\ nil) do
    today = today || DateTime.to_date(Clock.utc_now())

    with {:ok, account_id} <- cast_account_id(account_id),
         {:ok, feature} <- cast_feature(feature),
         {:ok, date} <- cast_date(date),
         true <- in_window?(date, today) do
      insert_feature_use(account_id, feature, date)
    else
      _ -> :ignored
    end
  end

  @doc """
  Schedules `record_feature_use/4` in a background job for server-side triggers (`older_history`).
  Unique per account, feature and date for 24 h. Always returns `:ok`: a failure to schedule is
  logged without identifiers and the fact is lost.
  """
  @spec record_feature_use_later(Ecto.UUID.t(), atom(), Date.t()) :: :ok
  def record_feature_use_later(account_id, feature, %Date{} = date) when feature in @features do
    %{
      "account_id" => account_id,
      "feature" => Atom.to_string(feature),
      "date" => Date.to_iso8601(date)
    }
    |> RecordFeatureUse.new()
    |> Oban.insert()
    |> case do
      {:ok, _job} -> :ok
      _error -> Logger.warning("feature use could not be scheduled")
    end

    :ok
  rescue
    _ -> warn_feature_use_lost()
  catch
    _, _ -> warn_feature_use_lost()
  end

  defp warn_feature_use_lost do
    Logger.warning("feature use could not be scheduled")
    :ok
  end

  defp cast_account_id(id) when is_binary(id), do: Ecto.UUID.cast(id)
  defp cast_account_id(_), do: :error

  defp cast_feature(feature) when is_binary(feature), do: Map.fetch(@feature_names, feature)
  defp cast_feature(feature) when feature in @features, do: {:ok, feature}
  defp cast_feature(_), do: :error

  defp cast_date(%Date{} = date), do: {:ok, date}
  defp cast_date(date) when is_binary(date), do: Date.from_iso8601(date)
  defp cast_date(_), do: :error

  defp in_window?(date, today),
    do:
      Date.compare(date, Date.add(today, -30)) != :lt and
        Date.compare(date, Date.add(today, 1)) != :gt

  # The `users` row is locked FOR KEY SHARE so a concurrent account deletion cannot slip between
  # the check and the insert and leave a row under the real id (the anonymization trigger runs
  # in that deletion).
  defp insert_feature_use(account_id, feature, date) do
    {:ok, result} =
      Repo.transaction(fn ->
        %{rows: locked} =
          Repo.query!(
            "SELECT 1 FROM users WHERE id = $1 FOR KEY SHARE",
            [Ecto.UUID.dump!(account_id)],
            log: false
          )

        case locked do
          [] ->
            :ignored

          _ ->
            case Repo.insert_all(
                   FeatureUse,
                   [%{account_id: account_id, feature: feature, date: date}],
                   on_conflict: :nothing,
                   log: false
                 ) do
              {1, _} -> :stored
              {0, _} -> :duplicate
            end
        end
      end)

    result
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
      growth: %{months: growth(today)},
      feature_use: %{weeks: feature_use(today)},
      tiers: tiers(Clock.utc_now())
    }
  end

  # Accounts by tier and trial conversion (data-model.md § 6). Counts only: no id, email or name
  # leaves the queries. `pro_subscribed` is a paid period covering now on an account not on trial;
  # `pro_other` is whatever else is on Pro (sales closed, or created while closed).
  defp tiers(now) do
    [[on_trial, pro_subscribed, free, total]] =
      """
      SELECT count(*) FILTER (WHERE u.tier = 'pro' AND t.state = 'running'),
             count(*) FILTER (WHERE u.tier = 'pro' AND t.state IS DISTINCT FROM 'running'
                                AND e.paid_until > $1),
             count(*) FILTER (WHERE u.tier = 'free'),
             count(*)
        FROM users u
        LEFT JOIN trials t ON t.user_id = u.id
        LEFT JOIN pro_entitlements e ON e.user_id = u.id
      """
      |> query!([now])

    per_origin =
      """
      SELECT t.origin,
             count(*) FILTER (WHERE t.state = 'converted'
                                OR t.state = 'ended' AND t.ends_at + interval '7 days' <= $1),
             count(*) FILTER (WHERE t.state <> 'converted'
                                AND NOT (t.state = 'ended' AND t.ends_at + interval '7 days' <= $1)),
             count(*) FILTER (WHERE t.state = 'converted')
        FROM trials t
       GROUP BY t.origin
      """
      |> query!([now])
      |> Map.new(fn [origin, decided, undecided, converted] ->
        {origin, %{decided: decided, undecided: undecided, converted: converted}}
      end)

    empty = %{decided: 0, undecided: 0, converted: 0}
    at_opening = Map.get(per_origin, "at_opening", empty)
    at_sign_up = Map.get(per_origin, "at_sign_up", empty)
    all = Map.merge(at_opening, at_sign_up, fn _key, a, b -> a + b end)

    %{
      accounts: %{
        on_trial: on_trial,
        free: free,
        pro_subscribed: pro_subscribed,
        pro_other: total - on_trial - pro_subscribed - free,
        total: total
      },
      trials: %{
        all: with_share(all),
        at_opening: with_share(at_opening),
        at_sign_up: with_share(at_sign_up)
      }
    }
  end

  defp with_share(%{decided: decided, converted: converted} = counts),
    do: Map.put(counts, :conversion_share, percent(converted, decided))

  # 12 weeks x 9 features, always all 108 cells (data-model.md § 4). Active accounts are the union
  # of accounts with a completed session and accounts with any feature-use row that week.
  defp feature_use(today) do
    """
    WITH w AS (
      SELECT date_trunc('week', $1::date)::date - n * 7 AS week_start
        FROM generate_series(0, #{@periods - 1}) AS n
    ), active AS (
      SELECT w.week_start, count(DISTINCT a.account_id) AS accounts
        FROM w
        LEFT JOIN (SELECT account_id, date FROM usage_events WHERE type = 'session_completed'
                   UNION ALL
                   SELECT account_id, date FROM feature_use_events) a
          ON a.date >= w.week_start AND a.date < w.week_start + 7
       GROUP BY w.week_start
    )
    SELECT w.week_start, active.accounts, f.name, count(DISTINCT u.account_id)
      FROM w
      JOIN active ON active.week_start = w.week_start
     CROSS JOIN unnest($2::text[]) WITH ORDINALITY AS f(name, ord)
      LEFT JOIN feature_use_events u
        ON u.feature = f.name AND u.date >= w.week_start AND u.date < w.week_start + 7
     GROUP BY w.week_start, active.accounts, f.name, f.ord
     ORDER BY w.week_start DESC, f.ord
    """
    |> query!([today, Enum.map(@features, &Atom.to_string/1)])
    |> Enum.chunk_by(fn [week_start, _active, _name, _accounts] -> week_start end)
    |> Enum.map(fn [[week_start, active | _] | _] = rows ->
      %{
        week_start: week_start,
        active_accounts: active,
        features:
          Enum.map(rows, fn [_week, _active, name, accounts] ->
            %{feature: name, accounts: accounts, share_percent: percent(accounts, active)}
          end)
      }
    end)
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

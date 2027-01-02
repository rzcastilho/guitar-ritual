defmodule Fretmonk.Progress do
  @moduledoc """
  Read-only context behind the weekly progress screen: week resolution, weekly totals,
  the seven-day chart and per-exercise tempo rows (contracts/progress-context.md).

  Every Repo call uses `log: false`: names are user content. All time zone arithmetic runs in
  PostgreSQL (research.md R-04), so results never depend on the server or session zone.
  """

  import Ecto.Query, only: [from: 2]

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Exercises.{Exercise, NameKey}
  alias Fretmonk.Plans
  alias Fretmonk.Plans.{Block, Plan}
  alias Fretmonk.Practice.{CompletedSession, TempoEntry}
  alias Fretmonk.Progress.{Meter, Sample, Streak}
  alias Fretmonk.{Clock, Entitlements, Practice, Repo}

  @repo_opts [log: false]
  @fallback_zone "America/Sao_Paulo"
  @chart_height 140
  @min_bar_height 4

  @type day :: %{
          weekday: 1..7,
          minutes: non_neg_integer(),
          bar_height: 0..140,
          show_value?: boolean(),
          today?: boolean()
        }

  @type summary :: %{
          mode: :real | :sample,
          minutes: non_neg_integer(),
          sessions: non_neg_integer(),
          tempos: non_neg_integer(),
          days: [day()],
          today_weekday: 1..7 | nil,
          current?: boolean(),
          empty?: boolean()
        }

  @type row :: %{
          key: String.t(),
          name: String.t(),
          deleted?: boolean(),
          first: pos_integer(),
          last: pos_integer(),
          entries: pos_integer(),
          first_at: DateTime.t(),
          target: pos_integer() | nil,
          remaining: pos_integer() | nil,
          reached?: boolean() | nil,
          fill: 0..100 | nil
        }

  @type week :: %{
          zone: String.t(),
          today: Date.t(),
          monday: Date.t(),
          sunday: Date.t(),
          today_weekday: 1..7 | nil,
          current?: boolean()
        }

  @doc """
  Resolves the zone, today's date and the Monday-to-Sunday week from raw device values.

  An unknown, empty or `nil` zone falls back to `America/Sao_Paulo`; a missing, malformed or
  out-of-window `today` falls back to the server clock converted to the zone in PostgreSQL.
  """
  @spec resolve_week(Scope.t(), String.t() | nil, String.t() | nil) :: week()
  def resolve_week(%Scope{}, time_zone, today) do
    zone = resolve_zone(time_zone)
    today = resolve_today(today, zone)
    weekday = Date.day_of_week(today)
    monday = Date.add(today, 1 - weekday)

    %{
      zone: zone,
      today: today,
      monday: monday,
      sunday: Date.add(monday, 6),
      today_weekday: weekday,
      current?: true
    }
  end

  @doc """
  The week whose Monday is the given date, keeping the base week's `zone` and `today`.

  The caller guarantees the date is a Monday within bounds (see `normalize_week/4`).
  """
  @spec week_for(week(), Date.t()) :: week()
  def week_for(base, %Date{} = monday) do
    current? = monday == base.monday

    %{
      zone: base.zone,
      today: base.today,
      monday: monday,
      sunday: Date.add(monday, 6),
      today_weekday: if(current?, do: base.today_weekday),
      current?: current?
    }
  end

  @doc """
  The oldest Monday the account may open: the base week's Monday minus `limit - 1` weeks, or
  `nil` when the history is unlimited (Pro). Free's limit of 4 gives the current Monday minus 21
  days (feature 068, R-09). The limit is read from `Fretmonk.Entitlements`.
  """
  @spec history_floor(Scope.t(), week()) :: Date.t() | nil
  def history_floor(%Scope{} = scope, base) do
    case Entitlements.limit(scope, :history_weeks) do
      :unlimited -> nil
      weeks -> Date.add(base.monday, -7 * (weeks - 1))
    end
  end

  @doc """
  Maps the `week` URL parameter to a Monday within `[earliest, base.monday]`.

  Returns `{monday, canonical?, visibility}`; `canonical?` is false when the address should be
  rewritten (the current week's address is `/progress`, so its ISO string is not canonical).
  `visibility` is `:beyond_limit` when the Monday is older than `floor` (see `history_floor/2`),
  else `:visible`; the caller must not query a `:beyond_limit` week.
  """
  @spec normalize_week(String.t() | nil, week(), Date.t(), Date.t() | nil) ::
          {Date.t(), boolean(), :visible | :beyond_limit}
  def normalize_week(param, base, earliest, floor) do
    {monday, canonical?} = clamp_week(param, base, earliest)

    visibility =
      if floor != nil and Date.compare(monday, floor) == :lt, do: :beyond_limit, else: :visible

    {monday, canonical?, visibility}
  end

  defp clamp_week(nil, base, _earliest), do: {base.monday, true}

  defp clamp_week(param, base, earliest) when is_binary(param) do
    case Date.from_iso8601(param) do
      {:ok, date} ->
        monday = Date.beginning_of_week(date, :monday)

        cond do
          Date.compare(monday, base.monday) != :lt -> {base.monday, false}
          Date.compare(monday, earliest) == :lt -> {earliest, false}
          true -> {monday, monday == date}
        end

      {:error, _} ->
        {base.monday, false}
    end
  end

  defp clamp_week(_param, base, _earliest), do: {base.monday, false}

  @doc """
  Monday (in the week's zone) of the earliest of sign-up, first completed session and first
  non-deleted tempo entry, never later than the base week's Monday.
  """
  @spec earliest_monday(Scope.t(), week()) :: Date.t()
  def earliest_monday(%Scope{user: user}, base) do
    %{rows: [[date]]} =
      Repo.query!(
        """
        SELECT least(
          (SELECT ((u.inserted_at AT TIME ZONE 'UTC') AT TIME ZONE $2::text)::date
             FROM users u WHERE u.id = $1),
          (SELECT min(s.date) FROM practice_sessions s WHERE s.user_id = $1),
          (SELECT min(((t.logged_at AT TIME ZONE 'UTC') AT TIME ZONE $2::text)::date)
             FROM practice_tempo_entries t
            WHERE t.user_id = $1 AND t.deleted_at IS NULL)
        )
        """,
        [Ecto.UUID.dump!(user.id), base.zone],
        @repo_opts
      )

    earliest = if date, do: Date.beginning_of_week(date, :monday), else: base.monday
    Enum.min([earliest, base.monday], Date)
  end

  @doc """
  The week's totals and the seven-day chart.

  Users with no completed session and no non-deleted tempo entry, ever, get the fixed sample
  week (`mode: :sample`) with the real `today_weekday`. Otherwise sessions use their stored local `date`; tempo entries are bucketed by their UTC `logged_at`
  converted to the week's zone in PostgreSQL, ignoring soft-deleted entries.
  """
  @spec week_summary(Scope.t(), week()) :: summary()
  def week_summary(%Scope{} = scope, week) do
    if has_data?(scope), do: real_summary(scope, week), else: sample_summary(week)
  end

  @doc "Whether the user has any completed session or any non-deleted tempo entry, ever."
  @spec has_data?(Scope.t()) :: boolean()
  def has_data?(%Scope{user: user}) do
    Repo.exists?(from(s in CompletedSession, where: s.user_id == ^user.id), @repo_opts) or
      Repo.exists?(
        from(t in TempoEntry, where: t.user_id == ^user.id and is_nil(t.deleted_at)),
        @repo_opts
      )
  end

  @doc """
  The three sample exercise rows, with names translated in the current locale. Never mixed
  with real rows: `exercise_rows/1` does not return sample data.
  """
  @spec sample_rows() :: [row()]
  def sample_rows do
    Sample.exercises()
    |> Enum.with_index(1)
    |> Enum.map(fn {exercise, index} ->
      name = Gettext.gettext(FretmonkWeb.Gettext, exercise.name_key)

      build_row(
        "sample-#{index}",
        Map.merge(exercise, %{name: name, first_at: ~U[2000-01-01 00:00:00Z]}),
        exercise.target
      )
    end)
  end

  defp sample_summary(week) do
    %{
      mode: :sample,
      minutes: Enum.sum(Sample.minutes()),
      sessions: Sample.sessions(),
      tempos: Sample.tempos(),
      days: build_days(Sample.minutes(), week.today_weekday),
      today_weekday: week.today_weekday,
      current?: true,
      empty?: false
    }
  end

  defp real_summary(%Scope{user: user}, week) do
    per_day =
      Repo.all(
        from(s in CompletedSession,
          where: s.user_id == ^user.id and s.date >= ^week.monday and s.date <= ^week.sunday,
          group_by: s.date,
          select: {s.date, sum(s.minutes), count(s.id)}
        ),
        @repo_opts
      )

    minutes_by_date = Map.new(per_day, fn {date, minutes, _count} -> {date, minutes} end)

    minutes = per_day |> Enum.map(&elem(&1, 1)) |> Enum.sum()
    sessions = per_day |> Enum.map(&elem(&1, 2)) |> Enum.sum()
    tempos = count_tempos(user.id, week)

    %{
      mode: :real,
      minutes: minutes,
      sessions: sessions,
      tempos: tempos,
      current?: week.current?,
      empty?: sessions == 0 and tempos == 0,
      days:
        build_days(
          for offset <- 0..6 do
            Map.get(minutes_by_date, Date.add(week.monday, offset), 0)
          end,
          week.today_weekday
        ),
      today_weekday: week.today_weekday
    }
  end

  @type streak_day :: %{
          weekday: 1..7,
          date: Date.t(),
          practiced?: boolean(),
          today?: boolean()
        }

  @type streak_view :: %{
          state: Streak.state(),
          current: non_neg_integer(),
          longest: non_neg_integer(),
          last_run: non_neg_integer(),
          days: [streak_day()]
        }

  @doc """
  The week streak view model of the Progress screen (data-model.md § 2.5).

  `week` is the base (current) week from `resolve_week/3`, never a browsed week. Counts every
  completed session of the user up to the end of that week, whatever the plan or tier; tempo
  entries and the sample week never feed it. Database failures raise for the caller to rescue.
  """
  @spec streak(Scope.t(), week()) :: streak_view()
  def streak(%Scope{user: user}, week) do
    figures = user.id |> counted_mondays(week.sunday) |> Streak.compute(week.monday)
    practiced = practiced_dates(user.id, week.monday, week.sunday)

    %{
      state: Streak.state(figures),
      current: figures.current,
      longest: figures.longest,
      last_run: figures.last_run,
      days:
        for offset <- 0..6 do
          date = Date.add(week.monday, offset)

          %{
            weekday: offset + 1,
            date: date,
            practiced?: MapSet.member?(practiced, date),
            today?: date == week.today
          }
        end
    }
  end

  @doc """
  The JSON-ready streak snapshot for the practice screen (data-model.md § 3).

  `date` is the device date, already inside `Practice.date_in_window?/1`. Database failures
  raise for the caller to rescue.
  """
  @spec streak_snapshot(Scope.t(), Date.t()) :: %{
          week: String.t(),
          practiced: [1..7],
          run_before: non_neg_integer(),
          longest: non_neg_integer(),
          last_run: non_neg_integer(),
          ever: boolean()
        }
  def streak_snapshot(%Scope{user: user}, %Date{} = date) do
    monday = Date.beginning_of_week(date, :monday)
    sunday = Date.add(monday, 6)
    figures = user.id |> counted_mondays(sunday) |> Streak.compute(monday)
    practiced = practiced_dates(user.id, monday, sunday)

    %{
      week: Date.to_iso8601(monday),
      practiced: practiced_weekdays(practiced, monday),
      run_before: figures.run_before,
      longest: figures.longest,
      last_run: figures.last_run,
      ever: figures.ever?
    }
  end

  # Mondays (ascending, unique) of the weeks with a completed session dated up to `until`.
  defp counted_mondays(user_id, until) do
    Repo.all(
      from(s in CompletedSession,
        where: s.user_id == ^user_id and s.date <= ^until,
        distinct: true,
        select: fragment("date_trunc('week', ?)::date", s.date),
        order_by: fragment("date_trunc('week', ?)::date", s.date)
      ),
      @repo_opts
    )
  end

  defp practiced_weekdays(practiced, monday) do
    for offset <- 0..6, MapSet.member?(practiced, Date.add(monday, offset)), do: offset + 1
  end

  defp practiced_dates(user_id, monday, sunday) do
    from(s in CompletedSession,
      where: s.user_id == ^user_id and s.date >= ^monday and s.date <= ^sunday,
      distinct: true,
      select: s.date
    )
    |> Repo.all(@repo_opts)
    |> MapSet.new()
  end

  @doc """
  One row per exercise with at least one non-deleted tempo entry, over all history.

  Existing exercises group by id (so a rename regroups under the current name); entries of
  deleted exercises group by their frozen name and carry no target or bar. Rows are sorted by
  first entry, then normalized name. Never returns sample data.
  """
  @spec exercise_rows(Scope.t()) :: [row()]
  def exercise_rows(%Scope{user: user} = scope) do
    groups = tempo_groups(user.id)
    ids = for %{exercise_id: id} when not is_nil(id) <- groups, do: id
    targets = plan_targets(scope, ids)

    groups
    |> Enum.sort_by(&{&1.first_at, NameKey.normalize(&1.name)})
    |> Enum.map_reduce(0, fn
      %{exercise_id: nil} = group, deleted_index ->
        {build_row("deleted-#{deleted_index}", group, nil), deleted_index + 1}

      group, deleted_index ->
        target = Map.get(targets, group.exercise_id, group.default_target)
        {build_row("ex-#{group.exercise_id}", group, target), deleted_index}
    end)
    |> elem(0)
  end

  defp tempo_groups(user_id) do
    Repo.all(
      from(t in TempoEntry,
        left_join: e in Exercise,
        on: e.id == t.exercise_id,
        where: t.user_id == ^user_id and is_nil(t.deleted_at),
        group_by: [
          t.exercise_id,
          fragment("CASE WHEN ? IS NULL THEN ? END", t.exercise_id, t.exercise_name)
        ],
        select: %{
          exercise_id: t.exercise_id,
          name: coalesce(max(e.name), max(t.exercise_name)),
          default_target: max(e.default_target_bpm),
          first:
            type(
              fragment("(array_agg(? ORDER BY ?, ?))[1]", t.bpm, t.logged_at, t.inserted_at),
              :integer
            ),
          last:
            type(
              fragment(
                "(array_agg(? ORDER BY ? DESC, ? DESC))[1]",
                t.bpm,
                t.logged_at,
                t.inserted_at
              ),
              :integer
            ),
          entries: count(t.id),
          first_at: min(t.logged_at)
        }
      ),
      @repo_opts
    )
  end

  # The target of the last block of each exercise across the active plans, in week order; a
  # tie on the same day and position goes to the first plan in plan order (R-08).
  defp plan_targets(_scope, []), do: %{}

  defp plan_targets(%Scope{user: %{id: user_id}} = scope, exercise_ids) do
    ranks = Plans.plan_ranks(scope)
    active_ids = Map.keys(ranks)

    from(b in Block,
      join: p in Plan,
      on: p.id == b.plan_id,
      where: p.user_id == ^user_id and p.id in ^active_ids and b.exercise_id in ^exercise_ids,
      select: %{
        exercise_id: b.exercise_id,
        target_bpm: b.target_bpm,
        day: b.day,
        position: b.position,
        plan_id: p.id
      }
    )
    |> Repo.all(@repo_opts)
    |> Enum.group_by(& &1.exercise_id)
    |> Map.new(fn {exercise_id, blocks} ->
      last = Enum.min_by(blocks, &{-&1.day, -&1.position, Map.fetch!(ranks, &1.plan_id)})
      {exercise_id, last.target_bpm}
    end)
  end

  defp build_row(key, group, nil) do
    %{
      key: key,
      name: group.name,
      deleted?: true,
      first: group.first,
      last: group.last,
      entries: group.entries,
      first_at: group.first_at,
      target: nil,
      remaining: nil,
      reached?: nil,
      fill: nil
    }
  end

  defp build_row(key, group, target) do
    %{
      key: key,
      name: group.name,
      deleted?: false,
      first: group.first,
      last: group.last,
      entries: group.entries,
      first_at: group.first_at,
      target: target,
      remaining: Meter.remaining(group.last, target),
      reached?: Meter.reached?(group.last, target),
      fill: Meter.fill(group.first, group.last, target)
    }
  end

  defp count_tempos(user_id, week) do
    Repo.one(
      from(t in TempoEntry,
        where:
          t.user_id == ^user_id and is_nil(t.deleted_at) and
            fragment(
              "? >= (?::date::timestamp AT TIME ZONE ?::text) AND ? < ((?::date + 1)::timestamp AT TIME ZONE ?::text)",
              t.logged_at,
              type(^week.monday, :date),
              ^week.zone,
              t.logged_at,
              type(^week.sunday, :date),
              ^week.zone
            ),
        select: count(t.id)
      ),
      @repo_opts
    )
  end

  # Seven minute values Monday to Sunday become the chart days (data-model.md § 3).
  defp build_days(minutes, today_weekday) do
    week_max = Enum.max(minutes)

    minutes
    |> Enum.with_index(1)
    |> Enum.map(fn {value, weekday} ->
      today? = weekday == today_weekday

      %{
        weekday: weekday,
        minutes: value,
        bar_height: bar_height(value, week_max),
        show_value?: value > 0 and (value == week_max or today?),
        today?: today?
      }
    end)
  end

  defp bar_height(0, _week_max), do: 0

  defp bar_height(value, week_max),
    do: max(@min_bar_height, round(value / week_max * @chart_height))

  defp resolve_zone(zone) when is_binary(zone) and zone != "" do
    case Repo.query(
           "SELECT name FROM pg_timezone_names WHERE name = $1 LIMIT 1",
           [zone],
           @repo_opts
         ) do
      {:ok, %{rows: [[name]]}} -> name
      {:ok, _} -> @fallback_zone
      {:error, error} -> raise error
    end
  end

  defp resolve_zone(_zone), do: @fallback_zone

  defp resolve_today(today, zone) do
    with value when is_binary(value) <- today,
         {:ok, date} <- Date.from_iso8601(value),
         true <- Practice.date_in_window?(date) do
      date
    else
      _ -> server_today(zone)
    end
  end

  defp server_today(zone) do
    %{rows: [[date]]} =
      Repo.query!(
        "SELECT ($1::timestamptz AT TIME ZONE $2)::date",
        [Clock.utc_now(), zone],
        @repo_opts
      )

    date
  end
end

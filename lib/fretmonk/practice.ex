defmodule Fretmonk.Practice do
  @moduledoc """
  The day's practice session: per-day state and completed-session records
  (contracts/practice-context.md).

  Every function takes a `%Scope{}` first and touches only that user's rows. Nothing here
  logs payloads: every Repo call uses `log: false`. Completion records are immutable and
  idempotent: the server derives what is new from the day's counted set, so resends, double
  taps and two tabs never create a second record (R-09).
  """
  import Ecto.Query

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Exercises
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Metrics
  alias Fretmonk.Plans
  alias Fretmonk.Practice.{CompletedSession, DayState, Fact, TempoEntry}
  alias Fretmonk.Repo

  @repo_opts [log: false]

  # Placeholder `saved_at` of a row created by `session_completed` before any state arrived,
  # so that the first real snapshot always wins.
  @epoch ~U[1970-01-01 00:00:00.000000Z]

  # How many days the device date may be from the server's UTC date (R-03). The e2e build
  # widens it: its specs pin the browser clock to fixed days, which drift from the real date.
  @date_window_days Application.compile_env(:fretmonk, :practice_date_window_days, 1)

  @doc """
  Applies one fact from the device atomically and at most once.

  Returns `{:ok, :applied | :duplicate}` or `{:invalid, field}`. Database failures raise so
  the controller can answer `503` and the device keeps the fact.
  """
  def record_fact(%Scope{user: user} = scope, raw) do
    FaultInjection.maybe_fail!(:practice_fact, user.id)

    with {:ok, fact} <- Fact.decode(raw) do
      plan_id = own_plan_id(scope, fact.plan_id)

      {:ok, result} =
        Repo.transaction(fn -> apply_fact(scope.user.id, plan_id, fact, scope) end, @repo_opts)

      # Measured only after the commit, and only for a record this call created (feature 029).
      case result do
        {:applied, {type, date}} ->
          Metrics.record(user.id, type, date)
          {:ok, :applied}

        other ->
          {:ok, other}
      end
    end
  end

  @doc """
  Opens today's session for `date`/`weekday` (computed by the client, R-03).

  Returns `{:ok, opening}`, `:no_plan` or `{:invalid, :date | :weekday}`.
  """
  def open(%Scope{} = scope, date, weekday) do
    with :ok <- check_window(date, weekday),
         :ok <- require_active(scope) do
      {:ok, build_opening(scope, date, weekday)}
    else
      :no_plan -> :no_plan
      {:invalid, _field} = invalid -> invalid
    end
  end

  # The `load` payload of `weekday` for `date`, without the streak and without any window check.
  defp build_opening(scope, date, weekday) do
    today = Plans.active_day_blocks(scope, weekday)
    rest_day = today == []

    practiced =
      if rest_day, do: last_saved_weekday(scope, date, weekday), else: weekday

    groups =
      cond do
        not rest_day -> today
        practiced == nil -> []
        true -> Plans.active_day_blocks(scope, practiced)
      end

    blocks = flatten_groups(groups)

    %{
      plan_id: single_plan_id(groups),
      plans: plan_refs(groups),
      today_weekday: weekday,
      rest_day: rest_day,
      day_counts: Plans.day_counts(scope),
      practiced_weekday: practiced,
      blocks: blocks,
      tempo_entries: tempo_entries_for(scope, exercise_ids(blocks), date),
      state: practiced && state_view(scope, date, practiced)
    }
  end

  @fallback_time_zone "America/Sao_Paulo"

  @doc """
  The Monday-to-Sunday week that holds `date` (the device's today, inside the date window), for
  the device to keep and start practice from with no connection (065, data-model.md § 1).

  Each of the seven days carries the `load` payload of its own weekday (`opening`, built by the
  same code as `open/3`, no streak), or `nil` when the day has nothing to open: `status` is
  `"no_plan"` with no active plan, `"empty"` for a rest day with nothing practiced, else `"ok"`.
  Reads only; every read is scoped by `scope`. `time_zone` is echoed back, an unknown zone becomes
  America/Sao_Paulo.

  Returns `{:ok, week}` or `{:invalid, :date}`.
  """
  def open_week(%Scope{user: user} = scope, %Date{} = date, time_zone) do
    if date_in_window?(date) do
      week_start = Date.beginning_of_week(date, :monday)
      active? = Plans.active_count(scope) > 0

      {:ok,
       %{
         owner_id: user.id,
         week_start: week_start,
         week_end: Date.add(week_start, 6),
         confirmed_at: DateTime.utc_now() |> DateTime.truncate(:second),
         locale: user.locale,
         time_zone: week_time_zone(time_zone),
         days: for(offset <- 0..6, do: week_day(scope, Date.add(week_start, offset), active?)),
         streak: week_streak(scope, date)
       }}
    else
      {:invalid, :date}
    end
  end

  def open_week(%Scope{}, _date, _time_zone), do: {:invalid, :date}

  defp week_time_zone(zone) do
    if Fretmonk.Reminders.Settings.valid_time_zone?(zone), do: zone, else: @fallback_time_zone
  end

  defp week_day(_scope, date, false),
    do: %{date: date, weekday: Date.day_of_week(date), status: "no_plan", opening: nil}

  defp week_day(scope, date, true) do
    weekday = Date.day_of_week(date)
    opening = build_opening(scope, date, weekday)

    if opening.rest_day and opening.blocks == [] do
      %{date: date, weekday: weekday, status: "empty", opening: nil}
    else
      %{date: date, weekday: weekday, status: "ok", opening: opening}
    end
  end

  # The streak never stops the week from opening, as for `load`: a failure sends `nil`.
  defp week_streak(scope, date) do
    Fretmonk.Progress.streak_snapshot(scope, date)
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] -> nil
  end

  @doc """
  Rest-day choice: the blocks and server state of `weekday` for `date`.

  Returns `{:ok, view}`, `:no_plan`, `{:invalid, field}` or `{:empty, weekday}`.
  """
  def open_day(%Scope{} = scope, date, weekday) do
    with :ok <- check_window(date, weekday),
         :ok <- require_active(scope) do
      case Plans.active_day_blocks(scope, weekday) do
        [] ->
          {:empty, weekday}

        groups ->
          blocks = flatten_groups(groups)

          {:ok,
           %{
             plan_id: single_plan_id(groups),
             plans: plan_refs(groups),
             practiced_weekday: weekday,
             blocks: blocks,
             tempo_entries: tempo_entries_for(scope, exercise_ids(blocks), date),
             state: state_view(scope, date, weekday)
           }}
      end
    else
      :no_plan -> :no_plan
      {:invalid, _field} = invalid -> invalid
    end
  end

  defp require_active(scope), do: if(Plans.active_count(scope) > 0, do: :ok, else: :no_plan)

  # The combined session: groups in plan order, then block `position` (R-04).
  defp flatten_groups(groups), do: Enum.flat_map(groups, & &1.blocks)

  defp plan_refs(groups), do: Enum.map(groups, &%{id: &1.plan_id, name: &1.plan_name})

  # The one contributing plan, `nil` when none or several contribute.
  defp single_plan_id([%{plan_id: plan_id}]), do: plan_id
  defp single_plan_id(_groups), do: nil

  @doc "Completed sessions of `date`, oldest first."
  def list_sessions(%Scope{user: user}, %Date{} = date) do
    from(s in CompletedSession,
      where: s.user_id == ^user.id and s.date == ^date,
      order_by: [asc: s.inserted_at, asc: s.id]
    )
    |> Repo.all(@repo_opts)
  end

  @doc "Number of records and minutes added up for `date` (FR-014)."
  def day_totals(%Scope{} = scope, %Date{} = date) do
    sessions = list_sessions(scope, date)
    %{sessions: length(sessions), minutes: sessions |> Enum.map(& &1.minutes) |> Enum.sum()}
  end

  @doc """
  Non-deleted tempo entries of the scope that belong to one of `exercise_ids` or fall in the
  summary window around `date` (protocol-delta § 1), oldest first. The name is the exercise's
  current one while linked, the frozen one otherwise.
  """
  def tempo_entries_for(%Scope{user: user}, exercise_ids, %Date{} = date) do
    window_start = DateTime.new!(Date.add(date, -1), ~T[00:00:00.000000], "Etc/UTC")
    window_end = DateTime.new!(Date.add(date, 2), ~T[00:00:00.000000], "Etc/UTC")

    from(t in TempoEntry,
      left_join: e in assoc(t, :exercise),
      where: t.user_id == ^user.id and is_nil(t.deleted_at),
      where:
        t.exercise_id in ^exercise_ids or
          (t.logged_at >= ^window_start and t.logged_at < ^window_end),
      order_by: [asc: t.logged_at, asc: t.inserted_at],
      select: %{
        id: t.id,
        exercise_id: t.exercise_id,
        exercise_name: coalesce(e.name, t.exercise_name),
        bpm: t.bpm,
        logged_at: t.logged_at
      }
    )
    |> Repo.all(@repo_opts)
  end

  @doc """
  Freezes the exercise's current name on its tempo entries; the foreign key then clears
  `exercise_id` when the exercise row goes (R-03). Call inside the deletion transaction.
  """
  def detach_exercise_entries(%Scope{user: user}, exercise_id) do
    from(t in TempoEntry,
      join: e in assoc(t, :exercise),
      where: t.user_id == ^user.id and t.exercise_id == ^exercise_id
    )
    |> Repo.update_all(
      [set: [exercise_name: dynamic([_t, e], e.name), updated_at: DateTime.utc_now()]],
      @repo_opts
    )

    :ok
  end

  @doc "All of the scope's tempo entries, tombstones included, by `logged_at`."
  def list_tempo_entries(%Scope{user: user}) do
    from(t in TempoEntry,
      where: t.user_id == ^user.id,
      order_by: [asc: t.logged_at, asc: t.inserted_at]
    )
    |> Repo.all(@repo_opts)
  end

  defp exercise_ids(blocks), do: blocks |> Enum.map(& &1.exercise_id) |> Enum.uniq()

  ## Facts

  defp apply_fact(user_id, _plan_id, %{kind: :tempo_logged, entry: entry}, scope) do
    now = DateTime.utc_now()

    exercise_id =
      if entry.exercise_id &&
           MapSet.member?(
             Exercises.usable_exercise_ids(scope, [entry.exercise_id]),
             entry.exercise_id
           ),
         do: entry.exercise_id

    row = %{
      id: entry.id,
      user_id: user_id,
      exercise_id: exercise_id,
      exercise_name: entry.exercise_name,
      bpm: entry.bpm,
      logged_at: entry.logged_at,
      deleted_at: nil,
      inserted_at: now,
      updated_at: now
    }

    case Repo.insert_all(
           TempoEntry,
           [row],
           [on_conflict: :nothing, conflict_target: :id] ++ @repo_opts
         ) do
      {1, _} -> {:applied, {:tempo_logged, DateTime.to_date(now)}}
      {0, _} -> :duplicate
    end
  end

  # Unknown ids get a tombstone; own active rows are marked; own deleted and foreign rows are
  # left alone. All answer alike (FR-022).
  defp apply_fact(user_id, _plan_id, %{kind: :tempo_deleted, entry: entry}, _scope) do
    now = DateTime.utc_now()

    row = %{
      id: entry.id,
      user_id: user_id,
      exercise_id: nil,
      exercise_name: entry.exercise_name,
      bpm: entry.bpm,
      logged_at: entry.logged_at,
      deleted_at: now,
      inserted_at: now,
      updated_at: now
    }

    Repo.insert_all(
      TempoEntry,
      [row],
      [
        on_conflict:
          from(t in TempoEntry,
            where: t.user_id == ^user_id and is_nil(t.deleted_at),
            update: [set: [deleted_at: ^now, updated_at: ^now]]
          ),
        conflict_target: :id
      ] ++ @repo_opts
    )

    :applied
  end

  defp apply_fact(user_id, plan_id, %{kind: :session_completed} = fact, _scope) do
    ensure_day_state(user_id, plan_id, fact)

    state =
      Repo.one!(
        from(s in DayState,
          where: s.user_id == ^user_id and s.date == ^fact.date and s.weekday == ^fact.weekday,
          lock: "FOR UPDATE"
        ),
        @repo_opts
      )

    case Enum.reject(fact.blocks, &(&1.block_id in state.counted_block_ids)) do
      [] -> :duplicate
      new -> record_session(user_id, plan_id, fact, state, new)
    end
  end

  defp apply_fact(user_id, plan_id, %{kind: kind} = fact, _scope) do
    upsert_state(user_id, plan_id, fact)

    if kind == :block_restarted do
      Repo.update_all(
        from(s in DayState,
          where: s.user_id == ^user_id and s.date == ^fact.date and s.weekday == ^fact.weekday
        ),
        [
          set: [
            counted_block_ids:
              dynamic(
                [s],
                fragment(
                  "array_remove(?, ?)",
                  s.counted_block_ids,
                  type(^fact.block_id, :binary_id)
                )
              )
          ]
        ],
        @repo_opts
      )
    end

    :applied
  end

  defp record_session(user_id, plan_id, fact, state, new) do
    now = DateTime.utc_now()

    row = %{
      id: fact.session_id,
      user_id: user_id,
      plan_id: plan_id,
      date: fact.date,
      weekday: fact.weekday,
      minutes: new |> Enum.map(& &1.duration_minutes) |> Enum.sum(),
      block_count: length(new),
      inserted_at: now
    }

    case Repo.insert_all(
           CompletedSession,
           [row],
           [on_conflict: :nothing, conflict_target: :id] ++ @repo_opts
         ) do
      {1, _} ->
        counted = Enum.uniq(state.counted_block_ids ++ Enum.map(new, & &1.block_id))

        Repo.update_all(
          from(s in DayState, where: s.id == ^state.id),
          [set: [counted_block_ids: counted]],
          @repo_opts
        )

        {:applied, {:session_completed, fact.date}}

      {0, _} ->
        :duplicate
    end
  end

  # Last-write-wins on the device's `saved_at`: an older snapshot is acknowledged but
  # changes nothing, and the counted set is never touched here. Block entries merge per block
  # (R-05): a snapshot replaces the entries it carries and keeps the stored entries of blocks
  # it lacks, so the progress of a deactivated plan survives until it is reactivated.
  defp upsert_state(user_id, plan_id, %{state: state} = fact) do
    now = DateTime.utc_now()

    Repo.insert_all(
      DayState,
      [
        %{
          id: Ecto.UUID.generate(),
          user_id: user_id,
          plan_id: plan_id,
          date: fact.date,
          weekday: fact.weekday,
          blocks: state.blocks,
          focus_block_id: state.focus_block_id,
          counted_block_ids: [],
          saved_at: state.saved_at,
          inserted_at: now,
          updated_at: now
        }
      ],
      [
        on_conflict:
          from(s in DayState,
            where: s.saved_at <= ^state.saved_at,
            update: [
              set: [
                blocks: fragment("? || ?::jsonb", s.blocks, ^state.blocks),
                focus_block_id: ^state.focus_block_id,
                saved_at: ^state.saved_at,
                updated_at: ^now
              ]
            ]
          ),
        conflict_target: [:user_id, :date, :weekday]
      ] ++ @repo_opts
    )
  end

  defp ensure_day_state(user_id, plan_id, fact) do
    now = DateTime.utc_now()

    Repo.insert_all(
      DayState,
      [
        %{
          id: Ecto.UUID.generate(),
          user_id: user_id,
          plan_id: plan_id,
          date: fact.date,
          weekday: fact.weekday,
          blocks: %{},
          focus_block_id: nil,
          counted_block_ids: [],
          saved_at: @epoch,
          inserted_at: now,
          updated_at: now
        }
      ],
      [on_conflict: :nothing, conflict_target: [:user_id, :date, :weekday]] ++ @repo_opts
    )
  end

  # A plan id that is not one of the scope's own plans is stored as NULL (FR-012b, FR-019).
  defp own_plan_id(_scope, nil), do: nil

  defp own_plan_id(scope, plan_id),
    do: if(Plans.owns_plan?(scope, plan_id), do: plan_id)

  ## Reads

  @doc """
  Whether `date` is within the date window (`practice_date_window_days`) of the server UTC date.
  """
  def date_in_window?(%Date{} = date) do
    today = Date.utc_today()

    Date.compare(date, Date.add(today, -@date_window_days)) != :lt and
      Date.compare(date, Date.add(today, @date_window_days)) != :gt
  end

  def date_in_window?(_date), do: false

  defp check_window(%Date{} = date, weekday) when is_integer(weekday) and weekday in 1..7 do
    if date_in_window?(date), do: :ok, else: {:invalid, :date}
  end

  defp check_window(%Date{}, _weekday), do: {:invalid, :weekday}
  defp check_window(_date, _weekday), do: {:invalid, :date}

  defp last_saved_weekday(%Scope{user: user}, date, weekday) do
    from(s in DayState,
      where: s.user_id == ^user.id and s.date == ^date and s.weekday != ^weekday,
      order_by: [desc: s.saved_at, desc: s.updated_at],
      limit: 1,
      select: s.weekday
    )
    |> Repo.one(@repo_opts)
  end

  defp state_view(%Scope{user: user}, date, weekday) do
    from(s in DayState,
      where: s.user_id == ^user.id and s.date == ^date and s.weekday == ^weekday
    )
    |> Repo.one(@repo_opts)
    |> case do
      nil ->
        nil

      %DayState{} = state ->
        %{
          focus_block_id: state.focus_block_id,
          blocks: state.blocks,
          counted_block_ids: state.counted_block_ids,
          saved_at: DateTime.to_iso8601(state.saved_at)
        }
    end
  end
end

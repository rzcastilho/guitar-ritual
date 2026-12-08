defmodule GuitarRitual.Plans do
  @moduledoc """
  A user's weekly plan in blocks (contracts/plans-context.md).

  Every function takes a `%Scope{}` first and touches only that user's rows. Missing,
  malformed and foreign ids are indistinguishable. Nothing here logs names, notes or
  change payloads: every Repo call uses `log: false`.
  """
  use Gettext, backend: GuitarRitualWeb.Gettext

  import Ecto.Query

  alias GuitarRitual.Accounts.Scope
  alias GuitarRitual.Exercises.{Exercise, FaultInjection, VideoClip}
  alias GuitarRitual.Plans.{Block, Change, Day, Plan, Tool}
  alias GuitarRitual.Repo

  # Bound parameters hold names and notes, so queries are never logged (R-19).
  @repo_opts [log: false]

  @max_blocks_per_day 30
  @over_limit_minutes 240

  @doc "The user's single plan, or `nil`."
  def get_plan(%Scope{user: user}),
    do: Repo.one(from(p in Plan, where: p.user_id == ^user.id), @repo_opts)

  @doc """
  The plan with its blocks ordered by `day, position`, or `nil` without a plan.

  Exercise name and category are joined at read time, never copied (data-model.md § 2).
  """
  def snapshot(%Scope{} = scope) do
    case get_plan(scope) do
      nil ->
        nil

      %Plan{} = plan ->
        blocks =
          from(b in Block,
            join: e in Exercise,
            on: e.id == b.exercise_id,
            where: b.plan_id == ^plan.id,
            order_by: [asc: b.day, asc: b.position],
            select: {b, e.name, e.category, e.team_key}
          )
          |> Repo.all(@repo_opts)
          |> Enum.map(fn {block, name, category, team_key} ->
            block_view(block, name, category, team_key)
          end)

        %{plan_id: plan.id, name: plan.name, blocks: blocks}
    end
  end

  @doc """
  The blocks of `weekday` for the practice session, ordered by `position`, or `nil` without
  a plan. Exercise data is read at call time, never copied (FR-013).
  """
  def day_blocks(%Scope{} = scope, weekday) do
    case get_plan(scope) do
      nil ->
        nil

      %Plan{} = plan ->
        blocks =
          from(b in Block,
            join: e in Exercise,
            on: e.id == b.exercise_id,
            where: b.plan_id == ^plan.id and b.day == ^weekday,
            order_by: [asc: b.position],
            select: %{
              id: b.id,
              exercise_id: b.exercise_id,
              position: b.position,
              duration_minutes: b.duration_minutes,
              notes: b.notes,
              tools: b.tools,
              start_bpm: b.start_bpm,
              target_bpm: b.target_bpm,
              exercise_name: e.name,
              category: e.category,
              origin: fragment("CASE WHEN ? IS NULL THEN 'own' ELSE 'template' END", e.team_key),
              instructions: e.instructions
            }
          )
          |> Repo.all(@repo_opts)

        %{plan_id: plan.id, blocks: with_clips(blocks)}
    end
  end

  # One query for all the blocks' exercises, grouped here (no N+1). Only exercises of the
  # scope's own plan blocks are asked for, so foreign clips are unreachable.
  defp with_clips([]), do: []

  defp with_clips(blocks) do
    ids = blocks |> Enum.map(& &1.exercise_id) |> Enum.uniq()

    by_exercise =
      from(c in VideoClip,
        where: c.exercise_id in ^ids,
        order_by: [asc: c.exercise_id, asc: c.position],
        select:
          {c.exercise_id,
           %{
             id: c.id,
             video_id: c.video_id,
             start_seconds: c.start_seconds,
             end_seconds: c.end_seconds,
             name: c.name,
             loop: c.loop
           }}
      )
      |> Repo.all(@repo_opts)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

    Enum.map(blocks, &Map.put(&1, :clips, Map.get(by_exercise, &1.exercise_id, [])))
  end

  @doc "Number of blocks of each weekday `1..7`; all zeros without a plan."
  def day_counts(%Scope{} = scope) do
    zeros = Map.new(Day.all(), &{&1, 0})

    case get_plan(scope) do
      nil ->
        zeros

      %Plan{} = plan ->
        counts =
          from(b in Block,
            where: b.plan_id == ^plan.id,
            group_by: b.day,
            select: {b.day, count(b.id)}
          )
          |> Repo.all(@repo_opts)
          |> Map.new()

        Map.merge(zeros, counts)
    end
  end

  @doc """
  Totals of a snapshot: minutes of the week and of each day, days with study and the days
  strictly above four hours (R-15). The oracle the tests compare the client against.
  """
  def totals(%{blocks: blocks}) do
    per_day =
      Enum.reduce(
        blocks,
        %{},
        &Map.update(&2, &1.day, &1.duration_minutes, fn m -> m + &1.duration_minutes end)
      )

    days = Map.new(Day.all(), &{&1, Map.get(per_day, &1, 0)})

    %{
      week_minutes: days |> Map.values() |> Enum.sum(),
      study_days: Enum.count(days, fn {_day, minutes} -> minutes > 0 end),
      days: days,
      over_limit: for({day, minutes} <- Enum.sort(days), minutes > @over_limit_minutes, do: day)
    }
  end

  @doc "Creates the user's plan, or returns the existing one (FR-001, R-09)."
  def create_plan(%Scope{user: user} = scope) do
    user.id
    |> Plan.create_changeset(gettext("plan.default_name"))
    |> Repo.insert(Keyword.merge(@repo_opts, on_conflict: :nothing, conflict_target: :user_id))
    |> case do
      {:ok, _maybe_inserted} -> {:ok, get_plan(scope)}
      {:error, changeset} -> {:error, changeset}
    end
  end

  @doc """
  Applies one client change atomically and at most once (R-03, R-08).

  Returns `{:ok, payload}`, `{:invalid, errors}`, `{:full, day}`, `{:unavailable, direction}`
  or `:gone`. Database failures raise so the caller can ask the client to retry.
  """
  def apply_change(%Scope{user: user}, change) when is_map(change) do
    FaultInjection.maybe_fail!(:plan_change)

    result =
      Repo.transaction(
        fn ->
          with {:ok, change_id} <- cast_id(Map.get(change, "id"), :id),
               {:ok, plan} <- lock_plan(user.id),
               :ok <- record_change(change_id, user.id) do
            dispatch(plan, change)
          else
            {:duplicate, payload} -> payload
            other -> Repo.rollback(other)
          end
        end,
        @repo_opts
      )

    case result do
      {:ok, {:ok, payload}} -> {:ok, payload}
      {:ok, payload} -> {:ok, payload}
      {:error, reply} -> reply
    end
  end

  def apply_change(%Scope{}, _change), do: {:invalid, %{change: "plan.error.change_invalid"}}

  @doc """
  Rewrites the positions of `day` to be contiguous `0..n-1` keeping the stored order.

  Safe inside a transaction because the unique index on `(plan_id, day, position)` is
  deferred.
  """
  def renumber_day(plan_id, day) do
    Repo.query!(
      """
      UPDATE plan_blocks AS b SET position = r.rn
      FROM (
        SELECT id, (row_number() OVER (ORDER BY position) - 1) AS rn
        FROM plan_blocks WHERE plan_id = $1 AND day = $2
      ) AS r
      WHERE b.id = r.id AND b.position <> r.rn
      """,
      [Ecto.UUID.dump!(plan_id), day],
      @repo_opts
    )

    :ok
  end

  @doc "The maximum number of blocks on one day (FR-022)."
  def max_blocks_per_day, do: @max_blocks_per_day

  # Ops are added per story as clauses of `run_op/3`; anything else is refused and never
  # resent (contracts/plans-context.md).
  defp dispatch(plan, change) do
    case run_op(Map.get(change, "op"), plan, change) do
      {:ok, payload} ->
        Repo.update_all(from(p in Plan, where: p.id == ^plan.id),
          set: [updated_at: DateTime.utc_now()]
        )

        {:ok, payload}

      reply ->
        Repo.rollback(reply)
    end
  end

  defp run_op("add", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, exercise_id} <- cast_id(Map.get(change, "exercise_id"), :exercise_id),
         {:ok, day} <- cast_day(Map.get(change, "day")),
         {:ok, exercise} <- fetch_exercise(plan, exercise_id),
         :ok <- ensure_room(plan.id, day),
         :ok <- ensure_new_block(block_id) do
      block =
        Repo.insert!(
          %Block{
            id: block_id,
            plan_id: plan.id,
            exercise_id: exercise.id,
            day: day,
            position: day_count(plan.id, day),
            duration_minutes: exercise.default_duration_minutes,
            start_bpm: exercise.default_start_bpm,
            target_bpm: exercise.default_target_bpm,
            tools: [],
            notes: ""
          },
          @repo_opts
        )

      {:ok, %{block: block_view(block, exercise.name, exercise.category, exercise.team_key)}}
    end
  end

  @update_fields ~w(duration_minutes start_bpm target_bpm notes)

  defp run_op("update", %Plan{} = plan, change) do
    field = Map.get(change, "field")

    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, field} <- cast_field(field),
         {:ok, block} <- fetch_block(plan, block_id) do
      # `force: true` touches `updated_at` even when the value is unchanged.
      block
      |> Block.values_changeset(%{field => Map.get(change, "value")})
      |> Repo.update([force: true] ++ @repo_opts)
      |> case do
        {:ok, _block} -> {:ok, %{}}
        {:error, changeset} -> {:invalid, changeset_errors(changeset, field)}
      end
    end
  end

  defp run_op("set_tool", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, tool} <- cast_tool(Map.get(change, "tool")),
         {:ok, on} <- cast_on(Map.get(change, "on")),
         {:ok, block} <- fetch_block(plan, block_id) do
      tools = if on, do: Enum.uniq(block.tools ++ [tool]), else: List.delete(block.tools, tool)

      block
      |> Ecto.Changeset.change(tools: tools)
      |> Repo.update([force: true] ++ @repo_opts)
      |> case do
        {:ok, _block} -> {:ok, %{}}
        {:error, _changeset} -> {:invalid, %{tool: "plan.error.tool_unavailable"}}
      end
    end
  end

  @directions ~w(up down prev_day next_day)

  defp run_op("move", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, direction} <- cast_direction(Map.get(change, "direction")),
         {:ok, block} <- fetch_block(plan, block_id) do
      move_block(plan, block, direction)
    end
  end

  defp run_op("duplicate", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, new_id} <- cast_id(Map.get(change, "new_block_id"), :new_block_id),
         {:ok, source} <- fetch_block(plan, block_id),
         :ok <- ensure_room(plan.id, source.day),
         :ok <- ensure_new_block(new_id) do
      from(b in Block,
        where: b.plan_id == ^plan.id and b.day == ^source.day and b.position > ^source.position
      )
      |> Repo.update_all([inc: [position: 1]], @repo_opts)

      copy =
        Repo.insert!(
          %Block{
            id: new_id,
            plan_id: plan.id,
            exercise_id: source.exercise_id,
            day: source.day,
            position: source.position + 1,
            duration_minutes: source.duration_minutes,
            start_bpm: source.start_bpm,
            target_bpm: source.target_bpm,
            tools: source.tools,
            notes: source.notes
          },
          @repo_opts
        )

      exercise = Repo.get!(Exercise, copy.exercise_id, @repo_opts)
      {:ok, %{block: block_view(copy, exercise.name, exercise.category, exercise.team_key)}}
    end
  end

  defp run_op("remove", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, block} <- fetch_block(plan, block_id) do
      Repo.delete!(block, @repo_opts)
      renumber_day(plan.id, block.day)
      {:ok, %{}}
    end
  end

  defp run_op(_op, %Plan{}, _change),
    do: Repo.rollback({:invalid, %{op: "plan.error.change_invalid"}})

  defp cast_direction(direction) when direction in @directions, do: {:ok, direction}
  defp cast_direction(_), do: {:invalid, %{direction: "plan.error.change_invalid"}}

  # Positional moves act on the stored order, whatever the client believed (FR-023).
  defp move_block(plan, block, direction) when direction in ["up", "down"] do
    ids =
      from(b in Block,
        where: b.plan_id == ^plan.id and b.day == ^block.day,
        order_by: [asc: b.position],
        select: b.id
      )
      |> Repo.all(@repo_opts)

    index = Enum.find_index(ids, &(&1 == block.id))
    target = if direction == "up", do: index - 1, else: index + 1

    if target < 0 or target >= length(ids) do
      {:unavailable, direction}
    else
      neighbour = Enum.at(ids, target)

      [{block.id, target}, {neighbour, index}]
      |> Enum.each(fn {id, position} ->
        Repo.update_all(
          from(b in Block, where: b.id == ^id),
          [set: [position: position]],
          @repo_opts
        )
      end)

      {:ok, %{}}
    end
  end

  defp move_block(plan, block, direction) do
    destination = if direction == "prev_day", do: block.day - 1, else: block.day + 1

    cond do
      not Day.valid?(destination) ->
        {:unavailable, direction}

      day_count(plan.id, destination) >= @max_blocks_per_day ->
        {:full, destination}

      true ->
        Repo.update_all(
          from(b in Block, where: b.id == ^block.id),
          [set: [day: destination, position: day_count(plan.id, destination)]],
          @repo_opts
        )

        renumber_day(plan.id, block.day)
        {:ok, %{}}
    end
  end

  defp cast_field(field) when field in @update_fields, do: {:ok, String.to_existing_atom(field)}
  defp cast_field(_), do: {:invalid, %{field: "plan.error.change_invalid"}}

  defp cast_tool(tool) do
    case Tool.cast_settable(tool) do
      {:ok, tool} -> {:ok, tool}
      :error -> {:invalid, %{tool: "plan.error.tool_unavailable"}}
    end
  end

  defp cast_on(on) when is_boolean(on), do: {:ok, on}
  defp cast_on(_), do: {:invalid, %{on: "plan.error.change_invalid"}}

  # Missing and foreign blocks are indistinguishable (FR-019).
  defp fetch_block(%Plan{id: plan_id}, block_id) do
    case Repo.one(
           from(b in Block, where: b.id == ^block_id and b.plan_id == ^plan_id),
           @repo_opts
         ) do
      nil -> :gone
      block -> {:ok, block}
    end
  end

  defp changeset_errors(changeset, field) do
    case Keyword.get(changeset.errors, field) do
      {key, _opts} -> %{field => key}
      nil -> %{field => "plan.error.change_invalid"}
    end
  end

  defp cast_day(day) do
    if Day.valid?(day), do: {:ok, day}, else: {:invalid, %{day: "plan.error.day_invalid"}}
  end

  # Own exercises and visible templates are usable; foreign, hidden and missing ones are
  # indistinguishable (FR-019).
  defp fetch_exercise(%Plan{user_id: user_id}, exercise_id) do
    case Repo.one(
           from(e in Exercise,
             where:
               e.id == ^exercise_id and
                 (e.user_id == ^user_id or (is_nil(e.user_id) and e.listed))
           ),
           @repo_opts
         ) do
      nil -> :gone
      exercise -> {:ok, exercise}
    end
  end

  defp day_count(plan_id, day) do
    Repo.aggregate(
      from(b in Block, where: b.plan_id == ^plan_id and b.day == ^day),
      :count,
      :id,
      @repo_opts
    )
  end

  defp ensure_room(plan_id, day) do
    if day_count(plan_id, day) >= @max_blocks_per_day, do: {:full, day}, else: :ok
  end

  # A client-chosen block id already used by any row is refused, never overwritten.
  defp ensure_new_block(block_id) do
    if Repo.exists?(from(b in Block, where: b.id == ^block_id), @repo_opts),
      do: :gone,
      else: :ok
  end

  @doc "How many of the user's blocks use `exercise_id` (0 for foreign or malformed ids)."
  def count_blocks_using_exercise(%Scope{user: user}, exercise_id) do
    case Ecto.UUID.cast(exercise_id) do
      {:ok, id} ->
        Repo.aggregate(
          from(b in Block,
            join: p in Plan,
            on: p.id == b.plan_id,
            where: b.exercise_id == ^id and p.user_id == ^user.id
          ),
          :count,
          :id,
          @repo_opts
        )

      :error ->
        0
    end
  end

  defp lock_plan(user_id) do
    from(p in Plan, where: p.user_id == ^user_id, lock: "FOR UPDATE")
    |> Repo.one(@repo_opts)
    |> case do
      nil -> :gone
      plan -> {:ok, plan}
    end
  end

  # An id already in the user's ledger was applied before: acknowledge without reapplying.
  # An id owned by someone else is indistinguishable from a missing resource.
  defp record_change(change_id, user_id) do
    row = %{
      id: change_id,
      user_id: user_id,
      inserted_at: DateTime.utc_now()
    }

    case Repo.insert_all(
           Change,
           [row],
           [on_conflict: :nothing, conflict_target: :id] ++ @repo_opts
         ) do
      {1, _} ->
        :ok

      {0, _} ->
        if Repo.exists?(
             from(c in Change, where: c.id == ^change_id and c.user_id == ^user_id),
             @repo_opts
           ),
           do: {:duplicate, {:ok, %{duplicate: true}}},
           else: :gone
    end
  end

  defp cast_id(value, field) do
    case Ecto.UUID.cast(value) do
      {:ok, uuid} -> {:ok, uuid}
      :error -> {:invalid, %{field => "plan.error.change_invalid"}}
    end
  end

  defp block_view(%Block{} = block, exercise_name, category, team_key) do
    %{
      id: block.id,
      day: block.day,
      position: block.position,
      exercise_id: block.exercise_id,
      exercise_name: exercise_name,
      category: category,
      origin: if(is_nil(team_key), do: "own", else: "template"),
      duration_minutes: block.duration_minutes,
      start_bpm: block.start_bpm,
      target_bpm: block.target_bpm,
      tools: block.tools,
      notes: block.notes
    }
  end
end

defmodule Fretmonk.PracticeFixtures do
  @moduledoc "Test helpers for practice plans, day states and facts."

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Practice
  alias Fretmonk.Practice.{CompletedSession, TempoEntry}
  alias Fretmonk.Repo

  import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1]
  import Fretmonk.PlansFixtures, only: [block_fixture: 4, plan_fixture: 1]

  @doc """
  Creates the scope's plan with blocks per weekday: `%{3 => [10, 15, 5]}` adds three blocks
  of those minutes on Wednesday. Returns `%{plan: plan, blocks: %{weekday => [block]}}`.
  """
  def practice_plan_fixture(%Scope{} = scope, days) do
    plan = plan_fixture(scope)

    blocks =
      Map.new(days, fn {weekday, minutes} ->
        {weekday,
         for m <- minutes do
           block_fixture(scope, plan, exercise_fixture(scope), %{
             day: weekday,
             duration_minutes: m
           })
         end}
      end)

    %{plan: plan, blocks: blocks}
  end

  @doc """
  Creates `count` (1..3) active plans, each with `blocks` blocks (up to 30) on `weekday`, and
  returns `[%{plan: plan, blocks: [block]}]` in plan order.
  """
  def active_practice_plans_fixture(%Scope{} = scope, count, weekday, blocks \\ 1) do
    for plan <- Fretmonk.PlansFixtures.active_plans_fixture(scope, count) do
      %{plan: plan, blocks: Fretmonk.PlansFixtures.seed_blocks(scope, plan, weekday, blocks)}
    end
  end

  @doc "A client date string for today (UTC)."
  def today, do: Date.utc_today()

  @doc "A `state` map as sent by the device: `entries` is `%{block_id => {remaining_ms, completed}}`."
  def state_map(entries, opts \\ []) do
    %{
      "focus_block_id" => Keyword.get(opts, :focus),
      "saved_at" => opts |> Keyword.get(:saved_at, DateTime.utc_now()) |> DateTime.to_iso8601(),
      "blocks" =>
        Map.new(entries, fn {id, {ms, completed}} ->
          {id, %{"remaining_ms" => ms, "completed" => completed}}
        end)
    }
  end

  @doc "A fact map with a fresh id; `attrs` (string keys) override."
  def fact(kind, plan_id, attrs \\ %{}) do
    Map.merge(
      %{
        "id" => Ecto.UUID.generate(),
        "kind" => kind,
        "date" => Date.to_iso8601(today()),
        "weekday" => 1,
        "plan_id" => plan_id
      },
      attrs
    )
  end

  @doc "A `session_completed` fact for `blocks` (blocks as returned by `block_fixture/4`)."
  def session_fact(plan_id, blocks, attrs \\ %{}) do
    fact(
      "session_completed",
      plan_id,
      Map.merge(
        %{
          "session_id" => Ecto.UUID.generate(),
          "blocks" =>
            Enum.map(blocks, &%{"block_id" => &1.id, "duration_minutes" => &1.duration_minutes})
        },
        attrs
      )
    )
  end

  @doc "Records a `day_state` fact and asserts it applied; `opts` are `:focus`, `:saved_at` and `:weekday`."
  def save_state!(%Scope{} = scope, plan_id, entries, opts \\ []) do
    {:ok, :applied} =
      Practice.record_fact(
        scope,
        fact("day_state", plan_id, %{
          "weekday" => Keyword.get(opts, :weekday, 1),
          "state" => state_map(entries, opts)
        })
      )
  end

  @doc """
  A `tempo_logged` / `tempo_deleted` fact (`kind`) for an entry; `entry_attrs` (string keys)
  override the entry, `attrs` the fact.
  """
  def tempo_fact(kind, plan_id, entry_attrs \\ %{}, attrs \\ %{}) do
    entry =
      Map.merge(
        %{
          "id" => Ecto.UUID.generate(),
          "exercise_id" => nil,
          "exercise_name" => "Alternate picking",
          "bpm" => 88,
          "logged_at" => DateTime.to_iso8601(DateTime.utc_now())
        },
        entry_attrs
      )

    fact(kind, plan_id, Map.merge(%{"entry" => entry}, attrs))
  end

  @doc "Records a `tempo_logged` fact for `exercise` and returns the entry id."
  def tempo_entry_fixture(%Scope{} = scope, exercise, attrs \\ %{}) do
    id = Ecto.UUID.generate()

    {:ok, :applied} =
      Practice.record_fact(
        scope,
        tempo_fact(
          "tempo_logged",
          nil,
          Map.merge(
            %{"id" => id, "exercise_id" => exercise.id, "exercise_name" => exercise.name},
            attrs
          )
        )
      )

    id
  end

  @doc """
  Inserts a completed session for `scope` on an explicit `date` with `minutes`; `opts` are
  `:weekday` (default from the date), `:block_count` (default 1), `:plan_id` and `:inserted_at`.
  """
  def completed_session_fixture(%Scope{user: user}, %Date{} = date, minutes, opts \\ []) do
    %CompletedSession{
      id: Ecto.UUID.generate(),
      user_id: user.id,
      plan_id: Keyword.get(opts, :plan_id),
      date: date,
      weekday: Keyword.get(opts, :weekday, Date.day_of_week(date)),
      minutes: minutes,
      block_count: Keyword.get(opts, :block_count, 1)
    }
    |> maybe_put(:inserted_at, opts[:inserted_at])
    |> Repo.insert!()
  end

  @doc """
  Inserts a tempo entry directly with explicit `:logged_at`, `:inserted_at`, `:deleted_at`,
  `:bpm`, `:exercise` (nil for an entry of a since-deleted exercise, which keeps the frozen
  `:exercise_name`). Returns the entry.
  """
  def tempo_entry_row_fixture(%Scope{user: user}, opts \\ []) do
    exercise = Keyword.get(opts, :exercise)

    %TempoEntry{
      id: Ecto.UUID.generate(),
      user_id: user.id,
      exercise_id: exercise && exercise.id,
      exercise_name:
        Keyword.get(opts, :exercise_name) || (exercise && exercise.name) || "Deleted exercise",
      bpm: Keyword.get(opts, :bpm, 88),
      logged_at: Keyword.get(opts, :logged_at, DateTime.utc_now()),
      deleted_at: Keyword.get(opts, :deleted_at)
    }
    |> maybe_put(:inserted_at, opts[:inserted_at])
    |> maybe_put(:updated_at, opts[:inserted_at])
    |> Repo.insert!()
  end

  @doc """
  Bulk-inserts one completed session per day from `first` to `last` and `per_day` tempo entries
  per day, cycling through `exercises`. Returns `%{sessions: n, tempo_entries: n}`.
  """
  def bulk_history_fixture(%Scope{user: user}, %Date.Range{} = days, exercises, per_day \\ 5) do
    now = DateTime.utc_now()
    exercises = List.to_tuple(exercises)
    count = tuple_size(exercises)

    {sessions, tempos} =
      days
      |> Enum.with_index()
      |> Enum.reduce({[], []}, fn {date, day_index}, {sessions, tempos} ->
        session = %{
          id: Ecto.UUID.generate(),
          user_id: user.id,
          date: date,
          weekday: Date.day_of_week(date),
          minutes: 30,
          block_count: 2,
          inserted_at: now
        }

        entries =
          for n <- 0..(per_day - 1)//1 do
            exercise = elem(exercises, rem(day_index * per_day + n, count))

            %{
              id: Ecto.UUID.generate(),
              user_id: user.id,
              exercise_id: exercise.id,
              exercise_name: exercise.name,
              bpm: 60 + rem(day_index + n, 100),
              logged_at: DateTime.new!(date, Time.new!(9 + n, 0, 0, {0, 6}), "Etc/UTC"),
              inserted_at: now,
              updated_at: now
            }
          end

        {[session | sessions], entries ++ tempos}
      end)

    sessions
    |> Enum.chunk_every(1_000)
    |> Enum.each(&Repo.insert_all(CompletedSession, &1))

    tempos
    |> Enum.chunk_every(2_000)
    |> Enum.each(&Repo.insert_all(TempoEntry, &1))

    %{sessions: length(sessions), tempo_entries: length(tempos)}
  end

  defp maybe_put(struct, _key, nil), do: struct
  defp maybe_put(struct, key, value), do: Map.put(struct, key, value)
end

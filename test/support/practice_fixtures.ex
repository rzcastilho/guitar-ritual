defmodule GuitarRitual.PracticeFixtures do
  @moduledoc "Test helpers for practice plans, day states and facts."

  alias GuitarRitual.Accounts.Scope
  alias GuitarRitual.Practice

  import GuitarRitual.ExercisesFixtures, only: [exercise_fixture: 1]
  import GuitarRitual.PlansFixtures, only: [block_fixture: 4, plan_fixture: 1]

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
end

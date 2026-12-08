defmodule GuitarRitual.PlansFixtures do
  @moduledoc "Test helpers for creating plans, blocks and changes."

  alias GuitarRitual.Accounts.Scope
  alias GuitarRitual.Exercises
  alias GuitarRitual.ExercisesFixtures
  alias GuitarRitual.Plans

  import GuitarRitual.ExercisesFixtures, only: [exercise_fixture: 1]

  @doc "The scope's plan, created when missing."
  def plan_fixture(%Scope{} = scope) do
    {:ok, plan} = Plans.create_plan(scope)
    plan
  end

  @doc """
  Adds a block of `exercise` through the context so positions stay contiguous.

  `attrs` may carry `:day` (default 1, Monday) and `:block_id`; other keys are applied
  with `update` changes afterwards (`:duration_minutes`, `:start_bpm`, `:target_bpm`,
  `:notes`). Returns the canonical block map.
  """
  def block_fixture(%Scope{} = scope, plan, exercise, attrs \\ %{}) do
    _ = plan_fixture_for(scope, plan)
    attrs = Map.new(attrs)
    {day, attrs} = Map.pop(attrs, :day, 1)
    {block_id, attrs} = Map.pop(attrs, :block_id, Ecto.UUID.generate())

    {:ok, %{block: block}} =
      Plans.apply_change(
        scope,
        change("add", %{"block_id" => block_id, "exercise_id" => exercise.id, "day" => day})
      )

    Enum.reduce(attrs, block, fn {field, value}, block ->
      {:ok, _} =
        Plans.apply_change(
          scope,
          change("update", %{
            "block_id" => block.id,
            "field" => to_string(field),
            "value" => value
          })
        )

      Map.put(block, field, value)
    end)
  end

  @doc """
  Creates an exercise carrying `count` clips (see `clip_attrs/2`) and adds a block of it
  to `day`. Returns `{exercise, block}`.
  """
  def block_with_clips_fixture(%Scope{} = scope, plan, count, attrs \\ %{}) do
    {:ok, exercise, _warnings} =
      Exercises.create_exercise(
        scope,
        ExercisesFixtures.exercise_attrs_with_clips(count, Map.get(attrs, :exercise, %{}))
      )

    {exercise, block_fixture(scope, plan, exercise, Map.delete(attrs, :exercise))}
  end

  @doc "A change map with a fresh id, as the client sends it."
  def change(op, attrs \\ %{}),
    do: Map.merge(%{"id" => Ecto.UUID.generate(), "op" => op}, stringify(attrs))

  @doc "Adds `count` blocks on `day`, each from its own exercise; returns the blocks."
  def seed_blocks(%Scope{} = scope, plan, day, count) do
    for _ <- 1..count//1 do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: day})
    end
  end

  defp plan_fixture_for(scope, plan), do: plan || plan_fixture(scope)

  defp stringify(attrs), do: Map.new(attrs, fn {k, v} -> {to_string(k), v} end)
end

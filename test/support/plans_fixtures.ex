defmodule Fretmonk.PlansFixtures do
  @moduledoc "Test helpers for creating plans, blocks and changes."

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Exercises
  alias Fretmonk.ExercisesFixtures
  alias Fretmonk.Plans
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Repo

  import Ecto.Query, only: [from: 2]
  import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1]

  @doc """
  The blocks of `weekday` as one list for the first active plan: `nil` without an active plan,
  else `%{plan_id, blocks}` (blocks of every active plan, flattened). A thin view over
  `Plans.active_day_blocks/2` for tests that care about block content, not grouping.
  """
  def day_blocks(%Scope{} = scope, weekday) do
    case Plans.list_active_plans(scope) do
      [] ->
        nil

      [first | _] ->
        blocks = scope |> Plans.active_day_blocks(weekday) |> Enum.flat_map(& &1.blocks)
        %{plan_id: first.id, blocks: blocks}
    end
  end

  @doc """
  The scope's plan, created when missing.

  With options it always inserts one more plan for the user (several plans per user):
  `:name` (default unique) and `:active` (default true only when the user has no active
  plan yet). Returns the `Plan`.
  """
  def plan_fixture(scope, opts \\ [])

  def plan_fixture(%Scope{} = scope, []) do
    List.first(Plans.list_active_plans(scope)) || plan_fixture(scope, active: true)
  end

  def plan_fixture(%Scope{user: user}, opts) do
    name = Keyword.get(opts, :name, "Plan #{System.unique_integer([:positive])}")
    active = Keyword.get_lazy(opts, :active, fn -> not active_plan?(user.id) end)

    Repo.insert!(Plan.create_changeset(user.id, name, active))
  end

  @doc """
  Adds `count` blocks on `day` (default 1, Monday), each carrying tools and notes, so
  duplication tests can compare every copied field. Returns the blocks.
  """
  def blocks_with_tools_and_notes_fixture(%Scope{} = scope, plan, day \\ 1, count \\ 2) do
    for n <- 1..count//1 do
      block =
        block_fixture(scope, plan, exercise_fixture(scope), %{
          day: day,
          notes: "Notes #{n}"
        })

      {:ok, _} =
        Plans.apply_change(
          scope,
          change(
            scope,
            "set_tool",
            %{"block_id" => block.id, "tool" => "metronome", "on" => true},
            plan
          )
        )

      Map.put(block, :tools, ["metronome"])
    end
  end

  @doc """
  Adds a block of `exercise` through the context so positions stay contiguous.

  `attrs` may carry `:day` (default 1, Monday) and `:block_id`; other keys are applied
  with `update` changes afterwards (`:duration_minutes`, `:start_bpm`, `:target_bpm`,
  `:notes`). Returns the canonical block map.
  """
  def block_fixture(%Scope{} = scope, plan, exercise, attrs \\ %{}) do
    plan = plan_fixture_for(scope, plan)
    attrs = Map.new(attrs)
    {day, attrs} = Map.pop(attrs, :day, 1)
    {block_id, attrs} = Map.pop(attrs, :block_id, Ecto.UUID.generate())

    {:ok, %{block: block}} =
      Plans.apply_change(
        scope,
        change(
          scope,
          "add",
          %{"block_id" => block_id, "exercise_id" => exercise.id, "day" => day},
          plan
        )
      )

    Enum.reduce(attrs, block, fn {field, value}, block ->
      {:ok, _} =
        Plans.apply_change(
          scope,
          change(
            scope,
            "update",
            %{"block_id" => block.id, "field" => to_string(field), "value" => value},
            plan
          )
        )

      Map.put(block, field, value)
    end)
  end

  @doc """
  Adds a block of `exercise` whose stored tools are the legacy `fretboard_scales` value (plus
  `extra` tools), written directly so it bypasses the `set_tool` guard. Returns the block map.
  """
  def legacy_fretboard_block_fixture(%Scope{} = scope, plan, exercise, extra \\ ["metronome"]) do
    block = block_fixture(scope, plan, exercise)
    tools = Enum.uniq(["fretboard_scales" | extra])

    {1, _} =
      Repo.update_all(
        from(b in "plan_blocks", where: b.id == type(^block.id, :binary_id)),
        set: [tools: tools]
      )

    Map.put(block, :tools, Enum.map(tools, &String.to_existing_atom/1))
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

  @doc "A change map with a fresh id and no plan, as a malformed client would send it."
  def change(op, attrs \\ %{}),
    do: Map.merge(%{"id" => Ecto.UUID.generate(), "op" => op}, stringify(attrs))

  @doc """
  A change map for the scope's active plan (or `plan`), as the client sends it.
  """
  def change(%Scope{} = scope, op, attrs, plan \\ nil) do
    plan_id = (plan || List.first(Plans.list_active_plans(scope))).id
    Map.put(change(op, attrs), "plan_id", plan_id)
  end

  @doc "The snapshot of the scope's active plan."
  def active_snapshot(%Scope{} = scope),
    do: Plans.snapshot(scope, List.first(Plans.list_active_plans(scope)).id)

  @doc "Adds `count` blocks on `day`, each from its own exercise; returns the blocks."
  def seed_blocks(%Scope{} = scope, plan, day, count) do
    for _ <- 1..count//1 do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: day})
    end
  end

  @doc """
  Creates `count` (1..3) active plans for the scope's user, each with `blocks` blocks on `day`
  (default Monday, up to 30), and returns them in plan order. Names sort as given, so the
  order is predictable: `"Plan A"`, `"Plan B"`, `"Plan C"`.
  """
  def active_plans_fixture(%Scope{} = scope, count, opts \\ []) when count in 1..3 do
    day = Keyword.get(opts, :day, 1)
    blocks = Keyword.get(opts, :blocks, 0)

    for letter <- Enum.take(~w(A B C), count) do
      plan = plan_fixture(scope, name: "Plan #{letter}", active: true)
      if blocks > 0, do: seed_blocks(scope, plan, day, blocks)
      plan
    end
  end

  defp active_plan?(user_id),
    do: Repo.exists?(from(p in Plan, where: p.user_id == ^user_id and p.active))

  defp plan_fixture_for(scope, plan), do: plan || plan_fixture(scope)

  defp stringify(attrs), do: Map.new(attrs, fn {k, v} -> {to_string(k), v} end)
end

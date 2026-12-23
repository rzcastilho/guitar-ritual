defmodule Fretmonk.Plans.MoveTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.Plans

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0, exercise_fixture: 1]
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]

  defp request_id, do: Ecto.UUID.generate()

  defp three_plans do
    scope = scope_fixture()
    a = plan_fixture(scope, name: "Alpha", active: true)
    b = plan_fixture(scope, name: "Bravo", active: true)
    c = plan_fixture(scope, name: "Charlie", active: true)
    {scope, a, b, c}
  end

  defp names(scope), do: Enum.map(Plans.list_active_plans(scope), & &1.name)

  test "the first move saves the name arrangement with the move applied (FR-006a)" do
    {scope, a, b, c} = three_plans()
    refute Plans.custom_plan_order?(scope)

    assert {:ok, %{order: order, position: 1, count: 3, duplicate: false}} =
             Plans.move_plan(scope, request_id(), b.id, "up")

    assert order == [b.id, a.id, c.id]
    assert Plans.custom_plan_order?(scope)
    assert names(scope) == ["Bravo", "Alpha", "Charlie"]
    assert Plans.plan_ranks(scope) == %{b.id => 1, a.id => 2, c.id => 3}
  end

  test "moves swap with the neighbour of a saved order" do
    {scope, a, b, c} = three_plans()
    {:ok, _} = Plans.move_plan(scope, request_id(), c.id, "up")
    assert names(scope) == ["Alpha", "Charlie", "Bravo"]

    assert {:ok, %{position: 2}} = Plans.move_plan(scope, request_id(), a.id, "down")
    assert names(scope) == ["Charlie", "Alpha", "Bravo"]
    assert {:ok, %{position: 2}} = Plans.move_plan(scope, request_id(), b.id, "up")
    assert names(scope) == ["Charlie", "Bravo", "Alpha"]
  end

  test "three plans reverse in at most three moves (SC-003)" do
    {scope, a, b, c} = three_plans()
    {:ok, _} = Plans.move_plan(scope, request_id(), c.id, "up")
    {:ok, _} = Plans.move_plan(scope, request_id(), c.id, "up")
    {:ok, _} = Plans.move_plan(scope, request_id(), b.id, "up")
    assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [c.id, b.id, a.id]
  end

  test "edges, inactive plans and a single active plan are refused and write nothing" do
    {scope, a, b, c} = three_plans()
    assert {:stale, :edge} = Plans.move_plan(scope, request_id(), a.id, "up")
    assert {:stale, :edge} = Plans.move_plan(scope, request_id(), c.id, "down")
    refute Plans.custom_plan_order?(scope)

    {:ok, _} = Plans.deactivate_plan(scope, request_id(), b.id)
    assert {:stale, :inactive} = Plans.move_plan(scope, request_id(), b.id, "up")

    {:ok, _} = Plans.deactivate_plan(scope, request_id(), c.id)
    assert {:stale, :edge} = Plans.move_plan(scope, request_id(), a.id, "down")
  end

  test "a refusal is not recorded: the same request id can be used again" do
    {scope, a, b, _c} = three_plans()
    id = request_id()
    assert {:stale, :edge} = Plans.move_plan(scope, id, a.id, "up")
    assert {:ok, %{duplicate: false}} = Plans.move_plan(scope, id, b.id, "up")
  end

  test "foreign, missing and malformed plan ids are :gone" do
    {scope, _a, _b, _c} = three_plans()
    other = scope_fixture()
    foreign = plan_fixture(other, name: "Foreign", active: true)

    assert Plans.move_plan(scope, request_id(), foreign.id, "up") == :gone
    assert Plans.move_plan(scope, request_id(), Ecto.UUID.generate(), "up") == :gone
    assert Plans.move_plan(scope, request_id(), "nope", "up") == :gone
  end

  test "malformed request id and direction are invalid" do
    {scope, a, _b, _c} = three_plans()
    assert {:invalid, %{request_id: _}} = Plans.move_plan(scope, "nope", a.id, "up")

    assert {:invalid, %{direction: "plans.error.move_invalid"}} =
             Plans.move_plan(scope, request_id(), a.id, "left")
  end

  test "a repeated request id does not move twice" do
    {scope, a, b, c} = three_plans()
    id = request_id()
    assert {:ok, %{duplicate: false}} = Plans.move_plan(scope, id, c.id, "up")

    assert {:ok, %{duplicate: true, order: order, position: 2}} =
             Plans.move_plan(scope, id, c.id, "up")

    assert order == [a.id, c.id, b.id]
    assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [a.id, c.id, b.id]
  end

  test "practice groups follow the saved order, blocks keep their plan order" do
    {scope, a, b, _c} = three_plans()
    exercise = exercise_fixture(scope)
    first = block_fixture(scope, a, exercise, %{day: 2})
    second = block_fixture(scope, a, exercise, %{day: 2})
    other = block_fixture(scope, b, exercise, %{day: 2})

    assert [%{plan_id: a_id}, %{plan_id: b_id}] = Plans.active_day_blocks(scope, 2)
    assert {a_id, b_id} == {a.id, b.id}

    {:ok, _} = Plans.move_plan(scope, request_id(), b.id, "up")

    assert [%{plan_id: b_id, blocks: [%{id: other_id}]}, %{plan_id: a_id, blocks: blocks}] =
             Plans.active_day_blocks(scope, 2)

    assert {b_id, other_id, a_id} == {b.id, other.id, a.id}
    assert Enum.map(blocks, & &1.id) == [first.id, second.id]
  end
end

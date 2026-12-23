defmodule Fretmonk.Plans.OwnershipTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.Plans

  import Fretmonk.ExercisesFixtures
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]

  alias Fretmonk.PlansFixtures

  setup do
    owner = scope_fixture()
    intruder = scope_fixture()
    plan_fixture(owner)
    plan_fixture(intruder)
    {:ok, owner: owner, intruder: intruder}
  end

  defp add(scope, exercise_id, block_id, plan_id \\ nil) do
    plan_id =
      case plan_id do
        :none -> nil
        nil -> (List.first(Plans.list_active_plans(scope)) || %{id: Ecto.UUID.generate()}).id
        id -> id
      end

    Plans.apply_change(
      scope,
      PlansFixtures.change("add", %{
        "plan_id" => plan_id,
        "block_id" => block_id,
        "exercise_id" => exercise_id,
        "day" => 1
      })
    )
  end

  defp snapshot(scope), do: PlansFixtures.active_snapshot(scope)

  test "exercise own/foreign/missing/malformed give the same outcome for foreign ones",
       %{owner: owner, intruder: intruder} do
    exercise = exercise_fixture(owner)

    assert {:ok, _} = add(owner, exercise.id, Ecto.UUID.generate())

    outcomes =
      for id <- [exercise.id, Ecto.UUID.generate()] do
        add(intruder, id, Ecto.UUID.generate())
      end

    assert outcomes == [:gone, :gone]
    assert {:invalid, _} = add(intruder, "malformed", Ecto.UUID.generate())
    assert snapshot(intruder).blocks == []
  end

  test "a change for a foreign, missing or malformed plan is plan_gone and writes nothing",
       %{owner: owner, intruder: intruder} do
    exercise = exercise_fixture(intruder)
    owner_plan = List.first(Plans.list_active_plans(owner))

    for plan_id <- [owner_plan.id, Ecto.UUID.generate(), "malformed", nil] do
      assert :plan_gone = add(intruder, exercise.id, Ecto.UUID.generate(), plan_id || :none)
    end

    assert snapshot(owner).blocks == []
    assert Repo.aggregate(Fretmonk.Plans.Change, :count) == 0
  end

  test "a foreign block id cannot be reused", %{owner: owner, intruder: intruder} do
    block = block_fixture(owner, nil, exercise_fixture(owner), %{day: 2})
    own_exercise = exercise_fixture(intruder)

    assert :gone = add(intruder, own_exercise.id, block.id)
    assert [%{id: id}] = snapshot(owner).blocks
    assert id == block.id
    assert snapshot(intruder).blocks == []
  end

  test "a foreign change id is gone, not duplicate", %{owner: owner, intruder: intruder} do
    exercise = exercise_fixture(owner)
    own = exercise_fixture(intruder)
    shared = Ecto.UUID.generate()

    assert {:ok, %{block: _}} =
             Plans.apply_change(
               owner,
               %{
                 "id" => shared,
                 "plan_id" => List.first(Plans.list_active_plans(owner)).id,
                 "op" => "add",
                 "block_id" => Ecto.UUID.generate(),
                 "exercise_id" => exercise.id,
                 "day" => 1
               }
             )

    assert :gone =
             Plans.apply_change(
               intruder,
               %{
                 "id" => shared,
                 "plan_id" => List.first(Plans.list_active_plans(intruder)).id,
                 "op" => "add",
                 "block_id" => Ecto.UUID.generate(),
                 "exercise_id" => own.id,
                 "day" => 1
               }
             )
  end

  test "a user without a plan gets plan_gone, not an error" do
    scope = scope_fixture()
    exercise = exercise_fixture(scope)
    assert :plan_gone = add(scope, exercise.id, Ecto.UUID.generate())
    assert List.first(Plans.list_active_plans(scope)) == nil
  end

  test "count_blocks_using_exercise only counts the user's blocks",
       %{owner: owner, intruder: intruder} do
    exercise = exercise_fixture(owner)
    for _ <- 1..2, do: add(owner, exercise.id, Ecto.UUID.generate())

    assert Plans.count_blocks_using_exercise(owner, exercise.id) == 2
    assert Plans.count_blocks_using_exercise(intruder, exercise.id) == 0
    assert Plans.count_blocks_using_exercise(owner, Ecto.UUID.generate()) == 0
    assert Plans.count_blocks_using_exercise(owner, "malformed") == 0
  end

  test "day_blocks never returns another user's clips", %{owner: owner, intruder: intruder} do
    {owner_exercise, _} = block_with_clips_fixture(owner, nil, 2, %{day: 1})
    {intruder_exercise, _} = block_with_clips_fixture(intruder, nil, 1, %{day: 1})

    assert %{blocks: [%{exercise_id: owner_id, clips: owner_clips}]} =
             PlansFixtures.day_blocks(owner, 1)

    assert %{blocks: [%{exercise_id: intruder_id, clips: intruder_clips}]} =
             PlansFixtures.day_blocks(intruder, 1)

    assert owner_id == owner_exercise.id
    assert intruder_id == intruder_exercise.id
    assert length(owner_clips) == 2
    assert length(intruder_clips) == 1
    assert MapSet.disjoint?(MapSet.new(owner_clips, & &1.id), MapSet.new(intruder_clips, & &1.id))
  end

  test "reads and writes give the same not-found outcome for foreign, missing and malformed plan ids",
       %{owner: owner, intruder: intruder} do
    owner_plan = List.first(Plans.list_active_plans(owner))
    ids = [owner_plan.id, Ecto.UUID.generate(), "malformed", nil]

    assert Enum.map(ids, &Plans.get_plan(intruder, &1)) == [nil, nil, nil, nil]
    assert Enum.map(ids, &Plans.owns_plan?(intruder, &1)) == [false, false, false, false]
    assert Enum.map(ids, &Plans.snapshot(intruder, &1)) == [nil, nil, nil, nil]

    assert Enum.map(ids, &Plans.activate_plan(intruder, Ecto.UUID.generate(), &1)) ==
             [:gone, :gone, :gone, :gone]

    assert Plans.get_plan(owner, owner_plan.id).active
    assert Plans.owns_plan?(owner, owner_plan.id)
  end
end

defmodule GuitarRitual.Plans.OwnershipTest do
  use GuitarRitual.DataCase, async: true

  alias GuitarRitual.Plans

  import GuitarRitual.ExercisesFixtures
  import GuitarRitual.PlansFixtures, except: [change: 1, change: 2]

  alias GuitarRitual.PlansFixtures

  setup do
    owner = scope_fixture()
    intruder = scope_fixture()
    plan_fixture(owner)
    plan_fixture(intruder)
    {:ok, owner: owner, intruder: intruder}
  end

  defp add(scope, exercise_id, block_id) do
    Plans.apply_change(
      scope,
      PlansFixtures.change("add", %{
        "block_id" => block_id,
        "exercise_id" => exercise_id,
        "day" => 1
      })
    )
  end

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
    assert Plans.snapshot(intruder).blocks == []
  end

  test "a foreign block id cannot be reused", %{owner: owner, intruder: intruder} do
    block = block_fixture(owner, nil, exercise_fixture(owner), %{day: 2})
    own_exercise = exercise_fixture(intruder)

    assert :gone = add(intruder, own_exercise.id, block.id)
    assert [%{id: id}] = Plans.snapshot(owner).blocks
    assert id == block.id
    assert Plans.snapshot(intruder).blocks == []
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
                 "op" => "add",
                 "block_id" => Ecto.UUID.generate(),
                 "exercise_id" => own.id,
                 "day" => 1
               }
             )
  end

  test "a user without a plan is gone, not an error" do
    scope = scope_fixture()
    exercise = exercise_fixture(scope)
    assert :gone = add(scope, exercise.id, Ecto.UUID.generate())
    assert Plans.get_plan(scope) == nil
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
             Plans.day_blocks(owner, 1)

    assert %{blocks: [%{exercise_id: intruder_id, clips: intruder_clips}]} =
             Plans.day_blocks(intruder, 1)

    assert owner_id == owner_exercise.id
    assert intruder_id == intruder_exercise.id
    assert length(owner_clips) == 2
    assert length(intruder_clips) == 1
    assert MapSet.disjoint?(MapSet.new(owner_clips, & &1.id), MapSet.new(intruder_clips, & &1.id))
  end
end

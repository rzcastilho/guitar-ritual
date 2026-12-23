defmodule Fretmonk.Plans.OrderValidityTest do
  use Fretmonk.DataCase, async: false

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
  import Fretmonk.GalleryFixtures
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]

  alias Fretmonk.Plans
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Repo

  defp request_id, do: Ecto.UUID.generate()
  defp names(scope), do: Enum.map(Plans.list_active_plans(scope), & &1.name)

  # Alpha, Bravo, Charlie active with a saved order of the same sequence.
  defp saved_order do
    scope = scope_fixture()
    a = plan_fixture(scope, name: "Alpha", active: true)
    b = plan_fixture(scope, name: "Bravo", active: true)
    c = plan_fixture(scope, name: "Charlie", active: true)
    {:ok, _} = Plans.move_plan(scope, request_id(), c.id, "up")
    {:ok, _} = Plans.move_plan(scope, request_id(), c.id, "down")
    assert Plans.custom_plan_order?(scope)
    assert names(scope) == ["Alpha", "Bravo", "Charlie"]
    {scope, a, b, c}
  end

  test "deactivate, activate, rename, delete and reactivate keep a valid order" do
    {scope, a, b, c} = saved_order()
    d = plan_fixture(scope, name: "Delta", active: false)

    {:ok, _} = Plans.deactivate_plan(scope, request_id(), b.id)
    assert names(scope) == ["Alpha", "Charlie"]
    assert Repo.get!(Plan, b.id).order_position == nil

    {:ok, _} = Plans.activate_plan(scope, request_id(), d.id)
    assert names(scope) == ["Alpha", "Charlie", "Delta"]

    {:ok, _} = Plans.rename_plan(scope, request_id(), a.id, "Zulu")
    assert names(scope) == ["Zulu", "Charlie", "Delta"]

    {:ok, _} = Plans.delete_plan(scope, request_id(), c.id)
    assert names(scope) == ["Zulu", "Delta"]

    {:ok, _} = Plans.activate_plan(scope, request_id(), b.id)
    assert names(scope) == ["Zulu", "Delta", "Bravo"]
    assert Map.values(Plans.plan_ranks(scope)) |> Enum.sort() == [1, 2, 3]
  end

  test "reactivation goes last and a no-op activation does not move the plan" do
    {scope, a, b, _c} = saved_order()

    {:ok, _} = Plans.deactivate_plan(scope, request_id(), a.id)
    {:ok, _} = Plans.activate_plan(scope, request_id(), a.id)
    assert names(scope) == ["Bravo", "Charlie", "Alpha"]

    {:ok, _} = Plans.activate_plan(scope, request_id(), b.id)
    assert names(scope) == ["Bravo", "Charlie", "Alpha"]
  end

  test "a rename keeps the position with a saved order and reorders without one" do
    {scope, a, _b, _c} = saved_order()
    {:ok, _} = Plans.rename_plan(scope, request_id(), a.id, "Zulu")
    assert names(scope) == ["Zulu", "Bravo", "Charlie"]

    other = scope_fixture()
    x = plan_fixture(other, name: "Alpha", active: true)
    _y = plan_fixture(other, name: "Bravo", active: true)
    refute Plans.custom_plan_order?(other)
    {:ok, _} = Plans.rename_plan(other, request_id(), x.id, "Zulu")
    assert names(other) == ["Bravo", "Zulu"]
  end

  test "a first plan created active takes position 1 in a saved order" do
    {scope, _a, b, c} = saved_order()
    for plan <- [b, c], do: {:ok, _} = Plans.delete_plan(scope, request_id(), plan.id)
    {:ok, _} = Plans.delete_plan(scope, request_id(), hd(Plans.list_active_plans(scope)).id)
    assert Plans.list_active_plans(scope) == []

    assert {:ok, %{plan: plan, activated: true}} = Plans.create_plan(scope, request_id(), "Fresh")
    assert plan.order_position == 1
    assert names(scope) == ["Fresh"]
  end

  test "activating a gallery copy places it last (US4-5)" do
    {scope, _a, _b, _c} = saved_order()
    source = shared_template_plan!()
    {:ok, %{plan: copy}} = Plans.copy_ready_plan(scope, request_id(), source.key)
    refute copy.active

    {:ok, _} = Plans.deactivate_plan(scope, request_id(), hd(Plans.list_active_plans(scope)).id)
    {:ok, _} = Plans.activate_plan(scope, request_id(), copy.id)
    assert List.last(Plans.list_active_plans(scope)).id == copy.id
  end

  test "the saved order survives deactivating every plan; the next activation goes last" do
    {scope, a, b, c} = saved_order()
    for plan <- [a, b, c], do: {:ok, _} = Plans.deactivate_plan(scope, request_id(), plan.id)
    assert Plans.list_active_plans(scope) == []
    assert Plans.plan_ranks(scope) == %{}
    assert Plans.custom_plan_order?(scope)

    {:ok, _} = Plans.activate_plan(scope, request_id(), c.id)
    {:ok, _} = Plans.activate_plan(scope, request_id(), a.id)
    assert names(scope) == ["Charlie", "Alpha"]
  end
end

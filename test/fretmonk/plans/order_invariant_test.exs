defmodule Fretmonk.Plans.OrderInvariantTest do
  use Fretmonk.DataCase, async: false

  import Ecto.Query
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]

  alias Fretmonk.Plans
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Repo

  @ops [:create, :activate, :deactivate, :rename, :delete, :move_up, :move_down]

  defp request_id, do: Ecto.UUID.generate()

  defp plans_of(scope), do: Repo.all(from(p in Plan, where: p.user_id == ^scope.user.id))

  defp assert_valid(scope) do
    plans = plans_of(scope)
    active_ids = for p <- plans, p.active, do: p.id
    ranks = Plans.plan_ranks(scope)

    assert Enum.sort(Map.keys(ranks)) == Enum.sort(active_ids)
    assert Enum.sort(Map.values(ranks)) == Enum.to_list(1..length(active_ids)//1)

    assert Enum.map(Plans.list_active_plans(scope), & &1.id) |> Enum.sort() ==
             Enum.sort(active_ids)

    for p <- plans do
      if p.active, do: assert(is_nil(p.order_position) or p.order_position >= 1)
      unless p.active, do: assert(is_nil(p.order_position))
    end

    if Plans.custom_plan_order?(scope) do
      positions = for p <- plans, p.active, do: p.order_position
      assert Enum.all?(positions, &is_integer/1)
      assert positions == Enum.uniq(positions)
    end
  end

  defp apply_op(scope, op, rand) do
    plans = plans_of(scope)
    pick = fn list -> if list == [], do: nil, else: Enum.at(list, rand.(length(list)) - 1) end

    case op do
      :create ->
        Plans.create_plan(scope, request_id(), "Plan #{rand.(1000)}")

      :activate ->
        if p = pick.(Enum.reject(plans, & &1.active)),
          do: Plans.activate_plan(scope, request_id(), p.id)

      :deactivate ->
        if p = pick.(Enum.filter(plans, & &1.active)),
          do: Plans.deactivate_plan(scope, request_id(), p.id)

      :rename ->
        if p = pick.(plans),
          do: Plans.rename_plan(scope, request_id(), p.id, "Name #{rand.(1000)}")

      :delete ->
        if p = pick.(plans), do: Plans.delete_plan(scope, request_id(), p.id)

      :move_up ->
        if p = pick.(Enum.filter(plans, & &1.active)),
          do: Plans.move_plan(scope, request_id(), p.id, "up")

      :move_down ->
        if p = pick.(Enum.filter(plans, & &1.active)),
          do: Plans.move_plan(scope, request_id(), p.id, "down")
    end
  end

  for seed <- 1..5 do
    test "random operation sequences keep the order valid (seed #{seed})" do
      scope = scope_fixture()
      :rand.seed(:exsss, {unquote(seed), 42, 7})
      rand = fn n -> :rand.uniform(n) end

      for _ <- 1..40 do
        op = Enum.at(@ops, rand.(length(@ops)) - 1)
        apply_op(scope, op, rand)
        assert_valid(scope)
      end
    end
  end

  test "concurrent operations leave a valid order" do
    scope = scope_fixture()
    for n <- 1..3, do: {:ok, _} = Plans.create_plan(scope, request_id(), "Seed #{n}")
    for p <- plans_of(scope), not p.active, do: Plans.activate_plan(scope, request_id(), p.id)

    1..24
    |> Task.async_stream(
      fn n ->
        :rand.seed(:exsss, {n, 3, 9})
        rand = fn m -> :rand.uniform(m) end
        op = Enum.at(@ops, rand.(length(@ops)) - 1)
        apply_op(scope, op, rand)
      end,
      timeout: :infinity,
      max_concurrency: 6
    )
    |> Stream.run()

    assert_valid(scope)
  end
end

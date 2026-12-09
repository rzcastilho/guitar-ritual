defmodule GuitarRitual.Plans.PerformanceTest do
  use GuitarRitual.DataCase, async: true

  alias GuitarRitual.Plans

  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 0]
  import GuitarRitual.PlansFixtures, except: [change: 1, change: 2]

  # SC-004: every plan action gives feedback within two seconds at the plan limit.
  @budget_ms 2_000

  defp timed(fun) do
    {micros, result} = :timer.tc(fun)
    assert micros / 1_000 < @budget_ms
    result
  end

  test "list, activate, create and rename stay within budget at 100 plans" do
    scope = scope_fixture()
    for n <- 1..99, do: plan_fixture(scope, name: "Plan #{n}")

    assert length(timed(fn -> Plans.list_plans(scope) end)) == 99

    target = scope |> Plans.list_plans() |> List.last()
    assert {:ok, _} = timed(fn -> Plans.activate_plan(scope, Ecto.UUID.generate(), target.id) end)

    assert {:ok, %{plan: plan}} =
             timed(fn -> Plans.create_plan(scope, Ecto.UUID.generate(), "Plan 100") end)

    assert {:ok, _} =
             timed(fn -> Plans.rename_plan(scope, Ecto.UUID.generate(), plan.id, "Renamed") end)

    assert {:limit, 100} =
             timed(fn -> Plans.create_plan(scope, Ecto.UUID.generate(), "Plan 101") end)

    assert length(timed(fn -> Plans.list_plans(scope) end)) == 100
  end
end

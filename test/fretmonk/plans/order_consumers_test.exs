defmodule Fretmonk.Plans.OrderConsumersTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.DataExport
  alias Fretmonk.Plans

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0, exercise_fixture: 2]
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]

  defp request_id, do: Ecto.UUID.generate()

  # SC-002: every reader of plan order shows one sequence.
  test "all readers of plan order agree on a saved order" do
    scope = scope_fixture()
    exercise = exercise_fixture(scope, %{})

    [a, b, c] =
      for name <- ~w(Alpha Bravo Charlie) do
        plan = plan_fixture(scope, name: name, active: true)
        block_fixture(scope, plan, exercise, %{day: 1})
        plan
      end

    {:ok, _} = Plans.move_plan(scope, request_id(), c.id, "up")
    {:ok, _} = Plans.move_plan(scope, request_id(), c.id, "up")
    {:ok, _} = Plans.move_plan(scope, request_id(), b.id, "up")
    expected = [c.id, b.id, a.id]

    assert Enum.map(Plans.list_active_plans(scope), & &1.id) == expected

    assert scope |> Plans.list_plans() |> Enum.filter(& &1.active) |> Enum.map(& &1.id) ==
             expected

    assert scope |> Plans.list_plan_rows() |> Enum.filter(& &1.active) |> Enum.map(& &1.id) ==
             expected

    assert scope |> Plans.plan_ranks() |> Enum.sort_by(&elem(&1, 1)) |> Enum.map(&elem(&1, 0)) ==
             expected

    assert Plans.default_plan(scope).id == c.id

    assert scope |> Plans.active_day_blocks(1) |> Enum.map(& &1.plan_id) |> Enum.uniq() ==
             expected

    exported =
      scope
      |> DataExport.build(~U[2026-12-12 23:59:58Z])
      |> DataExport.encode()
      |> IO.iodata_to_binary()
      |> Jason.decode!()

    assert exported["plans"]
           |> Enum.filter(& &1["active"])
           |> Enum.sort_by(& &1["order_position"])
           |> Enum.map(& &1["id"]) == expected
  end
end

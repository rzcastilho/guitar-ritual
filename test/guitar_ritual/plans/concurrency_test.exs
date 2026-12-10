defmodule GuitarRitual.Plans.ConcurrencyTest do
  # Parallel activations need the sandbox in shared mode.
  use GuitarRitual.DataCase, async: false

  alias GuitarRitual.Plans

  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 0]
  import GuitarRitual.PlansFixtures, except: [change: 1, change: 2]

  test "parallel activations leave exactly one active plan (SC-006)" do
    scope = scope_fixture()
    plans = for n <- 1..5, do: plan_fixture(scope, name: "Plan #{n}", active: n == 1)

    plans
    |> Enum.flat_map(&[&1, &1])
    |> Task.async_stream(
      fn plan -> Plans.activate_plan(scope, Ecto.UUID.generate(), plan.id) end,
      max_concurrency: 10,
      timeout: :infinity
    )
    |> Enum.each(fn {:ok, result} -> assert {:ok, _} = result end)

    assert [_one] = for(p <- Plans.list_plans(scope), p.active, do: p.id)
  end

  test "parallel creates at 99 plans yield exactly 100" do
    scope = scope_fixture()
    for n <- 1..99, do: plan_fixture(scope, name: "P#{n}")

    1..8
    |> Task.async_stream(
      fn n -> Plans.create_plan(scope, Ecto.UUID.generate(), "Extra #{n}") end,
      max_concurrency: 8,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, result} -> result end)
    |> then(fn results ->
      assert Enum.count(results, &match?({:ok, _}, &1)) == 1
      assert Enum.count(results, &match?({:limit, 100}, &1)) == 7
    end)

    assert length(Plans.list_plans(scope)) == 100
  end

  test "a doubled request id yields one plan" do
    scope = scope_fixture()
    request_id = Ecto.UUID.generate()

    1..4
    |> Task.async_stream(fn _ -> Plans.create_plan(scope, request_id, "Twice") end,
      max_concurrency: 4,
      timeout: :infinity
    )
    |> Enum.each(fn {:ok, result} -> assert {:ok, _} = result end)

    assert [%{name: "Twice"}] = Plans.list_plans(scope)
  end
end

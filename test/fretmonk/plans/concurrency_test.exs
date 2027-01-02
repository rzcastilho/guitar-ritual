defmodule Fretmonk.Plans.ConcurrencyTest do
  # Parallel activations need the sandbox in shared mode.
  use Fretmonk.DataCase, async: false

  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.Exercise
  alias Fretmonk.Plans
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Repo

  import Ecto.Query, only: [from: 2]
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
  import Fretmonk.FreeTierHelpers
  import Fretmonk.GalleryFixtures, only: [shared_template_plan!: 0]
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]

  test "parallel activations never leave more than 3 active plans (SC-004)" do
    scope = scope_fixture()
    plans = for n <- 1..6, do: plan_fixture(scope, name: "Plan #{n}", active: false)

    results =
      plans
      |> Task.async_stream(
        fn plan -> Plans.activate_plan(scope, Ecto.UUID.generate(), plan.id) end,
        max_concurrency: 6,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, result} -> result end)

    assert Enum.count(results, &match?({:ok, _}, &1)) == 3
    assert Enum.count(results, &(&1 == {:limit, :active_plans})) == 3
    assert Plans.active_count(scope) == 3
  end

  test "parallel repeated activations of the same plans stay within the limit" do
    scope = scope_fixture()
    plans = for n <- 1..5, do: plan_fixture(scope, name: "Plan #{n}", active: n == 1)

    plans
    |> Enum.flat_map(&[&1, &1])
    |> Task.async_stream(
      fn plan -> Plans.activate_plan(scope, Ecto.UUID.generate(), plan.id) end,
      max_concurrency: 10,
      timeout: :infinity
    )
    |> Enum.each(fn {:ok, result} ->
      assert match?({:ok, _}, result) or result == {:limit, :active_plans}
    end)

    assert Plans.active_count(scope) == 3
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
      assert Enum.count(results, &match?({:limit, %{limit: 100}}, &1)) == 7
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

  test "parallel moves leave each active plan exactly once (SC-004, FR-016)" do
    scope = scope_fixture()
    plans = for n <- 1..3, do: plan_fixture(scope, name: "Move #{n}", active: true)
    ids = Enum.map(plans, & &1.id)

    results =
      for(plan <- plans, direction <- ["up", "down"], _ <- 1..2, do: {plan, direction})
      |> Task.async_stream(
        fn {plan, direction} ->
          Plans.move_plan(scope, Ecto.UUID.generate(), plan.id, direction)
        end,
        max_concurrency: 12,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, result} -> result end)

    assert Enum.all?(results, fn
             {:ok, _} -> true
             {:stale, :edge} -> true
             _ -> false
           end)

    ranks = Plans.plan_ranks(scope)
    assert Enum.sort(Map.keys(ranks)) == Enum.sort(ids)
    assert Enum.sort(Map.values(ranks)) == [1, 2, 3]
  end

  describe "gallery copy at the Free plan limit (068)" do
    setup do
      limit = Entitlements.limit(Entitlements.for_tier(:free), :plans)
      %{limit: limit, source: shared_template_plan!()}
    end

    test "a copy at the limit is refused and nothing is partly created", ctx do
      scope = scope_fixture() |> set_tier(:free)
      seed_plans(scope, ctx.limit)

      assert {:limit, %{limit: limit, count: count}} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), ctx.source.key)

      assert {limit, count} == {ctx.limit, ctx.limit}

      assert Repo.aggregate(from(p in Plan, where: p.user_id == ^scope.user.id), :count) ==
               ctx.limit

      assert Repo.aggregate(from(e in Exercise, where: e.user_id == ^scope.user.id), :count) == 0
    end

    test "parallel copies with one slot left create exactly one whole plan", ctx do
      scope = scope_fixture() |> set_tier(:free)
      seed_plans(scope, ctx.limit - 1)

      results =
        1..4
        |> Task.async_stream(
          fn _ ->
            Plans.copy_ready_plan(scope, Ecto.UUID.generate(), ctx.source.key, again: true)
          end,
          max_concurrency: 4,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &match?({:ok, %{exercises_count: 2}}, &1)) == 1
      assert Enum.count(results, &match?({:limit, %{limit: _, count: _}}, &1)) == 3

      assert Repo.aggregate(from(p in Plan, where: p.user_id == ^scope.user.id), :count) ==
               ctx.limit

      # The one copy brought its two exercises, the refused ones brought none.
      assert Repo.aggregate(from(e in Exercise, where: e.user_id == ^scope.user.id), :count) == 2
    end
  end
end

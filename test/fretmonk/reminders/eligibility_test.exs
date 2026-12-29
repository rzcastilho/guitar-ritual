defmodule Fretmonk.Reminders.EligibilityTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.Plans
  alias Fretmonk.Practice.DayState
  alias Fretmonk.Reminders.Eligibility

  import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1, scope_fixture: 0]
  import Fretmonk.PlansFixtures

  # 2026-12-29 is a Tuesday
  @date ~D[2026-12-29]
  @tuesday 2

  setup do
    %{scope: scope_fixture()}
  end

  defp block(scope, plan, day, minutes) do
    block_fixture(scope, plan, exercise_fixture(scope), %{day: day, duration_minutes: minutes})
  end

  defp save_state(scope, plan, blocks, opts \\ []) do
    Repo.insert!(%DayState{
      user_id: scope.user.id,
      plan_id: plan.id,
      date: Keyword.get(opts, :date, @date),
      weekday: Keyword.get(opts, :weekday, @tuesday),
      blocks: Map.new(blocks, fn {block, completed} -> {block.id, entry(completed)} end),
      saved_at: DateTime.utc_now()
    })
  end

  defp entry(completed), do: %{"remaining_ms" => 0, "completed" => completed}

  defp today(scope), do: Eligibility.today(scope.user.id, @date, @tuesday)

  test "no plan at all is :no_blocks", %{scope: scope} do
    assert today(scope) == :no_blocks
  end

  test "a rest day is :no_blocks", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    block(scope, plan, 1, 10)

    assert today(scope) == :no_blocks
  end

  test "an inactive plan is ignored", %{scope: scope} do
    plan = plan_fixture(scope, active: false)
    block(scope, plan, @tuesday, 10)

    assert today(scope) == :no_blocks
  end

  test "an open day reminds with the plan, block count and minutes", %{scope: scope} do
    plan = plan_fixture(scope, name: "Warm up", active: true)
    for minutes <- [10, 15, 20], do: block(scope, plan, @tuesday, minutes)

    assert {:remind,
            %{plans: [%{name: "Warm up", blocks: 3, minutes: 45}], blocks: 3, minutes: 45}} =
             today(scope)
  end

  test "every block completed is :complete", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    one = block(scope, plan, @tuesday, 10)
    two = block(scope, plan, @tuesday, 10)
    save_state(scope, plan, [{one, true}, {two, true}])

    assert today(scope) == :complete
  end

  test "a partial day reminds and the totals count the whole day", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    one = block(scope, plan, @tuesday, 10)
    two = block(scope, plan, @tuesday, 20)
    save_state(scope, plan, [{one, true}, {two, false}])

    assert {:remind, %{blocks: 2, minutes: 30}} = today(scope)
  end

  test "a block without an entry is not completed", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    one = block(scope, plan, @tuesday, 10)
    block(scope, plan, @tuesday, 10)
    save_state(scope, plan, [{one, true}])

    assert {:remind, %{blocks: 2}} = today(scope)
  end

  test "a block added after completing the day reminds again", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    one = block(scope, plan, @tuesday, 10)
    save_state(scope, plan, [{one, true}])
    assert today(scope) == :complete

    block(scope, plan, @tuesday, 5)

    assert {:remind, %{blocks: 2, minutes: 15}} = today(scope)
  end

  test "practice on another weekday or date does not count", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    one = block(scope, plan, @tuesday, 10)
    save_state(scope, plan, [{one, true}], weekday: 3)
    save_state(scope, plan, [{one, true}], date: Date.add(@date, -7))

    assert {:remind, %{blocks: 1}} = today(scope)
  end

  test "several active plans are listed in plan order with summed totals", %{scope: scope} do
    [a, b, c] = active_plans_fixture(scope, 3)
    block(scope, c, @tuesday, 30)
    block(scope, a, @tuesday, 10)
    block(scope, a, @tuesday, 5)
    block(scope, b, 1, 45)

    assert {:remind, summary} = today(scope)

    assert [%{name: "Plan A", blocks: 2, minutes: 15}, %{name: "Plan C", blocks: 1, minutes: 30}] =
             summary.plans

    assert summary.blocks == 3
    assert summary.minutes == 45
  end

  test "another account's blocks are not read", %{scope: scope} do
    other = scope_fixture()
    block(other, plan_fixture(other, active: true), @tuesday, 10)

    assert today(scope) == :no_blocks
    assert Plans.reminder_day_blocks(scope.user.id, @tuesday) == []
  end
end

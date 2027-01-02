defmodule Fretmonk.PracticeTest do
  use Fretmonk.DataCase, async: false

  alias Fretmonk.Practice
  alias Fretmonk.Practice.{CompletedSession, DayState}

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
  import Fretmonk.PracticeFixtures

  setup do
    scope = scope_fixture()
    %{plan: plan, blocks: blocks} = practice_plan_fixture(scope, %{1 => [10, 15, 5], 3 => [20]})
    %{scope: scope, plan: plan, plan_id: plan.id, blocks: blocks, day1: blocks[1]}
  end

  defp state_row(scope), do: Repo.get_by!(DayState, user_id: scope.user.id)

  describe "record_fact/2 day state (LWW)" do
    test "an older saved_at never overwrites and never touches the counted set", ctx do
      %{scope: scope, plan_id: plan_id, day1: [b1, b2, _]} = ctx
      t1 = ~U[2026-12-08 10:00:00.000000Z]
      t2 = ~U[2026-12-08 10:05:00.000000Z]

      save_state!(scope, plan_id, %{b1.id => {1_000, false}}, focus: b1.id, saved_at: t2)
      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan_id, [b1]))

      # Older snapshot: acknowledged, ignored.
      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 fact("day_state", plan_id, %{
                   "state" => state_map(%{b2.id => {5, true}}, focus: b2.id, saved_at: t1)
                 })
               )

      row = state_row(ctx.scope)
      assert row.focus_block_id == b1.id
      assert row.blocks == %{b1.id => %{"remaining_ms" => 1_000, "completed" => false}}
      assert row.counted_block_ids == [b1.id]
      assert row.saved_at == t2

      # Newer snapshot replaces the state but never the counted set.
      save_state!(scope, plan_id, %{b2.id => {7, true}},
        focus: b2.id,
        saved_at: ~U[2026-12-08 10:10:00.000000Z]
      )

      row = state_row(scope)
      assert row.focus_block_id == b2.id
      assert row.counted_block_ids == [b1.id]
    end

    test "an equal saved_at is applied (resend)", %{
      scope: scope,
      plan_id: plan_id,
      day1: [b1 | _]
    } do
      t = ~U[2026-12-08 10:00:00.000000Z]
      save_state!(scope, plan_id, %{b1.id => {1, false}}, saved_at: t)
      save_state!(scope, plan_id, %{b1.id => {2, false}}, saved_at: t)
      assert state_row(scope).blocks[b1.id]["remaining_ms"] == 2
    end
  end

  describe "record_fact/2 after the trial ended (spec 072, FR-013)" do
    test "a fact queued on the device before the end is accepted once, never lost or doubled",
         ctx do
      %{scope: scope, plan_id: plan_id, day1: blocks} = ctx
      fact = session_fact(plan_id, blocks)

      # The trial ended while the device was offline: the account is Free when the fact arrives.
      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^scope.user.id),
        set: [tier: :free]
      )

      free_scope = %{scope | user: Repo.reload!(scope.user)}
      assert free_scope.user.tier == :free

      assert {:ok, :applied} = Practice.record_fact(free_scope, fact)
      assert {:ok, :duplicate} = Practice.record_fact(free_scope, fact)
      assert [%CompletedSession{minutes: 30}] = Practice.list_sessions(free_scope, today())
    end
  end

  describe "record_fact/2 session_completed" do
    test "the same fact twice gives one record", ctx do
      %{scope: scope, plan_id: plan_id, day1: blocks} = ctx
      fact = session_fact(plan_id, blocks)

      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert {:ok, :duplicate} = Practice.record_fact(scope, fact)

      assert [%CompletedSession{minutes: 30, block_count: 3, weekday: 1}] =
               Practice.list_sessions(scope, today())

      assert Enum.sort(state_row(scope).counted_block_ids) == Enum.sort(Enum.map(blocks, & &1.id))
    end

    test "two ids for the same blocks (two tabs) give one record", ctx do
      %{scope: scope, plan_id: plan_id, day1: blocks} = ctx

      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan_id, blocks))
      assert {:ok, :duplicate} = Practice.record_fact(scope, session_fact(plan_id, blocks))
      assert length(Practice.list_sessions(scope, today())) == 1
    end

    test "restarting a block and completing again records only that block", ctx do
      %{scope: scope, plan_id: plan_id, day1: [_, _, five] = blocks} = ctx
      assert five.duration_minutes == 5
      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan_id, blocks))

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 fact("block_restarted", plan_id, %{
                   "block_id" => five.id,
                   "state" => state_map(%{five.id => {300_000, false}})
                 })
               )

      assert five.id not in state_row(scope).counted_block_ids

      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan_id, blocks))

      assert [%{minutes: 30, block_count: 3}, %{minutes: 5, block_count: 1}] =
               Practice.list_sessions(scope, today())

      assert Practice.day_totals(scope, today()) == %{sessions: 2, minutes: 35}
    end

    test "60 minutes, restart a 5-minute block, record 2 holds that block only" do
      scope = scope_fixture()

      %{plan: plan, blocks: %{2 => blocks}} =
        practice_plan_fixture(scope, %{2 => [10, 10, 10, 10, 5, 15]})

      assert blocks |> Enum.map(& &1.duration_minutes) |> Enum.sum() == 60
      five = Enum.find(blocks, &(&1.duration_minutes == 5))
      at = %{"weekday" => 2}

      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan.id, blocks, at))

      restart =
        fact("block_restarted", plan.id, %{
          "weekday" => 2,
          "block_id" => five.id,
          "state" => state_map(%{five.id => {300_000, false}})
        })

      assert {:ok, :applied} = Practice.record_fact(scope, restart)
      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan.id, blocks, at))

      assert [%{block_count: 6, minutes: 60}, %{block_count: 1, minutes: 5}] =
               Practice.list_sessions(scope, today())

      assert Practice.day_totals(scope, today()) == %{sessions: 2, minutes: 65}
    end

    test "a block added later gives a new record", ctx do
      %{scope: scope, plan_id: plan_id, day1: blocks} = ctx
      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan_id, blocks))

      extra = hd(ctx.blocks[3])

      assert {:ok, :applied} =
               Practice.record_fact(scope, session_fact(plan_id, blocks ++ [extra]))

      assert [%{block_count: 3}, %{block_count: 1, minutes: 20}] =
               Practice.list_sessions(scope, today())
    end

    test "the record date is the fact's date, whatever the server time", ctx do
      %{scope: scope, plan_id: plan_id, day1: blocks} = ctx
      yesterday = Date.add(today(), -1)

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 session_fact(plan_id, blocks, %{"date" => Date.to_iso8601(yesterday)})
               )

      assert [%{date: ^yesterday}] = Practice.list_sessions(scope, yesterday)
      assert Practice.list_sessions(scope, today()) == []
    end
  end

  describe "record_fact/2 validation" do
    test "names the offending field", %{scope: scope, plan_id: plan_id, day1: blocks} do
      good = session_fact(plan_id, blocks)
      state = %{"state" => state_map(%{})}

      for {fact, field} <- [
            {Map.put(good, "kind", "nope"), :kind},
            {Map.delete(good, "kind"), :kind},
            {Map.put(good, "date", "2026-13-40"), :date},
            {Map.put(good, "date", "2025-12-31"), :date},
            {Map.put(good, "date", Date.to_iso8601(Date.add(today(), 2))), :date},
            {Map.put(good, "weekday", 8), :weekday},
            {Map.put(good, "weekday", "1"), :weekday},
            {Map.put(good, "session_id", "x"), :session_id},
            {Map.put(good, "blocks", []), :blocks},
            {Map.put(good, "blocks", [%{"block_id" => "x", "duration_minutes" => 5}]), :blocks},
            {Map.put(good, "blocks", [%{"block_id" => hd(blocks).id, "duration_minutes" => 7}]),
             :blocks},
            {fact("day_state", plan_id, %{}), :state},
            {fact("day_state", plan_id, %{"state" => %{state["state"] | "saved_at" => "x"}}),
             :state},
            {fact("day_state", plan_id, %{
               "state" => put_in(state, ["state", "blocks"], %{"x" => %{}})["state"]
             }), :state},
            {fact("block_completed", plan_id, state), :block_id}
          ] do
        assert Practice.record_fact(scope, fact) == {:invalid, field}, inspect(fact)
      end

      assert Repo.aggregate(DayState, :count) == 0
      assert Repo.aggregate(CompletedSession, :count) == 0
    end

    test "rejects a remaining_ms out of range", %{scope: scope, plan_id: plan_id, day1: [b | _]} do
      for ms <- [-1, 7_200_001, 1.5, "1"] do
        fact = fact("day_state", plan_id, %{"state" => state_map(%{b.id => {ms, false}})})
        assert Practice.record_fact(scope, fact) == {:invalid, :state}
      end
    end

    test "fails like a database failure when the seam is armed", %{scope: scope, plan_id: plan_id} do
      Fretmonk.Exercises.FaultInjection.fail_next!(:practice_fact)

      assert_raise DBConnection.ConnectionError, fn ->
        Practice.record_fact(scope, fact("day_state", plan_id, %{"state" => state_map(%{})}))
      end

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 fact("day_state", plan_id, %{"state" => state_map(%{})})
               )
    end
  end

  describe "open/3 and open_day/3" do
    test "a day with blocks", %{scope: scope, plan_id: plan_id, day1: [b1, b2, b3] = blocks} do
      save_state!(scope, plan_id, %{b1.id => {0, true}}, focus: b2.id)

      assert {:ok, opening} = Practice.open(scope, today(), 1)

      assert %{
               plan_id: ^plan_id,
               today_weekday: 1,
               rest_day: false,
               practiced_weekday: 1,
               day_counts: %{1 => 3, 2 => 0, 3 => 1, 4 => 0, 5 => 0, 6 => 0, 7 => 0},
               state: %{focus_block_id: focus, blocks: %{}, counted_block_ids: []}
             } = opening

      assert focus == b2.id
      assert Enum.map(opening.blocks, & &1.id) == Enum.map(blocks, & &1.id)
      assert Enum.map(opening.blocks, & &1.position) == [0, 1, 2]
      assert opening.state.blocks[b1.id] == %{"remaining_ms" => 0, "completed" => true}
      assert is_binary(opening.state.saved_at)
      assert b3.id in Enum.map(opening.blocks, & &1.id)
    end

    test "no state means nil", %{scope: scope} do
      assert {:ok, %{state: nil}} = Practice.open(scope, today(), 1)
    end

    test "a rest day starts without a practiced weekday", %{scope: scope} do
      assert {:ok, opening} = Practice.open(scope, today(), 2)
      assert %{rest_day: true, practiced_weekday: nil, blocks: [], state: nil} = opening
    end

    test "a rest day shows the most recently saved other weekday", ctx do
      %{scope: scope, plan_id: plan_id, blocks: blocks} = ctx
      [wed] = blocks[3]

      save_state!(scope, plan_id, %{wed.id => {1, false}},
        weekday: 3,
        focus: wed.id,
        saved_at: ~U[2026-12-08 10:00:00.000000Z]
      )

      assert {:ok, opening} = Practice.open(scope, today(), 2)
      assert %{rest_day: true, practiced_weekday: 3, blocks: [%{id: id}]} = opening
      assert id == wed.id
      assert opening.state.focus_block_id == wed.id
    end

    test "open_day returns blocks and state, or empty", ctx do
      %{scope: scope, plan_id: plan_id} = ctx
      assert {:empty, 2} = Practice.open_day(scope, today(), 2)

      assert {:ok, %{plan_id: ^plan_id, practiced_weekday: 3, blocks: [_], state: nil}} =
               Practice.open_day(scope, today(), 3)

      assert Practice.open_day(scope_fixture(), today(), 3) == :no_plan
    end

    test "the date window is utc_today ± 1", %{scope: scope} do
      for offset <- [-1, 0, 1] do
        assert {:ok, _} = Practice.open(scope, Date.add(today(), offset), 1)
      end

      for offset <- [-2, 2] do
        assert Practice.open(scope, Date.add(today(), offset), 1) == {:invalid, :date}
        assert Practice.open_day(scope, Date.add(today(), offset), 1) == {:invalid, :date}
      end

      assert Practice.open(scope, today(), 9) == {:invalid, :weekday}
    end

    test "after a plan change the server returns the current blocks with the saved state",
         %{scope: scope, plan_id: plan_id, plan: plan, day1: [b1, b2, b3]} do
      save_state!(scope, plan_id, %{b1.id => {0, true}, b2.id => {240_000, false}}, focus: b2.id)

      # The plan changes after the state was saved: a block is added to the same day.
      extra =
        Fretmonk.PlansFixtures.block_fixture(
          scope,
          plan,
          Fretmonk.ExercisesFixtures.exercise_fixture(scope),
          %{day: 1, duration_minutes: 20}
        )

      assert {:ok, opening} = Practice.open(scope, today(), 1)
      assert Enum.map(opening.blocks, & &1.id) == Enum.map([b1, b2, b3, extra], & &1.id)
      assert opening.state.focus_block_id == b2.id
      refute Map.has_key?(opening.state.blocks, extra.id)
    end

    test "state is returned only for the opened date: a new day after midnight starts clean",
         %{scope: scope, plan_id: plan_id, day1: [b1 | _]} do
      yesterday = Date.add(today(), -1)

      {:ok, :applied} =
        Practice.record_fact(
          scope,
          fact("day_state", plan_id, %{
            "date" => Date.to_iso8601(yesterday),
            "state" => state_map(%{b1.id => {0, true}}, focus: b1.id)
          })
        )

      assert {:ok, %{state: nil}} = Practice.open(scope, today(), 1)
      assert {:ok, %{state: %{blocks: %{}}}} = Practice.open(scope, yesterday, 1)
    end
  end

  describe "with several plans" do
    import Fretmonk.PlansFixtures, only: [plan_fixture: 2, block_fixture: 4]
    import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1, scope_fixture: 0]

    defp activate!(plan) do
      user_id = plan.user_id

      Repo.update_all(from(p in Fretmonk.Plans.Plan, where: p.user_id == ^user_id),
        set: [active: false]
      )

      Repo.update_all(from(p in Fretmonk.Plans.Plan, where: p.id == ^plan.id),
        set: [active: true]
      )
    end

    test "open builds from the active plan only", %{scope: scope, plan_id: plan_id, day1: day1} do
      other = plan_fixture(scope, name: "Other", active: false)
      other_block = block_fixture(scope, other, exercise_fixture(scope), %{day: 1})

      assert {:ok, %{plan_id: ^plan_id, blocks: blocks}} = Practice.open(scope, today(), 1)
      assert Enum.map(blocks, & &1.id) == Enum.map(day1, & &1.id)

      activate!(other)
      assert {:ok, %{plan_id: other_id, blocks: [block]}} = Practice.open(scope, today(), 1)
      assert other_id == other.id
      assert block.id == other_block.id
    end

    test "switching plans mid-day shows pending blocks and keeps earlier sessions", ctx do
      %{scope: scope, plan_id: plan_id, day1: day1} = ctx
      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan_id, day1))

      other = plan_fixture(scope, name: "Other", active: false)
      block_fixture(scope, other, exercise_fixture(scope), %{day: 1})
      activate!(other)

      assert {:ok, %{blocks: [block], state: state}} = Practice.open(scope, today(), 1)
      refute state && Map.has_key?(state.blocks, block.id)
      assert Repo.aggregate(CompletedSession, :count) == 1
    end

    test "no active plan opens as :no_plan", %{scope: scope, plan: plan} do
      Repo.update_all(from(p in Fretmonk.Plans.Plan, where: p.id == ^plan.id),
        set: [active: false]
      )

      assert Practice.open(scope, today(), 1) == :no_plan
    end

    test "a fact for a non-active own plan keeps its plan_id", ctx do
      %{scope: scope, day1: day1} = ctx
      other = plan_fixture(scope, name: "Other", active: false)

      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(other.id, day1))
      assert Repo.one!(CompletedSession).plan_id == other.id
    end

    test "a deleted or foreign plan_id is stored as NULL and still recorded", ctx do
      %{scope: scope, day1: day1} = ctx
      foreign = plan_fixture(scope_fixture(), [])

      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(foreign.id, day1))

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 session_fact(Ecto.UUID.generate(), day1, %{
                   "date" => Date.to_iso8601(Date.add(today(), -1))
                 })
               )

      assert Repo.all(CompletedSession) |> Enum.map(& &1.plan_id) == [nil, nil]
    end
  end

  describe "combined session over several active plans" do
    import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]

    setup do
      scope = scope_fixture()
      [a, b] = active_practice_plans_fixture(scope, 2, 1, 2)
      %{multi: scope, a: a, b: b}
    end

    test "groups follow plan order and each block names its plan", ctx do
      %{multi: scope, a: a, b: b} = ctx

      assert {:ok, opening} = Practice.open(scope, today(), 1)
      assert opening.plan_id == nil

      assert opening.plans == [
               %{id: a.plan.id, name: a.plan.name},
               %{id: b.plan.id, name: b.plan.name}
             ]

      assert Enum.map(opening.blocks, & &1.id) == Enum.map(a.blocks ++ b.blocks, & &1.id)

      assert Enum.map(opening.blocks, & &1.plan_id) ==
               [a.plan.id, a.plan.id, b.plan.id, b.plan.id]
    end

    test "the same exercise in two plans is two independent blocks", ctx do
      %{multi: scope, a: a, b: b} = ctx
      exercise = Fretmonk.ExercisesFixtures.exercise_fixture(scope)

      x = Fretmonk.PlansFixtures.block_fixture(scope, a.plan, exercise, %{day: 4})
      y = Fretmonk.PlansFixtures.block_fixture(scope, b.plan, exercise, %{day: 4})

      assert {:ok, %{blocks: [bx, by]}} = Practice.open(scope, today(), 4)
      assert {bx.id, by.id} == {x.id, y.id}
      assert bx.exercise_id == by.exercise_id
    end

    test "a plan without blocks that weekday does not contribute", ctx do
      %{multi: scope, b: b} = ctx
      Fretmonk.PlansFixtures.seed_blocks(scope, b.plan, 5, 1)

      assert {:ok, %{plan_id: plan_id, plans: [%{id: plan_id}], rest_day: false}} =
               Practice.open(scope, today(), 5)

      assert plan_id == b.plan.id
    end

    test "open_day gives the same grouping", ctx do
      %{multi: scope, a: a, b: b} = ctx
      assert {:ok, %{plans: plans, blocks: blocks}} = Practice.open_day(scope, today(), 1)
      assert Enum.map(plans, & &1.id) == [a.plan.id, b.plan.id]
      assert length(blocks) == 4
      assert {:empty, 6} = Practice.open_day(scope, today(), 6)
    end

    test "one completed session adds exactly one row and no plan link", ctx do
      %{multi: scope, a: a, b: b} = ctx
      blocks = a.blocks ++ b.blocks

      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(nil, blocks))
      assert [%{plan_id: nil, block_count: 4}] = Repo.all(CompletedSession)
    end

    test "a one-plan session links that plan", ctx do
      %{multi: scope, a: a} = ctx
      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(a.plan.id, a.blocks))
      assert [%{plan_id: plan_id}] = Repo.all(CompletedSession)
      assert plan_id == a.plan.id
    end

    test "90 blocks are accepted for state and completion, 91 are not" do
      scope = scope_fixture()
      three = active_practice_plans_fixture(scope, 3, 2, 30)
      blocks = Enum.flat_map(three, & &1.blocks)
      assert length(blocks) == 90
      ids = Map.new(blocks, &{&1.id, {1_000, false}})

      day_state = fn entries ->
        fact("day_state", nil, %{"weekday" => 2, "state" => state_map(entries)})
      end

      assert {:ok, :applied} = Practice.record_fact(scope, day_state.(ids))

      assert {:invalid, :state} =
               Practice.record_fact(
                 scope,
                 day_state.(Map.put(ids, Ecto.UUID.generate(), {1, false}))
               )

      too_many = blocks ++ [%{id: Ecto.UUID.generate(), duration_minutes: 5}]

      assert {:invalid, :blocks} =
               Practice.record_fact(scope, session_fact(nil, too_many, %{"weekday" => 2}))

      assert {:ok, :applied} =
               Practice.record_fact(scope, session_fact(nil, blocks, %{"weekday" => 2}))

      assert [%{block_count: 90, minutes: minutes}] = Repo.all(CompletedSession)
      assert minutes == Enum.sum(Enum.map(blocks, & &1.duration_minutes))
    end
  end

  describe "rest days over several active plans" do
    import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
    import Fretmonk.PlansFixtures, only: [active_plans_fixture: 2, seed_blocks: 4]

    # Blocks on Wednesday per plan (A, B): every combination of empty / filled.
    for {a_count, b_count} <- [{0, 0}, {0, 3}, {2, 0}, {2, 3}] do
      test "Wednesday with #{a_count} blocks in plan A and #{b_count} in plan B" do
        scope = scope_fixture()
        [a, b] = active_plans_fixture(scope, 2)
        seed_blocks(scope, a, 3, unquote(a_count))
        seed_blocks(scope, b, 3, unquote(b_count))
        total = unquote(a_count) + unquote(b_count)
        contributing = Enum.count([unquote(a_count), unquote(b_count)], &(&1 > 0))

        assert {:ok, opening} = Practice.open(scope, today(), 3)
        assert opening.rest_day == (total == 0)
        assert opening.day_counts[3] == total
        assert length(opening.blocks) == total
        assert length(opening.plans) == contributing

        if total == 0 do
          assert {:empty, 3} = Practice.open_day(scope, today(), 3)
        else
          assert {:ok, %{blocks: blocks}} = Practice.open_day(scope, today(), 3)
          assert length(blocks) == total
        end
      end
    end

    test "deactivating the only plan with blocks turns the day into a rest day" do
      scope = scope_fixture()
      [_a, b] = active_plans_fixture(scope, 2)
      seed_blocks(scope, b, 3, 3)

      assert {:ok, %{rest_day: false, day_counts: %{3 => 3}}} = Practice.open(scope, today(), 3)
      assert {:ok, _} = Fretmonk.Plans.deactivate_plan(scope, Ecto.UUID.generate(), b.id)

      assert {:ok, %{rest_day: true, blocks: [], day_counts: counts}} =
               Practice.open(scope, today(), 3)

      assert counts[3] == 0
      assert {:empty, 3} = Practice.open_day(scope, today(), 3)
    end

    test "no active plan means no_plan" do
      scope = scope_fixture()
      [a] = active_plans_fixture(scope, 1)
      seed_blocks(scope, a, 3, 1)
      assert {:ok, _} = Fretmonk.Plans.deactivate_plan(scope, Ecto.UUID.generate(), a.id)

      assert Practice.open(scope, today(), 3) == :no_plan
      assert Practice.open_day(scope, today(), 3) == :no_plan
    end
  end

  describe "day state merges per block (R-05)" do
    test "a save with fewer blocks keeps the stored entries of absent blocks", ctx do
      %{scope: scope, plan_id: plan_id, day1: [b1, b2, b3]} = ctx
      t = ~U[2026-12-08 10:00:00.000000Z]

      save_state!(scope, plan_id, %{b1.id => {1_000, false}, b2.id => {2_000, true}},
        focus: b1.id,
        saved_at: t
      )

      save_state!(scope, plan_id, %{b1.id => {500, false}, b3.id => {3_000, false}},
        focus: b3.id,
        saved_at: DateTime.add(t, 60)
      )

      row = state_row(scope)
      assert row.focus_block_id == b3.id
      assert row.blocks[b1.id] == %{"remaining_ms" => 500, "completed" => false}
      assert row.blocks[b2.id] == %{"remaining_ms" => 2_000, "completed" => true}
      assert row.blocks[b3.id] == %{"remaining_ms" => 3_000, "completed" => false}
    end

    test "an older saved_at is ignored and the stored map may exceed 90 entries" do
      scope = scope_fixture()
      t = ~U[2026-12-08 10:00:00.000000Z]
      snapshot = fn -> Map.new(1..60, fn _ -> {Ecto.UUID.generate(), {1_000, false}} end) end
      [{stale_id, _} | _] = first = Enum.to_list(snapshot.())

      save_state!(scope, nil, Map.new(first), saved_at: t)
      save_state!(scope, nil, snapshot.(), saved_at: DateTime.add(t, 60))
      assert map_size(state_row(scope).blocks) == 120

      save_state!(scope, nil, %{stale_id => {1, true}}, saved_at: DateTime.add(t, -60))

      assert state_row(scope).blocks[stale_id] == %{"remaining_ms" => 1_000, "completed" => false}
    end

    test "restarting a block resets only that block", ctx do
      %{scope: scope, plan_id: plan_id, day1: [b1, b2, _]} = ctx

      save_state!(scope, plan_id, %{b1.id => {0, true}, b2.id => {0, true}},
        saved_at: ~U[2026-12-08 10:00:00.000000Z]
      )

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 fact("block_restarted", plan_id, %{
                   "block_id" => b1.id,
                   "state" =>
                     state_map(%{b1.id => {600_000, false}},
                       saved_at: ~U[2026-12-08 10:01:00.000000Z]
                     )
                 })
               )

      row = state_row(scope)
      assert row.blocks[b1.id] == %{"remaining_ms" => 600_000, "completed" => false}
      assert row.blocks[b2.id] == %{"remaining_ms" => 0, "completed" => true}
    end

    test "deactivate A, save B, reactivate A: the entries of A are still there" do
      scope = scope_fixture()
      [a, b] = active_practice_plans_fixture(scope, 2, 1, 2)
      [a1, a2] = a.blocks
      [b1, _] = b.blocks
      t = ~U[2026-12-08 10:00:00.000000Z]

      save_state!(scope, nil, %{a1.id => {0, true}, a2.id => {4_000, false}}, saved_at: t)

      assert {:ok, _} = Fretmonk.Plans.deactivate_plan(scope, Ecto.UUID.generate(), a.plan.id)
      save_state!(scope, nil, %{b1.id => {9_000, false}}, saved_at: DateTime.add(t, 60))

      assert {:ok, _} = Fretmonk.Plans.activate_plan(scope, Ecto.UUID.generate(), a.plan.id)

      assert {:ok, %{state: state}} = Practice.open(scope, today(), 1)
      assert state.blocks[a1.id] == %{"remaining_ms" => 0, "completed" => true}
      assert state.blocks[a2.id] == %{"remaining_ms" => 4_000, "completed" => false}
      assert state.blocks[b1.id] == %{"remaining_ms" => 9_000, "completed" => false}
    end
  end

  describe "a tier change never refuses practice facts (068, FR-010, FR-017)" do
    import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1, scope_fixture: 0]
    import Fretmonk.FreeTierHelpers
    import Fretmonk.PlansFixtures, only: [block_fixture: 4, plan_fixture: 2]

    alias Fretmonk.{Entitlements, Exercises, Plans}
    alias Fretmonk.Practice.TempoEntry

    @free Entitlements.for_tier(:free)

    test "tempo log, block completion and session facts reach read-only plans and exercises" do
      scope = scope_fixture()
      plan = plan_fixture(scope, name: "Old plan", active: true)
      exercise = exercise_fixture(scope)
      block = block_fixture(scope, plan, exercise, %{day: 1})

      # Both are the least recently changed, then the account has more than Free keeps.
      long_ago = DateTime.add(DateTime.utc_now(), -86_400 * 30)

      Repo.update_all(from(p in Fretmonk.Plans.Plan, where: p.id == ^plan.id),
        set: [updated_at: long_ago]
      )

      Repo.update_all(from(e in Fretmonk.Exercises.Exercise, where: e.id == ^exercise.id),
        set: [updated_at: long_ago]
      )

      seed_plans(scope, Entitlements.limit(@free, :plans))
      seed_exercises(scope, Entitlements.limit(@free, :exercises))
      free = set_tier(scope, :free)

      assert Plans.read_only?(free, Repo.get!(Fretmonk.Plans.Plan, plan.id))
      assert Exercises.read_only?(free, Repo.get!(Fretmonk.Exercises.Exercise, exercise.id))

      entry_id = tempo_entry_fixture(free, exercise)
      assert Repo.get!(TempoEntry, entry_id).exercise_id == exercise.id

      save_state!(free, plan.id, %{block.id => {0, true}}, focus: block.id)
      assert {:ok, :applied} = Practice.record_fact(free, session_fact(plan.id, [block]))
      assert [%{block_count: 1}] = Repo.all(CompletedSession)
      assert state_row(free).counted_block_ids == [block.id]
    end

    test "a session opened on Pro finishes after the tier turns Free" do
      scope = scope_fixture()
      [_a, b] = active_practice_plans_fixture(scope, 2, 1, 2)
      [b1, b2] = b.blocks
      assert {:ok, %{blocks: opened}} = Practice.open(scope, today(), 1)
      assert length(opened) == 4

      save_state!(scope, nil, %{b1.id => {0, true}}, focus: b1.id)

      # The tier turns Free in the middle of the session: plan B is no longer effectively active.
      free = set_tier(scope, :free)
      refute Plans.effectively_active?(free, b.plan)

      tempo_id = tempo_entry_fixture(free, exercise_fixture(free))
      assert Repo.get!(TempoEntry, tempo_id)

      save_state!(free, nil, %{b1.id => {0, true}, b2.id => {0, true}}, focus: b2.id)
      assert {:ok, :applied} = Practice.record_fact(free, session_fact(b.plan.id, [b1, b2]))

      assert [%{block_count: 2, plan_id: plan_id}] = Repo.all(CompletedSession)
      assert plan_id == b.plan.id
      assert Enum.sort(state_row(free).counted_block_ids) == Enum.sort([b1.id, b2.id])

      # And back on Pro the day opens as before, with the facts kept.
      pro = set_tier(free, :pro)
      assert {:ok, %{blocks: reopened, state: state}} = Practice.open(pro, today(), 1)
      assert length(reopened) == 4
      assert state.blocks[b2.id]["completed"]
    end
  end
end

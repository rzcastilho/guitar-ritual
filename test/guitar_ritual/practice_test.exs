defmodule GuitarRitual.PracticeTest do
  use GuitarRitual.DataCase, async: false

  alias GuitarRitual.Practice
  alias GuitarRitual.Practice.{CompletedSession, DayState}

  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 0]
  import GuitarRitual.PracticeFixtures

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
      GuitarRitual.Exercises.FaultInjection.fail_next!(:practice_fact)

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
        GuitarRitual.PlansFixtures.block_fixture(
          scope,
          plan,
          GuitarRitual.ExercisesFixtures.exercise_fixture(scope),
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
    import GuitarRitual.PlansFixtures, only: [plan_fixture: 2, block_fixture: 4]
    import GuitarRitual.ExercisesFixtures, only: [exercise_fixture: 1, scope_fixture: 0]

    defp activate!(plan) do
      user_id = plan.user_id

      Repo.update_all(from(p in GuitarRitual.Plans.Plan, where: p.user_id == ^user_id),
        set: [active: false]
      )

      Repo.update_all(from(p in GuitarRitual.Plans.Plan, where: p.id == ^plan.id),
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
      Repo.update_all(from(p in GuitarRitual.Plans.Plan, where: p.id == ^plan.id),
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
end

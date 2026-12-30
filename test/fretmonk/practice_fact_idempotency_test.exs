defmodule Fretmonk.PracticeFactIdempotencyTest do
  # Offline facts are sent when the connection is back, possibly twice (two windows, a lost
  # reply) and possibly after the plan changed elsewhere (065, FR-009, FR-011, research R-12).
  use Fretmonk.DataCase, async: false

  alias Fretmonk.Practice
  alias Fretmonk.Practice.{CompletedSession, DayState}

  import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 2, scope_fixture: 0]
  import Fretmonk.PracticeFixtures

  setup do
    scope = scope_fixture()
    %{plan: plan, blocks: blocks} = practice_plan_fixture(scope, %{1 => [10, 15]})
    exercise = exercise_fixture(scope, %{name: "Alternate picking"})
    %{scope: scope, plan: plan, blocks: blocks[1], exercise: exercise}
  end

  defp days_ago(count), do: Date.utc_today() |> Date.add(-count) |> Date.to_iso8601()

  defp sessions(scope),
    do: Repo.all(from(s in CompletedSession, where: s.user_id == ^scope.user.id))

  defp day_states(scope), do: Repo.all(from(s in DayState, where: s.user_id == ^scope.user.id))

  describe "the same fact twice is stored once" do
    test "day_state", %{scope: scope, plan: plan, blocks: [b1 | _]} do
      fact =
        fact("day_state", plan.id, %{"state" => state_map(%{b1.id => {0, true}}, focus: b1.id)})

      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert {:ok, _} = Practice.record_fact(scope, fact)
      assert [%DayState{weekday: 1}] = day_states(scope)
    end

    test "block_completed", %{scope: scope, plan: plan, blocks: [b1 | _]} do
      fact =
        fact("block_completed", plan.id, %{
          "block_id" => b1.id,
          "state" => state_map(%{b1.id => {0, true}}, focus: b1.id)
        })

      # A state fact is an upsert of the day: the second send changes nothing.
      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert {:ok, _} = Practice.record_fact(scope, fact)
      assert [%DayState{counted_block_ids: counted}] = day_states(scope)
      assert Enum.count(counted, &(&1 == b1.id)) <= 1
    end

    test "block_restarted", %{scope: scope, plan: plan, blocks: [b1 | _]} do
      fact =
        fact("block_restarted", plan.id, %{
          "block_id" => b1.id,
          "state" => state_map(%{b1.id => {600_000, false}}, focus: b1.id)
        })

      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert {:ok, _} = Practice.record_fact(scope, fact)
      assert [%DayState{}] = day_states(scope)
    end

    test "session_completed", %{scope: scope, plan: plan, blocks: blocks} do
      fact = session_fact(plan.id, blocks)

      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert {:ok, :duplicate} = Practice.record_fact(scope, fact)
      assert [%CompletedSession{minutes: 25}] = sessions(scope)
    end

    test "tempo_logged", %{scope: scope} do
      fact = tempo_fact("tempo_logged", nil)

      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert {:ok, :duplicate} = Practice.record_fact(scope, fact)
      assert [%{bpm: 88}] = Practice.list_tempo_entries(scope)
    end

    test "tempo_deleted", %{scope: scope, exercise: exercise} do
      id = tempo_entry_fixture(scope, exercise)
      fact = tempo_fact("tempo_deleted", nil, %{"id" => id})

      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert {:ok, _} = Practice.record_fact(scope, fact)
      assert [%{id: ^id, deleted_at: %DateTime{}}] = Practice.list_tempo_entries(scope)
    end
  end

  describe "a fact made on a plan that changed elsewhere (FR-011)" do
    test "a session for a deleted plan is accepted on its own date", ctx do
      %{scope: scope, plan: plan, blocks: blocks} = ctx
      date = days_ago(2)
      fact = session_fact(plan.id, blocks, %{"date" => date})

      assert {:ok, _} = Fretmonk.Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)

      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert {:ok, :duplicate} = Practice.record_fact(scope, fact)
      assert [%CompletedSession{date: saved}] = sessions(scope)
      assert Date.to_iso8601(saved) == date
    end

    test "a day state for a deleted plan is accepted on its own date", ctx do
      %{scope: scope, plan: plan, blocks: [b1 | _]} = ctx
      date = days_ago(1)

      assert {:ok, _} = Fretmonk.Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)

      fact =
        fact("day_state", plan.id, %{
          "date" => date,
          "state" => state_map(%{b1.id => {1_000, false}}, focus: b1.id)
        })

      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert [%DayState{date: saved}] = day_states(scope)
      assert Date.to_iso8601(saved) == date
    end

    test "a tempo for a deleted exercise is accepted on its own date", ctx do
      %{scope: scope, exercise: exercise} = ctx
      assert :ok = Fretmonk.Exercises.delete_exercise(scope, exercise.id)

      fact =
        tempo_fact("tempo_logged", nil, %{"exercise_id" => exercise.id}, %{"date" => days_ago(3)})

      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      assert {:ok, :duplicate} = Practice.record_fact(scope, fact)
      assert [%{exercise_id: nil}] = Practice.list_tempo_entries(scope)
    end
  end

  describe "a fact dated days earlier (R-12)" do
    test "six days old is accepted", %{scope: scope, plan: plan, blocks: blocks} do
      date = days_ago(6)

      assert {:ok, :applied} =
               Practice.record_fact(scope, session_fact(plan.id, blocks, %{"date" => date}))

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 tempo_fact("tempo_logged", nil, %{}, %{"date" => date})
               )

      assert [%CompletedSession{date: saved}] = sessions(scope)
      assert Date.to_iso8601(saved) == date
    end
  end
end

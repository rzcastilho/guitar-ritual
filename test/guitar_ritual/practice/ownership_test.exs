defmodule GuitarRitual.Practice.OwnershipTest do
  use GuitarRitual.DataCase, async: true

  alias GuitarRitual.Practice
  alias GuitarRitual.Practice.{CompletedSession, DayState}

  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 0]
  import GuitarRitual.PracticeFixtures

  setup do
    a = scope_fixture()
    b = scope_fixture()

    %{
      a: a,
      b: b,
      plan_a: practice_plan_fixture(a, %{1 => [10]}),
      plan_b: practice_plan_fixture(b, %{1 => [10]})
    }
  end

  test "a foreign plan_id is stored NULL", %{a: a, plan_a: plan_a, plan_b: plan_b} do
    assert {:ok, :applied} =
             Practice.record_fact(
               a,
               fact("day_state", plan_b.plan.id, %{"state" => state_map(%{})})
             )

    assert {:ok, :applied} =
             Practice.record_fact(
               a,
               session_fact(plan_b.plan.id, plan_a.blocks[1])
             )

    assert [%DayState{plan_id: nil}] = Repo.all(DayState)
    assert [%CompletedSession{plan_id: nil}] = Repo.all(CompletedSession)
  end

  test "the own plan_id is kept", %{a: a, plan_a: plan_a} do
    assert {:ok, :applied} =
             Practice.record_fact(a, session_fact(plan_a.plan.id, plan_a.blocks[1]))

    plan_id = plan_a.plan.id
    assert [%CompletedSession{plan_id: ^plan_id}] = Repo.all(CompletedSession)
  end

  test "user A never reads or changes B's states or sessions", %{
    a: a,
    b: b,
    plan_a: plan_a,
    plan_b: plan_b
  } do
    [block_b] = plan_b.blocks[1]
    save_state!(b, plan_b.plan.id, %{block_b.id => {120_000, false}}, focus: block_b.id)
    assert {:ok, :applied} = Practice.record_fact(b, session_fact(plan_b.plan.id, [block_b]))

    # A's open shows nothing of B's state, sessions or totals.
    assert {:ok, %{state: nil}} = Practice.open(a, today(), 1)
    assert Practice.list_sessions(a, today()) == []
    assert Practice.day_totals(a, today()) == %{sessions: 0, minutes: 0}

    # A writing the same date and weekday creates A's own row; B's is unchanged.
    [block_a] = plan_a.blocks[1]
    save_state!(a, plan_a.plan.id, %{block_a.id => {5_000, false}})

    assert %{blocks: blocks} = Repo.get_by!(DayState, user_id: b.user.id)
    assert Map.keys(blocks) == [block_b.id]
    assert Practice.day_totals(b, today()) == %{sessions: 1, minutes: 10}
  end

  test "open_day without a plan is :no_plan and never reveals other users", %{} do
    assert Practice.open_day(scope_fixture(), today(), 1) == :no_plan
    assert Practice.open(scope_fixture(), today(), 1) == :no_plan
  end

  describe "tempo entries" do
    alias GuitarRitual.Practice.TempoEntry

    import GuitarRitual.ExercisesFixtures, only: [exercise_fixture: 2]

    test "reads are scoped to the user", %{a: a, b: b} do
      exercise_a = exercise_fixture(a, %{name: "Mine"})
      id = tempo_entry_fixture(a, exercise_a)

      assert [%{id: ^id}] = Practice.list_tempo_entries(a)
      assert Practice.list_tempo_entries(b) == []

      assert [%{id: ^id}] = Practice.tempo_entries_for(a, [exercise_a.id], today())
      assert Practice.tempo_entries_for(b, [exercise_a.id], today()) == []
    end

    test "a log with another user's exercise_id is stored unlinked under the sender", %{
      a: a,
      b: b
    } do
      foreign = exercise_fixture(b, %{name: "Theirs"})

      assert {:ok, :applied} =
               Practice.record_fact(
                 a,
                 tempo_fact("tempo_logged", nil, %{
                   "exercise_id" => foreign.id,
                   "exercise_name" => "Theirs"
                 })
               )

      a_id = a.user.id

      assert [%TempoEntry{user_id: ^a_id, exercise_id: nil, exercise_name: "Theirs"}] =
               Repo.all(TempoEntry)
    end

    test "deleting another user's entry id answers applied and changes nothing", %{a: a, b: b} do
      id = tempo_entry_fixture(a, exercise_fixture(a, %{name: "Mine"}))

      assert {:ok, :applied} =
               Practice.record_fact(b, tempo_fact("tempo_deleted", nil, %{"id" => id}))

      assert [%TempoEntry{id: ^id, deleted_at: nil}] = Repo.all(TempoEntry)
      assert [%{id: ^id}] = Practice.tempo_entries_for(a, [], today())
    end

    test "a foreign id is the same as an unknown id to the sender", %{a: a, b: b} do
      id = tempo_entry_fixture(a, exercise_fixture(a, %{name: "Mine"}))
      unknown = Ecto.UUID.generate()

      assert Practice.record_fact(b, tempo_fact("tempo_deleted", nil, %{"id" => id})) ==
               Practice.record_fact(b, tempo_fact("tempo_deleted", nil, %{"id" => unknown}))
    end
  end
end

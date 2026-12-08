defmodule GuitarRitual.Practice.TempoEntriesTest do
  use GuitarRitual.DataCase, async: true

  alias GuitarRitual.Practice

  import GuitarRitual.ExercisesFixtures, only: [exercise_fixture: 2, scope_fixture: 0]
  import GuitarRitual.PracticeFixtures

  setup do
    scope = scope_fixture()
    %{scope: scope, exercise: exercise_fixture(scope, %{name: "Alternate picking"})}
  end

  defp entry_ids(scope), do: scope |> Practice.list_tempo_entries() |> Enum.map(& &1.id)

  test "the same tempo_logged twice stores one row and answers duplicate", %{scope: scope} do
    fact = tempo_fact("tempo_logged", nil)

    assert {:ok, :applied} = Practice.record_fact(scope, fact)
    assert {:ok, :duplicate} = Practice.record_fact(scope, fact)
    assert [%{bpm: 88, deleted_at: nil}] = Practice.list_tempo_entries(scope)
  end

  test "tempo_deleted before tempo_logged leaves one tombstone and never resurrects", %{
    scope: scope
  } do
    id = Ecto.UUID.generate()

    assert {:ok, :applied} =
             Practice.record_fact(scope, tempo_fact("tempo_deleted", nil, %{"id" => id}))

    assert {:ok, :duplicate} =
             Practice.record_fact(scope, tempo_fact("tempo_logged", nil, %{"id" => id}))

    assert [%{id: ^id, deleted_at: %DateTime{}}] = Practice.list_tempo_entries(scope)
    assert Practice.tempo_entries_for(scope, [], Date.utc_today()) == []
  end

  test "deleting twice keeps the first deletion time", %{scope: scope, exercise: exercise} do
    id = tempo_entry_fixture(scope, exercise)
    delete = tempo_fact("tempo_deleted", nil, %{"id" => id})

    assert {:ok, :applied} = Practice.record_fact(scope, delete)
    [%{deleted_at: first}] = Practice.list_tempo_entries(scope)
    assert {:ok, :applied} = Practice.record_fact(scope, delete)
    assert [%{deleted_at: ^first}] = Practice.list_tempo_entries(scope)
  end

  test "a late log for a deleted exercise is stored unlinked with its carried name", %{
    scope: scope,
    exercise: exercise
  } do
    assert :ok = GuitarRitual.Exercises.delete_exercise(scope, exercise.id)

    assert {:ok, :applied} =
             Practice.record_fact(
               scope,
               tempo_fact("tempo_logged", nil, %{
                 "exercise_id" => exercise.id,
                 "exercise_name" => "  Alternate picking "
               })
             )

    assert [%{exercise_id: nil, exercise_name: "Alternate picking"}] =
             Practice.list_tempo_entries(scope)
  end

  describe "open/3 tempo_entries (R-06)" do
    setup %{scope: scope, exercise: exercise} do
      today = Date.utc_today()
      %{plan: plan} = practice_plan_with(scope, exercise, today)
      %{plan: plan, today: today}
    end

    defp practice_plan_with(scope, exercise, today) do
      plan = GuitarRitual.PlansFixtures.plan_fixture(scope)
      weekday = Date.day_of_week(today)

      _ =
        GuitarRitual.PlansFixtures.block_fixture(scope, plan, exercise, %{day: weekday})

      %{plan: plan}
    end

    defp at(date, time), do: DateTime.new!(date, time, "Etc/UTC") |> DateTime.to_iso8601()

    test "carries the exercise's entries of any date and the window's entries", ctx do
      %{scope: scope, exercise: exercise, today: today} = ctx

      own_old =
        tempo_entry_fixture(scope, exercise, %{
          "logged_at" => at(Date.add(today, -30), ~T[10:00:00])
        })

      other_in_window =
        tempo_entry_fixture(scope, exercise_fixture(scope, %{name: "Other"}), %{
          "exercise_id" => nil,
          "exercise_name" => "Other",
          "logged_at" => at(Date.add(today, -1), ~T[00:00:00])
        })

      _outside =
        tempo_entry_fixture(scope, exercise_fixture(scope, %{name: "Elsewhere"}), %{
          "exercise_id" => nil,
          "exercise_name" => "Elsewhere",
          "logged_at" => at(Date.add(today, -2), ~T[23:59:59])
        })

      _after_window =
        tempo_fact("tempo_logged", nil, %{
          "logged_at" => at(Date.add(today, 2), ~T[00:00:00]),
          "exercise_name" => "Late"
        })
        |> then(&Practice.record_fact(scope, &1))

      {:ok, %{tempo_entries: entries}} =
        Practice.open(scope, today, Date.day_of_week(today))

      assert Enum.map(entries, & &1.id) == [own_old, other_in_window]
      assert Enum.map(entries, & &1.bpm) == [88, 88]
    end

    test "orders by logged_at then inserted_at and uses the current exercise name", ctx do
      %{scope: scope, exercise: exercise, today: today} = ctx
      same = at(today, ~T[09:00:00])

      first = tempo_entry_fixture(scope, exercise, %{"logged_at" => same})
      second = tempo_entry_fixture(scope, exercise, %{"logged_at" => same})
      earlier = tempo_entry_fixture(scope, exercise, %{"logged_at" => at(today, ~T[08:00:00])})

      {:ok, _exercise, _warnings} =
        GuitarRitual.Exercises.update_exercise(scope, exercise.id, exercise.lock_version, %{
          name: "Renamed"
        })

      {:ok, %{tempo_entries: entries}} =
        Practice.open(scope, today, Date.day_of_week(today))

      assert Enum.map(entries, & &1.id) == [earlier, first, second]
      assert Enum.all?(entries, &(&1.exercise_name == "Renamed"))
    end

    test "open_day/3 carries tempo_entries too", ctx do
      %{scope: scope, exercise: exercise, today: today} = ctx
      id = tempo_entry_fixture(scope, exercise)

      {:ok, %{tempo_entries: [%{id: ^id}]}} =
        Practice.open_day(scope, today, Date.day_of_week(today))
    end

    test "deleted entries are not returned", ctx do
      %{scope: scope, exercise: exercise, today: today} = ctx
      id = tempo_entry_fixture(scope, exercise)

      {:ok, :applied} =
        Practice.record_fact(scope, tempo_fact("tempo_deleted", nil, %{"id" => id}))

      {:ok, %{tempo_entries: []}} = Practice.open(scope, today, Date.day_of_week(today))
      assert entry_ids(scope) == [id]
    end
  end

  describe "tempo_logged for templates (FR-022)" do
    import GuitarRitual.TemplatesFixtures

    test "a visible template is linked and the entry is the sender's", %{scope: scope} do
      template = template_fixture()

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 tempo_fact("tempo_logged", nil, %{"exercise_id" => template.id})
               )

      assert [%{exercise_id: id, user_id: user_id}] = Practice.list_tempo_entries(scope)
      assert id == template.id
      assert user_id == scope.user.id
    end

    test "a hidden template is stored unlinked", %{scope: scope} do
      hidden = hidden_template_fixture()

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 tempo_fact("tempo_logged", nil, %{"exercise_id" => hidden.id})
               )

      assert [%{exercise_id: nil}] = Practice.list_tempo_entries(scope)
    end

    test "the entry shows the template's current name and is private", %{scope: scope} do
      template = template_fixture()
      id = tempo_entry_fixture(scope, template, %{"exercise_id" => template.id})
      today = Date.utc_today()

      assert [%{id: ^id, exercise_name: name}] =
               Practice.tempo_entries_for(scope, [template.id], today)

      assert name == template.name

      other = scope_fixture()
      assert Practice.tempo_entries_for(other, [template.id], today) == []
      assert Practice.list_tempo_entries(other) == []
    end
  end
end

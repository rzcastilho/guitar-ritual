defmodule GuitarRitual.Practice.ConstraintsTest do
  use GuitarRitual.DataCase, async: true

  alias GuitarRitual.Practice.{CompletedSession, DayState}

  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 0]

  setup do
    %{scope: scope_fixture()}
  end

  defp insert_state(user_id, attrs \\ %{}) do
    Repo.insert!(
      struct!(
        DayState,
        Map.merge(
          %{
            user_id: user_id,
            date: ~D[2026-12-08],
            weekday: 2,
            blocks: %{},
            counted_block_ids: [],
            saved_at: ~U[2026-12-08 10:00:00.000000Z]
          },
          attrs
        )
      )
    )
  end

  defp insert_session(user_id, attrs) do
    Repo.insert!(
      struct!(
        CompletedSession,
        Map.merge(
          %{
            id: Ecto.UUID.generate(),
            user_id: user_id,
            date: ~D[2026-12-08],
            weekday: 2,
            minutes: 15,
            block_count: 1
          },
          attrs
        )
      )
    )
  end

  test "a day state is unique per user, date and weekday", %{scope: scope} do
    insert_state(scope.user.id)

    assert_raise Ecto.ConstraintError, ~r/practice_day_states_user_date_weekday_index/, fn ->
      insert_state(scope.user.id)
    end

    # Another weekday, another date and another user are separate rows.
    insert_state(scope.user.id, %{weekday: 3})
    insert_state(scope.user.id, %{date: ~D[2026-12-09]})
    insert_state(scope_fixture().user.id)
  end

  test "day state CHECKs reject bad direct inserts", %{scope: scope} do
    for {attrs, name} <- [
          {%{weekday: 0}, "weekday_range"},
          {%{weekday: 8}, "weekday_range"},
          {%{date: ~D[2025-12-31]}, "date_floor"}
        ] do
      assert_raise Ecto.ConstraintError, ~r/practice_day_states_#{name}/, fn ->
        insert_state(scope.user.id, attrs)
      end
    end

    assert_raise Postgrex.Error, ~r/practice_day_states_blocks_object/, fn ->
      Repo.query!(
        """
        INSERT INTO practice_day_states
          (id, user_id, date, weekday, blocks, counted_block_ids, saved_at, inserted_at, updated_at)
        VALUES (gen_random_uuid(), $1, '2026-12-08', 2, '[]'::jsonb, '{}', now(), now(), now())
        """,
        [Ecto.UUID.dump!(scope.user.id)]
      )
    end
  end

  test "session CHECKs reject bad direct inserts", %{scope: scope} do
    for {attrs, name} <- [
          {%{weekday: 9}, "weekday_range"},
          {%{minutes: 4}, "minutes_range"},
          {%{minutes: 3601}, "minutes_range"},
          {%{block_count: 0}, "block_count_range"},
          {%{block_count: 31}, "block_count_range"}
        ] do
      assert_raise Ecto.ConstraintError, ~r/practice_sessions_#{name}/, fn ->
        insert_session(scope.user.id, attrs)
      end
    end

    insert_session(scope.user.id, %{minutes: 3600, block_count: 30})
  end

  test "a session id is unique", %{scope: scope} do
    id = Ecto.UUID.generate()
    insert_session(scope.user.id, %{id: id})

    assert_raise Ecto.ConstraintError, ~r/practice_sessions_pkey/, fn ->
      insert_session(scope.user.id, %{id: id})
    end
  end

  describe "tempo entries" do
    alias GuitarRitual.Practice
    alias GuitarRitual.Practice.TempoEntry

    import GuitarRitual.PracticeFixtures, only: [tempo_fact: 2, tempo_fact: 3]

    defp insert_entry(user_id, attrs) do
      Repo.insert!(
        struct!(
          TempoEntry,
          Map.merge(
            %{
              id: Ecto.UUID.generate(),
              user_id: user_id,
              exercise_name: "Alternate picking",
              bpm: 88,
              logged_at: ~U[2026-12-08 10:00:00.000000Z]
            },
            attrs
          )
        )
      )
    end

    test "CHECKs reject bad direct inserts", %{scope: scope} do
      for {attrs, name} <- [
            {%{bpm: 39}, "bpm_range"},
            {%{bpm: 241}, "bpm_range"},
            {%{logged_at: ~U[2025-12-31 23:59:59.000000Z]}, "logged_at_floor"},
            {%{exercise_name: ""}, "name_length"},
            {%{exercise_name: String.duplicate("a", 101)}, "name_length"}
          ] do
        assert_raise Ecto.ConstraintError, ~r/practice_tempo_entries_#{name}/, fn ->
          insert_entry(scope.user.id, attrs)
        end
      end

      insert_entry(scope.user.id, %{bpm: 40})
      insert_entry(scope.user.id, %{bpm: 240, exercise_name: String.duplicate("a", 100)})
    end

    test "fact decoding bounds answer invalid entry", %{scope: scope} do
      too_late = DateTime.utc_now() |> DateTime.add(25 * 3600) |> DateTime.to_iso8601()
      soon = DateTime.utc_now() |> DateTime.add(23 * 3600) |> DateTime.to_iso8601()

      for entry <- [
            %{"bpm" => 39},
            %{"bpm" => 241},
            %{"bpm" => 88.0},
            %{"bpm" => "88"},
            %{"logged_at" => too_late},
            %{"logged_at" => "2025-12-31T23:59:59Z"},
            %{"logged_at" => "2026-12-08"},
            %{"logged_at" => 1},
            %{"id" => "nope"},
            %{"exercise_id" => "nope"},
            %{"exercise_name" => "   "},
            %{"exercise_name" => String.duplicate("a", 101)},
            %{"exercise_name" => 5},
            %{"extra" => 1}
          ] do
        for kind <- ["tempo_logged", "tempo_deleted"] do
          assert {:invalid, :entry} = Practice.record_fact(scope, tempo_fact(kind, nil, entry)),
                 inspect(entry)
        end
      end

      for key <- ~w(id exercise_id exercise_name bpm logged_at) do
        bad = update_in(tempo_fact("tempo_logged", nil), ["entry"], &Map.delete(&1, key))
        assert {:invalid, :entry} = Practice.record_fact(scope, bad)
      end

      assert {:invalid, :entry} =
               Practice.record_fact(scope, Map.put(tempo_fact("tempo_logged", nil), "entry", nil))

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 tempo_fact("tempo_logged", nil, %{"logged_at" => soon})
               )

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 tempo_fact("tempo_logged", nil, %{
                   "bpm" => 40,
                   "logged_at" => "2026-12-08T10:04:05.123-03:00"
                 })
               )

      assert [%{logged_at: ~U[2026-12-08 13:04:05.123000Z]}] =
               scope |> Practice.list_tempo_entries() |> Enum.filter(&(&1.bpm == 40))
    end
  end
end

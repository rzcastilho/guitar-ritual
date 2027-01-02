defmodule Fretmonk.MigrationsTest do
  use Fretmonk.DataCase, async: true

  # The rename must not touch history: same files, same versions (feature 020, data-model § 1).
  @versions ~w(
    20261207170715 20261207220303 20261207220306 20261207230108 20261208001410
    20261208011352 20261208035954 20261208124538 20261208135747 20261208220614
    20261209181257 20261209193001 20261209205634 20261210174501 20261210193602 20261210211558
    20261210222059 20261210234754 20261211020132 20261211202028
    20261211214052 20261211231411 20261212032912 20261212110547 20261212125053 20261212143918 20261212174610 20261213023815 20261213173707 20261213230000
    20261217223129 20261219000208 20261223125507 20261223211306 20261227154541 20261227170838
    20261227221042 20261227225223 20261228205910 20261231001701 20261231043948 20270101013409 20270101050434 20270101133438
  )

  test "the migration files keep their versions" do
    found =
      "priv/repo/migrations/*.exs"
      |> Path.wildcard()
      |> Enum.map(&(&1 |> Path.basename() |> String.split("_", parts: 2) |> hd()))
      |> Enum.sort()

    assert found == @versions
  end

  test "every migration is applied" do
    migrations = Ecto.Migrator.migrations(Fretmonk.Repo)

    assert migrations
           |> Enum.map(fn {_status, version, _name} -> to_string(version) end)
           |> Enum.sort() ==
             @versions

    assert Enum.all?(migrations, fn {status, _, _} -> status == :up end)
  end

  describe "tablature columns (feature 021)" do
    setup do
      user = Fretmonk.AccountsFixtures.user_fixture()
      %{user_id: Ecto.UUID.dump!(user.id)}
    end

    defp insert_exercise(user_id, extra \\ "") do
      Ecto.Adapters.SQL.query(
        Fretmonk.Repo,
        """
        INSERT INTO exercises
          (id, user_id, name, name_key, category, default_duration_minutes,
           default_start_bpm, default_target_bpm, instructions, inserted_at, updated_at#{extra_columns(extra)})
        VALUES
          (gen_random_uuid(), $1, 'T', 't', 'technique', 15, 60, 120, '', now(), now()#{extra_values(extra)})
        """,
        [user_id]
      )
    end

    defp extra_columns(""), do: ""
    defp extra_columns({column, _}), do: ", " <> column
    defp extra_values(""), do: ""
    defp extra_values({_, value}), do: ", " <> value

    test "a row inserted without the new columns reads back the defaults", %{user_id: user_id} do
      assert {:ok, _} = insert_exercise(user_id)

      assert %{rows: [["standard", [tablature]]]} =
               Ecto.Adapters.SQL.query!(
                 Fretmonk.Repo,
                 "SELECT tuning, tablatures FROM exercises WHERE user_id = $1",
                 [user_id]
               )

      assert tablature == %{
               "label" => nil,
               "signature" => "4/4",
               "measures" => 2,
               "tempo_hint" => nil,
               "notes" => []
             }
    end

    test "the CHECK constraints reject out-of-range values", %{user_id: user_id} do
      one = ~s({"label":null,"signature":"4/4","measures":2,"tempo_hint":null,"notes":[]})
      notes = fn count -> "[" <> Enum.join(List.duplicate("[1,1,0,null]", count), ",") <> "]" end

      with_notes = fn count ->
        ~s([{"label":null,"signature":"4/4","measures":2,"tempo_hint":null,"notes":#{notes.(count)}}])
      end

      for {column, value, constraint} <- [
            {"tuning", "'open_g'", "exercises_tuning_valid"},
            {"tablatures", "'[]'::jsonb", "exercises_tablatures_shape"},
            {"tablatures", "'[#{Enum.join(List.duplicate(one, 9), ",")}]'::jsonb",
             "exercises_tablatures_shape"},
            {"tablatures", "'#{with_notes.(1537)}'::jsonb", "exercises_tablatures_shape"},
            {"tablatures", "'{}'::jsonb", "exercises_tablatures_shape"}
          ] do
        assert {:error, %Postgrex.Error{postgres: %{constraint: ^constraint}}} =
                 insert_exercise(user_id, {column, value})
      end
    end

    test "the CHECK constraint accepts 1 and 8 tablatures and 1,536 notes", %{user_id: user_id} do
      one = ~s({"label":null,"signature":"4/4","measures":2,"tempo_hint":null,"notes":[]})
      eight = "'[#{Enum.join(List.duplicate(one, 8), ",")}]'::jsonb"
      assert {:ok, _} = insert_exercise(user_id, {"tablatures", eight})

      notes = "[" <> Enum.join(List.duplicate("[1,1,0,null]", 1536), ",") <> "]"

      full =
        ~s('[{"label":null,"signature":"4/4","measures":16,"tempo_hint":null,"notes":#{notes}}]'::jsonb)

      assert {:ok, _} = insert_exercise(user_id, {"tablatures", full})
    end
  end

  describe "fretboard column (feature 022)" do
    setup do
      user = Fretmonk.AccountsFixtures.user_fixture()
      %{user_id: Ecto.UUID.dump!(user.id)}
    end

    test "a row inserted without the new column reads back NULL", %{user_id: user_id} do
      assert {:ok, _} = insert_exercise(user_id)

      assert %{rows: [[nil]]} =
               Ecto.Adapters.SQL.query!(
                 Fretmonk.Repo,
                 "SELECT fretboard FROM exercises WHERE user_id = $1",
                 [user_id]
               )
    end

    test "the CHECK constraint accepts an object and rejects other JSON values", %{
      user_id: user_id
    } do
      assert {:ok, _} = insert_exercise(user_id, {"fretboard", "'{}'::jsonb"})

      for value <- ["'[]'::jsonb", "'\"x\"'::jsonb", "'1'::jsonb"] do
        assert {:error, %Postgrex.Error{postgres: %{constraint: "exercises_fretboard_shape"}}} =
                 insert_exercise(user_id, {"fretboard", value})
      end
    end
  end

  describe "fretboard region backfill (feature 023)" do
    @version 20_261_210_211_558
    @default ~s({"kind":"whole","from":0,"to":17,"shape":"E","position":1})

    setup do
      user = Fretmonk.AccountsFixtures.user_fixture()
      %{user_id: Ecto.UUID.dump!(user.id)}
    end

    defp fretboard_row(user_id, json, name) do
      Ecto.Adapters.SQL.query!(
        Fretmonk.Repo,
        """
        INSERT INTO exercises
          (id, user_id, name, name_key, category, default_duration_minutes,
           default_start_bpm, default_target_bpm, instructions, inserted_at, updated_at, fretboard)
        VALUES
          (gen_random_uuid(), $1, $2, $2, 'technique', 15, 60, 120, '', now(), now(), #{json})
        """,
        [user_id, name]
      )
    end

    defp read_rows(user_id) do
      %{rows: rows} =
        Ecto.Adapters.SQL.query!(
          Fretmonk.Repo,
          "SELECT name, fretboard, lock_version FROM exercises WHERE user_id = $1 ORDER BY name",
          [user_id]
        )

      Map.new(rows, fn [name, fretboard, lock] -> {name, {fretboard, lock}} end)
    end

    defp migrate(direction) do
      module = Fretmonk.Repo.Migrations.AddRegionToExerciseFretboards

      unless Code.ensure_loaded?(module) do
        Code.require_file(
          "priv/repo/migrations/20261210211558_add_region_to_exercise_fretboards.exs"
        )
      end

      Ecto.Migration.Runner.run(
        Fretmonk.Repo,
        Fretmonk.Repo.config(),
        @version,
        module,
        :forward,
        direction,
        :up,
        log: false
      )
    end

    test "up backfills, keeps existing regions and NULLs; down removes; lock_version untouched",
         %{user_id: user_id} do
      fretboard_row(user_id, ~s('{"mode":"scale"}'::jsonb), "a_plain")
      fretboard_row(user_id, ~s('{"mode":"chord","region":{"kind":"caged"}}'::jsonb), "b_has")
      fretboard_row(user_id, "NULL", "c_null")
      before = read_rows(user_id)

      migrate(:up)
      after_up = read_rows(user_id)

      assert {%{"mode" => "scale", "region" => region}, lock} = after_up["a_plain"]
      assert region == Jason.decode!(@default)
      assert lock == elem(before["a_plain"], 1)
      assert {%{"region" => %{"kind" => "caged"}}, _} = after_up["b_has"]
      assert {nil, _} = after_up["c_null"]

      assert Map.new(after_up, fn {k, {_, l}} -> {k, l} end) ==
               Map.new(before, fn {k, {_, l}} -> {k, l} end)

      migrate(:down)
      after_down = read_rows(user_id)

      assert {%{"mode" => "scale"} = plain, _} = after_down["a_plain"]
      refute Map.has_key?(plain, "region")
      assert {%{"mode" => "chord"} = has, _} = after_down["b_has"]
      refute Map.has_key?(has, "region")
      assert {nil, _} = after_down["c_null"]
    end
  end

  describe "fretboard marks and name backfill (feature 024)" do
    @marks_version 20_261_210_222_059

    setup do
      user = Fretmonk.AccountsFixtures.user_fixture()
      %{user_id: Ecto.UUID.dump!(user.id)}
    end

    defp insert_fretboard(user_id, json, name) do
      Ecto.Adapters.SQL.query!(
        Fretmonk.Repo,
        """
        INSERT INTO exercises
          (id, user_id, name, name_key, category, default_duration_minutes,
           default_start_bpm, default_target_bpm, instructions, inserted_at, updated_at, fretboard)
        VALUES
          (gen_random_uuid(), $1, $2, $2, 'technique', 15, 60, 120, '', now(), now(), #{json})
        """,
        [user_id, name]
      )
    end

    defp rows_by_name(user_id) do
      %{rows: rows} =
        Ecto.Adapters.SQL.query!(
          Fretmonk.Repo,
          "SELECT name, fretboard, lock_version FROM exercises WHERE user_id = $1",
          [user_id]
        )

      Map.new(rows, fn [name, fretboard, lock] -> {name, {fretboard, lock}} end)
    end

    defp run_marks_migration(direction) do
      module = Fretmonk.Repo.Migrations.AddMarksToExerciseFretboards

      unless Code.ensure_loaded?(module) do
        Code.require_file(
          "priv/repo/migrations/20261210222059_add_marks_to_exercise_fretboards.exs"
        )
      end

      Ecto.Migration.Runner.run(
        Fretmonk.Repo,
        Fretmonk.Repo.config(),
        @marks_version,
        module,
        :forward,
        direction,
        :up,
        log: false
      )
    end

    test "up backfills marks and name; down removes them; lock_version untouched", %{
      user_id: user_id
    } do
      insert_fretboard(user_id, ~s('{"mode":"scale"}'::jsonb), "a_plain")
      insert_fretboard(user_id, "NULL", "b_null")

      insert_fretboard(
        user_id,
        ~s('{"mode":"manual","marks":[{"string":1}],"name":"X"}'::jsonb),
        "c_full"
      )

      insert_fretboard(user_id, ~s('{"mode":"manual","marks":[]}'::jsonb), "d_no_name")
      before = rows_by_name(user_id)

      run_marks_migration(:up)
      up = rows_by_name(user_id)

      assert {%{"mode" => "scale", "marks" => [], "name" => ""}, _} = up["a_plain"]
      assert {nil, _} = up["b_null"]
      assert {%{"marks" => [%{"string" => 1}], "name" => "X"}, _} = up["c_full"]
      assert {%{"marks" => [], "name" => ""}, _} = up["d_no_name"]

      assert Map.new(up, fn {k, {_, l}} -> {k, l} end) ==
               Map.new(before, fn {k, {_, l}} -> {k, l} end)

      run_marks_migration(:down)
      down = rows_by_name(user_id)

      assert {%{"mode" => "scale"} = plain, _} = down["a_plain"]
      refute Map.has_key?(plain, "marks") or Map.has_key?(plain, "name")
      assert {nil, _} = down["b_null"]
      assert {%{"mode" => "manual"} = full, _} = down["c_full"]
      refute Map.has_key?(full, "marks") or Map.has_key?(full, "name")
    end
  end

  describe "audio_items table (feature 025)" do
    setup do
      user = Fretmonk.AccountsFixtures.user_fixture()
      scope = Fretmonk.ExercisesFixtures.scope_fixture(user)
      %{exercise: Fretmonk.ExercisesFixtures.exercise_fixture(scope)}
    end

    @valid %{
      position: 0,
      url: "https://site.com/a.mp3",
      start_seconds: nil,
      end_seconds: nil,
      name: nil,
      kind: "backing"
    }

    defp insert_audio(exercise, overrides) do
      row = Map.merge(@valid, overrides)

      Ecto.Adapters.SQL.query(
        Fretmonk.Repo,
        """
        INSERT INTO audio_items
          (id, exercise_id, position, url, start_seconds, end_seconds, name, kind,
           inserted_at, updated_at)
        VALUES (gen_random_uuid(), $1, $2, $3, $4, $5, $6, $7, now(), now())
        """,
        [
          Ecto.UUID.dump!(exercise.id),
          row.position,
          row.url,
          row.start_seconds,
          row.end_seconds,
          row.name,
          row.kind
        ],
        mode: :savepoint
      )
    end

    defp constraint_of({:error, %Postgrex.Error{postgres: %{constraint: name}}}), do: name

    test "a valid row is accepted", %{exercise: exercise} do
      assert {:ok, _} = insert_audio(exercise, %{})
      assert {:ok, _} = insert_audio(exercise, %{position: 1, start_seconds: 0, end_seconds: 1})
    end

    test "each rule is enforced by the database", %{exercise: exercise} do
      cases = [
        {%{position: 20}, "audio_items_position_range"},
        {%{position: -1}, "audio_items_position_range"},
        {%{url: "http://site.com/a.mp3"}, "audio_items_url_format"},
        {%{url: "https://"}, "audio_items_url_format"},
        {%{url: "https://site.com/a b.mp3"}, "audio_items_url_format"},
        {%{url: "https://site.com/" <> String.duplicate("a", 2040)}, "audio_items_url_format"},
        {%{start_seconds: -1}, "audio_items_start_range"},
        {%{start_seconds: 43_201}, "audio_items_start_range"},
        {%{start_seconds: 10, end_seconds: 10}, "audio_items_end_range"},
        {%{end_seconds: 0}, "audio_items_end_range"},
        {%{end_seconds: 43_201}, "audio_items_end_range"},
        {%{name: ""}, "audio_items_name_length"},
        {%{name: " x"}, "audio_items_name_length"},
        {%{name: String.duplicate("a", 101)}, "audio_items_name_length"},
        {%{kind: "other"}, "audio_items_kind_valid"}
      ]

      for {overrides, constraint} <- cases do
        assert constraint_of(insert_audio(exercise, overrides)) == constraint,
               inspect(overrides, limit: 5)
      end
    end

    test "a position is unique within an exercise", %{exercise: exercise} do
      assert {:ok, _} = insert_audio(exercise, %{})

      assert {:ok, _} =
               Ecto.Adapters.SQL.query(Fretmonk.Repo, "SET CONSTRAINTS ALL IMMEDIATE", [])

      assert constraint_of(insert_audio(exercise, %{})) == "audio_items_exercise_position_index"
    end

    test "deleting the exercise removes its audio", %{exercise: exercise} do
      assert {:ok, _} = insert_audio(exercise, %{})
      Fretmonk.Repo.delete!(exercise)

      assert %{rows: [[0]]} =
               Ecto.Adapters.SQL.query!(Fretmonk.Repo, "SELECT count(*) FROM audio_items", [])
    end
  end

  describe "media parity (issue #70)" do
    setup do
      user = Fretmonk.AccountsFixtures.user_fixture()
      scope = Fretmonk.ExercisesFixtures.scope_fixture(user)
      %{exercise: Fretmonk.ExercisesFixtures.exercise_fixture(scope)}
    end

    defp insert_clip(exercise, overrides) do
      row =
        Map.merge(
          %{position: 0, start_seconds: nil, end_seconds: nil, name: nil},
          overrides
        )

      Ecto.Adapters.SQL.query(
        Fretmonk.Repo,
        """
        INSERT INTO video_clips
          (id, exercise_id, position, video_id, start_seconds, end_seconds, name,
           inserted_at, updated_at)
        VALUES (gen_random_uuid(), $1, $2, 'dQw4w9WgXcQ', $3, $4, $5, now(), now())
        """,
        [
          Ecto.UUID.dump!(exercise.id),
          row.position,
          row.start_seconds,
          row.end_seconds,
          row.name
        ],
        mode: :savepoint
      )
    end

    defp clip_constraint({:error, %Postgrex.Error{postgres: %{constraint: name}}}), do: name

    test "a clip without start, end or name is accepted", %{exercise: exercise} do
      assert {:ok, _} = insert_clip(exercise, %{})
      assert {:ok, _} = insert_clip(exercise, %{position: 1, end_seconds: 1})
      assert {:ok, _} = insert_clip(exercise, %{position: 2, start_seconds: 5})
    end

    test "the clip rules match the audio rules", %{exercise: exercise} do
      cases = [
        {%{start_seconds: -1}, "video_clips_start_range"},
        {%{start_seconds: 43_201}, "video_clips_start_range"},
        {%{start_seconds: 10, end_seconds: 10}, "video_clips_end_range"},
        {%{end_seconds: 0}, "video_clips_end_range"},
        {%{end_seconds: 43_201}, "video_clips_end_range"},
        {%{name: ""}, "video_clips_name_length"},
        {%{name: " x"}, "video_clips_name_length"},
        {%{name: String.duplicate("a", 101)}, "video_clips_name_length"}
      ]

      for {overrides, constraint} <- cases do
        assert clip_constraint(insert_clip(exercise, overrides)) == constraint,
               inspect(overrides, limit: 5)
      end
    end

    test "an audio item loops only when asked", %{exercise: exercise} do
      Ecto.Adapters.SQL.query!(
        Fretmonk.Repo,
        """
        INSERT INTO audio_items (id, exercise_id, position, url, kind, inserted_at, updated_at)
        VALUES (gen_random_uuid(), $1, 0, 'https://site.com/a.mp3', 'backing', now(), now())
        """,
        [Ecto.UUID.dump!(exercise.id)]
      )

      assert %{rows: [[false]]} =
               Ecto.Adapters.SQL.query!(Fretmonk.Repo, "SELECT loop FROM audio_items", [])
    end
  end
end

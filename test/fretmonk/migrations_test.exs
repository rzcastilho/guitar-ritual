defmodule Fretmonk.MigrationsTest do
  use Fretmonk.DataCase, async: true

  # The rename must not touch history: same files, same versions (feature 020, data-model § 1).
  @versions ~w(
    20261207170715 20261207220303 20261207220306 20261207230108 20261208001410
    20261208011352 20261208035954 20261208124538 20261208135747 20261208220614
    20261209181257 20261209193001 20261209205634 20261210174501 20261210193602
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

      assert %{rows: [["standard", "4/4", 2, []]]} =
               Ecto.Adapters.SQL.query!(
                 Fretmonk.Repo,
                 "SELECT tuning, tab_signature, tab_measures, tab_notes FROM exercises WHERE user_id = $1",
                 [user_id]
               )
    end

    test "the CHECK constraints reject out-of-range values", %{user_id: user_id} do
      for {column, value, constraint} <- [
            {"tab_measures", "0", "exercises_tab_measures_range"},
            {"tab_measures", "17", "exercises_tab_measures_range"},
            {"tuning", "'open_g'", "exercises_tuning_valid"},
            {"tab_signature", "'2/4'", "exercises_tab_signature_valid"},
            {"tab_notes", "'{}'::jsonb", "exercises_tab_notes_shape"}
          ] do
        assert {:error, %Postgrex.Error{postgres: %{constraint: ^constraint}}} =
                 insert_exercise(user_id, {column, value})
      end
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
end

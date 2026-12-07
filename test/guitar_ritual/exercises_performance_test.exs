defmodule GuitarRitual.ExercisesPerformanceTest do
  use GuitarRitual.DataCase, async: true

  import Ecto.Query
  import GuitarRitual.ExercisesFixtures

  alias GuitarRitual.Exercises
  alias GuitarRitual.Exercises.Exercise
  alias GuitarRitual.Repo

  @index "exercises_user_id_name_key_inserted_at_index"

  setup do
    scope = scope_fixture()
    now = DateTime.utc_now()

    rows =
      for n <- 1..500 do
        name = "Exercise #{n |> Integer.to_string() |> String.pad_leading(3, "0")}"

        %{
          id: Ecto.UUID.generate(),
          user_id: scope.user.id,
          name: name,
          name_key: GuitarRitual.Exercises.NameKey.normalize(name),
          category: :technique,
          default_duration_minutes: 15,
          default_start_bpm: 60,
          default_target_bpm: 120,
          instructions: "",
          lock_version: 1,
          inserted_at: now,
          updated_at: now
        }
      end

    Repo.insert_all(Exercise, rows)
    Repo.query!("ANALYZE exercises")
    %{scope: scope}
  end

  test "the list lookup is served by the (user_id, name_key, inserted_at) index", %{scope: scope} do
    # The sandbox transaction is rolled back, so the setting does not leak.
    Repo.query!("SET LOCAL enable_seqscan = off")

    query =
      from e in Exercise,
        where: e.user_id == ^scope.user.id,
        order_by: [asc: e.name_key, asc: e.inserted_at, asc: e.id]

    {sql, params} = Repo.to_sql(:all, query)
    %{rows: rows} = Repo.query!("EXPLAIN " <> sql, params)

    plan = rows |> List.flatten() |> Enum.join("\n")
    assert plan =~ @index
  end

  test "listing and searching 500 exercises is fast", %{scope: scope} do
    # The first query pays for connection and plan warm-up; the budget is for a steady one.
    Exercises.list_exercises(scope)

    assert length(Exercises.list_exercises(scope)) == 500
    assert fastest(fn -> Exercises.list_exercises(scope) end) < 100_000

    assert length(Exercises.list_exercises(scope, q: "exercise 42")) == 10
    assert fastest(fn -> Exercises.list_exercises(scope, q: "exercise 42") end) < 100_000
  end

  defp fastest(fun), do: Enum.min(for _ <- 1..3, do: elem(:timer.tc(fun), 0))
end

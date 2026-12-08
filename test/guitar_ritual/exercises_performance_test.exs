defmodule GuitarRitual.ExercisesPerformanceTest do
  use GuitarRitual.DataCase, async: true

  import Ecto.Query
  import GuitarRitual.ExercisesFixtures
  import GuitarRitual.TemplatesFixtures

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

  describe "library with 100 templates" do
    setup %{scope: scope} do
      identity = team_identity_fixture()

      for n <- 1..100 do
        template_fixture(%{
          identity: identity,
          key: "perf-#{n}",
          texts: %{
            "pt" => %{
              "name" => "Modelo #{n |> Integer.to_string() |> String.pad_leading(3, "0")}",
              "instructions" => ""
            }
          }
        })
      end

      Repo.query!("ANALYZE exercises")
      %{scope: scope}
    end

    test "list, search and count are fast and return own plus templates", %{scope: scope} do
      Exercises.list_library(scope)

      assert length(Exercises.list_library(scope)) == 600
      assert fastest(fn -> Exercises.list_library(scope) end) < 100_000

      assert length(Exercises.list_library(scope, q: "modelo 04")) == 10
      assert fastest(fn -> Exercises.list_library(scope, q: "modelo 04") end) < 100_000

      assert Exercises.library_counts(scope) == %{own: 500, templates: 100}
      assert fastest(fn -> Exercises.library_counts(scope) end) < 100_000
    end

    test "list and count are one query each", %{scope: scope} do
      for fun <- [
            fn -> Exercises.list_library(scope) end,
            fn -> Exercises.list_library(scope, q: "modelo") end,
            fn -> Exercises.library_counts(scope) end
          ] do
        assert query_count(fun) == 1
      end
    end
  end

  defp query_count(fun) do
    ref = make_ref()
    me = self()

    :telemetry.attach(
      ref,
      [:guitar_ritual, :repo, :query],
      fn _, _, _, _ -> if self() == me, do: send(me, {ref, :query}) end,
      nil
    )

    fun.()
    :telemetry.detach(ref)
    count_messages(ref, 0)
  end

  defp count_messages(ref, n) do
    receive do
      {^ref, :query} -> count_messages(ref, n + 1)
    after
      0 -> n
    end
  end

  defp fastest(fun), do: Enum.min(for _ <- 1..3, do: elem(:timer.tc(fun), 0))
end

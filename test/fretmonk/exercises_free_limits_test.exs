defmodule Fretmonk.ExercisesFreeLimitsTest do
  # async: false: the concurrent creation test needs the sandbox in shared mode.
  use Fretmonk.DataCase, async: false

  import Ecto.Query, only: [from: 2]
  import Fretmonk.ExercisesFixtures
  import Fretmonk.FreeTierHelpers
  import Fretmonk.TemplatesFixtures, only: [template_fixture: 0]

  alias Fretmonk.{Entitlements, Exercises}
  alias Fretmonk.Exercises.Exercise

  @free_max Entitlements.limit(Entitlements.for_tier(:free), :exercises)

  defp free_scope do
    scope = scope_fixture()
    set_tier(scope, :free)
  end

  defp free_scope_with(count) do
    scope = free_scope()
    seed_exercises(scope, count)
    scope
  end

  describe "create_exercise/3 on Free (FR-001)" do
    test "is refused at the limit with the limit and the count; nothing is stored" do
      scope = free_scope_with(@free_max)

      assert {:limit, :exercises, %{limit: @free_max, count: @free_max}} =
               Exercises.create_exercise(scope, valid_exercise_attrs(%{name: "Over"}))

      assert Exercises.count_own_exercises(scope) == @free_max
      refute Repo.get_by(Exercise, user_id: scope.user.id, name: "Over")
    end

    test "is allowed one below the limit and refused right after" do
      scope = free_scope_with(@free_max - 1)

      assert {:ok, %Exercise{}, _warnings} =
               Exercises.create_exercise(scope, valid_exercise_attrs())

      assert {:limit, :exercises, %{limit: @free_max}} =
               Exercises.create_exercise(scope, valid_exercise_attrs())
    end

    test "is refused when the account holds more than the limit" do
      scope = free_scope_with(@free_max + 2)

      assert {:limit, :exercises, %{limit: @free_max, count: count}} =
               Exercises.create_exercise(scope, valid_exercise_attrs())

      assert count == @free_max + 2
    end

    test "deleting one makes room again" do
      scope = free_scope()
      [first | _] = seed_exercises(scope, @free_max)

      assert {:limit, :exercises, _} = Exercises.create_exercise(scope, valid_exercise_attrs())
      assert :ok = Exercises.delete_exercise(scope, first.id)
      assert {:ok, _, _} = Exercises.create_exercise(scope, valid_exercise_attrs())
    end

    test "customizing a team template goes through the same refusal" do
      scope = free_scope_with(@free_max)
      template = template_fixture()

      assert {:limit, :exercises, _} =
               Exercises.create_exercise(scope, valid_exercise_attrs(), template_id: template.id)
    end

    test "reads the stored tier, not the struct in the scope" do
      scope = scope_fixture()
      seed_exercises(scope, @free_max)
      assert scope.user.tier == :pro
      assert {:ok, _, _} = Exercises.create_exercise(scope, valid_exercise_attrs())

      set_tier(scope, :free)
      assert {:limit, :exercises, _} = Exercises.create_exercise(scope, valid_exercise_attrs())
    end
  end

  describe "create_exercise/3 on Pro" do
    test "is not refused past the Free limit" do
      scope = scope_fixture()
      seed_exercises(scope, @free_max + 5)

      assert {:ok, _, _} = Exercises.create_exercise(scope, valid_exercise_attrs())
    end
  end

  describe "count_own_exercises/1" do
    test "does not count team templates or gallery copies (source_key)" do
      scope = free_scope_with(2)
      template_fixture()

      [copied | _] = seed_exercises(scope, 1, prefix: "Copied")

      Repo.update_all(from(e in Exercise, where: e.id == ^copied.id),
        set: [source_key: Ecto.UUID.generate(), source_title: "Plan", source_author: "Ana Souza"]
      )

      assert Exercises.count_own_exercises(scope) == 2
      assert Exercises.count_own_exercises(scope.user.id) == 2
    end
  end

  describe "concurrent creation (FR-021)" do
    test "two tasks racing for the last slot end at the limit" do
      scope = free_scope_with(@free_max - 1)

      results =
        1..2
        |> Task.async_stream(
          fn _ -> Exercises.create_exercise(scope, valid_exercise_attrs()) end,
          max_concurrency: 2,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &match?({:ok, _, _}, &1)) == 1
      assert Enum.count(results, &match?({:limit, :exercises, _}, &1)) == 1
      assert Exercises.count_own_exercises(scope) == @free_max
    end
  end

  describe "an exercise made as a duplicate of another (FR-008)" do
    # There is no duplicate-exercise function: a duplicate is a new exercise created from the
    # attributes of an existing one, so it goes through create_exercise/3 like any other.
    defp duplicate_attrs(exercise) do
      %{
        "name" => exercise.name <> " (copy)",
        "category" => exercise.category,
        "default_duration_minutes" => exercise.default_duration_minutes,
        "default_start_bpm" => exercise.default_start_bpm,
        "default_target_bpm" => exercise.default_target_bpm,
        "instructions" => exercise.instructions,
        "tuning" => exercise.tuning,
        "clips" => clip_attrs(length(exercise.clips)),
        "tablatures" => exercise.tablatures |> Enum.map(&Map.from_struct/1) |> Jason.encode!()
      }
    end

    test "counts, carries all its content and is refused at the limit" do
      scope = free_scope()
      [room | _] = seed_exercises(scope, @free_max - 1)

      clips = Entitlements.limit(Entitlements.for_tier(:free), :clips_per_exercise)

      {:ok, original, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_clips(clips, %{name: "Original"})
          |> Map.put("tablatures", exercise_attrs_with_tablature()["tablatures"])
        )

      assert Exercises.count_own_exercises(scope) == @free_max

      original = Exercises.get_exercise(scope, original.id)

      assert {:limit, :exercises, %{limit: @free_max, count: @free_max}} =
               Exercises.create_exercise(scope, duplicate_attrs(original))

      :ok = Exercises.delete_exercise(scope, room.id)
      assert Exercises.count_own_exercises(scope) == @free_max - 1

      assert {:ok, copy, _} = Exercises.create_exercise(scope, duplicate_attrs(original))
      copy = Exercises.get_exercise(scope, copy.id)

      assert Exercises.count_own_exercises(scope) == @free_max
      assert length(copy.clips) == length(original.clips)
      assert length(copy.tablatures) == length(original.tablatures)
      assert is_nil(copy.source_key)
    end
  end
end

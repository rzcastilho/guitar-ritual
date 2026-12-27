defmodule Fretmonk.ExercisesTest do
  # Not async: the fault-injection seam is global
  use Fretmonk.DataCase, async: false

  import Fretmonk.ExercisesFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Exercises
  alias Fretmonk.Exercises.{Category, Exercise, FaultInjection}

  setup do
    %{scope: scope_fixture()}
  end

  defp create(scope, attrs), do: Exercises.create_exercise(scope, valid_exercise_attrs(attrs))

  defp field_errors(scope, attrs) do
    {:error, changeset} = create(scope, attrs)
    errors_on(changeset)
  end

  describe "defaults" do
    test "new_exercise_defaults/0" do
      assert Exercises.new_exercise_defaults() == %{
               name: "",
               category: :technique,
               default_duration_minutes: 15,
               default_start_bpm: 60,
               default_target_bpm: 120,
               instructions: ""
             }
    end

    test "a name-only create takes the defaults", %{scope: scope} do
      attrs = %{name: "Only a name"}

      assert {:ok, exercise, []} =
               Exercises.create_exercise(
                 scope,
                 Map.merge(Exercises.new_exercise_defaults(), attrs)
               )

      assert exercise.category == :technique
      assert exercise.default_duration_minutes == 15
      assert {exercise.default_start_bpm, exercise.default_target_bpm} == {60, 120}
      assert exercise.lock_version == 1
    end
  end

  describe "validation" do
    test "whitespace-only name is required", %{scope: scope} do
      assert %{name: ["exercise.error.name_required"]} = field_errors(scope, %{name: "   "})
      assert Exercises.count_exercises(scope) == 0
    end

    test "name of 100 characters is accepted, 101 refused", %{scope: scope} do
      assert {:ok, _, _} = create(scope, %{name: String.duplicate("a", 100)})
      assert %{name: [_]} = field_errors(scope, %{name: String.duplicate("a", 101)})
    end

    test "names are counted in code points", %{scope: scope} do
      assert {:ok, _, _} = create(scope, %{name: String.duplicate("é", 50)})
      assert %{name: [_]} = field_errors(scope, %{name: String.duplicate("é", 50) <> "a"})
      assert {:ok, _, _} = create(scope, %{name: String.duplicate("👍🏽", 25)})
    end

    test "the name is stored trimmed with its key", %{scope: scope} do
      {:ok, exercise, _} = create(scope, %{name: "  Escalas maiores "})
      assert exercise.name == "Escalas maiores"
      assert exercise.name_key == "escalas maiores"
    end

    test "duration", %{scope: scope} do
      for bad <- [0, 3, 7, 125] do
        assert %{default_duration_minutes: [_]} =
                 field_errors(scope, %{default_duration_minutes: bad})
      end

      for good <- [5, 120] do
        assert {:ok, _, _} = create(scope, %{default_duration_minutes: good})
      end
    end

    test "tempo range and whole numbers", %{scope: scope} do
      for field <- [:default_start_bpm, :default_target_bpm], bad <- [39, 241] do
        assert %{^field => ["exercise.error.tempo_range"]} = field_errors(scope, %{field => bad})
      end

      assert %{default_start_bpm: ["exercise.error.tempo_whole_number"]} =
               field_errors(scope, %{default_start_bpm: "60.5"})
    end

    test "start above target is accepted", %{scope: scope} do
      assert {:ok, _, _} = create(scope, %{default_start_bpm: 200, default_target_bpm: 80})
    end

    test "category must be one of the six", %{scope: scope} do
      assert %{category: [_]} = field_errors(scope, %{category: "nope"})
    end

    test "instructions up to 10,000 characters, stored as typed", %{scope: scope} do
      assert {:ok, exercise, _} = create(scope, %{instructions: "a\n\nb  "})
      assert exercise.instructions == "a\n\nb  "
      assert {:ok, _, _} = create(scope, %{instructions: String.duplicate("a", 10_000)})

      assert %{instructions: [_]} =
               field_errors(scope, %{instructions: String.duplicate("a", 10_001)})
    end

    test "empty instructions are kept as an empty string", %{scope: scope} do
      assert {:ok, %{instructions: ""}, _} = create(scope, %{instructions: ""})
    end

    test "user_id, name_key and lock_version are not cast", %{scope: scope} do
      other = scope_fixture()

      {:ok, exercise, _} =
        create(scope, %{
          name: "Mine",
          user_id: other.user.id,
          name_key: "forged",
          lock_version: 9
        })

      assert exercise.user_id == scope.user.id
      assert exercise.name_key == "mine"
      assert exercise.lock_version == 1
    end
  end

  describe "database constraints" do
    defp insert_raw(scope, overrides) do
      row =
        Map.merge(
          %{
            user_id: scope.user.id,
            name: "x",
            name_key: "x",
            category: :technique,
            default_duration_minutes: 15,
            default_start_bpm: 60,
            default_target_bpm: 120,
            instructions: "",
            lock_version: 1
          },
          overrides
        )

      struct!(Exercise, row)
    end

    test "each CHECK is surfaced as a changeset error", %{scope: scope} do
      cases = [
        {%{name: ""}, :name},
        {%{name: String.duplicate("a", 101)}, :name},
        {%{default_duration_minutes: 7}, :default_duration_minutes},
        {%{default_start_bpm: 39}, :default_start_bpm},
        {%{default_target_bpm: 241}, :default_target_bpm},
        {%{instructions: String.duplicate("a", 10_001)}, :instructions}
      ]

      for {overrides, field} <- cases do
        {:error, changeset} =
          scope
          |> insert_raw(overrides)
          |> Ecto.Changeset.change()
          |> constraint_for(field)
          |> Repo.insert()

        assert Keyword.has_key?(changeset.errors, field)
      end
    end

    test "an unknown category is refused by the database", %{scope: scope} do
      assert_raise Postgrex.Error, ~r/exercises_category_valid/, fn ->
        Repo.query!(
          "UPDATE exercises SET category = 'bogus' WHERE id = $1",
          [Ecto.UUID.dump!(exercise_fixture(scope).id)]
        )
      end
    end

    defp constraint_for(changeset, field) do
      names = %{
        name: :exercises_name_length,
        default_duration_minutes: :exercises_duration_valid,
        default_start_bpm: :exercises_start_bpm_valid,
        default_target_bpm: :exercises_target_bpm_valid,
        instructions: :exercises_instructions_length
      }

      Ecto.Changeset.check_constraint(changeset, field, name: Map.fetch!(names, field))
    end
  end

  describe "listing" do
    test "orders by name without case or accent, ties by inserted_at", %{scope: scope} do
      for name <- ["c", "b", "A", "É"], do: exercise_fixture(scope, %{name: name})
      first = exercise_fixture(scope, %{name: "same"})
      second = exercise_fixture(scope, %{name: "Same"})

      names = scope |> Exercises.list_exercises() |> Enum.map(& &1.name)
      assert names == ["A", "b", "c", "É", "same", "Same"]
      ids = scope |> Exercises.list_exercises(q: "same") |> Enum.map(& &1.id)
      assert ids == [first.id, second.id]
    end

    test "search ignores case, accents and surrounding whitespace", %{scope: scope} do
      match = exercise_fixture(scope, %{name: "Ação rápida"})
      exercise_fixture(scope, %{name: "Other"})

      for q <- ["acao", "AÇÃO", "  rapida ", "ão r"] do
        assert [%{id: id}] = Exercises.list_exercises(scope, q: q)
        assert id == match.id
      end

      assert length(Exercises.list_exercises(scope, q: "   ")) == 2
      assert length(Exercises.list_exercises(scope, q: nil)) == 2
    end

    test "wildcards in the search term are literal", %{scope: scope} do
      exercise_fixture(scope, %{name: "100% scales"})
      exercise_fixture(scope, %{name: "a_b"})
      exercise_fixture(scope, %{name: "axb"})
      exercise_fixture(scope, %{name: "back\\slash"})

      assert [%{name: "100% scales"}] = Exercises.list_exercises(scope, q: "%")
      assert [%{name: "a_b"}] = Exercises.list_exercises(scope, q: "a_b")
      assert [%{name: "back\\slash"}] = Exercises.list_exercises(scope, q: "\\")
    end

    test "filters by category", %{scope: scope} do
      exercise_fixture(scope, %{name: "t", category: :theory})
      exercise_fixture(scope, %{name: "w", category: :warm_up})

      assert [%{name: "t"}] = Exercises.list_exercises(scope, category: :theory)
      assert [%{name: "w"}] = Exercises.list_exercises(scope, category: "warm_up")
      assert length(Exercises.list_exercises(scope, category: nil)) == 2
      assert length(Exercises.list_exercises(scope, category: "bogus")) == 2
      assert [%{name: "t"}] = Exercises.list_exercises(scope, q: "t", category: :theory)
    end

    test "count_exercises counts only the user's", %{scope: scope} do
      exercise_fixtures(scope, 3)
      exercise_fixtures(scope_fixture(), 2)
      assert Exercises.count_exercises(scope) == 3
    end
  end

  describe "duplicate names" do
    test "create warns about a same-key exercise", %{scope: scope} do
      exercise_fixture(scope, %{name: "Escala"})
      assert {:ok, _, [:duplicate_name]} = create(scope, %{name: "  ESCALA "})
      assert {:ok, _, []} = create(scope, %{name: "Different"})
    end

    test "duplicate_name?/3 excludes itself and ignores other users", %{scope: scope} do
      mine = exercise_fixture(scope, %{name: "Escala"})
      exercise_fixture(scope_fixture(), %{name: "Outra"})

      refute Exercises.duplicate_name?(scope, "Escala", mine.id)
      assert Exercises.duplicate_name?(scope, "escála", nil)
      refute Exercises.duplicate_name?(scope, "Outra", nil)
    end
  end

  describe "update_exercise/4" do
    test "bumps the version and reports duplicates", %{scope: scope} do
      exercise = exercise_fixture(scope, %{name: "One"})
      exercise_fixture(scope, %{name: "Two"})

      assert {:ok, updated, [:duplicate_name]} =
               Exercises.update_exercise(scope, exercise.id, 1, %{name: "two"})

      assert updated.lock_version == 2
      assert updated.name_key == "two"
    end

    test "a stale version returns the latest", %{scope: scope} do
      exercise = exercise_fixture(scope)
      {:ok, _, _} = Exercises.update_exercise(scope, exercise.id, 1, %{name: "First"})

      assert {:error, :stale, latest} =
               Exercises.update_exercise(scope, exercise.id, 1, %{name: "Second"})

      assert latest.name == "First"
      assert latest.lock_version == 2
    end

    test "overwrite with the latest version succeeds", %{scope: scope} do
      exercise = exercise_fixture(scope)
      {:ok, _, _} = Exercises.update_exercise(scope, exercise.id, 1, %{name: "First"})

      assert {:ok, %{name: "Second", lock_version: 3}, _} =
               Exercises.update_exercise(scope, exercise.id, 2, %{name: "Second"})
    end

    test "invalid attrs are reported before the version check", %{scope: scope} do
      exercise = exercise_fixture(scope)
      {:ok, _, _} = Exercises.update_exercise(scope, exercise.id, 1, %{name: "First"})

      assert {:error, %Ecto.Changeset{}} =
               Exercises.update_exercise(scope, exercise.id, 1, %{name: ""})
    end

    test "a deleted exercise is not found", %{scope: scope} do
      exercise = exercise_fixture(scope)
      :ok = Exercises.delete_exercise(scope, exercise.id)
      assert {:error, :not_found} = Exercises.update_exercise(scope, exercise.id, 1, %{name: "x"})
    end

    test "deleted between read and write is not found", %{scope: scope} do
      exercise = exercise_fixture(scope)
      Repo.delete!(exercise)
      assert {:error, :not_found} = Exercises.update_exercise(scope, exercise.id, 1, %{name: "x"})
    end
  end

  describe "delete_exercise/2" do
    test "removes the exercise once", %{scope: scope} do
      exercise = exercise_fixture(scope)
      assert :ok = Exercises.delete_exercise(scope, exercise.id)
      assert Exercises.get_exercise(scope, exercise.id) == nil
      assert {:error, :not_found} = Exercises.delete_exercise(scope, exercise.id)
    end
  end

  describe "delete_exercise/2 with plan blocks" do
    import Fretmonk.PlansFixtures

    alias Fretmonk.Plans.Block

    test "removes exactly the blocks of the exercise and keeps the rest contiguous", %{
      scope: scope
    } do
      plan = plan_fixture(scope)
      doomed = exercise_fixture(scope, %{name: "Doomed"})
      other = exercise_fixture(scope, %{name: "Other"})

      kept_first = block_fixture(scope, plan, other, %{day: 1})
      block_fixture(scope, plan, doomed, %{day: 1})
      kept_second = block_fixture(scope, plan, other, %{day: 1})
      block_fixture(scope, plan, doomed, %{day: 2})
      block_fixture(scope, plan, doomed, %{day: 3})

      assert Fretmonk.Plans.count_blocks_using_exercise(scope, doomed.id) == 3
      assert :ok = Exercises.delete_exercise(scope, doomed.id)

      assert Exercises.get_exercise(scope, doomed.id) == nil
      assert Fretmonk.Plans.count_blocks_using_exercise(scope, doomed.id) == 0

      remaining = Repo.all(from(b in Block, where: b.plan_id == ^plan.id, order_by: b.position))
      assert Enum.map(remaining, & &1.id) == [kept_first.id, kept_second.id]
      assert Enum.all?(remaining, &(&1.exercise_id == other.id))
    end

    test "an exercise used in two plans is counted and removed across both", %{scope: scope} do
      a = plan_fixture(scope)
      b = plan_fixture(scope, name: "Second", active: false)
      doomed = exercise_fixture(scope, %{name: "Doomed"})

      block_fixture(scope, a, doomed, %{day: 1})
      block_fixture(scope, b, doomed, %{day: 2})
      block_fixture(scope, b, doomed, %{day: 3})

      assert Fretmonk.Plans.count_blocks_using_exercise(scope, doomed.id) == 3
      assert :ok = Exercises.delete_exercise(scope, doomed.id)
      assert Fretmonk.Plans.count_blocks_using_exercise(scope, doomed.id) == 0
      assert Repo.aggregate(Block, :count) == 0
    end
  end

  describe "ownership" do
    setup %{scope: scope} do
      %{own: exercise_fixture(scope, %{name: "Mine"}), other: scope_fixture()}
    end

    test "list and count", %{scope: scope, own: own, other: other} do
      assert [%{id: id}] = Exercises.list_exercises(scope)
      assert id == own.id
      assert Exercises.list_exercises(other) == []
      assert Exercises.count_exercises(other) == 0
    end

    test "get", %{scope: scope, own: own, other: other} do
      assert %{id: id} = Exercises.get_exercise(scope, own.id)
      assert id == own.id

      for id <- [own.id, Ecto.UUID.generate(), "not-a-uuid", ""] do
        assert Exercises.get_exercise(other, id) == nil
      end

      assert Exercises.get_exercise(scope, Ecto.UUID.generate()) == nil
      assert Exercises.get_exercise(scope, "not-a-uuid") == nil
    end

    test "update", %{scope: scope, own: own, other: other} do
      for id <- [own.id, Ecto.UUID.generate(), "not-a-uuid"] do
        assert {:error, :not_found} = Exercises.update_exercise(other, id, 1, %{name: "Hijack"})
      end

      assert Exercises.get_exercise(scope, own.id).name == "Mine"
    end

    test "delete", %{scope: scope, own: own, other: other} do
      for id <- [own.id, Ecto.UUID.generate(), "not-a-uuid"] do
        assert {:error, :not_found} = Exercises.delete_exercise(other, id)
      end

      assert Exercises.get_exercise(scope, own.id)
    end

    test "duplicate_name?/3 does not see other users' names", %{own: _own, other: other} do
      refute Exercises.duplicate_name?(other, "Mine", nil)
    end
  end

  describe "fault injection" do
    test "fails the next save once", %{scope: scope} do
      exercise = exercise_fixture(scope)
      FaultInjection.fail_next_save!()

      assert_raise DBConnection.ConnectionError, fn -> create(scope, %{}) end
      assert {:ok, _, _} = create(scope, %{})

      FaultInjection.fail_next_save!()

      assert_raise DBConnection.ConnectionError, fn ->
        Exercises.update_exercise(scope, exercise.id, 1, %{name: "x"})
      end

      assert {:ok, _, _} = Exercises.update_exercise(scope, exercise.id, 1, %{name: "x"})
    end
  end

  describe "category" do
    test "parse/1 never makes new atoms and keeps display order" do
      assert Category.parse("theory") == :theory
      assert Category.parse("nope") == nil
      assert Category.parse(nil) == nil

      assert Category.all() == [
               :warm_up,
               :technique,
               :theory,
               :repertoire,
               :improvisation,
               :ear_training
             ]

      assert Category.css_token(:ear_training) == "--fm-color-category-ear"
    end
  end

  describe "clips" do
    defp clip_rows(exercise_id) do
      Fretmonk.Repo.query!(
        "SELECT position, video_id, start_seconds, end_seconds, name, loop " <>
          "FROM video_clips WHERE exercise_id = $1 ORDER BY position",
        [Ecto.UUID.dump!(exercise_id)]
      ).rows
    end

    test "create keeps order and fields", %{scope: scope} do
      attrs = exercise_attrs_with_clips(3)
      assert {:ok, exercise, _} = Exercises.create_exercise(scope, attrs)

      assert Enum.map(exercise.clips, & &1.position) == [0, 1, 2]
      assert Enum.map(exercise.clips, & &1.name) == ["Clip 1", "Clip 2", "Clip 3"]

      stored = Exercises.get_exercise(scope, exercise.id)

      assert Enum.map(stored.clips, & &1.video_id) == [
               "vid00000001",
               "vid00000002",
               "vid00000003"
             ]

      assert Enum.map(stored.clips, &{&1.start_seconds, &1.end_seconds, &1.loop}) ==
               List.duplicate({0, 60, false}, 3)
    end

    test "a clip without start, end or name is stored as such (#70)", %{scope: scope} do
      clips = %{
        "0" => %{
          "video_id" => "aaaaaaaaaaa",
          "start_seconds" => "",
          "end_seconds" => "",
          "name" => ""
        },
        "1" => %{"video_id" => "bbbbbbbbbbb", "start_seconds" => "45", "name" => "  "}
      }

      assert {:ok, exercise, _} =
               Exercises.create_exercise(
                 scope,
                 Map.put(exercise_attrs_with_clips(0), "clips", clips)
               )

      assert clip_rows(exercise.id) == [
               [0, "aaaaaaaaaaa", nil, nil, nil, false],
               [1, "bbbbbbbbbbb", 45, nil, nil, false]
             ]
    end

    test "a clip end must come after its start, a missing start counting as 0", %{scope: scope} do
      for {start, finish} <- [{"", "0"}, {"30", "30"}] do
        clips = %{
          "0" => %{"video_id" => "aaaaaaaaaaa", "start_seconds" => start, "end_seconds" => finish}
        }

        assert {:error, changeset} =
                 Exercises.create_exercise(
                   scope,
                   Map.put(exercise_attrs_with_clips(0), "clips", clips)
                 )

        refute changeset.valid?
      end
    end

    test "the same video twice and another video are all kept", %{scope: scope} do
      clips = %{
        "0" => %{
          "video_id" => "aaaaaaaaaaa",
          "start_seconds" => 0,
          "end_seconds" => 30,
          "name" => "A"
        },
        "1" => %{
          "video_id" => "aaaaaaaaaaa",
          "start_seconds" => 40,
          "end_seconds" => 90,
          "name" => "B"
        },
        "2" => %{
          "video_id" => "bbbbbbbbbbb",
          "start_seconds" => 0,
          "end_seconds" => 10,
          "name" => "C"
        }
      }

      assert {:ok, exercise, _} =
               Exercises.create_exercise(
                 scope,
                 Map.put(exercise_attrs_with_clips(0), "clips", clips)
               )

      assert Enum.map(exercise.clips, &{&1.video_id, &1.name}) ==
               [{"aaaaaaaaaaa", "A"}, {"aaaaaaaaaaa", "B"}, {"bbbbbbbbbbb", "C"}]
    end

    test "another user's exercise cannot be opened or updated with clips", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(2))
      other = scope_fixture()

      assert Exercises.get_exercise(other, exercise.id) == nil

      assert {:error, :not_found} =
               Exercises.update_exercise(other, exercise.id, exercise.lock_version, %{
                 "clips" => clip_attrs(1, %{"name" => "Hijack"})
               })

      assert Enum.map(clip_rows(exercise.id), &Enum.at(&1, 4)) == ["Clip 1", "Clip 2"]
    end

    test "clip ids, exercise_id and position in params are ignored", %{scope: scope} do
      other = scope_fixture()
      {:ok, theirs, _} = Exercises.create_exercise(other, exercise_attrs_with_clips(1))
      [their_clip] = theirs.clips

      {:ok, mine, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(0))

      forged =
        for {i, clip} <- clip_attrs(2), into: %{} do
          {i,
           Map.merge(clip, %{
             "id" => their_clip.id,
             "exercise_id" => theirs.id,
             "position" => "7"
           })}
        end

      assert {:ok, updated, _} =
               Exercises.update_exercise(scope, mine.id, mine.lock_version, %{"clips" => forged})

      assert Enum.map(updated.clips, & &1.position) == [0, 1]
      refute their_clip.id in Enum.map(updated.clips, & &1.id)
      assert Enum.all?(updated.clips, &(&1.exercise_id == mine.id))

      untouched = Exercises.get_exercise(other, theirs.id)
      assert [%{id: id, position: 0}] = untouched.clips
      assert id == their_clip.id
      assert length(clip_rows(mine.id)) == 2
    end

    test "update replaces the whole list", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(3))

      replacement = %{
        "0" => %{
          "video_id" => "zzzzzzzzzzz",
          "start_seconds" => 5,
          "end_seconds" => 15,
          "name" => "New",
          "loop" => true
        }
      }

      assert {:ok, updated, _} =
               Exercises.update_exercise(scope, exercise.id, exercise.lock_version, %{
                 "clips" => replacement
               })

      assert [%{video_id: "zzzzzzzzzzz", position: 0, loop: true}] = updated.clips
      assert [[0, "zzzzzzzzzzz", 5, 15, "New", true]] = clip_rows(exercise.id)
    end

    test "an absent clips key leaves the list untouched", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(2))

      assert {:ok, updated, _} =
               Exercises.update_exercise(scope, exercise.id, exercise.lock_version, %{
                 "name" => "Renamed"
               })

      assert length(updated.clips) == 2
      assert length(clip_rows(exercise.id)) == 2
    end

    test "an empty clips map removes every clip", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(2))

      assert {:ok, %{clips: []}, _} =
               Exercises.update_exercise(scope, exercise.id, exercise.lock_version, %{
                 "clips" => %{}
               })

      assert clip_rows(exercise.id) == []
    end

    test "20 clips are accepted and 21 refused", %{scope: scope} do
      assert {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(20))
      assert length(exercise.clips) == 20

      assert {:error, changeset} = Exercises.create_exercise(scope, exercise_attrs_with_clips(21))
      refute changeset.valid?

      assert [%{position: ["clip.error.limit"]}] =
               errors_on(changeset).clips |> Enum.reject(&(&1 == %{}))

      assert Exercises.count_exercises(scope) == 1
    end

    test "a Free account is refused at the Free value, read from the stored tier", %{scope: scope} do
      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^scope.user.id),
        set: [tier: :free]
      )

      max =
        Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :clips_per_exercise)

      assert {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(max))
      assert length(exercise.clips) == max

      assert {:error, changeset} =
               Exercises.create_exercise(scope, exercise_attrs_with_clips(max + 1))

      refute changeset.valid?
    end

    test "more than 30 exercises can be created", %{scope: scope} do
      exercise_fixtures(scope, 31)
      assert Exercises.count_exercises(scope) == 31
    end

    test "the database refuses a position outside 0..19", %{scope: scope} do
      exercise = exercise_fixture(scope)

      assert_raise Postgrex.Error, ~r/video_clips_position_range/, fn ->
        Fretmonk.Repo.query!(
          "INSERT INTO video_clips (id, exercise_id, position, video_id, start_seconds, end_seconds, name, loop, inserted_at, updated_at) " <>
            "VALUES (gen_random_uuid(), $1, 20, 'aaaaaaaaaaa', 0, 10, 'x', false, now(), now())",
          [Ecto.UUID.dump!(exercise.id)]
        )
      end
    end

    test "deleting the exercise deletes its clips", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(2))
      assert :ok = Exercises.delete_exercise(scope, exercise.id)
      assert clip_rows(exercise.id) == []
    end

    test "only the FR-011 columns are stored" do
      assert Fretmonk.Repo.query!(
               "SELECT column_name FROM information_schema.columns WHERE table_name = 'video_clips' ORDER BY column_name"
             ).rows
             |> List.flatten() ==
               ~w(end_seconds exercise_id id inserted_at loop name position start_seconds updated_at video_id)
    end

    test "invalid clips are refused and nothing is stored", %{scope: scope} do
      attrs = exercise_attrs_with_clips(1)
      bad = put_in(attrs, ["clips", "0", "end_seconds"], 0)

      assert {:error, changeset} = Exercises.create_exercise(scope, bad)
      refute changeset.valid?
      assert Exercises.count_exercises(scope) == 0
    end

    test "list_exercises/2 carries clip_count", %{scope: scope} do
      {:ok, with_clips, _} =
        Exercises.create_exercise(scope, exercise_attrs_with_clips(3, %{name: "A"}))

      without = exercise_fixture(scope, %{name: "B"})

      counts = Map.new(Exercises.list_exercises(scope), &{&1.id, &1.clip_count})
      assert counts == %{with_clips.id => 3, without.id => 0}
    end

    test "a failed save stores neither the fields nor the clips", %{scope: scope} do
      FaultInjection.fail_next_save!()

      assert_raise DBConnection.ConnectionError, fn ->
        Exercises.create_exercise(scope, exercise_attrs_with_clips(2))
      end

      assert Exercises.count_exercises(scope) == 0
      assert {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(2))
      assert length(clip_rows(exercise.id)) == 2
    end
  end

  describe "tempo entries on deletion (FR-021)" do
    alias Fretmonk.Practice
    alias Fretmonk.Practice.TempoEntry

    import Fretmonk.PracticeFixtures, only: [tempo_entry_fixture: 3]

    test "delete_exercise/2 freezes the current name, unlinks and keeps the entries", %{
      scope: scope
    } do
      {:ok, exercise, _} = create(scope, %{name: "Old name"})

      {:ok, renamed, _} =
        Exercises.update_exercise(scope, exercise.id, exercise.lock_version, %{name: "New name"})

      id = tempo_entry_fixture(scope, renamed, %{"exercise_name" => "Old name"})

      assert :ok = Exercises.delete_exercise(scope, exercise.id)

      assert [%TempoEntry{id: ^id, exercise_id: nil, exercise_name: "New name", deleted_at: nil}] =
               Repo.all(TempoEntry)

      assert [%{id: ^id, exercise_name: "New name"}] =
               Practice.tempo_entries_for(scope, [], Date.utc_today())
    end

    test "another user's exercise cannot be deleted and its entries stay linked", %{scope: scope} do
      other = scope_fixture()
      {:ok, exercise, _} = create(scope, %{})
      id = tempo_entry_fixture(scope, exercise, %{})

      assert {:error, :not_found} = Exercises.delete_exercise(other, exercise.id)
      assert {:error, :not_found} = Exercises.delete_exercise(scope, "not-a-uuid")
      assert [%TempoEntry{id: ^id, exercise_id: exercise_id}] = Repo.all(TempoEntry)
      assert exercise_id == exercise.id
    end
  end

  describe "owned_exercise_ids/2" do
    test "returns only the scope's ids", %{scope: scope} do
      other = scope_fixture()
      {:ok, mine, _} = create(scope, %{})
      {:ok, theirs, _} = create(other, %{})
      missing = Ecto.UUID.generate()

      assert Exercises.owned_exercise_ids(scope, [mine.id, theirs.id, missing]) ==
               MapSet.new([mine.id])

      assert Exercises.owned_exercise_ids(scope, []) == MapSet.new()
    end
  end

  describe "library with templates" do
    test "list_library/2 merges own and visible templates in list order", %{scope: scope} do
      own = exercise_fixture(scope, %{name: "Bravo own"})
      a = template_fixture(%{texts: %{"pt" => %{"name" => "Alfa modelo", "instructions" => "x"}}})

      c =
        template_fixture(%{texts: %{"pt" => %{"name" => "Charlie modelo", "instructions" => ""}}})

      exercise_fixture(scope_fixture(), %{name: "Foreign"})

      assert Enum.map(Exercises.list_library(scope), & &1.id) == [a.id, own.id, c.id]
      assert Enum.all?(Exercises.list_library(scope), &is_integer(&1.clip_count))
    end

    test "hidden templates are excluded", %{scope: scope} do
      hidden_template_fixture()
      assert Exercises.list_library(scope) == []
      assert Exercises.library_counts(scope) == %{own: 0, templates: 0}
    end

    test "search and category filter apply to templates", %{scope: scope} do
      t =
        template_fixture(%{
          category: "theory",
          texts: %{"pt" => %{"name" => "Escala maior", "instructions" => ""}}
        })

      exercise_fixture(scope, %{name: "Escala menor", category: :technique})

      assert Enum.map(Exercises.list_library(scope, q: "ESCALA"), & &1.name) ==
               ["Escala maior", "Escala menor"]

      assert Enum.map(Exercises.list_library(scope, category: :theory), & &1.id) == [t.id]
      assert Enum.map(Exercises.list_library(scope, q: "menor"), & &1.name) == ["Escala menor"]
    end

    test "list_exercises/2 and count_exercises/1 stay owner-only", %{scope: scope} do
      template_fixture()
      assert Exercises.list_exercises(scope) == []
      assert Exercises.count_exercises(scope) == 0
    end

    test "library_counts/1", %{scope: scope} do
      template_fixture()
      template_fixture()
      exercise_fixture(scope)
      exercise_fixture(scope_fixture())

      assert Exercises.library_counts(scope) == %{own: 1, templates: 2}
    end

    test "library_counts/2 follows search and category", %{scope: scope} do
      template_fixture(%{
        category: "theory",
        texts: %{"pt" => %{"name" => "Escala maior", "instructions" => ""}}
      })

      template_fixture(%{texts: %{"pt" => %{"name" => "Arpejo", "instructions" => ""}}})
      exercise_fixture(scope, %{name: "Escala menor", category: :technique})

      assert Exercises.library_counts(scope, q: "escala") == %{own: 1, templates: 1}
      assert Exercises.library_counts(scope, category: :theory) == %{own: 0, templates: 1}
      assert Exercises.library_counts(scope, q: "zzz") == %{own: 0, templates: 0}
    end

    test "list_library/2 keeps one origin with :origin", %{scope: scope} do
      t = template_fixture()
      own = exercise_fixture(scope)

      assert Enum.map(Exercises.list_library(scope, origin: :mine), & &1.id) == [own.id]
      assert Enum.map(Exercises.list_library(scope, origin: :templates), & &1.id) == [t.id]
      assert length(Exercises.list_library(scope, origin: :all)) == 2
    end

    test "a template row says whether the user has a copy of it", %{scope: scope} do
      t = template_fixture()
      other = template_fixture()

      {:ok, copy, _} = Exercises.create_exercise(scope, valid_exercise_attrs(), template_id: t.id)
      assert copy.template_id == t.id

      {:ok, _, _} =
        Exercises.create_exercise(scope_fixture(), valid_exercise_attrs(), template_id: other.id)

      rows = Map.new(Exercises.list_library(scope), &{&1.id, &1.has_own_version})
      assert rows[t.id] == true
      assert rows[other.id] == false
      assert rows[copy.id] == false
    end

    test "create_exercise/3 ignores a template id that is not a visible template", %{scope: scope} do
      hidden = hidden_template_fixture()
      own = exercise_fixture(scope)

      for id <- [hidden.id, own.id, Ecto.UUID.generate(), "not-a-uuid"] do
        {:ok, exercise, _} =
          Exercises.create_exercise(scope, valid_exercise_attrs(), template_id: id)

        assert is_nil(exercise.template_id)
      end
    end

    test "a template stays listed after the user customizes it", %{scope: scope} do
      t = template_fixture()
      {:ok, _, _} = Exercises.create_exercise(scope, valid_exercise_attrs(), template_id: t.id)

      assert t.id in Enum.map(Exercises.list_library(scope), & &1.id)
    end

    test "usable_exercise_ids/2", %{scope: scope} do
      mine = exercise_fixture(scope)
      theirs = exercise_fixture(scope_fixture())
      t = template_fixture()
      hidden = hidden_template_fixture()

      assert Exercises.usable_exercise_ids(scope, [
               mine.id,
               theirs.id,
               t.id,
               hidden.id,
               Ecto.UUID.generate()
             ]) == MapSet.new([mine.id, t.id])

      assert Exercises.usable_exercise_ids(scope, []) == MapSet.new()
    end

    test "get_library_item/2", %{scope: scope} do
      mine = exercise_fixture(scope)
      t = template_fixture()

      assert {:own, %Exercise{id: id, clips: []}} = Exercises.get_library_item(scope, mine.id)
      assert id == mine.id
      assert {:template, %Exercise{id: tid}} = Exercises.get_library_item(scope, t.id)
      assert tid == t.id
    end

    test "get_library_item/2 and get_visible_template/2 hide everything else", %{scope: scope} do
      theirs = exercise_fixture(scope_fixture())
      hidden = hidden_template_fixture()

      for id <- [theirs.id, hidden.id, Ecto.UUID.generate(), "nope", nil, 42] do
        assert Exercises.get_library_item(scope, id) == nil
        assert Exercises.get_visible_template(scope, id) == nil
      end

      mine = exercise_fixture(scope)
      assert Exercises.get_visible_template(scope, mine.id) == nil
      t = template_fixture()
      assert %Exercise{} = Exercises.get_visible_template(scope, t.id)
    end
  end

  describe "templates are protected" do
    test "update_exercise/4 refuses a template and leaves it unchanged", %{scope: scope} do
      template = template_fixture()

      assert {:error, :template} =
               Exercises.update_exercise(scope, template.id, template.lock_version, %{
                 name: "Hacked"
               })

      assert Repo.get!(Exercise, template.id) == template
    end

    test "delete_exercise/2 refuses a template and leaves it in place", %{scope: scope} do
      template = template_fixture()

      assert {:error, :template} = Exercises.delete_exercise(scope, template.id)
      assert Repo.get!(Exercise, template.id) == template
    end

    test "hidden and unknown ids stay not found", %{scope: scope} do
      hidden = hidden_template_fixture()

      for id <- [hidden.id, Ecto.UUID.generate(), "nope"] do
        assert {:error, :not_found} = Exercises.update_exercise(scope, id, 1, %{name: "x"})
        assert {:error, :not_found} = Exercises.delete_exercise(scope, id)
      end

      assert Repo.get!(Exercise, hidden.id) == hidden
    end
  end

  describe "tablature" do
    alias Fretmonk.Exercises.Tablature

    test "a create without tablature gives a blank 2 x 4/4 Standard staff", %{scope: scope} do
      exercise = exercise_fixture(scope)

      assert %{
               tuning: :standard,
               tablatures: [
                 %{label: nil, signature: "4/4", measures: 2, tempo_hint: nil, notes: []}
               ]
             } = exercise

      assert Tablature.to_payload(exercise).tablatures == [
               %{label: nil, signature: "4/4", measures: 2, tempo_hint: nil, notes: []}
             ]
    end

    test "an update with a tablature normalizes the order and bumps the version", %{scope: scope} do
      exercise = exercise_fixture(scope)

      attrs =
        exercise_attrs_with_tablature(
          [notes: [[6, 2, "x", nil], [3, 17, 12, "h"], [1, 2, 0, nil]], tuning: "drop_d"],
          %{name: exercise.name}
        )

      assert {:ok, updated, _} = Exercises.update_exercise(scope, exercise.id, 1, attrs)
      assert updated.lock_version == 2
      assert updated.tuning == :drop_d

      stored = Exercises.get_exercise(scope, exercise.id)

      assert [%{notes: notes}] = Tablature.to_payload(stored).tablatures

      assert notes == [
               [1, 2, 0, nil],
               [6, 2, "x", nil],
               [3, 17, 12, "h"]
             ]
    end

    test "a tablature-only change makes a save from a second tab stale", %{scope: scope} do
      exercise = exercise_fixture(scope)

      assert {:ok, _, _} =
               Exercises.update_exercise(
                 scope,
                 exercise.id,
                 1,
                 exercise_attrs_with_tablature([notes: [[1, 1, 3, nil]]], %{name: exercise.name})
               )

      assert {:error, :stale, latest} =
               Exercises.update_exercise(scope, exercise.id, 1, %{name: "From the other tab"})

      assert latest.lock_version == 2
      assert [%{notes: [%{fret: 3}]}] = latest.tablatures
    end

    test "an invalid tablature stores nothing, other fields included", %{scope: scope} do
      exercise = exercise_fixture(scope, %{name: "Before"})

      attrs =
        exercise_attrs_with_tablature([notes: [[1, 1, 25, nil]]], %{name: "After"})

      assert {:error, changeset} = Exercises.update_exercise(scope, exercise.id, 1, attrs)

      assert {"tablature.error.invalid_named", [name: _]} =
               changeset.errors[:tablatures]

      stored = Exercises.get_exercise(scope, exercise.id)
      assert stored.name == "Before"
      assert stored.lock_version == 1
      assert [%{notes: []}] = stored.tablatures
    end

    test "several labeled tablatures are stored whole, in order", %{scope: scope} do
      exercise = exercise_fixture(scope)

      attrs =
        exercise_attrs_with_tablature(
          [
            tablatures: [
              %{"label" => " Position 5 ", "tempo_hint" => 90, "notes" => [[1, 1, 5, nil]]},
              %{"label" => "Legato", "signature" => "3/4", "measures" => 1}
            ]
          ],
          %{name: exercise.name}
        )

      assert {:ok, updated, _} = Exercises.update_exercise(scope, exercise.id, 1, attrs)
      assert updated.lock_version == 2

      assert [
               %{label: "Position 5", tempo_hint: 90, notes: [%{fret: 5}]},
               %{label: "Legato", signature: "3/4", measures: 1, tempo_hint: nil, notes: []}
             ] = Exercises.get_exercise(scope, exercise.id).tablatures

      assert Enum.find(Exercises.list_exercises(scope), &(&1.id == exercise.id)).has_tablature
    end

    test "has_tablature is false when every tablature is blank", %{scope: scope} do
      exercise = exercise_fixture(scope)

      attrs =
        exercise_attrs_with_tablature(
          [tablatures: [%{"label" => "A"}, %{"label" => "B"}]],
          %{name: exercise.name}
        )

      assert {:ok, _, _} = Exercises.update_exercise(scope, exercise.id, 1, attrs)
      refute Enum.find(Exercises.list_exercises(scope), &(&1.id == exercise.id)).has_tablature
    end

    test "one invalid tablature among valid ones stores nothing, naming it", %{scope: scope} do
      exercise = exercise_fixture(scope, %{name: "Before"})

      attrs =
        exercise_attrs_with_tablature(
          [tablatures: [%{"label" => "A"}, %{"label" => "A "}]],
          %{name: "After"}
        )

      assert {:error, changeset} = Exercises.update_exercise(scope, exercise.id, 1, attrs)

      assert {"tablature.error.label_duplicate", [name: "A"]} =
               changeset.errors[:tablatures]

      stored = Exercises.get_exercise(scope, exercise.id)
      assert stored.name == "Before"
      assert stored.lock_version == 1
    end

    test "an absent tablatures value leaves the stored list untouched", %{scope: scope} do
      exercise = exercise_fixture(scope)

      assert {:ok, _, _} =
               Exercises.update_exercise(
                 scope,
                 exercise.id,
                 1,
                 exercise_attrs_with_tablature([notes: [[1, 1, 3, nil]]], %{name: exercise.name})
               )

      assert {:ok, _, _} =
               Exercises.update_exercise(scope, exercise.id, 2, %{name: "Renamed"})

      assert [%{notes: [%{fret: 3}]}] = Exercises.get_exercise(scope, exercise.id).tablatures
    end

    test "an unknown tuning stores nothing", %{scope: scope} do
      exercise = exercise_fixture(scope, %{name: "Before"})
      attrs = exercise_attrs_with_tablature([tuning: "open_g"], %{name: "After"})

      assert {:error, changeset} = Exercises.update_exercise(scope, exercise.id, 1, attrs)
      assert {"tablature.error.tuning_invalid", _} = changeset.errors[:tuning]
      assert Exercises.get_exercise(scope, exercise.id).name == "Before"
    end

    test "another user's exercise is not found", %{scope: scope} do
      exercise = exercise_fixture(scope)
      other = scope_fixture()

      assert {:error, :not_found} =
               Exercises.update_exercise(
                 other,
                 exercise.id,
                 1,
                 exercise_attrs_with_tablature(notes: [[1, 1, 3, nil]])
               )

      assert [%{notes: []}] = Exercises.get_exercise(scope, exercise.id).tablatures
    end

    test "has_tablature in the lists", %{scope: scope} do
      blank = exercise_fixture(scope, %{name: "A blank"})

      {:ok, written, _} =
        Exercises.create_exercise(scope, exercise_attrs_with_tablature(notes: [[2, 3, 5, nil]]))

      for rows <- [Exercises.list_exercises(scope), Exercises.list_library(scope)] do
        flags = Map.new(rows, &{&1.id, &1.has_tablature})
        assert flags[blank.id] == false
        assert flags[written.id] == true
      end
    end
  end

  describe "fretboard" do
    test "create stores the normalized map", %{scope: scope} do
      attrs = exercise_attrs_with_fretboard(%{"extras" => [3, 6], "highlights" => [0, 4, 6]})
      assert {:ok, exercise, _} = Exercises.create_exercise(scope, attrs)

      assert exercise.fretboard["extras"] == [3, 6]
      assert exercise.fretboard["highlights"] == [0, 4, 6]
      assert Exercises.get_exercise(scope, exercise.id).fretboard == exercise.fretboard
    end

    test "update normalizes extras that are already in the base", %{scope: scope} do
      exercise = exercise_fixture(scope)

      attrs = exercise_attrs_with_fretboard(%{"extras" => [4], "highlights" => []})
      assert {:ok, updated, _} = Exercises.update_exercise(scope, exercise.id, 1, attrs)
      assert updated.fretboard["extras"] == []
      assert updated.fretboard["highlights"] == [0]
    end

    test "blank stores NULL and absent leaves it untouched", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_fretboard())
      assert exercise.fretboard

      assert {:ok, same, _} =
               Exercises.update_exercise(scope, exercise.id, 1, %{name: "Renamed"})

      assert same.fretboard == exercise.fretboard

      blank = exercise_attrs_with_fretboard(%{}, value: "blank")
      assert {:ok, cleared, _} = Exercises.update_exercise(scope, exercise.id, 2, blank)
      assert cleared.fretboard == nil
      assert Exercises.get_exercise(scope, exercise.id).fretboard == nil
    end

    test "an invalid value saves nothing else", %{scope: scope} do
      exercise = exercise_fixture(scope, %{name: "Before"})
      attrs = exercise_attrs_with_fretboard(%{}, [value: "{nope"], %{name: "After"})

      assert {:error, %Ecto.Changeset{} = changeset} =
               Exercises.update_exercise(scope, exercise.id, 1, attrs)

      assert %{fretboard: ["fretboard.error.invalid"]} = errors_on(changeset)

      stored = Exercises.get_exercise(scope, exercise.id)
      assert stored.name == "Before"
      assert stored.fretboard == nil
      assert stored.lock_version == 1
    end

    test "a diagram-only change bumps lock_version and the old copy goes stale", %{scope: scope} do
      exercise = exercise_fixture(scope)

      assert {:ok, %{lock_version: 2}, _} =
               Exercises.update_exercise(
                 scope,
                 exercise.id,
                 1,
                 %{"fretboard" => Jason.encode!(fretboard_config())}
               )

      assert {:error, :stale, latest} =
               Exercises.update_exercise(scope, exercise.id, 1, %{name: "Late"})

      assert latest.fretboard["mode"] == "scale"
    end

    test "a foreign exercise is not found", %{scope: scope} do
      foreign = exercise_fixture(scope_fixture())

      assert {:error, :not_found} =
               Exercises.update_exercise(scope, foreign.id, 1, exercise_attrs_with_fretboard())
    end

    test "list rows carry has_fretboard", %{scope: scope} do
      {:ok, with, _} =
        Exercises.create_exercise(scope, exercise_attrs_with_fretboard(%{}, [], %{name: "With"}))

      without = exercise_fixture(scope, %{name: "Without"})

      flags = Map.new(Exercises.list_exercises(scope), &{&1.id, &1.has_fretboard})
      assert flags[with.id] == true
      assert flags[without.id] == false

      library = Map.new(Exercises.list_library(scope), &{&1.id, &1.has_fretboard})
      assert library[with.id] == true
    end
  end

  describe "audio items" do
    test "the loop flag is stored and read back (#70)", %{scope: scope} do
      items = %{
        "0" => %{"url" => "https://site.com/a.mp3", "loop" => "true"},
        "1" => %{"url" => "https://site.com/b.mp3"}
      }

      attrs = Map.put(exercise_attrs_with_audio(0), "audio_items", items)
      assert {:ok, exercise, _} = Exercises.create_exercise(scope, attrs)

      assert Enum.map(Exercises.get_exercise(scope, exercise.id).audio_items, & &1.loop) ==
               [true, false]
    end

    test "url, times, name, kind and order equal after reopen", %{scope: scope} do
      items = %{
        "0" => %{
          "url" => "https://site.com/a.mp3",
          "start_seconds" => 30,
          "end_seconds" => nil,
          "name" => "First",
          "kind" => "backing"
        },
        "1" => %{
          "url" => "https://other.org/b.ogg",
          "start_seconds" => 0,
          "end_seconds" => 90,
          "name" => nil,
          "kind" => "reference"
        }
      }

      attrs = Map.put(exercise_attrs_with_audio(0), "audio_items", items)
      assert {:ok, exercise, _} = Exercises.create_exercise(scope, attrs)

      stored = Exercises.get_exercise(scope, exercise.id)

      assert Enum.map(
               stored.audio_items,
               &{&1.position, &1.url, &1.start_seconds, &1.end_seconds, &1.name, &1.kind}
             ) == [
               {0, "https://site.com/a.mp3", 30, nil, "First", :backing},
               {1, "https://other.org/b.ogg", 0, 90, nil, :reference}
             ]
    end

    test "another user's exercise is not found", %{scope: scope} do
      other = scope_fixture()
      {:ok, theirs, _} = Exercises.create_exercise(other, exercise_attrs_with_audio(2))

      assert Exercises.get_exercise(scope, theirs.id) == nil

      assert {:error, :not_found} =
               Exercises.update_exercise(scope, theirs.id, theirs.lock_version, %{
                 "audio_items" => audio_attrs(1)
               })

      assert length(Exercises.get_exercise(other, theirs.id).audio_items) == 2
    end

    test "a forged hidden item with an http link is refused and nothing is stored", %{
      scope: scope
    } do
      attrs =
        Map.put(exercise_attrs_with_audio(0), "audio_items", %{
          "0" => %{"url" => "http://site.com/a.mp3", "kind" => "backing"}
        })

      assert {:error, %Ecto.Changeset{} = changeset} = Exercises.create_exercise(scope, attrs)
      refute changeset.valid?

      assert Exercises.list_exercises(scope) |> Enum.filter(&(&1.name == attrs["name"])) == []
    end

    test "20 items are accepted and 21 refused with the limit message", %{scope: scope} do
      assert {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_audio(20))
      assert length(exercise.audio_items) == 20

      assert {:error, changeset} = Exercises.create_exercise(scope, exercise_attrs_with_audio(21))
      refute changeset.valid?

      assert [%{position: ["audio.error.limit"]}] =
               errors_on(changeset).audio_items |> Enum.reject(&(&1 == %{}))

      assert Exercises.count_exercises(scope) == 1
    end

    test "an audio-only change bumps lock_version and a second tab goes stale", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_audio(2))
      version = Exercises.get_exercise(scope, exercise.id).lock_version

      assert {:ok, %{lock_version: bumped}, _} =
               Exercises.update_exercise(scope, exercise.id, version, %{
                 "audio_items" => audio_attrs(1)
               })

      assert bumped == version + 1

      assert {:error, :stale, latest} =
               Exercises.update_exercise(scope, exercise.id, version, %{name: "Late"})

      assert [%{name: "Audio 1"}] = latest.audio_items
    end

    test "overwrite replaces the stored list", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_audio(2))
      version = Exercises.get_exercise(scope, exercise.id).lock_version

      {:ok, _, _} =
        Exercises.update_exercise(scope, exercise.id, version, %{"audio_items" => audio_attrs(1)})

      latest = Exercises.get_exercise(scope, exercise.id)

      assert {:ok, _, _} =
               Exercises.update_exercise(scope, exercise.id, latest.lock_version, %{
                 "audio_items" => audio_attrs(3)
               })

      assert Enum.map(Exercises.get_exercise(scope, exercise.id).audio_items, & &1.name) ==
               ["Audio 1", "Audio 2", "Audio 3"]
    end
  end

  describe "audio_count" do
    setup do
      %{scope: scope_fixture()}
    end

    test "list_exercises/2 and list_library/2 count audio without loading rows", %{scope: scope} do
      {:ok, with_audio, _} =
        Exercises.create_exercise(scope, exercise_attrs_with_audio(2, %{name: "A"}))

      without = exercise_fixture(scope, %{name: "B"})

      expected = %{with_audio.id => 2, without.id => 0}
      assert Map.new(Exercises.list_exercises(scope), &{&1.id, &1.audio_count}) == expected

      library = Map.new(Exercises.list_library(scope), &{&1.id, &1.audio_count})
      assert library == expected

      refute Enum.any?(Exercises.list_exercises(scope), &Ecto.assoc_loaded?(&1.audio_items))
    end
  end

  describe "chord_label_mode" do
    test "defaults to notes", %{scope: scope} do
      assert {:ok, exercise, _} = create(scope, %{})
      assert exercise.chord_label_mode == :notes
      assert Exercises.get_exercise(scope, exercise.id).chord_label_mode == :notes
    end

    test "intervals is saved and an absent param leaves it untouched", %{scope: scope} do
      assert {:ok, exercise, _} = create(scope, %{chord_label_mode: "intervals"})
      assert exercise.chord_label_mode == :intervals

      assert {:ok, same, _} =
               Exercises.update_exercise(scope, exercise.id, exercise.lock_version, %{
                 name: "Renamed"
               })

      assert same.chord_label_mode == :intervals

      assert {:ok, back, _} =
               Exercises.update_exercise(scope, exercise.id, same.lock_version, %{
                 chord_label_mode: "notes"
               })

      assert back.chord_label_mode == :notes
    end

    test "any other submitted value is chords.error.label_mode", %{scope: scope} do
      assert {:error, changeset} = create(scope, %{chord_label_mode: "fingers"})
      assert %{chord_label_mode: ["chords.error.label_mode"]} = errors_on(changeset)
    end

    test "a raw unknown stored value loads as notes", %{scope: scope} do
      {:ok, exercise, _} = create(scope, %{chord_label_mode: "intervals"})

      # The check constraint keeps the column clean; the lenient load covers other raw values.
      assert {:ok, :notes} = Fretmonk.Exercises.ChordLabelMode.load("fingers")
      assert {:ok, :notes} = Fretmonk.Exercises.ChordLabelMode.load(nil)

      assert_raise Postgrex.Error, ~r/exercises_chord_label_mode_valid/, fn ->
        Fretmonk.Repo.query!("UPDATE exercises SET chord_label_mode = 'fingers' WHERE id = $1", [
          Ecto.UUID.dump!(exercise.id)
        ])
      end
    end

    test "the type casts, dumps and reads" do
      alias Fretmonk.Exercises.ChordLabelMode
      assert ChordLabelMode.cast("notes") == {:ok, :notes}
      assert ChordLabelMode.cast(:intervals) == {:ok, :intervals}
      assert ChordLabelMode.cast("fingers") == :error
      assert ChordLabelMode.dump(:intervals) == {:ok, "intervals"}
      assert ChordLabelMode.dump("intervals") == :error
      assert ChordLabelMode.read("intervals") == "intervals"
      assert ChordLabelMode.read("fingers") == "notes"
      assert ChordLabelMode.read(nil) == "notes"
    end
  end

  describe "chords" do
    test "create stores the list in order, normalized", %{scope: scope} do
      chords = [
        barre_chord_fixture(),
        above_first_fret_chord_fixture(%{"name" => " Bm "}),
        chord_fixture()
      ]

      assert {:ok, exercise, _} =
               Exercises.create_exercise(scope, exercise_attrs_with_chords(chords))

      assert Enum.map(exercise.chords, & &1["name"]) == ["F", "Bm", "Am"]
      assert Exercises.get_exercise(scope, exercise.id).chords == exercise.chords
      assert Enum.at(exercise.chords, 1)["starting_fret"] == 2
      assert Enum.at(exercise.chords, 0)["barre"] == %{"row" => 1, "from" => 6}
    end

    test "material_payloads/1 returns the chords, [] when none", %{scope: scope} do
      {:ok, plain, _} = create(scope, %{})
      assert %{chords: []} = Exercises.material_payloads(plain)

      {:ok, chorded, _} =
        Exercises.create_exercise(scope, exercise_attrs_with_chords([chord_fixture()]))

      assert %{chords: [%{"name" => "Am"}], tablatures: nil, fretboard: nil} =
               Exercises.material_payloads(chorded)
    end

    test "material_payloads/1 carries every tablature, nil when none has a note", %{scope: scope} do
      {:ok, written, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(
            tablatures: [
              %{"label" => "Written", "notes" => [[1, 1, 5, nil]]},
              %{"label" => "Blank", "tempo_hint" => 90}
            ]
          )
        )

      assert %{tablatures: [%{label: "Written"}, %{label: "Blank", tempo_hint: 90, notes: []}]} =
               Exercises.material_payloads(written)

      {:ok, blanks, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(tablatures: [%{"label" => "A"}, %{"label" => "B"}])
        )

      assert %{tablatures: nil} = Exercises.material_payloads(blanks)
    end

    test "a new exercise without the param has no chords", %{scope: scope} do
      assert {:ok, exercise, _} = create(scope, %{})
      assert exercise.chords == []
    end

    test "accepts a list as well as a JSON string", %{scope: scope} do
      attrs = valid_exercise_attrs(%{}) |> Map.new(fn {k, v} -> {to_string(k), v} end)

      assert {:ok, exercise, _} =
               Exercises.create_exercise(scope, Map.put(attrs, "chords", [chord_fixture()]))

      assert [%{"name" => "Am"}] = exercise.chords
    end

    test "update replaces the whole list and reordering is kept", %{scope: scope} do
      {:ok, exercise, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_chords([chord_fixture(), barre_chord_fixture()])
        )

      attrs = %{"chords" => Jason.encode!([barre_chord_fixture(), chord_fixture()])}

      assert {:ok, updated, _} =
               Exercises.update_exercise(scope, exercise.id, exercise.lock_version, attrs)

      assert Enum.map(updated.chords, & &1["name"]) == ["F", "Am"]
    end

    test "a missing param keeps the stored list", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_chords())

      assert {:ok, same, _} =
               Exercises.update_exercise(scope, exercise.id, exercise.lock_version, %{
                 name: "Renamed"
               })

      assert same.name == "Renamed"
      assert same.chords == exercise.chords
    end

    test "an empty list removes the chords", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_chords())

      assert {:ok, updated, _} =
               Exercises.update_exercise(scope, exercise.id, exercise.lock_version, %{
                 "chords" => "[]"
               })

      assert updated.chords == []
    end

    test "an invalid element refuses the whole save", %{scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_chords())
      attrs = %{"name" => "Other", "chords" => Jason.encode!([chord_fixture(%{"name" => ""})])}

      assert {:error, changeset} =
               Exercises.update_exercise(scope, exercise.id, exercise.lock_version, attrs)

      assert "chords.error.invalid" in errors_on(changeset).chords
      assert Exercises.get_exercise(scope, exercise.id).name == exercise.name
    end

    test "the 13th chord is refused", %{scope: scope} do
      attrs = exercise_attrs_with_chords(List.duplicate(chord_fixture(), 13))
      assert {:error, changeset} = Exercises.create_exercise(scope, attrs)
      assert "chords.error.limit" in errors_on(changeset).chords
    end

    test "twelve chords are accepted", %{scope: scope} do
      attrs = exercise_attrs_with_chords(List.duplicate(chord_fixture(), 12))
      assert {:ok, exercise, _} = Exercises.create_exercise(scope, attrs)
      assert length(exercise.chords) == 12
    end

    test "the database check rejects more than 12 chords", %{scope: scope} do
      chords = List.duplicate(chord_fixture(), 13)
      changeset = scope |> insert_raw(%{chords: chords}) |> Ecto.Changeset.change()

      assert {:error, changeset} =
               changeset
               |> Ecto.Changeset.check_constraint(:chords,
                 name: :exercises_chords_valid,
                 message: "chords.error.limit"
               )
               |> Fretmonk.Repo.insert()

      assert "chords.error.limit" in errors_on(changeset).chords
    end

    test "existing rows default to no chords", %{scope: scope} do
      exercise = exercise_fixture(scope)
      assert exercise.chords == []
      assert Exercises.get_exercise(scope, exercise.id).chords == []
    end

    test "the list queries select chord_count", %{scope: scope} do
      {:ok, with_chords, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_chords([chord_fixture(), barre_chord_fixture()], %{name: "With"})
        )

      exercise_fixture(scope, %{name: "Without"})

      counts = Map.new(Exercises.list_exercises(scope), &{&1.name, &1.chord_count})
      assert counts == %{"With" => 2, "Without" => 0}

      library = Map.new(Exercises.list_library(scope), &{&1.id, &1.chord_count})
      assert library[with_chords.id] == 2
    end
  end
end

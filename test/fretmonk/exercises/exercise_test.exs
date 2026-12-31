defmodule Fretmonk.Exercises.ExerciseTest do
  use ExUnit.Case, async: true

  import Fretmonk.ExercisesFixtures,
    only: [exercise_attrs_with_audio: 1, exercise_attrs_with_clips: 1]

  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.Exercise

  defp entry(key, value), do: put_in(Entitlements.for_tier(:pro).limits[key], value)

  defp changeset(attrs, entitlements),
    do: Exercise.changeset(%Exercise{}, attrs, entitlements)

  describe "changeset/3 limits (057)" do
    test "clips are accepted up to the limit passed in and refused beyond, keeping count:" do
      for max <- [2, 20] do
        entitlements = entry(:clips_per_exercise, max)

        assert changeset(exercise_attrs_with_clips(max), entitlements).valid?

        refuted = changeset(exercise_attrs_with_clips(max + 1), entitlements)
        refute refuted.valid?

        assert {"clip.error.limit", opts} = refuted.errors[:clips]
        assert opts[:count] == max
      end
    end

    test "audio items are accepted up to the limit passed in and refused beyond, keeping count:" do
      for max <- [3, 20] do
        entitlements = entry(:audio_links_per_exercise, max)

        assert changeset(exercise_attrs_with_audio(max), entitlements).valid?

        refuted = changeset(exercise_attrs_with_audio(max + 1), entitlements)
        refute refuted.valid?

        assert {"audio.error.limit", opts} = refuted.errors[:audio_items]
        assert opts[:count] == max
      end
    end

    test ":unlimited skips the length validation" do
      # Five items: over a limit of 2, under the storage position range (0..19) of the schema.
      refute changeset(exercise_attrs_with_clips(5), entry(:clips_per_exercise, 2)).valid?
      refute changeset(exercise_attrs_with_audio(5), entry(:audio_links_per_exercise, 2)).valid?

      assert changeset(exercise_attrs_with_clips(5), entry(:clips_per_exercise, :unlimited)).valid?

      assert changeset(exercise_attrs_with_audio(5), entry(:audio_links_per_exercise, :unlimited)).valid?
    end

    test "the tablature maximum follows the entitlements" do
      two = for n <- 1..2, do: tab("V#{n}")
      attrs = %{"tablatures" => Jason.encode!(two)}

      assert {"tablature.error.limit", [count: 1]} =
               changeset(attrs, entry(:tablatures_per_exercise, 1)).errors[:tablatures]

      refute Keyword.has_key?(
               changeset(attrs, entry(:tablatures_per_exercise, 2)).errors,
               :tablatures
             )
    end

    defp tab(label),
      do: %{
        "label" => label,
        "signature" => "4/4",
        "measures" => 2,
        "tempo_hint" => nil,
        "notes" => []
      }
  end

  describe "growth-only rule for clips, audio and tablatures (068)" do
    alias Fretmonk.Exercises.{AudioItem, TabVariation, VideoClip}

    defp loaded(struct), do: Ecto.put_meta(struct, state: :loaded)

    defp stored(clips, audio, tablatures) do
      %Exercise{
        clips: for(_ <- 1..clips//1, do: loaded(%VideoClip{id: Ecto.UUID.generate()})),
        audio_items: for(_ <- 1..audio//1, do: loaded(%AudioItem{id: Ecto.UUID.generate()})),
        tablatures: for(n <- 1..tablatures//1, do: %TabVariation{label: "V#{n}"})
      }
    end

    defp free, do: Entitlements.for_tier(:free)

    defp base_attrs, do: Map.delete(exercise_attrs_with_clips(0), "clips")

    defp tablatures_attrs(count),
      do: Map.put(base_attrs(), "tablatures", Jason.encode!(for(n <- 1..count, do: tab("V#{n}"))))

    test "an exercise above the limit saves an edit that leaves the clips alone" do
      limit = Entitlements.limit(free(), :clips_per_exercise)
      exercise = stored(limit + 3, 0, 1)

      changeset = Exercise.changeset(exercise, Map.put(base_attrs(), "name", "Renamed"), free())

      assert changeset.valid?
    end

    test "clips above the limit may be kept or shrunk, never grown" do
      limit = Entitlements.limit(free(), :clips_per_exercise)
      stored_count = limit + 3
      exercise = stored(stored_count, 0, 1)

      for count <- [stored_count, stored_count - 1, limit] do
        assert Exercise.changeset(exercise, exercise_attrs_with_clips(count), free()).valid?
      end

      refuted = Exercise.changeset(exercise, exercise_attrs_with_clips(stored_count + 1), free())
      refute refuted.valid?
      assert {"clip.error.limit", opts} = refuted.errors[:clips]
      assert opts[:count] == limit
    end

    test "after removing down below the limit a clip can be added again" do
      limit = Entitlements.limit(free(), :clips_per_exercise)
      exercise = stored(limit - 1, 0, 1)

      assert Exercise.changeset(exercise, exercise_attrs_with_clips(limit), free()).valid?
      refute Exercise.changeset(exercise, exercise_attrs_with_clips(limit + 1), free()).valid?
    end

    test "a new exercise follows the plain limit" do
      limit = Entitlements.limit(free(), :clips_per_exercise)

      assert changeset(exercise_attrs_with_clips(limit), free()).valid?
      refute changeset(exercise_attrs_with_clips(limit + 1), free()).valid?
    end

    test "audio items above the limit may shrink but never grow" do
      entitlements = entry(:audio_links_per_exercise, 2)
      exercise = stored(0, 4, 1)

      assert Exercise.changeset(exercise, exercise_attrs_with_audio(4), entitlements).valid?
      assert Exercise.changeset(exercise, exercise_attrs_with_audio(3), entitlements).valid?

      refuted = Exercise.changeset(exercise, exercise_attrs_with_audio(5), entitlements)
      refute refuted.valid?
      assert {"audio.error.limit", opts} = refuted.errors[:audio_items]
      assert opts[:count] == 2
    end

    test "tablatures above the limit may be kept or shrunk, never grown" do
      limit = Entitlements.limit(free(), :tablatures_per_exercise)
      stored_count = limit + 2
      exercise = stored(0, 0, stored_count)

      for count <- [stored_count, stored_count - 1, limit] do
        assert Exercise.changeset(exercise, tablatures_attrs(count), free()).valid?
      end

      refuted = Exercise.changeset(exercise, tablatures_attrs(stored_count + 1), free())
      refute refuted.valid?
      assert {"tablature.error.limit", [count: ^limit]} = refuted.errors[:tablatures]
    end

    test "a new exercise cannot hold more tablatures than the limit" do
      limit = Entitlements.limit(free(), :tablatures_per_exercise)

      assert changeset(tablatures_attrs(limit), free()).valid?
      refute changeset(tablatures_attrs(limit + 1), free()).valid?
    end
  end

  describe "from_community?/1" do
    test "is true only for an author other than the team" do
      assert Exercise.from_community?(%Exercise{source_author: "Ana Souza"})
      refute Exercise.from_community?(%Exercise{source_author: "team"})
    end

    test "is false for rows from before the source was recorded" do
      refute Exercise.from_community?(%Exercise{source_author: nil})
    end
  end

  describe "provenance/1" do
    test "a team template is a template, whatever its copy fields hold" do
      assert Exercise.provenance(%Exercise{team_key: "spider"}) == :template
    end

    test "a copy made from a team template is a team copy" do
      assert Exercise.provenance(%Exercise{source_author: "team"}) == :team_copy
      assert Exercise.provenance(%Exercise{template_id: Ecto.UUID.generate()}) == :team_copy

      assert Exercise.provenance(%Exercise{
               template_id: Ecto.UUID.generate(),
               source_author: "team"
             }) == :team_copy
    end

    test "a copy from a community plan is a community copy" do
      assert Exercise.provenance(%Exercise{source_author: "Ana Souza"}) == :community_copy
    end

    test "an exercise with no recorded source is created by the user" do
      assert Exercise.provenance(%Exercise{}) == :created
    end
  end

  describe "provenance fields are not castable (068)" do
    test "source_key, source_title and source_author never come from input" do
      attrs = %{
        "name" => "Mine",
        "category" => "technique",
        "default_duration_minutes" => 15,
        "default_start_bpm" => 60,
        "default_target_bpm" => 120,
        "tuning" => "standard",
        "source_key" => "gallery-plan",
        "source_title" => "A gallery plan",
        "source_author" => "team"
      }

      for entitlements <- [Entitlements.for_tier(:free), Entitlements.for_tier(:pro)] do
        changeset = changeset(attrs, entitlements)

        refute Map.has_key?(changeset.changes, :source_key)
        refute Map.has_key?(changeset.changes, :source_title)
        refute Map.has_key?(changeset.changes, :source_author)
      end
    end

    test "an edit cannot clear the provenance of a copied exercise" do
      copied = %Exercise{source_key: "k", source_title: "T", source_author: "team"}

      changeset =
        Exercise.changeset(
          copied,
          %{"source_key" => nil, "source_title" => nil, "source_author" => nil},
          Entitlements.for_tier(:free)
        )

      refute Map.has_key?(changeset.changes, :source_key)
      refute Map.has_key?(changeset.changes, :source_title)
      refute Map.has_key?(changeset.changes, :source_author)
    end
  end
end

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
end

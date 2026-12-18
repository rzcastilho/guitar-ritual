defmodule Fretmonk.Exercises.ExerciseTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.Exercise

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

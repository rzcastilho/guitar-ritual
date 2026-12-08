defmodule GuitarRitual.Templates.StarterContentTest do
  use GuitarRitual.DataCase, async: true

  import GuitarRitual.TemplatesFixtures

  alias GuitarRitual.Exercises.Exercise
  alias GuitarRitual.Templates

  @path Path.expand("../../../priv/content/templates.json", __DIR__)

  setup do
    %{params: @path |> File.read!() |> Jason.decode!()}
  end

  test "applies cleanly and a second push is all unchanged", %{params: params} do
    identity = team_identity_fixture()
    count = length(params["templates"])

    assert {:ok, results} = Templates.apply_batch(identity, params)
    assert length(results) == count
    assert Enum.all?(results, &(&1.status == :loaded))

    assert {:ok, again} = Templates.apply_batch(identity, params)
    assert Enum.all?(again, &(&1.status == :unchanged))
  end

  test "has at least 3 templates, all with Portuguese text", %{params: params} do
    assert length(params["templates"]) >= 3
    assert Enum.all?(params["templates"], &get_in(&1, ["texts", "pt", "name"]))
  end

  test "includes chromatic-1-2-3-4 as Cromático 1-2-3-4 in warm_up", %{params: params} do
    {:ok, _} = Templates.apply_batch(team_identity_fixture(), params)
    exercise = Repo.get_by!(Exercise, team_key: "chromatic-1-2-3-4")

    assert exercise.name == "Cromático 1-2-3-4"
    assert exercise.category == :warm_up
    assert exercise.listed
  end
end

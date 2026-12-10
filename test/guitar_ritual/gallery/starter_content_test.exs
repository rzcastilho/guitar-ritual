defmodule GuitarRitual.Gallery.StarterContentTest do
  use GuitarRitual.DataCase, async: true

  import GuitarRitual.TemplatesFixtures

  alias GuitarRitual.Gallery.{PlanInput, ReadyPlan}
  alias GuitarRitual.TeamContent

  @content_dir Path.expand("../../../priv/content", __DIR__)

  defp read!(name), do: @content_dir |> Path.join(name) |> File.read!() |> Jason.decode!()

  defp template_keys,
    do: read!("templates.json")["templates"] |> Enum.map(& &1["key"]) |> MapSet.new()

  test "the starter plans are valid under PlanInput" do
    assert {:ok, plans} = PlanInput.validate_batch(read!("plans.json"), template_keys())
    assert length(plans) >= 6
  end

  test "at least 2 plans per level, 4 topics, both languages, only the starter templates" do
    plans = read!("plans.json")["plans"]

    for level <- ["beginner", "intermediate", "advanced"] do
      assert Enum.count(plans, &(&1["level"] == level)) >= 2
    end

    topics = plans |> Enum.flat_map(& &1["topics"]) |> Enum.uniq()
    assert length(topics) >= 4

    for topic <- ~w(technique scales rhythm improvisation music-theory),
        do: assert(topic in topics)

    assert Enum.all?(plans, &(Map.keys(&1["texts"]) |> Enum.sort() == ["en", "pt"]))

    used = plans |> Enum.flat_map(& &1["blocks"]) |> Enum.map(& &1["template"]) |> MapSet.new()
    assert MapSet.subset?(used, template_keys())
  end

  test "loads through TeamContent and is unchanged on a second run" do
    identity = team_identity_fixture()
    body = Map.merge(read!("templates.json"), read!("plans.json"))

    assert {:ok, first} = TeamContent.apply(identity, body)
    assert Enum.all?(first.plans, &(&1.status == :loaded))
    assert length(first.plans) == Repo.aggregate(ReadyPlan, :count)
    assert Repo.aggregate(from(p in ReadyPlan, where: p.listed), :count) == length(first.plans)

    assert {:ok, second} = TeamContent.apply(identity, body)
    assert Enum.all?(second.plans, &(&1.status == :unchanged))
    assert Enum.all?(second.templates, &(&1.status == :unchanged))
  end

  test "pentatonic-starter is the 4-day, 80-minute plan the browse test relies on" do
    identity = team_identity_fixture()
    body = Map.merge(read!("templates.json"), read!("plans.json"))
    {:ok, _} = TeamContent.apply(identity, body)

    plan = Repo.get_by!(ReadyPlan, team_key: "pentatonic-starter")
    assert {plan.study_days, plan.weekly_minutes} == {4, 80}
  end
end

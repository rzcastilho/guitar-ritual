defmodule Fretmonk.Gallery.RockDisciplineContentTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Gallery.{PlanInput, ReadyPlan}
  alias Fretmonk.TeamContent
  alias Fretmonk.Templates.Input

  @file_path Path.expand("../../../priv/content/rock-discipline.json", __DIR__)

  defp body, do: @file_path |> File.read!() |> Jason.decode!()

  test "the templates and the plan are valid" do
    body = body()
    keys = body["templates"] |> Enum.map(& &1["key"]) |> MapSet.new()

    assert {:ok, templates} = Input.validate_batch(body)
    assert length(templates) == 11
    assert {:ok, [_plan]} = PlanInput.validate_batch(body, keys)
  end

  test "one YouTube clip per method part, no audio, both languages" do
    templates = body()["templates"]

    assert Enum.count(templates, &(length(&1["clips"] || []) == 1)) == 9
    assert Enum.all?(templates, &(Map.get(&1, "audio_items", []) == []))
    assert Enum.all?(templates, &(Map.keys(&1["texts"]) |> Enum.sort() == ["en", "pt"]))
  end

  test "every day is five blocks and 60 minutes" do
    [plan] = body()["plans"]
    by_day = Enum.group_by(plan["blocks"], & &1["day"])

    assert Map.keys(by_day) |> Enum.sort() == Enum.to_list(1..7)

    for {_day, blocks} <- by_day do
      assert length(blocks) == 5
      assert blocks |> Enum.map(& &1["duration_minutes"]) |> Enum.sum() == 60
    end
  end

  test "loads through TeamContent and is unchanged on a second run" do
    identity = team_identity_fixture()
    body = body()

    assert {:ok, first} = TeamContent.apply(identity, body)
    assert Enum.all?(first.plans, &(&1.status == :loaded))

    plan = Repo.get_by!(ReadyPlan, team_key: "rock-discipline")
    assert {plan.study_days, plan.weekly_minutes} == {7, 420}

    assert {:ok, second} = TeamContent.apply(identity, body)
    assert Enum.all?(second.plans, &(&1.status == :unchanged))
    assert Enum.all?(second.templates, &(&1.status == :unchanged))
  end
end

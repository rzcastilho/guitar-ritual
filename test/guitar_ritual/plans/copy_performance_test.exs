defmodule GuitarRitual.Plans.CopyPerformanceTest do
  use GuitarRitual.DataCase, async: false

  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 0]
  import GuitarRitual.GalleryFixtures
  import GuitarRitual.TemplatesFixtures

  alias GuitarRitual.Plans

  # SC-008: copying a full week (7 days x 30 blocks) takes under three seconds.
  test "a 7-day, 30-blocks-per-day plan is copied in under 3 seconds" do
    templates =
      for n <- 1..30,
          do: template_attrs(%{key: "perf-#{System.unique_integer([:positive])}-#{n}"})

    blocks =
      for day <- 1..7, {t, pos} <- Enum.with_index(templates, 1) do
        %{
          "template" => t["key"],
          "day" => day,
          "position" => pos,
          "duration_minutes" => 5,
          "start_bpm" => 60,
          "target_bpm" => 80
        }
      end

    input = plan_input(%{blocks: blocks})
    load_plans!([input], templates: templates)

    scope = scope_fixture()

    {micros, result} =
      :timer.tc(fn -> Plans.copy_ready_plan(scope, Ecto.UUID.generate(), input["key"]) end)

    assert {:ok, %{exercises_count: 30}} = result
    assert micros / 1_000 < 3_000
  end
end

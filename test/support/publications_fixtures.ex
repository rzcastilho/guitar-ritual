defmodule Fretmonk.PublicationsFixtures do
  @moduledoc "Test helpers for publishing plans."

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Publications

  import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1]
  import Fretmonk.PlansFixtures, only: [block_fixture: 4, plan_fixture: 2]

  @doc "Valid publish form params; `overrides` replace single keys."
  def publish_params(overrides \\ %{}) do
    Map.merge(
      %{
        "title" => "Week of scales",
        "description" => "Four days of scale work.",
        "level" => "beginner",
        "topics" => ["scales"]
      },
      Map.new(overrides, fn {k, v} -> {to_string(k), v} end)
    )
  end

  @doc "A new plan of the scope with `days` days of one block each (one exercise per block)."
  def publishable_plan_fixture(%Scope{} = scope, days \\ 2) do
    plan = plan_fixture(scope, name: "Plan #{System.unique_integer([:positive])}")

    for day <- 1..days//1 do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: day})
    end

    plan
  end

  @doc "Previews and publishes `plan`; returns the `Publication`."
  def publication_fixture(%Scope{} = scope, plan \\ nil, overrides \\ %{}) do
    plan = plan || publishable_plan_fixture(scope)
    params = publish_params(overrides)
    {:ok, %{digest: digest}} = Publications.preview(scope, plan.id, params)

    {:ok, %{publication: publication}} =
      Publications.publish(scope, Ecto.UUID.generate(), plan.id, %{
        form: params,
        digest: digest
      })

    publication
  end
end

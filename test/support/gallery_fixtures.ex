defmodule GuitarRitual.GalleryFixtures do
  @moduledoc "Test helpers for building ready-made plan inputs and loading them through the team operation."

  import GuitarRitual.TemplatesFixtures

  alias GuitarRitual.TeamContent

  @doc """
  A plan item in the `PUT /team/content` format (string keys). Override any top-level field in
  `attrs` (`:key`, `:level`, `:topics`, `:texts`, `:blocks`). When `:blocks` is not given, one
  block references `:template` (default `"chromatic-1-2-3-4"`), which the caller must have loaded.
  """
  def plan_input(attrs \\ %{}) do
    attrs = Map.new(attrs)
    n = System.unique_integer([:positive])
    {template, attrs} = Map.pop(attrs, :template, "chromatic-1-2-3-4")

    Map.merge(
      %{
        "key" => "plan-#{n}",
        "level" => "beginner",
        "topics" => ["technique"],
        "texts" => %{
          "pt" => %{"title" => "Plano #{n}", "description" => "Descrição #{n}"},
          "en" => %{"title" => "Plan #{n}", "description" => "Description #{n}"}
        },
        "blocks" => [
          %{
            "template" => template,
            "day" => 1,
            "position" => 1,
            "duration_minutes" => 10,
            "start_bpm" => 60,
            "target_bpm" => 80
          }
        ]
      },
      Map.new(attrs, fn {k, v} -> {to_string(k), v} end)
    )
  end

  @doc """
  Applies `plans` (and optional `templates`) through `TeamContent.apply/2` with a granted team
  identity (option `:identity`, default a fresh one). Returns the per-key results; raises on error.
  """
  def load_plans!(plans, opts \\ []) do
    templates = Keyword.get(opts, :templates, [])
    identity = Keyword.get_lazy(opts, :identity, &team_identity_fixture/0)

    body =
      %{"plans" => plans}
      |> then(&if templates == [], do: &1, else: Map.put(&1, "templates", templates))

    {:ok, results} = TeamContent.apply(identity, body)
    results
  end
end

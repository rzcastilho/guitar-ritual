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

  @doc """
  Loads a plan whose week shares one template between two blocks (days 1 and 3) and uses a second
  template once (day 1, position 5, to exercise position gaps). Option `:shared_name` and
  `:other_name` set the Portuguese names of the two templates (to build name clashes).
  Returns `%{key, title, shared_key, other_key, shared_name, other_name}`.
  """
  def shared_template_plan!(opts \\ []) do
    n = System.unique_integer([:positive])
    shared_name = Keyword.get(opts, :shared_name, "Compartilhado #{n}")
    other_name = Keyword.get(opts, :other_name, "Outro #{n}")
    shared_key = "shared-#{n}"
    other_key = "other-#{n}"

    templates = [
      template_attrs(%{
        key: shared_key,
        texts: %{
          "pt" => %{"name" => shared_name, "instructions" => "Instruções #{n}"},
          "en" => %{"name" => "Shared #{n}", "instructions" => "Instructions #{n}"}
        }
      }),
      template_attrs(%{
        key: other_key,
        texts: %{
          "pt" => %{"name" => other_name, "instructions" => "Instruções outro #{n}"},
          "en" => %{"name" => "Other #{n}", "instructions" => "Other instructions #{n}"}
        }
      })
    ]

    block = fn template, day, position ->
      %{
        "template" => template,
        "day" => day,
        "position" => position,
        "duration_minutes" => 10,
        "start_bpm" => 60,
        "target_bpm" => 80
      }
    end

    input =
      plan_input(%{
        blocks: [
          block.(shared_key, 1, 1),
          block.(other_key, 1, 5),
          block.(shared_key, 3, 1)
        ]
      })

    load_plans!([input], templates: templates)

    %{
      key: input["key"],
      title: input["texts"]["pt"]["title"],
      shared_key: shared_key,
      other_key: other_key,
      shared_name: shared_name,
      other_name: other_name
    }
  end
end

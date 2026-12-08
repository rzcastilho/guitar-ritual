defmodule GuitarRitual.TemplatesFixtures do
  @moduledoc "Test helpers for loading team templates and creating team identities."

  alias GuitarRitual.Repo
  alias GuitarRitual.Templates
  alias GuitarRitual.Templates.TeamIdentity

  @doc "A persisted team identity valid for 180 days (no token; use `Templates.grant_identity/2` for one)."
  def team_identity_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs)

    token =
      Map.get(
        attrs,
        :token,
        "grt_" <> Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
      )

    %TeamIdentity{
      label: Map.get(attrs, :label, "Team member #{System.unique_integer([:positive])}"),
      token_hash: :crypto.hash(:sha256, token),
      expires_at: Map.get(attrs, :expires_at, DateTime.add(DateTime.utc_now(), 180, :day)),
      revoked_at: Map.get(attrs, :revoked_at)
    }
    |> Repo.insert!()
  end

  @doc """
  A template item in the `PUT /team/templates` format (string keys). Override any top-level
  field in `attrs`; `:texts` replaces the whole texts map.
  """
  def template_attrs(attrs \\ %{}) do
    n = System.unique_integer([:positive])

    Map.merge(
      %{
        "key" => "template-#{n}",
        "category" => "technique",
        "default_duration_minutes" => 10,
        "default_start_bpm" => 60,
        "default_target_bpm" => 100,
        "texts" => %{
          "pt" => %{"name" => "Modelo #{n}", "instructions" => "Instruções #{n}"},
          "en" => %{"name" => "Template #{n}", "instructions" => "Instructions #{n}"}
        }
      },
      Map.new(attrs, fn {k, v} -> {to_string(k), v} end)
    )
  end

  @doc """
  Loads one template through `Templates.apply_batch/2` and returns the stored exercise.
  Options: `:identity` (default: a fresh one) plus any `template_attrs/1` override.
  """
  def template_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs)
    {identity, attrs} = Map.pop_lazy(attrs, :identity, &team_identity_fixture/0)
    item = template_attrs(attrs)

    {:ok, _results} = Templates.apply_batch(identity, %{"templates" => [item]})
    Repo.get_by!(GuitarRitual.Exercises.Exercise, team_key: item["key"])
  end

  @doc "A template loaded with English text only, so it is hidden from every user path."
  def hidden_template_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs)
    n = System.unique_integer([:positive])

    texts =
      Map.get(attrs, :texts, %{"en" => %{"name" => "Hidden #{n}", "instructions" => ""}})

    template_fixture(Map.put(attrs, :texts, texts))
  end
end

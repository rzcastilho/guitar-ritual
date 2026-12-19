defmodule Fretmonk.TemplateMaterialFixtures do
  @moduledoc """
  Test helpers for template material in the `PUT /team/templates` format (string keys):
  clips, audio items, tablature, a fretboard diagram and a full template item (033).
  """

  import Fretmonk.ExercisesFixtures, only: [default_region: 0, fretboard_config: 1]
  import Fretmonk.TemplatesFixtures, only: [template_attrs: 1]

  @doc "A valid clip item; `overrides` replace fields."
  def clip_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        "url" => "https://youtu.be/dQw4w9WgXcQ",
        "start_seconds" => 30,
        "end_seconds" => 95,
        "name" => "Shape E",
        "loop" => true
      },
      stringify(overrides)
    )
  end

  @doc "A valid audio item; `overrides` replace fields."
  def audio_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        "url" => "https://example.com/backing-a-major-90.mp3",
        "start_seconds" => 0,
        "end_seconds" => 120,
        "name" => "Backing in A",
        "kind" => "backing",
        "loop" => false
      },
      stringify(overrides)
    )
  end

  @doc "A valid tablature object in the API form (notes are `[string, position, fret, technique]`)."
  def tablature_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        "signature" => "4/4",
        "measures" => 1,
        "notes" => [[6, 1, 5, nil], [6, 3, 7, "h"], [5, 5, 4, nil], [5, 7, "x", nil]]
      },
      stringify(overrides)
    )
  end

  @doc """
  A valid `tablatures` list in the API form: each element is `tablature_attrs/1` with a `label`
  and a `tempo_hint` (`nil`), so two or more elements need distinct labels. `overrides` is one
  map of overrides per element; the default is two tablatures, "Ascending" and "Descending".
  """
  def tablatures_attrs(overrides \\ [%{"label" => "Ascending"}, %{"label" => "Descending"}]) do
    for element <- overrides do
      Map.merge(%{"label" => nil, "tempo_hint" => nil}, tablature_attrs(element))
    end
  end

  @doc """
  A fretboard diagram as the fretboard editor produces it (every key present, with a region);
  `overrides` replace keys.
  """
  def fretboard_attrs(overrides \\ %{}) do
    fretboard_config(Map.merge(%{"region" => default_region()}, stringify(overrides)))
  end

  @doc """
  A template item carrying all five material fields (`tuning`, `clips`, `audio_items`,
  `tablature`, `fretboard`). `attrs` override any top-level field.
  """
  def template_with_material_attrs(attrs \\ %{}) do
    template_attrs(
      Map.merge(
        %{
          "tuning" => "drop_d",
          "clips" => [clip_attrs(), clip_attrs(%{"start_seconds" => 100, "end_seconds" => 160})],
          "audio_items" => [audio_attrs(), audio_attrs(%{"kind" => "reference"})],
          "tablature" => tablature_attrs(),
          "fretboard" => fretboard_attrs()
        },
        stringify(attrs)
      )
    )
  end

  @doc """
  The SC-006 batch: `count` (default 200) templates, each with 2 clips, 2 audio items with
  links of about 100 characters, a 4-measure tablature of 64 notes and a diagram.
  """
  def sc006_batch(count \\ 200) do
    for i <- 1..count do
      template_with_material_attrs(%{
        "key" => "sc006-#{i}",
        "audio_items" => [
          audio_attrs(%{"url" => long_audio_url(i, 1)}),
          audio_attrs(%{"url" => long_audio_url(i, 2), "kind" => "reference"})
        ],
        "tablature" => %{
          "signature" => "4/4",
          "measures" => 4,
          "notes" => sc006_notes()
        }
      })
    end
  end

  # 64 notes, one per position of 4 measures of 4/4 (16 positions each), strings cycling 1-6.
  defp sc006_notes do
    for position <- 1..64, do: [1 + rem(position, 6), position, rem(position, 12), nil]
  end

  defp long_audio_url(i, n) do
    base = "https://audio.example.com/templates/#{i}/backing-#{n}-"
    base <> String.duplicate("a", 100 - String.length(base)) <> ".mp3"
  end

  defp stringify(map), do: Map.new(map, fn {k, v} -> {to_string(k), v} end)
end

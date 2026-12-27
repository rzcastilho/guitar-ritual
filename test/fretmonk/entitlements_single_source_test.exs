defmodule Fretmonk.EntitlementsSingleSourceTest do
  # R-11: a limit moved into `Fretmonk.Entitlements` must not come back as a literal elsewhere.
  use ExUnit.Case, async: true

  @self Path.expand(__ENV__.file)
  @source_of_truth Path.expand("lib/fretmonk/entitlements.ex")

  # Module-attribute definitions (`@max_clips 20`), not the `@max_clips` assign read in a template.
  @removed [
    ~r/^\s*@max_plans\s/m,
    ~r/^\s*@max_active_plans\s/m,
    ~r/^\s*@max_clips\s/m,
    ~r/^\s*@max_audio\s/m,
    ~r/^\s*@max_variations\s/m,
    ~r/\bMAX_TABLATURES\b/,
    ~r/validate_length\(:clips, max: 2/,
    ~r/validate_length\(:audio_items, max: 2/,
    ~r/^\s*@publish_rate_max\b/m
  ]

  defp files(glob) do
    glob
    |> Path.wildcard()
    |> Enum.map(&Path.expand/1)
    |> Enum.reject(&(&1 in [@self, @source_of_truth]))
  end

  defp hits(files, needle) do
    for file <- files, File.read!(file) =~ needle, do: Path.relative_to_cwd(file)
  end

  test "no removed limit identifier reappears in lib or the device code" do
    files = files("lib/**/*.ex") ++ files("assets/js/**/*.ts")

    for needle <- @removed do
      assert hits(files, needle) == [],
             "#{inspect(needle)} is back in #{inspect(hits(files, needle))}"
    end
  end

  test "material_input.ex holds no @max_entries" do
    assert hits(files("lib/fretmonk/templates/material_input.ex"), ~r/@max_entries/) == []
  end

  test "the day's block maximum is not defined twice" do
    assert hits(files("lib/**/*.ex"), ~r/@max_blocks_per_day/) == []
  end

  test "the guard reads the files it checks" do
    assert files("lib/**/*.ex") != []
    assert files("assets/js/**/*.ts") != []
  end
end

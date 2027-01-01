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

  # Feature 068: the free-tier limits (30 exercises, 3 plans, 4 weeks, 1 kept take) are read from
  # `Entitlements` by the modules that enforce them, the notice component and the device code.
  # FR-004, SC-010.
  @free_tier_literals [
    ~r/@(max|free)_(exercises|plans|active_plans|kept_takes|history_weeks|takes)\b/,
    ~r/@(history|kept)_(weeks|takes)\s+\d/,
    ~r/\b(MAX_KEPT_TAKES|MAX_TAKES|KEPT_TAKES|HISTORY_WEEKS|FREE_[A-Z_]*)\b/,
    ~r/\bmaxKeptTakes\s*(:\s*number\s*)?=\s*\d/,
    ~r/\b(keptTakes|maxTakes|historyWeeks)\s*(:\s*number\s*)?=\s*\d/,
    ~r/\bkept\.length\s*(>=|>|===|==)\s*\d/,
    ~r/\b(count|stored|length)\s*(>=|>|<=|<|==)\s*(30|3|4)\b/,
    ~r/\b7\s*\*\s*\(?\s*(30|3|4)\b/,
    ~r/\bweeks?:\s*(30|3|4)\b/
  ]

  @free_tier_modules [
    "lib/fretmonk_web/components/limit_components.ex",
    "lib/fretmonk/exercises.ex",
    "lib/fretmonk/exercises/*.ex",
    "lib/fretmonk/templates.ex",
    "lib/fretmonk/plans.ex",
    "lib/fretmonk/plans/*.ex",
    "lib/fretmonk/progress.ex",
    "lib/fretmonk/progress/*.ex",
    "lib/fretmonk_web/live/**/*.ex",
    "lib/fretmonk_web/controllers/practice*.ex"
  ]

  test "no free-tier limit value is a literal in the modules that enforce or show it" do
    files = Enum.flat_map(@free_tier_modules, &files/1)
    assert files != []

    for needle <- @free_tier_literals do
      assert hits(files, needle) == [],
             "#{inspect(needle)} found in #{inspect(hits(files, needle))}"
    end
  end

  test "the limit notice component holds no number of its own" do
    [component] = files("lib/fretmonk_web/components/limit_components.ex")
    source = File.read!(component)
    code = Regex.replace(~r/^\s*#.*$/m, source, "")
    code = Regex.replace(~r/@(module)?doc\s+"""(.|\n)*?"""/, code, "")

    refute code =~ ~r/(?<![\w.])(30|3|4)(?![\w.])/,
           "limit_components.ex must take every limit from its `limit` attribute"
  end

  test "the device practice code holds no kept-take, history or exercise limit value" do
    files = files("assets/js/practice/**/*.ts")
    assert files != []

    for needle <- @free_tier_literals do
      assert hits(files, needle) == [],
             "#{inspect(needle)} found in #{inspect(hits(files, needle))}"
    end
  end

  # Feature 069 (FR-001, SC-010): which tier has which capability is written in
  # `Fretmonk.Entitlements` only. A line that names a tier and a capability together, or a
  # capability set of its own, is a second table.
  @capability_names ~w(clip_speed audio_speed add_backing_audio speed_trainer note_reader
                       edit_fretboard_regions edit_caged edit_drawings)
  @pro_tool_files ["lib/fretmonk_web/components/limit_components.ex", "assets/js/pro_tools.ts"]

  defp pro_tool_files do
    (@pro_tool_files ++ Path.wildcard("lib/fretmonk/exercises/pro_material.ex"))
    |> Enum.map(&Path.expand/1)
    |> Enum.filter(&File.exists?/1)
  end

  test "the Pro tool modules hold no capability-by-tier table" do
    files = pro_tool_files()
    assert Enum.any?(files, &String.ends_with?(&1, "pro_tools.ts"))

    capability = Enum.join(@capability_names, "|")
    tier_then_capability = ~r/\b(free|pro)\b["']?\s*(:|=>|->|=)[^\n]*\b(#{capability})\b/i
    capability_then_tier = ~r/\b(#{capability})\b["']?\s*(:|=>|->|=)\s*["':]?(free|pro)\b/i
    own_set = ~r/@(free|pro)_capabilities|\bcapabilities\s*:\s*(MapSet|\[|%)|tiers?\[/

    for file <- files, pattern <- [tier_then_capability, capability_then_tier, own_set] do
      refute File.read!(file) =~ pattern,
             "#{Path.relative_to_cwd(file)} holds a capability-by-tier table (#{inspect(pattern)})"
    end
  end

  test "no module but the entitlements holds a capability set per tier" do
    files = files("lib/**/*.ex") ++ files("assets/js/**/*.ts")

    assert hits(files, ~r/@(free|pro)_capabilities/) == []
  end

  test "the guard reads the files it checks" do
    assert files("lib/**/*.ex") != []
    assert files("assets/js/**/*.ts") != []
  end
end

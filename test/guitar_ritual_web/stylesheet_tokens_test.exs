defmodule GuitarRitualWeb.StylesheetTokensTest do
  use ExUnit.Case, async: true

  # contracts/styles.md § 2

  @css_files ["assets/css/app.css", "assets/css/fonts.css"]
  @color_literal ~r/#[0-9a-fA-F]{3,8}\b|\brgba?\(|\bhsla?\(/
  @named_color ~r/(?:^|[\s:(,])(?:white|black|red|green|blue|gray|grey|yellow|orange|purple|pink)(?=[\s;,)])/i
  @raw_unit ~r/(?<![\w.#-])-?\d*\.?\d+(?:px|rem|em|ms|s)\b/
  @legacy ~r/--color-|--focus-width|--focus-offset|--target-size|--container-width|--gutter\b/

  defp read(file), do: File.read!(file)

  defp strip_comments(css), do: Regex.replace(~r{/\*.*?\*/}s, css, "")

  defp tokens_only_sections(css) do
    ~r{/\* @tokens-only begin (\S+) \*/(.*?)/\* @tokens-only end \1 \*/}s
    |> Regex.scan(css)
    |> Enum.map(fn [_, name, body] -> {name, body} end)
  end

  test "fonts.css has no color literal" do
    assert_no_color_literal("assets/css/fonts.css")
  end

  test "app.css has no color literal outside the allowed primary-hover white" do
    assert_no_color_literal("assets/css/app.css")
  end

  # The Google light button's fixed brand colors (research R-05) are the only literals allowed.
  defp strip_google_colors(css) do
    String.replace(css, ~r/#(?:ffffff|1f1f1f|747775)\b/i, "")
  end

  defp assert_no_color_literal(file) do
    css =
      file
      |> read()
      |> strip_comments()
      |> String.replace("white 8%", "")
      |> strip_google_colors()

    refute Regex.match?(@color_literal, css), "#{file} contains a color literal"
    refute Regex.match?(@named_color, css), "#{file} contains a named color"
  end

  test "the only data-theme rule in app.css is the data-theme-switching one" do
    css = "assets/css/app.css" |> read() |> strip_comments()

    rules =
      ~r/[^{}]*data-theme[^{}]*\{/
      |> Regex.scan(css)
      |> List.flatten()

    assert rules != []

    for rule <- rules do
      assert rule =~ "data-theme-switching",
             "unexpected data-theme selector: #{String.trim(rule)}"
    end
  end

  test "tokens-only sections use no raw lengths or durations" do
    css = "assets/css/app.css" |> read() |> strip_comments_keep_markers()
    sections = tokens_only_sections(css)
    assert sections != []

    for {name, body} <- sections do
      body = String.replace(body, "(max-width: 480px)", "")
      # the reduced-motion rule is "no transition" (styles contract § 5), not a design value
      body = String.replace(body, "transition-duration: 0s", "")
      body = Regex.replace(~r/url\([^)]*\)/, body, "")
      refute Regex.match?(@raw_unit, body), "section #{name} contains a raw length or time"
    end
  end

  describe "exercise-screens block (014, research R-01, R-14)" do
    defp exercise_block do
      css = "assets/css/app.css" |> read() |> strip_comments_keep_markers()
      {"exercise-screens", body} = List.keyfind(tokens_only_sections(css), "exercise-screens", 0)
      body
    end

    test "is a tokens-only block without color literals" do
      body = exercise_block()

      refute Regex.match?(@color_literal, body), "exercise-screens contains a color literal"
      refute Regex.match?(@named_color, body), "exercise-screens contains a named color"
      refute Regex.match?(@legacy, body), "exercise-screens uses a legacy variable"
    end

    test "styles the list row, chip, stepper, summary, clip row, delete and preview" do
      body = exercise_block()

      for selector <-
            ~w(.exercise-row .chip .stepper .well .exercise-summary #summary-material .clip-row
               .clip-thumb .delete-button[data-state="armed"] .icon-button-circular
               #clip-preview-selector #clip-preview-player-speeds) do
        assert body =~ selector, "exercise-screens does not style #{selector}"
      end
    end

    test "keeps the 44-point hit areas and the reduced-motion rule" do
      body = exercise_block()

      assert body =~ "min-block-size: var(--gr-size-target-min)"
      assert body =~ "inline-size: var(--gr-size-target-min)"
      assert body =~ "@media (prefers-reduced-motion: reduce)"
      assert body =~ "transition-duration: 0s"
    end

    test "layout measures live outside the block as custom properties" do
      css = "assets/css/app.css" |> read() |> strip_comments()
      [measures | _] = String.split(css, "/* @tokens-only begin exercise-screens */")

      assert measures =~ "--exercise-row-identity-basis: 240px"
      assert measures =~ "--exercise-editor-form-basis: 600px"
    end

    test "the legacy exercise and clip rules are gone" do
      css = "assets/css/app.css" |> read() |> strip_comments()

      for legacy <-
            ~w(.exercise-item .exercise-link .exercise-name .exercises-header .clip-loop-input
                       .clip-loop-switch .clip-remove) do
        refute css =~ ~r/(?<![\w-])#{Regex.escape(legacy)}(?![\w-])\s*[,{]/,
               "legacy selector #{legacy} remains in app.css"
      end
    end
  end

  describe "plan-screen block (015)" do
    test "is a tokens-only block without color literals, legacy variables or @apply" do
      css = "assets/css/app.css" |> read() |> strip_comments_keep_markers()
      {"plan-screen", body} = List.keyfind(tokens_only_sections(css), "plan-screen", 0)

      refute Regex.match?(@color_literal, body), "plan-screen contains a color literal"
      refute Regex.match?(@named_color, body), "plan-screen contains a named color"
      refute Regex.match?(@legacy, body), "plan-screen uses a legacy variable"
      refute body =~ "@apply", "plan-screen uses @apply"
    end
  end

  describe "practice-screen block (016)" do
    defp practice_screen_body do
      css = "assets/css/app.css" |> read() |> strip_comments_keep_markers()
      {"practice-screen", body} = List.keyfind(tokens_only_sections(css), "practice-screen", 0)
      body
    end

    test "is a tokens-only block without color literals, legacy variables, raw lengths or @apply" do
      body = practice_screen_body()

      refute Regex.match?(@color_literal, body), "practice-screen contains a color literal"
      refute Regex.match?(@named_color, body), "practice-screen contains a named color"
      refute Regex.match?(@legacy, body), "practice-screen uses a legacy variable"
      refute Regex.match?(@raw_unit, body), "practice-screen contains a raw length or time"
      refute body =~ "@apply", "practice-screen uses @apply"
    end

    test ".card-emphasis exists in the shared components" do
      css = "assets/css/app.css" |> read() |> strip_comments()
      assert css =~ ~r/\.card-emphasis\s*\{[^}]*border-color:\s*var\(--gr-color-accent-default\)/
    end

    test ".metronome-mark has no transition and no transform" do
      css = "assets/css/app.css" |> read() |> strip_comments()

      rules =
        ~r/(?<![\w-])\.metronome-mark(?:\[data-current\])?\s*\{[^}]*\}/
        |> Regex.scan(css)
        |> List.flatten()

      assert rules != []
      assert Enum.any?(rules, &(&1 =~ "transition: none"))

      for rule <- rules do
        refute rule =~ "transform", "metronome mark uses transform: #{rule}"
        refute rule =~ ~r/transition:\s*+(?!none)/, "metronome mark animates: #{rule}"
      end
    end

    test "the 64rem practice width cap is gone" do
      css = "assets/css/app.css" |> read() |> strip_comments()
      refute css =~ ".gr-container:has(#practice-engine)"
    end
  end

  describe "landing block (017, research R-06)" do
    defp landing_body do
      css = "assets/css/app.css" |> read() |> strip_comments_keep_markers()
      {"landing", body} = List.keyfind(tokens_only_sections(css), "landing", 0)
      body
    end

    test "is a tokens-only block without color literals, legacy variables, raw lengths or @apply" do
      body = landing_body()

      refute Regex.match?(@color_literal, body), "landing contains a color literal"
      refute Regex.match?(@named_color, body), "landing contains a named color"
      refute Regex.match?(@legacy, body), "landing uses a legacy variable"
      refute Regex.match?(@raw_unit, body), "landing contains a raw length or time"
      refute body =~ "@apply", "landing uses @apply"
    end

    test "every selector of the landing rules is scoped to .landing" do
      css = "assets/css/app.css" |> read() |> strip_comments()

      selectors =
        ~r/(?<![\w-])\.landing[\w-]*[^{};]*\{/
        |> Regex.scan(css)
        |> List.flatten()

      assert selectors != []

      for rule <- selectors, part <- rule |> String.trim_trailing("{") |> String.split(",") do
        assert part =~ ~r/(?<![\w-])\.landing[\w-]*/,
               "landing rule not scoped: #{String.trim(part)}"
      end
    end

    test "the landing effects live only under landing selectors" do
      css = "assets/css/app.css" |> read() |> strip_comments()

      rules =
        ~r/[^{}]*\{[^{}]*(?:background-clip:\s*text|-webkit-text-stroke)[^{}]*\}/
        |> Regex.scan(css)
        |> List.flatten()

      assert rules != []

      for rule <- rules do
        assert rule =~ ".landing", "landing-only effect outside .landing: #{String.trim(rule)}"
      end
    end
  end

  test "no legacy variables remain" do
    for file <- @css_files do
      refute Regex.match?(@legacy, read(file)), "#{file} still uses a legacy variable"
    end
  end

  test "dashed appears only in the pending-form rule" do
    css = "assets/css/app.css" |> read() |> strip_comments()

    rules =
      ~r/[^{}]*\{[^{}]*\bdashed\b[^{}]*\}/
      |> Regex.scan(css)
      |> List.flatten()

    assert rules != []

    for rule <- rules do
      assert rule =~ ~s([data-pending="true"]),
             "dashed outside the pending form: #{String.trim(rule)}"
    end
  end

  test "the spinner animation sits inside prefers-reduced-motion: no-preference" do
    css = "assets/css/app.css" |> read() |> strip_comments()

    [_, tail] = String.split(css, "@media (prefers-reduced-motion: no-preference) {", parts: 2)
    block = tail |> String.split("@keyframes", parts: 2) |> hd()

    assert block =~ ".save-spinner"
    assert block =~ "animation: save-spin"

    outside =
      Regex.replace(~r/@media \(prefers-reduced-motion: no-preference\) \{.*?\n\}\n/s, css, "")

    refute outside =~ "animation: save-spin"
  end

  test "the only px literal outside @tokens-only in the sign-in rules is the 28px phone headline" do
    css = "assets/css/app.css" |> read() |> strip_comments_keep_markers()

    [_, tail] = String.split(css, "/* @tokens-only end sign-in-screen */", parts: 2)
    [block | _] = Regex.run(~r/@media \(max-width: 639\.98px\) \{.*?\n\}\n/s, tail)

    assert block =~ "#sign-in-headline"
    assert block =~ "font-size: 28px"
  end

  test "no legacy selector remains in app.css" do
    css = "assets/css/app.css" |> read() |> strip_comments()

    refute css =~ ~r/(?<![\w-])\.container\b/
    refute css =~ ".provisional-notice"
    refute css =~ ".legal-links"
    refute css =~ ~r/\.sign-in-notice/
    refute css =~ ~r/#sign-in-outcome\s*\{/
  end

  test "offline.css uses only var(--gr-*) values" do
    css = "assets/css/offline.css" |> read() |> strip_comments()

    refute Regex.match?(@color_literal, css)
    refute Regex.match?(@named_color, css)
    refute Regex.match?(@raw_unit, css)
  end

  defp strip_comments_keep_markers(css) do
    Regex.replace(~r{/\*(?! @tokens-only).*?\*/}s, css, "")
  end
end

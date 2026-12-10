defmodule GuitarRitualWeb.DesignTokensTest do
  use GuitarRitualWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  test "assets/css/tokens.css equals docs/system-design/tokens.css" do
    assert File.read!("assets/css/tokens.css") == File.read!("docs/system-design/tokens.css")
  end

  test "tokens.css defines the Google provider button height" do
    for path <- ["assets/css/tokens.css", "docs/system-design/tokens.css"] do
      assert File.read!(path) =~ ~r/--gr-size-button-provider:\s*52px;/
    end
  end

  test ".gr-media token values equal the dark :root values of tokens.css" do
    css = File.read!("assets/css/media-scope.css")
    [_, block] = Regex.run(~r/\.gr-media\s*\{(.*?)\}/s, css)
    scoped = token_pairs(block)
    assert scoped != []

    dark = first_values()

    for [_, name, value] <- scoped do
      assert Map.fetch!(dark, name) == String.trim(value), "#{name} differs from dark tokens.css"
    end
  end

  test "the signed-out root has no data-theme", %{conn: conn} do
    html = html_response(get(conn, ~p"/"), 200)
    doc = LazyHTML.from_document(html)
    assert LazyHTML.query(doc, "html") |> Enum.any?()
    assert LazyHTML.query(doc, "html[data-theme]") |> Enum.empty?()
  end

  test "the offline page has no data-theme", %{conn: conn} do
    html = html_response(get(conn, ~p"/offline"), 200)
    assert LazyHTML.query(LazyHTML.from_document(html), "html[data-theme]") |> Enum.empty?()
  end

  for template <- ["404", "500"] do
    test "#{template}.html has no data-theme" do
      html = render_to_string(GuitarRitualWeb.ErrorHTML, unquote(template), "html", [])
      doc = LazyHTML.from_document(html)
      assert LazyHTML.query(doc, "html") |> Enum.any?()
      assert LazyHTML.query(doc, "html[data-theme]") |> Enum.empty?()
    end
  end

  test "the offline page's light values sit in a prefers-color-scheme: light media query", %{
    conn: conn
  } do
    first = first_values()
    light = light_values()
    html = html_response(get(conn, ~p"/offline"), 200)
    [_, style] = Regex.run(~r/<style>(.*?)<\/style>/s, html)

    [_, block] =
      Regex.run(
        ~r/@media \(prefers-color-scheme: light\)\s*\{\s*:root(?::not\(\[data-theme\]\))?\s*\{(.*?)\}/s,
        style
      )

    inline = Regex.scan(~r/(--gr-[\w-]+):\s*([^;]+);/, block)
    assert inline != []

    for [_, name, value] <- inline do
      assert Map.fetch!(light, name) == String.trim(value),
             "#{name} differs from tokens.css light"

      assert Map.has_key?(first, name)
    end
  end

  defp token_pairs(css) do
    Regex.scan(~r/(--gr-[\w-]+):\s*([^;]+?)\s*(?:\/\*.*?\*\/)?;/, css)
  end

  defp first_values do
    "assets/css/tokens.css"
    |> File.read!()
    |> token_pairs()
    |> Enum.reduce(%{}, fn [_, k, v], acc -> Map.put_new(acc, k, v) end)
  end

  # The values of `:root[data-theme="light"]`.
  defp light_values do
    css = File.read!("assets/css/tokens.css")
    [_, block] = Regex.run(~r/:root\[data-theme="light"\]\s*\{(.*?)\n\}/s, css)
    block |> token_pairs() |> Map.new(fn [_, k, v] -> {k, v} end)
  end

  test "the offline page's inline --gr-* values equal tokens.css", %{conn: conn} do
    tokens =
      Regex.scan(
        ~r/(--gr-[\w-]+):\s*([^;]+?)\s*(?:\/\*.*?\*\/)?;/,
        File.read!("assets/css/tokens.css")
      )

    # The first declaration of each name in tokens.css is the dark (default) value.
    first = Enum.reduce(tokens, %{}, fn [_, k, v], acc -> Map.put_new(acc, k, v) end)

    html = html_response(get(conn, ~p"/offline"), 200)
    [_, style] = Regex.run(~r/<style>(.*?)<\/style>/s, html)
    [_, root] = Regex.run(~r/:root\s*\{(.*?)\}/s, style)
    inline = Regex.scan(~r/(--gr-[\w-]+):\s*([^;]+);/, root)
    assert inline != []

    for [_, name, value] <- inline do
      assert Map.fetch!(first, name) == String.trim(value), "#{name} differs from tokens.css"
    end
  end

  describe "landing tokens" do
    @landing_bgs ["--gr-color-bg-band", "--gr-color-bg-surface-tint"]
    @texts [
      "--gr-color-text-primary",
      "--gr-color-text-secondary",
      "--gr-color-text-tertiary"
    ]

    for theme <- [:dark, :light], bg <- @landing_bgs, text <- @texts do
      test "#{text} reaches 4.5:1 on #{bg} (#{theme})" do
        values = if unquote(theme) == :dark, do: first_values(), else: light_values()

        ratio = contrast(Map.fetch!(values, unquote(text)), Map.fetch!(values, unquote(bg)))
        assert ratio >= 4.5, "#{unquote(text)} on #{unquote(bg)} is #{Float.round(ratio, 2)}:1"
      end
    end

    test "the light-media theme block carries the same landing values as the forced light one" do
      css = File.read!("assets/css/tokens.css")
      [_, media] = Regex.run(~r/@media \(prefers-color-scheme: light\)\s*\{(.*?)\n\}/s, css)
      media_values = media |> token_pairs() |> Map.new(fn [_, k, v] -> {k, v} end)

      for name <- @landing_bgs do
        assert Map.fetch!(media_values, name) == Map.fetch!(light_values(), name)
      end
    end

    test "tokens.json and tokens.light.json agree with tokens.css" do
      for {file, values} <- [
            {"docs/system-design/tokens.json", first_values()},
            {"docs/system-design/tokens.light.json", light_values()}
          ],
          {key, name} <- [
            {"band", "--gr-color-bg-band"},
            {"surface-tint", "--gr-color-bg-surface-tint"}
          ] do
        json = file |> File.read!() |> Jason.decode!()
        assert get_in(json, ["color", "bg", key, "$value"]) == Map.fetch!(values, name)
      end
    end

    test "docs and asset copies of tokens.css are identical" do
      assert File.read!("assets/css/tokens.css") == File.read!("docs/system-design/tokens.css")
    end
  end

  describe "selection and field-label tokens" do
    @pairs [
      {"--gr-color-text-on-selected", "--gr-color-bg-selected"},
      {"--gr-color-text-on-selected", "--gr-color-bg-selected-on-raised"},
      {"--gr-color-text-tertiary", "--gr-color-bg-page"},
      {"--gr-color-text-tertiary", "--gr-color-bg-surface"},
      {"--gr-color-text-tertiary", "--gr-color-bg-raised"}
    ]

    for theme <- [:dark, :light], {text, bg} <- @pairs do
      test "#{text} reaches 4.5:1 on #{bg} (#{theme})" do
        values = if unquote(theme) == :dark, do: first_values(), else: light_values()

        ratio = contrast(Map.fetch!(values, unquote(text)), Map.fetch!(values, unquote(bg)))
        assert ratio >= 4.5, "#{unquote(text)} on #{unquote(bg)} is #{Float.round(ratio, 2)}:1"
      end
    end
  end

  defp contrast(a, b) do
    {la, lb} = {luminance(a), luminance(b)}
    (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
  end

  defp luminance("#" <> hex) do
    [r, g, b] =
      for <<c::binary-size(2) <- hex>> do
        v = String.to_integer(c, 16) / 255
        if v <= 0.03928, do: v / 12.92, else: :math.pow((v + 0.055) / 1.055, 2.4)
      end

    0.2126 * r + 0.7152 * g + 0.0722 * b
  end
end

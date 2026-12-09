defmodule GuitarRitualWeb.DesignTokensTest do
  use GuitarRitualWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  test "assets/css/tokens.css equals docs/system-design/tokens.css" do
    assert File.read!("assets/css/tokens.css") == File.read!("docs/system-design/tokens.css")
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
end

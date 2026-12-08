defmodule GuitarRitualWeb.DesignTokensTest do
  use GuitarRitualWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  test "assets/css/tokens.css equals docs/system-design/tokens.css" do
    assert File.read!("assets/css/tokens.css") == File.read!("docs/system-design/tokens.css")
  end

  test "the root layout sets data-theme=dark", %{conn: conn} do
    html = html_response(get(conn, ~p"/"), 200)
    assert LazyHTML.query(LazyHTML.from_document(html), "html[data-theme='dark']") |> Enum.any?()
  end

  test "the offline page sets data-theme=dark", %{conn: conn} do
    html = html_response(get(conn, ~p"/offline"), 200)
    assert LazyHTML.query(LazyHTML.from_document(html), "html[data-theme='dark']") |> Enum.any?()
  end

  for template <- ["404", "500"] do
    test "#{template}.html sets data-theme=dark" do
      html = render_to_string(GuitarRitualWeb.ErrorHTML, unquote(template), "html", [])

      assert LazyHTML.query(LazyHTML.from_document(html), "html[data-theme='dark']")
             |> Enum.any?()
    end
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

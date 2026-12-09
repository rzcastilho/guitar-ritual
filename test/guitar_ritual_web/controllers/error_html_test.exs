defmodule GuitarRitualWeb.ErrorHTMLTest do
  use GuitarRitualWeb.ConnCase, async: true

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template, only: [render_to_string: 4]

  for template <- ["404", "500"] do
    test "renders #{template}.html as a full accessible page" do
      html = render_to_string(GuitarRitualWeb.ErrorHTML, unquote(template), "html", [])
      document = LazyHTML.from_document(html)

      assert LazyHTML.attribute(LazyHTML.query(document, "html"), "lang") == ["pt-BR"]
      assert LazyHTML.query(document, "main h1") |> Enum.count() == 1
      assert LazyHTML.query(document, "title") |> Enum.count() == 1
      assert LazyHTML.query(document, "main article.prose-page h1") |> Enum.count() == 1
    end
  end

  describe "through the endpoint" do
    test "unknown path answers 404 with the catalog texts and a link to /", %{conn: conn} do
      conn = get(conn, "/no-such-page")
      document = conn |> html_response(404) |> LazyHTML.from_document()

      assert LazyHTML.text(LazyHTML.query(document, "main h1")) =~ "Página não encontrada"
      assert LazyHTML.text(LazyHTML.query(document, "main p")) =~ "Não encontramos"
      assert LazyHTML.attribute(LazyHTML.query(document, "#back-link"), "href") == ["/"]
    end

    test "a raising route answers 500 with a generic message and no error code", %{conn: conn} do
      ExUnit.CaptureLog.capture_log(fn ->
        {500, _headers, body} = assert_error_sent(500, fn -> get(conn, "/__test__/boom") end)
        document = LazyHTML.from_document(body)

        assert LazyHTML.text(LazyHTML.query(document, "main h1")) =~ "Algo deu errado"
        assert LazyHTML.attribute(LazyHTML.query(document, "#back-link"), "href") == ["/"]
        refute body =~ "500"
        refute body =~ "boom"
      end)
    end
  end
end

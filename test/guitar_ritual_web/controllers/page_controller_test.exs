defmodule GuitarRitualWeb.PageControllerTest do
  use GuitarRitualWeb.ConnCase, async: true

  defp document(conn), do: conn |> html_response(200) |> LazyHTML.from_document()

  defp titles do
    for path <- ["/", "/terms", "/privacy"] do
      doc = build_conn() |> get(path) |> document()
      doc |> LazyHTML.query("title") |> LazyHTML.text() |> String.trim()
    end
  end

  describe "GET /" do
    test "shows the introduction and legal links, with no sign-in controls", %{conn: conn} do
      conn = get(conn, ~p"/")
      doc = document(conn)

      assert LazyHTML.query(doc, "html[lang='pt-BR']") |> Enum.count() == 1
      assert LazyHTML.query(doc, "main#main h1") |> Enum.count() == 1
      assert has_selector?(doc, "#introduction")

      hrefs = doc |> LazyHTML.query("main a") |> LazyHTML.attribute("href")
      assert hrefs == ["/terms", "/privacy"]

      for selector <- ["button", "form", "input", "a[href='/plan']", "a[href^='/plan']"] do
        refute has_selector?(doc, selector), "unexpected #{selector}"
      end
    end
  end

  for path <- ["/terms", "/privacy"] do
    describe "GET #{path}" do
      test "has title, provisional notice and back link", %{conn: conn} do
        doc = conn |> get(unquote(path)) |> document()

        assert LazyHTML.query(doc, "html[lang='pt-BR']") |> Enum.count() == 1
        assert LazyHTML.query(doc, "main h1") |> Enum.count() == 1
        assert has_selector?(doc, ".provisional-notice")
        assert has_selector?(doc, "main a[href='/']")
      end
    end
  end

  test "each public page has a distinct <title>" do
    titles = titles()
    assert Enum.all?(titles, &(&1 != ""))
    assert titles == Enum.uniq(titles)
  end

  defp has_selector?(doc, selector), do: LazyHTML.query(doc, selector) |> Enum.count() > 0
end

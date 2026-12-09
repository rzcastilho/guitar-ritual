defmodule GuitarRitualWeb.OfflineTest do
  use GuitarRitualWeb.ConnCase, async: true

  describe "GET /offline" do
    test "serves a self-contained, non-indexable notice", %{conn: conn} do
      conn = get(conn, ~p"/offline")
      doc = conn |> html_response(200) |> LazyHTML.from_document()

      assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
      assert count(doc, "html[lang='pt-BR']") == 1
      assert count(doc, "h1") == 1
      assert count(doc, "main p") >= 1
      assert count(doc, "a[href='']") == 1

      refute count(doc, "script") > 0
      refute count(doc, "link[rel=stylesheet]") > 0
      refute count(doc, "[src]") > 0
      refute html_response(conn, 200) =~ ~r{(https?:)?//[a-z]}i
    end

    test "has a brand-only top bar and the compiled stylesheet as its only style", %{conn: conn} do
      html = conn |> get(~p"/offline") |> html_response(200)
      doc = LazyHTML.from_document(html)

      assert count(doc, "#top-bar #brand-lockup") == 1
      assert count(doc, "#top-bar a") == 0
      assert count(doc, "style") == 1

      style = doc |> LazyHTML.query("style") |> LazyHTML.text() |> String.trim()
      assert style == String.trim(GuitarRitualWeb.PageHTML.offline_css())
    end

    test "carries none of the old hand-copied values outside the stylesheet", %{conn: conn} do
      html = conn |> get(~p"/offline") |> html_response(200)
      outside = Regex.replace(~r{<style>.*?</style>}s, html, "")

      for old <- ["#14151c", "#ececf4", "#a5a8ff", "#f4f4f8", "#4f52c9", "Space Grotesk"] do
        refute outside =~ old
      end
    end

    test "has a title distinct from the public pages", %{conn: conn} do
      title = fn path ->
        build_conn()
        |> get(path)
        |> html_response(200)
        |> LazyHTML.from_document()
        |> LazyHTML.query("title")
        |> LazyHTML.text()
        |> String.trim()
      end

      offline = title.(~p"/offline")
      assert offline != ""
      refute offline in Enum.map(["/", "/terms", "/privacy"], title)
      _ = conn
    end
  end

  test "GET /sw.js is served revalidated, not cached", %{conn: conn} do
    conn = get(conn, "/sw.js")
    assert response(conn, 200) =~ "offline"
    assert get_resp_header(conn, "cache-control") == ["no-cache"]
  end

  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()
end

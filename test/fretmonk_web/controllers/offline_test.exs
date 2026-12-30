defmodule FretmonkWeb.OfflineTest do
  use FretmonkWeb.ConnCase, async: true

  describe "GET /offline" do
    test "serves the account-free app shell, non-indexable", %{conn: conn} do
      conn = get(conn, ~p"/offline")
      doc = conn |> html_response(200) |> LazyHTML.from_document()

      assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
      assert count(doc, "html[lang='pt-BR']") == 1
      assert count(doc, "body[data-offline-shell]") == 1
      assert count(doc, "#offline-notice h1") == 1
      assert count(doc, "#offline-notice p") >= 1
      assert count(doc, "#offline-notice a#try-again[href='']") == 1
      assert count(doc, "#practice-offline-root") == 1
      assert count(doc, "#practice-offline[hidden]") == 1

      # The shell links the digested bundles the worker keeps, and nothing from another origin.
      assert count(doc, "link[rel=stylesheet][href^='/assets/css/app.css']") == 1
      assert count(doc, "script[src^='/assets/js/app.js']") == 1
      refute html_response(conn, 200) =~ ~r{(https?:)?//[a-z]}i
    end

    test "lists the font files to keep with the shell, and no account data", %{conn: conn} do
      html = conn |> get(~p"/offline") |> html_response(200)
      doc = LazyHTML.from_document(html)

      [attr] = doc |> LazyHTML.query("body") |> LazyHTML.attribute("data-precache")
      files = Jason.decode!(attr)

      assert files != []
      assert Enum.all?(files, &String.starts_with?(&1, "/fonts/"))
      assert Enum.all?(files, &String.contains?(&1, ".woff2"))
      assert count(doc, "[data-user-id]") == 0
      assert count(doc, "meta[name=csrf-token]") == 0
    end

    test "has a brand-only top bar and the compiled stylesheet as its only style", %{conn: conn} do
      html = conn |> get(~p"/offline") |> html_response(200)
      doc = LazyHTML.from_document(html)

      assert count(doc, "#top-bar #brand-lockup") == 1
      assert count(doc, "#top-bar a") == 0
      assert count(doc, "style") == 1

      style = doc |> LazyHTML.query("style") |> LazyHTML.text() |> String.trim()
      assert style == String.trim(FretmonkWeb.PageHTML.offline_css())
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

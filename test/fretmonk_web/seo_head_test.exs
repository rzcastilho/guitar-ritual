defmodule FretmonkWeb.SeoHeadTest do
  @moduledoc """
  Head tags of the six public pages and their absence everywhere else
  (specs/055-make-fretmonk-app-indexable-by/contracts/head-tags.md; FR-004–FR-007, FR-012).
  """
  use FretmonkWeb.ConnCase, async: true

  @origin FretmonkWeb.Endpoint.url()

  # {address, canonical, english_url, portuguese_url, html lang, og:locale}
  @pages [
    {"/", "/", "/", "/pt-BR", "en-US", "en_US"},
    {"/terms", "/terms", "/terms", "/pt-BR/terms", "en-US", "en_US"},
    {"/privacy", "/privacy", "/privacy", "/pt-BR/privacy", "en-US", "en_US"},
    {"/pt-BR", "/pt-BR", "/", "/pt-BR", "pt-BR", "pt_BR"},
    {"/pt-BR/terms", "/pt-BR/terms", "/terms", "/pt-BR/terms", "pt-BR", "pt_BR"},
    {"/pt-BR/privacy", "/pt-BR/privacy", "/privacy", "/pt-BR/privacy", "pt-BR", "pt_BR"}
  ]

  defp document(conn), do: conn |> html_response(200) |> LazyHTML.from_document()

  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()

  defp attr(doc, selector, name) do
    case doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name) do
      [value] -> value
      other -> flunk("expected one #{selector}, got #{inspect(other)}")
    end
  end

  # The browser collapses the whitespace the template leaves inside <title>.
  defp title(doc) do
    doc |> LazyHTML.query("title") |> LazyHTML.text() |> String.split() |> Enum.join(" ")
  end

  # ConnCase asks for Portuguese by default; the English addresses are checked in English.
  defp english(conn), do: put_req_header(conn, "accept-language", "en")

  defp alternates(doc) do
    doc
    |> LazyHTML.query("link[rel=alternate][hreflang]")
    |> Enum.map(fn node ->
      [hreflang] = LazyHTML.attribute(node, "hreflang")
      [href] = LazyHTML.attribute(node, "href")
      {hreflang, href}
    end)
  end

  describe "the six public pages" do
    for {path, canonical, english, portuguese, lang, og_locale} <- @pages do
      test "#{path} carries the full head", %{conn: conn} do
        doc = conn |> english() |> get(unquote(path)) |> document()
        canonical = @origin <> unquote(canonical)
        description = attr(doc, "meta[name=description]", "content")

        assert doc |> LazyHTML.query("html") |> LazyHTML.attribute("lang") == [unquote(lang)]
        assert count(doc, "link[rel=canonical]") == 1
        assert attr(doc, "link[rel=canonical]", "href") == canonical

        assert alternates(doc) == [
                 {"en", @origin <> unquote(english)},
                 {"pt-BR", @origin <> unquote(portuguese)},
                 {"x-default", @origin <> unquote(english)}
               ]

        for selector <- [
              "meta[name=description]",
              "meta[property='og:type']",
              "meta[property='og:site_name']",
              "meta[property='og:title']",
              "meta[property='og:description']",
              "meta[property='og:url']",
              "meta[property='og:image']",
              "meta[property='og:image:width']",
              "meta[property='og:image:height']",
              "meta[property='og:image:alt']",
              "meta[property='og:locale']",
              "meta[property='og:locale:alternate']",
              "meta[name='twitter:card']",
              "meta[name='twitter:title']",
              "meta[name='twitter:description']",
              "meta[name='twitter:image']"
            ] do
          assert count(doc, selector) == 1, "expected one #{selector}"
        end

        assert attr(doc, "meta[property='og:url']", "content") == canonical
        assert attr(doc, "meta[property='og:type']", "content") == "website"
        assert attr(doc, "meta[property='og:site_name']", "content") == "Fretmonk"
        assert attr(doc, "meta[property='og:title']", "content") == title(doc)
        assert attr(doc, "meta[name='twitter:title']", "content") == title(doc)
        assert attr(doc, "meta[property='og:description']", "content") == description
        assert attr(doc, "meta[name='twitter:description']", "content") == description
        assert attr(doc, "meta[property='og:locale']", "content") == unquote(og_locale)

        assert attr(doc, "meta[property='og:locale:alternate']", "content") ==
                 if(unquote(og_locale) == "pt_BR", do: "en_US", else: "pt_BR")

        image = @origin <> "/images/og-image.png"
        assert attr(doc, "meta[property='og:image']", "content") == image
        assert attr(doc, "meta[name='twitter:image']", "content") == image
        assert attr(doc, "meta[property='og:image:width']", "content") == "1200"
        assert attr(doc, "meta[property='og:image:height']", "content") == "630"
        assert attr(doc, "meta[property='og:image:alt']", "content") != ""
        assert attr(doc, "meta[name='twitter:card']", "content") == "summary_large_image"
      end
    end

    for path <- ["/", "/pt-BR"] do
      test "#{path} title is the catalog title with the product name once", %{conn: conn} do
        title = conn |> english() |> get(unquote(path)) |> document() |> title()

        assert title =~ "Fretmonk"
        assert length(String.split(title, "Fretmonk")) == 2
      end
    end

    test "terms and privacy keep the page · product title", %{conn: conn} do
      for path <- ["/terms", "/pt-BR/privacy"] do
        assert conn |> english() |> get(path) |> document() |> title() =~ " · Fretmonk"
      end
    end

    test "the three pages of a language have different descriptions", %{conn: conn} do
      for prefix <- ["", "/pt-BR"] do
        descriptions =
          for page <- ["", "/terms", "/privacy"], path = prefix <> page, path != "" do
            conn
            |> english()
            |> get(path)
            |> document()
            |> attr("meta[name=description]", "content")
          end

        assert length(Enum.uniq(descriptions)) == length(descriptions)
      end
    end

    test "a query string never reaches a URL of the head", %{conn: conn} do
      for path <- ["/?utm_source=x", "/terms?a=1", "/pt-BR/privacy?x=1"] do
        doc = conn |> english() |> get(path) |> document()

        urls =
          [
            attr(doc, "link[rel=canonical]", "href"),
            attr(doc, "meta[property='og:url']", "content"),
            attr(doc, "meta[property='og:image']", "content")
            | Enum.map(alternates(doc), &elem(&1, 1))
          ]

        for url <- urls, do: refute(url =~ ~r/[?#]/, "#{url} has a query or fragment")
      end
    end

    test "/ rendered in Portuguese by accept-language keeps its own canonical", %{conn: conn} do
      doc = conn |> get("/") |> document()

      assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/"
      assert attr(doc, "meta[property='og:locale']", "content") == "pt_BR"
      assert attr(doc, "meta[property='og:url']", "content") == @origin <> "/"

      in_english = build_conn() |> english() |> get("/") |> document()

      assert attr(in_english, "meta[property='og:locale']", "content") == "en_US"
      assert attr(in_english, "link[rel=canonical]", "href") == @origin <> "/"

      refute attr(doc, "meta[name=description]", "content") ==
               attr(in_english, "meta[name=description]", "content")
    end
  end

  describe "every other page" do
    @tags [
      "meta[name=description]",
      "link[rel=canonical]",
      "link[rel=alternate][hreflang]",
      "meta[property^='og:']",
      "meta[name^='twitter:']"
    ]

    defp refute_tags(doc) do
      for selector <- @tags, do: assert(count(doc, selector) == 0, "found #{selector}")
    end

    test "sign-in, offline and the 404 page carry none", %{conn: conn} do
      refute_tags(conn |> get("/sign-in") |> document())
      refute_tags(conn |> get("/offline") |> document())

      conn = get(conn, "/pt-br")
      refute_tags(conn |> html_response(404) |> LazyHTML.from_document())
    end

    test "the signed-in plan page carries none", %{conn: conn} do
      conn = log_in_user(conn, user_fixture())

      refute_tags(conn |> get("/plan") |> document())
    end

    # Spec 061 (plan.md assumption 4) supersedes "none" for this one path.
    test "/gallery carries the list head, signed in or not", %{conn: conn} do
      signed_in = log_in_user(conn, user_fixture())

      for conn <- [conn, signed_in] do
        doc = conn |> english() |> get("/gallery") |> document()

        assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/gallery"
        assert attr(doc, "meta[property='og:url']", "content") == @origin <> "/gallery"
        assert attr(doc, "meta[property='og:title']", "content") == title(doc)
        assert title(doc) =~ " · Fretmonk"
        assert count(doc, "meta[name=description]") == 1
        assert count(doc, "link[rel=alternate][hreflang]") == 0
        assert count(doc, "meta[property='og:locale']") == 0
      end
    end
  end
end

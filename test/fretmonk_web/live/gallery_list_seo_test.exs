defmodule FretmonkWeb.GalleryListSeoTest do
  @moduledoc """
  The head of the gallery list: one title, description and preferred address on every variant
  (specs/061-search-and-sharing/contracts/head-tags.md § 3).
  """
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.GalleryFixtures
  import Fretmonk.TemplatesFixtures

  @origin FretmonkWeb.Endpoint.url()

  @variants [
    "/gallery",
    "/gallery?level=beginner",
    "/gallery?topic=technique",
    "/gallery?source=community",
    "/gallery?q=plano",
    "/gallery?limit=40",
    "/gallery?level=beginner&topic=technique&source=team&q=plano&limit=40"
  ]

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})

    load_plans!([
      plan_input(%{
        key: "k",
        texts: %{
          "pt" => %{"title" => "Plano k", "description" => "Descrição do plano k"},
          "en" => %{"title" => "Plan k", "description" => "Description of plan k"}
        }
      })
    ])

    :ok
  end

  defp english(conn), do: put_req_header(conn, "accept-language", "en")
  defp portuguese(conn), do: put_req_header(conn, "accept-language", "pt-BR")

  defp document(conn), do: conn |> html_response(200) |> LazyHTML.from_document()

  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()

  defp attr(doc, selector, name) do
    case doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name) do
      [value] -> value
      other -> flunk("expected one #{selector}, got #{inspect(other)}")
    end
  end

  defp title(doc),
    do: doc |> LazyHTML.query("title") |> LazyHTML.text() |> String.split() |> Enum.join(" ")

  @english_description "Free ready-made guitar practice plans by level and topic: open a week of timed exercises and practice today."
  @portuguese_description "Planos prontos e gratuitos de estudo de guitarra por nível e tema: abra uma semana de exercícios com tempo e estude hoje."

  describe "the head" do
    test "English: fixed title, description and the unfiltered address", %{conn: conn} do
      doc = conn |> english() |> get(~p"/gallery") |> document()

      assert title(doc) == "Gallery · Fretmonk"
      assert attr(doc, "meta[property='og:title']", "content") == "Gallery · Fretmonk"
      assert attr(doc, "meta[name='twitter:title']", "content") == "Gallery · Fretmonk"
      assert attr(doc, "meta[name=description]", "content") == @english_description
      assert attr(doc, "meta[property='og:description']", "content") == @english_description
      assert attr(doc, "meta[name='twitter:description']", "content") == @english_description
      assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/gallery"
      assert attr(doc, "meta[property='og:url']", "content") == @origin <> "/gallery"

      assert attr(doc, "meta[property='og:image']", "content") ==
               @origin <> "/images/og-image.png"
    end

    test "Portuguese: the same head in the language shown", %{conn: conn} do
      doc = conn |> portuguese() |> get(~p"/gallery") |> document()

      assert title(doc) == "Galeria · Fretmonk"
      assert attr(doc, "meta[name=description]", "content") == @portuguese_description
      assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/gallery"
    end

    test "no alternates, locale or robots tags", %{conn: conn} do
      doc = conn |> english() |> get(~p"/gallery") |> document()

      assert count(doc, "link[rel=alternate][hreflang]") == 0
      assert count(doc, "meta[property='og:locale']") == 0
      assert count(doc, "meta[property='og:locale:alternate']") == 0
      assert count(doc, "meta[name=robots]") == 0
    end
  end

  describe "every variant" do
    for path <- @variants do
      test "#{path} shares the head of the unfiltered list", %{conn: conn} do
        conn = english(conn)
        plain = conn |> get("/gallery") |> document()
        doc = conn |> get(unquote(path)) |> document()

        assert title(doc) == title(plain)
        assert attr(doc, "meta[name=description]", "content") == @english_description
        assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/gallery"
        assert attr(doc, "meta[property='og:url']", "content") == @origin <> "/gallery"
        assert attr(doc, "meta[property='og:title']", "content") == "Gallery · Fretmonk"
        assert count(doc, "link[rel=alternate][hreflang]") == 0
        assert count(doc, "meta[property='og:locale']") == 0
        assert count(doc, "meta[name=robots]") == 0
      end
    end

    test "a filtered list names no plan in any head tag", %{conn: conn} do
      doc = conn |> english() |> get("/gallery?q=plan") |> document()

      head =
        doc
        |> LazyHTML.query("title, meta, link")
        |> Enum.map_join(" ", &LazyHTML.to_html/1)

      refute head =~ "Plan k"
      refute head =~ "Description of plan k"
    end
  end

  describe "the list stays usable" do
    test "filters still narrow the list and the head does not move", %{conn: conn} do
      {:ok, view, html} = conn |> english() |> live(~p"/gallery")

      assert html =~ ~s(href="#{@origin}/gallery")
      assert has_element?(view, "#gallery-filters")

      view |> element("#gallery-filters") |> render_change(%{"q" => "plan"})
      assert_patch(view, ~p"/gallery?q=plan")

      assert has_element?(view, "#gallery-count")
      assert has_element?(view, "#gallery_plans")

      {:ok, _view, filtered} = conn |> english() |> live(~p"/gallery?q=plan")
      assert filtered =~ ~s(href="#{@origin}/gallery")
    end
  end
end

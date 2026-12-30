defmodule FretmonkWeb.AppHeadTest do
  use FretmonkWeb.ConnCase, async: true

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.Scope
  alias FretmonkWeb.AppManifest

  defp page_head(conn, path) do
    conn |> get(path) |> html_response(200) |> LazyHTML.from_document()
  end

  defp theme_tags(doc) do
    doc
    |> LazyHTML.query(~s(meta[name="theme-color"]))
    |> Enum.map(fn node ->
      {node |> LazyHTML.attribute("content") |> List.first(),
       node |> LazyHTML.attribute("media") |> List.first()}
    end)
  end

  defp scope_of(user), do: %Scope{user: user, session_id: Ecto.UUID.generate()}

  defp attr_of(doc, selector, name) do
    doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)
  end

  for path <- ["/", "/sign-in"] do
    test "#{path} links the manifest, the apple touch icon and the app title", %{conn: conn} do
      doc = page_head(conn, unquote(path))

      assert attr_of(doc, ~s(link[rel="manifest"]), "href") == ["/manifest.webmanifest"]

      assert [href] = attr_of(doc, ~s(link[rel="apple-touch-icon"]), "href")
      assert href =~ "/images/app/apple-touch-icon-180.png"

      assert attr_of(doc, ~s(meta[name="apple-mobile-web-app-title"]), "content") == ["Fretmonk"]
    end

    test "#{path} keeps the existing icon links", %{conn: conn} do
      doc = page_head(conn, unquote(path))

      assert [_ | _] = attr_of(doc, ~s(link[rel="icon"][type="image/svg+xml"]), "href")
      assert [_ | _] = attr_of(doc, ~s(link[rel="icon"][sizes="32x32"]), "href")
    end

    test "#{path} gives a visitor two media-scoped theme-color tags", %{conn: conn} do
      %{dark: dark, light: light} = AppManifest.theme_colors()
      doc = page_head(conn, unquote(path))

      assert theme_tags(doc) == [
               {dark, "(prefers-color-scheme: dark)"},
               {light, "(prefers-color-scheme: light)"}
             ]

      first = LazyHTML.query(doc, ~s(meta[name="theme-color"]))
      assert hd(LazyHTML.attribute(first, "data-theme-color-dark")) == dark
      assert hd(LazyHTML.attribute(first, "data-theme-color-light")) == light
    end
  end

  describe "signed in" do
    setup :register_and_sign_in

    test "a system preference renders two media-scoped tags", %{conn: conn} do
      %{dark: dark, light: light} = AppManifest.theme_colors()
      doc = page_head(conn, "/plan")

      assert attr_of(doc, ~s(link[rel="manifest"]), "href") == ["/manifest.webmanifest"]

      assert theme_tags(doc) == [
               {dark, "(prefers-color-scheme: dark)"},
               {light, "(prefers-color-scheme: light)"}
             ]
    end

    test "a dark preference renders one dark tag", %{conn: conn, user: user} do
      {:ok, _} = Accounts.update_theme(scope_of(user), :dark)
      %{dark: dark, light: light} = AppManifest.theme_colors()
      doc = page_head(conn, "/plan")

      assert theme_tags(doc) == [{dark, nil}]
      first = LazyHTML.query(doc, ~s(meta[name="theme-color"]))
      assert LazyHTML.attribute(first, "data-theme-color-dark") == [dark]
      assert LazyHTML.attribute(first, "data-theme-color-light") == [light]
    end

    test "a light preference renders one light tag", %{conn: conn, user: user} do
      {:ok, _} = Accounts.update_theme(scope_of(user), :light)
      %{light: light} = AppManifest.theme_colors()

      assert theme_tags(page_head(conn, "/plan")) == [{light, nil}]
    end
  end
end

defmodule FretmonkWeb.CrawlerController do
  @moduledoc """
  The two files search-engine crawlers ask for: `/robots.txt` and `/sitemap.xml`
  (specs/055-make-fretmonk-app-indexable-by/contracts/crawler-files.md). Both are built
  from `FretmonkWeb.PublicPages`, so the sitemap lists exactly the canonical addresses.
  """
  use FretmonkWeb, :controller

  alias FretmonkWeb.PublicPages

  def robots(conn, _params) do
    body = "User-agent: *\n\nSitemap: " <> FretmonkWeb.Endpoint.url() <> "/sitemap.xml\n"

    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, body)
  end

  def sitemap(conn, _params) do
    urls =
      Enum.map_join(PublicPages.sitemap_urls(), "", fn url ->
        "  <url><loc>" <> xml_escape(url) <> "</loc></url>\n"
      end)

    body =
      ~s(<?xml version="1.0" encoding="UTF-8"?>\n) <>
        ~s(<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n) <>
        urls <> "</urlset>\n"

    conn
    |> put_resp_content_type("application/xml")
    |> send_resp(200, body)
  end

  defp xml_escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end
end

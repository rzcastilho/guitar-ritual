defmodule FretmonkWeb.CrawlerControllerTest do
  use FretmonkWeb.ConnCase, async: true

  @origin FretmonkWeb.Endpoint.url()

  defp locs(body), do: Regex.scan(~r{<loc>([^<]*)</loc>}, body) |> Enum.map(&List.last/1)

  describe "GET /robots.txt" do
    test "answers plain text that allows everything and points at the sitemap", %{conn: conn} do
      conn = get(conn, "/robots.txt")

      assert response(conn, 200) ==
               "User-agent: *\n\nSitemap: #{@origin}/sitemap.xml\n"

      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "text/plain"
      assert content_type =~ "charset=utf-8"
    end

    test "has one Sitemap line and no Disallow", %{conn: conn} do
      body = conn |> get("/robots.txt") |> response(200)

      assert length(Regex.scan(~r/^Sitemap:/m, body)) == 1
      refute body =~ "Disallow"
      refute body =~ "/sign-in"
      refute body =~ "/auth"
    end
  end

  describe "GET /sitemap.xml" do
    test "answers XML with the six canonical addresses in order", %{conn: conn} do
      conn = get(conn, "/sitemap.xml")
      body = response(conn, 200)

      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "application/xml"
      assert content_type =~ "charset=utf-8"

      assert locs(body) ==
               Enum.map(
                 ["/", "/terms", "/privacy", "/pt-BR", "/pt-BR/terms", "/pt-BR/privacy"],
                 &(@origin <> &1)
               )

      assert body =~ ~s(xmlns="http://www.sitemaps.org/schemas/sitemap/0.9")
      refute body =~ "lastmod"
      refute body =~ "changefreq"
      refute body =~ "priority"
    end
  end

  describe "signed in and any Accept header" do
    setup :register_and_sign_in

    test "both files answer the same as for a signed-out visitor", %{conn: conn} do
      anonymous = Phoenix.ConnTest.build_conn()

      for path <- ["/robots.txt", "/sitemap.xml"] do
        expected = anonymous |> get(path) |> response(200)

        assert conn
               |> Plug.Conn.put_req_header("accept", "text/html")
               |> get(path)
               |> response(200) ==
                 expected
      end
    end
  end
end

defmodule FretmonkWeb.AppManifestControllerTest do
  use FretmonkWeb.ConnCase, async: true

  describe "GET /manifest.webmanifest" do
    test "answers the manifest without session, CSRF or authentication", %{conn: conn} do
      conn = get(conn, "/manifest.webmanifest")

      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "application/manifest+json"
      assert content_type =~ "charset=utf-8"
      assert get_resp_header(conn, "cache-control") == ["no-cache"]
      assert get_resp_header(conn, "set-cookie") == []

      body = json_response_body(conn)
      assert body == FretmonkWeb.AppManifest.manifest()
      assert body["start_url"] == "/practice"
    end

    test "every icon url answers a PNG", %{conn: conn} do
      icons = FretmonkWeb.AppManifest.manifest()["icons"]
      urls = Enum.map(icons, & &1["src"]) ++ ["/images/app/apple-touch-icon-180.png"]

      for url <- urls do
        conn = get(conn, url)
        assert response(conn, 200)
        assert [content_type] = get_resp_header(conn, "content-type")
        assert content_type =~ "image/png"
      end
    end
  end

  defp json_response_body(conn), do: conn |> response(200) |> Jason.decode!()
end

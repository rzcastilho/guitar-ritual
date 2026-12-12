defmodule FretmonkWeb.Plugs.LocaleTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Fretmonk.Repo

  defp lang(conn),
    do: Regex.run(~r/<html[^>]*\slang="([^"]+)"/, html_response(conn, 200)) |> Enum.at(1)

  defp with_header(conn, nil), do: delete_req_header(conn, "accept-language")
  defp with_header(conn, value), do: put_req_header(conn, "accept-language", value)

  describe "signed-out visitors" do
    for {header, expected} <- [
          {"pt-BR", "pt-BR"},
          {"en-US", "en-US"},
          {"es-ES", "en-US"},
          {nil, "en-US"},
          {"pt-BR;q=0.3, en;q=0.9", "en-US"}
        ] do
      test "accept-language #{inspect(header)} gives #{expected}", %{conn: conn} do
        conn = conn |> with_header(unquote(header)) |> get(~p"/")
        assert lang(conn) == unquote(expected)
        assert conn.assigns.locale == unquote(expected)
      end
    end

    test "the sign-in page follows the browser", %{conn: conn} do
      conn = conn |> with_header("en-US") |> get(~p"/sign-in")
      assert lang(conn) == "en-US"
    end

    test "the not-found page is translated too", %{conn: conn} do
      conn = conn |> with_header("en-US") |> get("/no-such-page")
      assert [_ | _] = Regex.run(~r/<html[^>]*\slang="en-US"/, html_response(conn, 404))
    end
  end

  describe "signed-in users" do
    setup :register_and_sign_in

    test "the account language wins over the browser", %{conn: conn, user: user} do
      user |> Ecto.Changeset.change(locale: "en-US") |> Repo.update!()

      conn = conn |> with_header("pt-BR") |> get(~p"/plan")
      assert conn.assigns.locale == "en-US"
      assert get_session(conn, "locale") == "en-US"
    end

    test "a Portuguese account stays Portuguese with an English browser", %{conn: conn} do
      conn = conn |> with_header("en-US") |> get(~p"/plan")
      assert conn.assigns.locale == "pt-BR"
    end

    test "LiveViews mount in the account language", %{conn: conn, user: user} do
      user |> Ecto.Changeset.change(locale: "en-US") |> Repo.update!()
      {:ok, _view, html} = conn |> with_header("pt-BR") |> live(~p"/plan")
      assert html =~ ~s(lang="en-US")
    end
  end

  test "an unsupported session locale is ignored", %{conn: conn} do
    conn =
      conn
      |> init_test_session(%{"locale" => "xx-YY"})
      |> with_header("en-US")
      |> get(~p"/")

    assert lang(conn) == "en-US"
  end

  test "a session locale of a signed-out browser is dropped by the pipeline", %{conn: conn} do
    conn =
      conn
      |> init_test_session(%{"locale" => "pt-BR"})
      |> with_header("en-US")
      |> get(~p"/sign-in")

    assert conn.assigns.locale == "en-US"
    refute get_session(conn, "locale")
  end
end

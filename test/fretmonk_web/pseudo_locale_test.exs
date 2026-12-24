defmodule FretmonkWeb.PseudoLocaleTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  setup %{conn: conn} do
    on_exit(fn -> Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR") end)
    %{conn: log_in_user(conn, user_fixture())}
  end

  test "qps-ploc shows the pt_BR text 40% longer inside brackets" do
    Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
    source = Gettext.dgettext(FretmonkWeb.Gettext, "default", "menu.plan")
    Gettext.put_locale(FretmonkWeb.Gettext, "qps-ploc")
    pseudo = Gettext.dgettext(FretmonkWeb.Gettext, "default", "menu.plan")

    assert String.starts_with?(pseudo, "⟦") and String.ends_with?(pseudo, "⟧")
    assert String.length(pseudo) - 2 >= ceil(1.4 * String.length(source))
  end

  test "the test route turns it on for the session and the page declares it", %{conn: conn} do
    conn = post(conn, "/__test__/locale/pseudo")
    assert response(conn, 204)

    {:ok, _view, html} = live(conn, "/plan")

    assert html
           |> LazyHTML.from_document()
           |> LazyHTML.query("html[lang=qps-ploc]")
           |> Enum.count() == 1
  end

  test "the pages whose address forces Portuguese declare it too" do
    conn = post(build_conn(), "/__test__/locale/pseudo")
    assert response(conn, 204)

    for path <- ["/pt-BR", "/pt-BR/terms", "/pt-BR/privacy"] do
      doc = conn |> get(path) |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("html[lang=qps-ploc]") |> Enum.count() == 1, path
      assert doc |> LazyHTML.query("h1") |> LazyHTML.text() =~ "⟦", path
    end
  end
end

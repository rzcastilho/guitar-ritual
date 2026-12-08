defmodule GuitarRitualWeb.ThemeAttrsTest do
  use GuitarRitualWeb.ConnCase, async: true

  import GuitarRitual.AccountsFixtures

  alias GuitarRitual.Accounts.Scope
  alias GuitarRitualWeb.Layouts

  defp scope(theme),
    do: %Scope{user: user_fixture(%{theme: theme}), session_id: Ecto.UUID.generate()}

  test "dark preference sets both attributes" do
    attrs = Layouts.theme_attrs(scope(:dark))
    assert {"data-theme", "dark"} in attrs
    assert {"data-theme-preference", "dark"} in attrs
  end

  test "light preference sets both attributes" do
    attrs = Layouts.theme_attrs(scope(:light))
    assert {"data-theme", "light"} in attrs
    assert {"data-theme-preference", "light"} in attrs
  end

  test "system preference leaves data-theme absent" do
    attrs = Layouts.theme_attrs(scope(:system))
    refute List.keymember?(attrs, "data-theme", 0)
    assert {"data-theme-preference", "system"} in attrs
  end

  test "a missing preference is treated as system" do
    scope = %Scope{user: %{user_fixture() | theme: nil}, session_id: Ecto.UUID.generate()}
    attrs = Layouts.theme_attrs(scope)
    refute List.keymember?(attrs, "data-theme", 0)
    assert {"data-theme-preference", "system"} in attrs
  end

  test "no scope renders neither attribute" do
    assert Layouts.theme_attrs(nil) == []
  end

  test "an override replaces the stored preference and marks it unsaved" do
    attrs = Layouts.theme_attrs(scope(:system), :light)
    assert {"data-theme", "light"} in attrs
    assert {"data-theme-preference", "light"} in attrs
    assert {"data-theme-unsaved", ""} in attrs

    attrs = Layouts.theme_attrs(scope(:dark), :system)
    refute List.keymember?(attrs, "data-theme", 0)
    assert {"data-theme-preference", "system"} in attrs
    assert {"data-theme-unsaved", ""} in attrs
  end

  describe "visit override cookie" do
    @cookie "_gr_theme_visit"

    defp html_tag(conn), do: Regex.run(~r/<html[^>]*>/, html_response(conn, 200)) |> hd()

    defp deleted?(conn) do
      case conn.resp_cookies[@cookie] do
        %{max_age: 0} -> true
        _ -> false
      end
    end

    setup %{conn: conn} do
      user = user_fixture(%{theme: :dark})
      %{conn: log_in_user(conn, user), user: user}
    end

    test "is applied for the same signed-in user and deleted", %{conn: conn, user: user} do
      conn = conn |> put_req_cookie(@cookie, "#{user.id}.light") |> get("/plan")
      tag = html_tag(conn)

      assert tag =~ ~s(data-theme="light")
      assert tag =~ ~s(data-theme-preference="light")
      assert tag =~ "data-theme-unsaved"
      assert deleted?(conn)
    end

    test "is ignored for another user and deleted", %{conn: conn} do
      conn = conn |> put_req_cookie(@cookie, "#{Ecto.UUID.generate()}.light") |> get("/plan")
      tag = html_tag(conn)

      assert tag =~ ~s(data-theme="dark")
      refute tag =~ "data-theme-unsaved"
      assert deleted?(conn)
    end

    test "is ignored when malformed and deleted", %{conn: conn, user: user} do
      for value <- ["garbage", "#{user.id}.sepia", "#{user.id}.", ".light", "#{user.id}"] do
        conn = conn |> put_req_cookie(@cookie, value) |> get("/plan")
        tag = html_tag(conn)

        assert tag =~ ~s(data-theme="dark")
        refute tag =~ "data-theme-unsaved"
        assert deleted?(conn)
      end
    end

    test "is ignored on a signed-out page and deleted", %{user: user} do
      conn =
        build_conn() |> put_req_cookie(@cookie, "#{user.id}.light") |> get("/terms")

      tag = html_tag(conn)

      refute tag =~ "data-theme"
      assert deleted?(conn)
    end
  end
end

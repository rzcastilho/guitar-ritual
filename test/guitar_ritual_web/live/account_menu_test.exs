defmodule GuitarRitualWeb.AccountMenuTest do
  use GuitarRitualWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  @email "private.person@example.test"

  setup %{conn: conn} do
    user = user_fixture(%{email: @email, name: "Private Person"})
    %{conn: log_in_user(conn, user), user: user}
  end

  # Everything except the contents of `#account-email` (FR-006, SC-007).
  defp without_account_email(html),
    do: Regex.replace(~r/<p[^>]*id="account-email"[^>]*>.*?<\/p>/s, html, "")

  describe "panel" do
    test "shows photo, name, email, provider and sign-out on every internal screen", %{conn: conn} do
      for path <- ["/plan", "/practice", "/exercises"] do
        {:ok, view, _html} = live(conn, path)

        assert has_element?(view, "#account-menu-trigger[aria-expanded=false]")
        assert has_element?(view, "#account-menu-trigger[aria-controls=account-menu-panel]")
        assert has_element?(view, "#account-menu-panel[hidden] #account-photo")

        assert has_element?(
                 view,
                 "#account-menu-trigger #account-menu-avatar[referrerpolicy=no-referrer]"
               )

        assert has_element?(view, "#account-menu-trigger .account-menu-chevron")
        assert has_element?(view, "#account-name", "Private Person")
        assert has_element?(view, "#account-email", @email)
        assert has_element?(view, "#account-provider")
        assert has_element?(view, ~s(#account-menu-panel form[action="/sign-out"][method=post]))
        assert has_element?(view, ~s(#account-menu-panel form input[name=_method][value=delete]))
        assert has_element?(view, ~s(#account-menu-panel form button#sign-out[type=submit]))
        refute has_element?(view, "a#sign-out")
      end
    end

    test "the trigger announces the menu and its provider line is the new catalog value",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/plan")

      assert has_element?(view, "#account-menu-trigger[aria-label*='Private Person']")
      assert has_element?(view, "#account-provider")
    end

    test "uses a placeholder when there is no photo", %{conn: conn} do
      conn = log_in_user(conn, user_fixture(%{picture: nil}))
      {:ok, view, _html} = live(conn, "/plan")

      assert has_element?(view, "#account-menu-trigger #account-menu-placeholder .hero-user")
      assert has_element?(view, "#account-photo-placeholder")
      refute has_element?(view, "#account-menu-avatar")
      refute has_element?(view, "#account-photo")
    end

    test "falls back to the catalog default name, never the email", %{conn: conn} do
      conn = log_in_user(conn, user_fixture(%{name: nil}))
      {:ok, view, _html} = live(conn, "/plan")

      default = Gettext.dgettext(GuitarRitualWeb.Gettext, "default", "account.default_name")
      assert view |> element("#account-name") |> render() =~ default
      refute view |> element("#account-name") |> render() =~ "@"
    end
  end

  describe "email exposure" do
    for path <- ["/", "/plan", "/practice", "/exercises", "/terms", "/privacy"] do
      test "GET #{path} shows the email only inside #account-email", %{conn: conn} do
        conn = get(conn, unquote(path))
        body = if conn.status == 302, do: "", else: conn.resp_body

        refute without_account_email(body) =~ @email
      end
    end

    test "GET /auth/status carries no user data", %{conn: conn} do
      conn = conn |> put_req_header("accept", "application/json") |> get(~p"/auth/status")

      assert json_response(conn, 200) == %{"signed_in" => true}
      refute conn.resp_body =~ @email
    end

    test "GET /auth/status reports a signed-out browser" do
      conn = build_conn() |> put_req_header("accept", "application/json") |> get(~p"/auth/status")
      assert json_response(conn, 200) == %{"signed_in" => false}
      assert get_resp_header(conn, "cache-control") == ["no-store"]
    end
  end
end

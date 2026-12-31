defmodule FretmonkWeb.AccountMenuTest do
  use FretmonkWeb.ConnCase, async: true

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

    test "shows the initials when there is no photo", %{conn: conn} do
      conn = log_in_user(conn, user_fixture(%{picture: nil, name: "Ana Souza"}))
      {:ok, view, _html} = live(conn, "/plan")

      assert has_element?(
               view,
               "#account-menu-trigger #account-menu-avatar-initials[data-initials=AS]"
             )

      assert has_element?(view, "#account-photo-initials[data-initials=AS]")
      refute has_element?(view, "#account-menu-placeholder")
      refute has_element?(view, "#account-menu-trigger .avatar-frame hr")
    end

    test "the avatar frame carries the fallback hook", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/plan")

      assert has_element?(
               view,
               ~s(#account-menu-avatar-frame[phx-hook=AvatarFallback][phx-update=ignore] #account-menu-avatar)
             )

      refute has_element?(view, "#account-menu hr, #account-menu [role=separator]")
    end

    test "uses a placeholder when there is no photo and no name", %{conn: conn} do
      conn = log_in_user(conn, user_fixture(%{picture: nil, name: nil}))
      {:ok, view, _html} = live(conn, "/plan")

      assert has_element?(view, "#account-menu-trigger #account-menu-placeholder .hero-user")
      assert has_element?(view, "#account-photo-placeholder")
      refute has_element?(view, "#account-menu-avatar")
      refute has_element?(view, "#account-photo")
    end

    test "falls back to the catalog default name, never the email", %{conn: conn} do
      conn = log_in_user(conn, user_fixture(%{name: nil}))
      {:ok, view, _html} = live(conn, "/plan")

      default = Gettext.dgettext(FretmonkWeb.Gettext, "default", "account.default_name")
      assert view |> element("#account-name") |> render() =~ default
      refute view |> element("#account-name") |> render() =~ "@"
    end
  end

  describe "an email account" do
    test "shows the avatar named by the display name, name, own address, method and sign-out",
         %{conn: conn} do
      user = Fretmonk.AccountsFixtures.email_user_fixture("ana@example.com", name: "Ana Souza")
      {:ok, view, _html} = live(log_in_user(conn, user), "/plan")

      refute has_element?(view, "#account-photo")
      refute has_element?(view, "#account-menu-avatar")
      assert has_element?(view, "#account-photo-initials[data-initials=AS]")
      assert has_element?(view, "#account-menu-trigger[aria-label*='Ana Souza']")
      assert has_element?(view, "#account-name", "Ana Souza")
      assert has_element?(view, "#account-email", "ana@example.com")
      assert has_element?(view, "#account-provider", "Email")
      refute has_element?(view, "#account-provider", "Google")
      assert has_element?(view, ~s(#account-menu-panel form[action="/sign-out"] #sign-out))
    end

    test "a Google account's method line names Google only", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/plan")
      assert has_element?(view, "#account-provider", "Google")
      refute has_element?(view, "#account-provider", "Email")
    end
  end

  describe "sign-in methods (067, FR-006)" do
    test "the method line lists every connected method in row order", %{conn: conn} do
      user = user_with_methods(:both)
      {:ok, view, _html} = live(log_in_user(conn, user), "/plan")

      assert element(view, "#account-provider") |> render() =~ "Google · Email"
    end

    test "the link follows the reminders link and leads to the screen", %{conn: conn} do
      {:ok, view, html} = live(log_in_user(conn, user_with_methods(:both)), "/plan")

      assert has_element?(
               view,
               ~s(#account-sign-in-methods-link[href="/account/sign-in-methods"])
             )

      ids =
        html
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#account-reminders-link, #account-sign-in-methods-link")
        |> LazyHTML.attribute("id")

      assert ids == ["account-reminders-link", "account-sign-in-methods-link"]
    end

    test "the own address is the oldest method's after the removal of the first", %{conn: conn} do
      user = user_with_methods(:both, google_email: "g@example.com", email: "e@example.com")
      assert user.email == "g@example.com"

      scope = %Fretmonk.Accounts.Scope{user: user, session_id: Ecto.UUID.generate()}
      assert {:ok, _} = Fretmonk.Accounts.SignInMethods.remove(scope, :google)

      {:ok, view, _html} = live(log_in_user(conn, user), "/plan")
      assert has_element?(view, "#account-email", "e@example.com")
      assert element(view, "#account-provider") |> render() =~ "Email"
    end
  end

  describe "theme control" do
    test "renders the labeled group with one pressed item before sign-out", %{conn: conn} do
      {:ok, view, html} = live(conn, "/plan")

      assert has_element?(view, "#account-menu-panel #theme-preference[phx-hook=ThemeControl]")
      assert has_element?(view, "#theme-preference[phx-update=ignore]")
      assert has_element?(view, "#theme-label")

      assert has_element?(
               view,
               ~s(#theme-options.segmented[role=group][aria-labelledby=theme-label])
             )

      for value <- ~w(system dark light) do
        assert has_element?(view, "#theme-option-#{value}.theme-option.segmented-option")
      end

      for value <- ~w(system dark light) do
        assert has_element?(
                 view,
                 ~s(#theme-option-#{value}[type=button][data-theme-value=#{value}][aria-pressed])
               )
      end

      assert has_element?(view, "#theme-save-status")
      assert has_element?(view, "#theme-announcement[role=status]")
      assert has_element?(view, "#theme-option-system[aria-pressed=true]")

      assert html
             |> LazyHTML.from_fragment()
             |> LazyHTML.query(~s(#theme-options [aria-pressed="true"]))
             |> Enum.count() == 1

      doc = LazyHTML.from_fragment(html)

      ids =
        doc
        |> LazyHTML.query("#account-provider, #theme-preference, #sign-out")
        |> LazyHTML.attribute("id")

      assert ids == ["account-provider", "theme-preference", "sign-out"]
    end

    test "the stored preference is the pressed item", %{conn: conn} do
      conn = log_in_user(conn, user_fixture(%{theme: :light}))
      {:ok, view, _html} = live(conn, "/plan")

      assert has_element?(view, "#theme-option-light[aria-pressed=true]")
      refute has_element?(view, "#theme-option-system[aria-pressed=true]")
    end

    test "theme:set persists, replies ok and updates the scope", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, "/plan")

      render_hook(view, "theme:set", %{"theme" => "dark", "seq" => 1})
      assert_reply(view, %{ok: true, theme: "dark", seq: 1})

      assert Fretmonk.Repo.reload!(user).theme == :dark
    end

    test "theme:set with an invalid value replies not ok and writes nothing", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _html} = live(conn, "/plan")
      render_hook(view, "theme:set", %{"theme" => "sepia", "seq" => 2})
      assert_reply(view, %{ok: false, seq: 2})

      assert Fretmonk.Repo.reload!(user).theme == :system
    end
  end

  describe "session-end animation control (026)" do
    test "shows On pressed for a new account", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/plan")

      assert has_element?(
               view,
               "#account-menu-panel #session-end-animation-preference[phx-hook=SessionEndAnimationControl][phx-update=ignore]"
             )

      assert has_element?(
               view,
               ~s(#session-end-animation-options[role=group][aria-labelledby=session-end-animation-label])
             )

      assert has_element?(view, "#session-end-animation-on[aria-pressed=true]")
      assert has_element?(view, "#session-end-animation-off[aria-pressed=false]")
    end

    test "session_end_animation:set persists, replies ok and updates the page", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _html} = live(conn, "/practice")

      render_hook(view, "session_end_animation:set", %{"enabled" => false, "seq" => 3})
      assert_reply(view, %{ok: true, enabled: false, seq: 3})
      assert Fretmonk.Repo.reload!(user).animate_session_end == false
    end

    test "session_end_animation:set with a non-boolean replies not ok and writes nothing", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _html} = live(conn, "/plan")

      render_hook(view, "session_end_animation:set", %{"enabled" => "no", "seq" => 4})
      assert_reply(view, %{ok: false, seq: 4})
      assert Fretmonk.Repo.reload!(user).animate_session_end == true
    end
  end

  describe "theme save failure" do
    test "theme:set with the armed :theme_save fault replies not ok and writes nothing", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _html} = live(conn, "/plan")

      Fretmonk.Exercises.FaultInjection.fail_next!(:theme_save)
      render_hook(view, "theme:set", %{"theme" => "dark", "seq" => 7})
      assert_reply(view, %{ok: false, seq: 7})
      assert Fretmonk.Repo.reload!(user).theme == :system

      # The fault fires once: the next save goes through.
      render_hook(view, "theme:set", %{"theme" => "dark", "seq" => 8})
      assert_reply(view, %{ok: true, theme: "dark", seq: 8})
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

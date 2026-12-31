defmodule FretmonkWeb.UserAuthTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.UserSession
  alias Fretmonk.Repo

  @frame_paths ["/plan", "/practice", "/exercises"]
  @public_paths ["/terms", "/privacy", "/offline", "/health"]

  describe "renamed identifiers (feature 020)" do
    test "the theme visit cookie literal matches the client's" do
      source = File.read!("lib/fretmonk_web/user_auth.ex")
      assert source =~ ~s(@visit_cookie "_fm_theme_visit")
    end
  end

  describe "signed out" do
    test "each frame route redirects to sign-in with the path to return to", %{conn: conn} do
      for path <- @frame_paths do
        conn = get(conn, path)
        assert redirected_to(conn) == "/sign-in?" <> URI.encode_query(return_to: path)
        assert Phoenix.Flash.get(conn.assigns.flash, :restricted)
      end
    end

    test "the return path keeps its query string", %{conn: conn} do
      conn = get(conn, "/exercises?tab=scales")
      assert redirected_to(conn) == "/sign-in?return_to=%2Fexercises%3Ftab%3Dscales"
    end

    test "redirects are never cached", %{conn: conn} do
      conn = get(conn, "/plan")
      assert get_resp_header(conn, "cache-control") == ["no-store, private"]
      assert get_resp_header(conn, "pragma") == ["no-cache"]
    end

    test "the sign-in screen shows the restricted notice after the redirect", %{conn: conn} do
      conn = conn |> get("/practice") |> recycle() |> get("/sign-in?return_to=%2Fpractice")
      doc = conn |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#sign-in-notice #notice-restricted") |> Enum.count() == 1

      assert doc |> LazyHTML.query("#google-sign-in") |> LazyHTML.attribute("data-return-to") ==
               ["/practice"]
    end

    test "without a redirect there is no restricted notice", %{conn: conn} do
      doc = conn |> get("/sign-in") |> html_response(200) |> LazyHTML.from_document()
      assert doc |> LazyHTML.query("#notice-restricted") |> Enum.count() == 0
    end

    test "public pages are reachable", %{conn: conn} do
      for path <- @public_paths do
        assert get(conn, path).status == 200, "#{path} should be public"
      end
    end
  end

  describe "signed in" do
    setup :register_and_sign_in

    test "frame routes render and public pages stay reachable", %{conn: conn} do
      for path <- @frame_paths, do: assert(html_response(get(conn, path), 200))
      for path <- @public_paths, do: assert(get(conn, path).status == 200)
    end

    test "frame responses are never cached", %{conn: conn} do
      conn = get(conn, "/plan")
      assert get_resp_header(conn, "cache-control") == ["no-store, private"]
      assert get_resp_header(conn, "pragma") == ["no-cache"]
    end

    test "the sign-in address redirects to the Plan", %{conn: conn} do
      assert conn |> get("/sign-in") |> redirected_to() == "/plan"
    end

    test "a revoked session is refused at mount", %{conn: conn} do
      Repo.delete_all(UserSession)

      for path <- @frame_paths do
        assert {:error, {:redirect, %{to: to}}} = live(conn, path)
        assert to == "/sign-in?" <> URI.encode_query(return_to: path)
      end
    end

    test "a revoked session ends the LiveView on the next event", %{conn: conn} do
      {:ok, view, _} = live(conn, "/practice")
      Repo.delete_all(UserSession)

      assert {:error, {:redirect, %{to: "/sign-in?return_to=%2Fpractice"}}} =
               render_click(view, "any-event", %{})
    end

    test "the session still resolves before revocation", %{conn: conn} do
      token = Plug.Conn.get_session(conn, :user_token)
      assert %Accounts.Scope{} = Accounts.fetch_scope_by_token(token)
    end
  end

  describe "account that has not chosen its display name (spec 066)" do
    import Fretmonk.AccountsFixtures, only: [email_user_fixture: 2]

    setup %{conn: conn} do
      user = email_user_fixture("new@example.com", name: nil)
      %{conn: log_in_user(conn, user), user: user}
    end

    test "gated pages redirect to the name step with the path to come back to", %{conn: conn} do
      for path <- ["/plan", "/practice", "/account/export", "/account/delete"] do
        conn = get(conn, path)
        assert redirected_to(conn) == "/account/name?" <> URI.encode_query(return_to: path)
      end
    end

    test "the return path keeps its query string", %{conn: conn} do
      conn = get(conn, "/exercises?tab=scales")
      assert redirected_to(conn) == "/account/name?return_to=%2Fexercises%3Ftab%3Dscales"
    end

    test "a LiveView mount outside the name step is redirected to it", %{conn: conn} do
      assert {:error, {:redirect, %{to: to}}} = live(conn, "/practice")
      assert to == "/account/name?" <> URI.encode_query(return_to: "/practice")
    end

    test "the name step itself renders", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/account/name")
      assert has_element?(view, "#display-name-form")
    end

    test "public pages render as a visitor", %{conn: conn} do
      for path <- ["/terms", "/privacy"] do
        doc = conn |> get(path) |> html_response(200) |> LazyHTML.from_document()
        assert doc |> LazyHTML.query("#account-menu") |> Enum.count() == 0
      end

      {:ok, view, _html} = live(conn, "/gallery")
      refute has_element?(view, "#account-menu")
    end

    test "the sign-in address redirects to the Plan, which redirects to the name step",
         %{conn: conn} do
      assert conn |> get("/sign-in") |> redirected_to() == "/plan"
    end

    test "JSON pipelines answer 403 name_required", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> get("/practice/week")

      assert json_response(conn, 403) == %{"error" => "name_required"}
    end

    test "the sign-in status still says signed in", %{conn: conn} do
      conn = conn |> put_req_header("accept", "application/json") |> get("/auth/status")
      assert json_response(conn, 200) == %{"signed_in" => true}
    end

    test "signing out works", %{conn: conn} do
      conn = delete(conn, "/sign-out")
      assert redirected_to(conn) == "/sign-in"
    end
  end

  describe "expired session" do
    setup :register_and_sign_in

    # The test formatter prints no custom metadata, so read the event itself.
    setup do
      id = :"session_expired_capture_#{System.unique_integer([:positive])}"
      Logger.put_module_level(Accounts, :info)

      :ok =
        :logger.add_handler(id, __MODULE__, %{
          config: %{pid: self()},
          filters: [],
          level: :info
        })

      on_exit(fn ->
        :logger.remove_handler(id)
        Logger.delete_module_level(Accounts)
      end)
    end

    @doc false
    def log(%{meta: %{event: "session_expired"}} = event, %{config: %{pid: pid}}),
      do: send(pid, {:logged, event})

    def log(_event, _config), do: :ok

    defp expire_sessions do
      old = DateTime.utc_now() |> DateTime.add(-15 * 86_400) |> DateTime.truncate(:second)
      Repo.update_all(UserSession, set: [last_active_at: old])
    end

    test "an expired session mid-LiveView returns to the current screen", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _} = live(conn, "/practice")
      expire_sessions()

      assert {:error, {:redirect, %{to: "/sign-in?return_to=%2Fpractice"}}} =
               render_click(view, "any-event", %{})

      user_id = user.id
      assert_receive {:logged, %{meta: %{user_id: ^user_id}}}
      assert Repo.aggregate(UserSession, :count) == 0
    end

    test "the expiry log carries the user id and nothing personal", %{conn: conn, user: user} do
      expire_sessions()

      assert conn |> get("/plan") |> redirected_to() == "/sign-in?return_to=%2Fplan"

      user_id = user.id
      assert_receive {:logged, %{meta: %{user_id: ^user_id} = meta}}
      refute Map.has_key?(meta, :email)
      refute Map.has_key?(meta, :name)
    end

    test "an expired session at mount redirects with the restricted notice", %{conn: conn} do
      expire_sessions()
      assert {:error, {:redirect, %{to: to, flash: flash}}} = live(conn, "/exercises")
      assert to == "/sign-in?return_to=%2Fexercises"
      assert flash["restricted"]
    end
  end

  # `on_mount(:mount_current_scope)` serves the plan pages a visitor may read (spec 059, R-09).
  # The hooks are driven on a bare socket: a route test needs the visitor view of the plan page.
  describe "mount_current_scope" do
    alias Phoenix.LiveView.{Lifecycle, Socket}

    defp bare_socket do
      %Socket{
        router: FretmonkWeb.Router,
        endpoint: FretmonkWeb.Endpoint,
        view: FretmonkWeb.GalleryPlanLive,
        assigns: %{__changed__: %{}, flash: %{}},
        private: %{lifecycle: %Lifecycle{}, live_temp: %{}}
      }
    end

    defp mount_scope(session) do
      {:cont, socket} =
        FretmonkWeb.UserAuth.on_mount(:mount_current_scope, %{}, session, bare_socket())

      {:cont, socket} = FretmonkWeb.FrameHooks.on_mount(:default, %{}, session, socket)
      socket
    end

    defp event(socket, name, params), do: Lifecycle.handle_event(name, params, socket)

    test "visitor_session carries the request language and the client address, nothing else" do
      conn = Plug.Conn.assign(Phoenix.ConnTest.build_conn(), :locale, "pt-BR")

      assert FretmonkWeb.UserAuth.visitor_session(conn) ==
               %{"visitor_locale" => "pt-BR", "client_address" => "127.0.0.1"}

      assert FretmonkWeb.UserAuth.visitor_session(Phoenix.ConnTest.build_conn()) ==
               %{"client_address" => "127.0.0.1"}
    end

    test "no token assigns a nil scope and the request language" do
      socket = mount_scope(%{"visitor_locale" => "en-US"})

      assert socket.assigns.current_scope == nil
      assert socket.assigns.locale == "en-US"
      assert Gettext.get_locale(FretmonkWeb.Gettext) == Fretmonk.Languages.gettext_locale("en-US")
    end

    test "an unsupported or missing visitor language falls back to the default" do
      for session <- [%{}, %{"visitor_locale" => "xx"}] do
        socket = mount_scope(session)
        assert socket.assigns.locale == Fretmonk.Languages.default()
      end
    end

    test "a revoked token assigns nil instead of redirecting" do
      user = Fretmonk.AccountsFixtures.user_fixture()
      token = Fretmonk.AccountsFixtures.session_token_fixture(user)
      Repo.delete_all(UserSession)

      socket = mount_scope(%{"user_token" => token, "visitor_locale" => "pt-BR"})

      assert socket.assigns.current_scope == nil
      assert socket.redirected == nil
    end

    test "a valid token assigns the scope and the account language" do
      user = Fretmonk.AccountsFixtures.user_fixture()
      token = Fretmonk.AccountsFixtures.session_token_fixture(user)

      socket = mount_scope(%{"user_token" => token, "visitor_locale" => "xx"})

      assert %Accounts.Scope{user: %{id: id}} = socket.assigns.current_scope
      assert id == user.id
      assert socket.assigns.locale == user.locale
    end

    test "a valid token is revalidated on every event" do
      user = Fretmonk.AccountsFixtures.user_fixture()
      token = Fretmonk.AccountsFixtures.session_token_fixture(user)
      socket = mount_scope(%{"user_token" => token})

      assert {:cont, _} = event(socket, "anything", %{})

      Repo.delete_all(UserSession)
      assert {:halt, socket} = event(socket, "anything", %{})
      assert {:redirect, %{to: "/sign-in" <> _}} = socket.redirected
    end

    test "the account-menu events are ignored for a visitor" do
      socket = mount_scope(%{})
      before = Repo.all(Fretmonk.Accounts.User)

      for {name, params} <- [
            {"theme:set", %{"theme" => "dark", "seq" => 1}},
            {"language:set", %{"language" => "en", "seq" => 2}},
            {"session_end_animation:set", %{"enabled" => false, "seq" => 3}},
            {"welcome:seen", %{}}
          ] do
        assert {:halt, %{ok: false}, returned} = event(socket, name, params)
        assert returned.assigns.current_scope == nil
      end

      assert Repo.all(Fretmonk.Accounts.User) == before
    end

    test "other events pass through for a visitor" do
      assert {:cont, _} = event(mount_scope(%{}), "copy", %{})
    end
  end
end

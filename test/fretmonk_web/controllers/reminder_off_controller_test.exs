defmodule FretmonkWeb.ReminderOffControllerTest do
  use FretmonkWeb.ConnCase, async: false

  alias Fretmonk.Reminders

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]

  setup do
    user = user_fixture()
    scope = scope_fixture(user)
    {:ok, settings} = Reminders.save(scope, %{"enabled" => "true"}, "America/Sao_Paulo")
    path = "/reminders/off/" <> Base.url_encode64(settings.unsubscribe_token, padding: false)
    %{user: user, scope: scope, settings: settings, path: path}
  end

  defp set_locale(user, locale) do
    user |> Fretmonk.Accounts.User.locale_changeset(%{locale: locale}) |> Fretmonk.Repo.update!()
  end

  describe "GET /reminders/off/:token" do
    test "turns reminders off and confirms in the account language", %{
      conn: conn,
      user: user,
      scope: scope,
      path: path
    } do
      set_locale(user, "en-US")
      conn = get(conn, path)

      assert html_response(conn, 200)
      refute Reminders.get_settings(scope).enabled
      assert element?(conn, "#reminders-off-title")
      assert element?(conn, "#reminders-off-text")
      assert element?(conn, ~s|#reminders-off-open[href="/account/reminders"]|)
      assert conn.resp_body =~ "Reminders are off"
    end

    test "answers in Portuguese for a Portuguese account", %{conn: conn, user: user, path: path} do
      set_locale(user, "pt-BR")
      conn = get(conn, path)

      assert html_response(conn, 200) =~ ~s|lang="pt-BR"|
      assert element?(conn, "#reminders-off-title")
      refute conn.resp_body =~ "Reminders are off"
    end

    test "a repeat gives the identical page", %{conn: conn, path: path} do
      first = conn |> get(path) |> html_response(200)
      second = build_conn() |> get(path) |> html_response(200)

      assert strip_csrf(first) == strip_csrf(second)
    end

    test "an older email link turns reminders off again", %{
      conn: conn,
      scope: scope,
      path: path
    } do
      assert conn |> get(path) |> html_response(200)
      {:ok, _} = Reminders.save(scope, %{"enabled" => "true"}, nil)
      assert Reminders.get_settings(scope).enabled

      assert build_conn() |> get(path) |> html_response(200)
      refute Reminders.get_settings(scope).enabled
    end

    test "a malformed or unknown token gets the neutral page", %{scope: scope} do
      for token <- [
            "garbled",
            "AAAA",
            Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
          ] do
        conn = get(build_conn(), "/reminders/off/" <> token)

        assert html_response(conn, 200)
        assert element?(conn, "#reminders-off-invalid-title")
        assert element?(conn, "#reminders-off-invalid-body")
        assert element?(conn, ~s|#reminders-off-sign-in[href*="/sign-in"]|)
        refute element?(conn, "#reminders-off-title")
      end

      assert Reminders.get_settings(scope).enabled
    end

    test "writes no session and renders no account data", %{
      conn: conn,
      user: user,
      path: path
    } do
      conn = get(conn, path)
      body = html_response(conn, 200)

      assert get_session(conn, :user_token) == nil
      refute body =~ user.email
      refute body =~ "America/Sao_Paulo"
      refute body =~ "19:00"
      refute conn.assigns.current_scope
    end

    test "sets the privacy headers", %{conn: conn, path: path} do
      conn = get(conn, path)

      assert ["no-referrer"] = get_resp_header(conn, "referrer-policy")
      assert ["noindex"] = get_resp_header(conn, "x-robots-tag")
      assert ["no-store, private"] = get_resp_header(conn, "cache-control")
    end

    test "sets the same headers on the neutral page", %{conn: conn} do
      conn = get(conn, "/reminders/off/garbled")

      assert ["no-referrer"] = get_resp_header(conn, "referrer-policy")
      assert ["noindex"] = get_resp_header(conn, "x-robots-tag")
      assert ["no-store, private"] = get_resp_header(conn, "cache-control")
    end

    test "a signed-in visitor sees the same result", %{path: path, user: user, scope: scope} do
      conn = build_conn() |> log_in_user(user) |> get(path)

      assert html_response(conn, 200)
      assert element?(conn, "#reminders-off-title")
      refute Reminders.get_settings(scope).enabled
    end
  end

  describe "POST /reminders/off/:token (one click)" do
    test "turns reminders off with an empty 200", %{conn: conn, scope: scope, path: path} do
      conn = post(conn, path, %{"List-Unsubscribe" => "One-Click"})

      assert response(conn, 200) == ""
      refute Reminders.get_settings(scope).enabled
    end

    test "answers the same for a token matching nothing", %{conn: conn} do
      unknown = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)

      assert conn |> post("/reminders/off/" <> unknown) |> response(200) == ""
      assert build_conn() |> post("/reminders/off/garbled") |> response(200) == ""
    end

    test "needs no CSRF token and starts no session", %{conn: conn, path: path} do
      conn =
        conn
        |> put_private(:plug_skip_csrf_protection, false)
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> post(path, "List-Unsubscribe=One-Click")

      assert response(conn, 200) == ""
      assert get_resp_header(conn, "set-cookie") == []
    end
  end

  defp element?(conn, selector) do
    conn.resp_body |> LazyHTML.from_document() |> LazyHTML.query(selector) |> Enum.any?()
  end

  defp strip_csrf(html), do: Regex.replace(~r/csrf[^"]*"[^"]*"/i, html, "")
end

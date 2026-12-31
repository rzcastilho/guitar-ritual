defmodule FretmonkWeb.SessionControllerTest do
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query, only: [from: 2]
  import ExUnit.CaptureLog

  alias Fretmonk.Accounts
  alias Fretmonk.Repo
  alias FretmonkWeb.Endpoint

  setup %{conn: conn} do
    user = user_fixture()
    token = session_token_fixture(user)

    conn =
      conn
      |> Phoenix.ConnTest.init_test_session(%{})
      |> Plug.Conn.put_session(:user_token, token)
      |> Plug.Conn.put_session(:live_socket_id, Accounts.live_socket_id(token))

    %{conn: conn, user: user, token: token}
  end

  describe "DELETE /sign-out" do
    test "deletes only this session, disconnects its sockets and redirects without flash",
         %{conn: conn, user: user, token: token} do
      other = session_token_fixture(user)
      Endpoint.subscribe(Accounts.live_socket_id(token))

      conn = delete(conn, ~p"/sign-out")

      assert redirected_to(conn) == ~p"/sign-in"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) == nil
      assert Phoenix.Flash.get(conn.assigns.flash, :error) == nil
      assert Accounts.fetch_scope_by_token(token) == nil
      assert Accounts.fetch_scope_by_token(other)
      assert_receive %Phoenix.Socket.Broadcast{event: "disconnect"}
      assert Repo.aggregate(Fretmonk.Accounts.UserSession, :count) == 1
    end

    test "drops the cookie session so the browser is signed out", %{conn: conn} do
      conn = delete(conn, ~p"/sign-out")
      conn = conn |> recycle() |> get(~p"/plan")

      assert redirected_to(conn) =~ "/sign-in"
      assert conn.assigns.current_scope == nil
    end

    test "a session row removed by a sign-in method removal sends the browser to sign-in (067)",
         %{conn: conn, user: user} do
      Repo.delete_all(from(s in Fretmonk.Accounts.UserSession, where: s.user_id == ^user.id))

      conn = get(conn, ~p"/plan")

      assert redirected_to(conn) =~ "/sign-in"
      assert conn.assigns.current_scope == nil
    end

    test "is idempotent when signed out" do
      conn = Plug.Test.init_test_session(build_conn(), %{}) |> delete(~p"/sign-out")
      assert redirected_to(conn) == ~p"/sign-in"
    end

    test "is idempotent for an already revoked token", %{conn: conn, token: token} do
      Accounts.delete_session(token)
      conn = delete(conn, ~p"/sign-out")
      assert redirected_to(conn) == ~p"/sign-in"
    end

    test "is CSRF protected", %{conn: conn, token: token} do
      # The rejected request is rendered as a 403, which the error views do not
      # define a template for; either way the session must survive.
      assert_raise ArgumentError, ~r/403/, fn ->
        conn |> Plug.Conn.put_private(:plug_skip_csrf_protection, false) |> delete(~p"/sign-out")
      end

      assert Accounts.fetch_scope_by_token(token)
    end

    test "logs the user id only", %{conn: conn, user: user} do
      previous = Logger.level()
      Logger.configure(level: :info)
      on_exit(fn -> Logger.configure(level: previous) end)

      log = capture_log([level: :info], fn -> delete(conn, ~p"/sign-out") end)

      assert log =~ "sign_out"
      refute log =~ user.email
    end
  end
end

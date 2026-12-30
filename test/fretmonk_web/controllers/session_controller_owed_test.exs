defmodule FretmonkWeb.SessionControllerOwedTest do
  use FretmonkWeb.ConnCase, async: false

  alias Fretmonk.Accounts

  setup %{conn: conn} do
    user = user_fixture()
    token = session_token_fixture(user)

    conn =
      conn
      |> Phoenix.ConnTest.init_test_session(%{})
      |> Plug.Conn.put_session(:user_token, token)
      |> Plug.Conn.put_session(:live_socket_id, Accounts.live_socket_id(token))
      |> Plug.Conn.put_req_header("accept", "application/json")

    %{conn: conn, token: token}
  end

  describe "POST /sign-out/device" do
    test "204 deletes the session token and later requests are signed out", %{
      conn: conn,
      token: token
    } do
      conn =
        conn
        |> put_req_header("x-fretmonk-sign-out", "owed")
        |> put_req_header("sec-fetch-site", "same-origin")
        |> post(~p"/sign-out/device")

      assert response(conn, 204) == ""
      assert Accounts.fetch_scope_by_token(token) == nil

      conn = conn |> recycle() |> put_req_header("accept", "text/html") |> get(~p"/plan")
      assert redirected_to(conn) =~ "/sign-in"
    end

    test "204 again when there is no session (idempotent)", %{conn: conn} do
      conn = put_req_header(conn, "x-fretmonk-sign-out", "owed")

      assert conn |> post(~p"/sign-out/device") |> response(204)

      anonymous =
        build_conn()
        |> Phoenix.ConnTest.init_test_session(%{})
        |> put_req_header("accept", "application/json")
        |> put_req_header("x-fretmonk-sign-out", "owed")

      assert anonymous |> post(~p"/sign-out/device") |> response(204)
    end

    test "403 without the owed header, session kept", %{conn: conn, token: token} do
      conn = post(conn, ~p"/sign-out/device")

      assert response(conn, 403) == ""
      assert Accounts.fetch_scope_by_token(token)
    end

    test "403 when the request is cross-site, session kept", %{conn: conn, token: token} do
      conn =
        conn
        |> put_req_header("x-fretmonk-sign-out", "owed")
        |> put_req_header("sec-fetch-site", "cross-site")
        |> post(~p"/sign-out/device")

      assert response(conn, 403) == ""
      assert Accounts.fetch_scope_by_token(token)
    end
  end
end

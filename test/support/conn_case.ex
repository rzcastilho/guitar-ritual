defmodule FretmonkWeb.ConnCase do
  @moduledoc """
  This module defines the test case to be used by
  tests that require setting up a connection.

  Such tests rely on `Phoenix.ConnTest` and also
  import other functionality to make it easier
  to build common data structures and query the data layer.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use FretmonkWeb.ConnCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      # The default endpoint for testing
      @endpoint FretmonkWeb.Endpoint

      use FretmonkWeb, :verified_routes

      # Import conveniences for testing with connections
      import Plug.Conn
      import Phoenix.ConnTest
      import FretmonkWeb.ConnCase
      import Fretmonk.AccountsFixtures
    end
  end

  setup tags do
    Fretmonk.DataCase.setup_sandbox(tags)
    # Existing tests assert Portuguese; browsers with no language header would now get English.
    conn =
      Phoenix.ConnTest.build_conn()
      |> Plug.Conn.put_req_header("accept-language", "pt-BR")
      |> Map.put(:remote_ip, unique_remote_ip())

    {:ok, conn: conn}
  end

  @doc """
  A client address no other test uses, so the plan-page rate limit (spec 059), which is shared by
  the whole node, never counts one test's openings against another's.
  """
  def unique_remote_ip do
    n = System.unique_integer([:positive])

    {10, Bitwise.band(Bitwise.bsr(n, 16), 255), Bitwise.band(Bitwise.bsr(n, 8), 255),
     Bitwise.band(n, 255)}
  end

  @doc """
  Setup helper: creates a user and signs the test connection in.

      setup :register_and_sign_in
  """
  def register_and_sign_in(%{conn: conn} = context) do
    user = Fretmonk.AccountsFixtures.user_fixture(context[:identity] || %{})
    %{conn: log_in_user(conn, user), user: user}
  end

  @doc "Puts a fresh session token of `user` in the test session cookie."
  def log_in_user(conn, user) do
    token = Fretmonk.AccountsFixtures.session_token_fixture(user)

    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session(:user_token, token)
    |> Plug.Conn.put_session(:live_socket_id, Fretmonk.Accounts.live_socket_id(token))
  end
end

defmodule FretmonkWeb.DataExportControllerTest do
  use FretmonkWeb.ConnCase, async: false

  setup :register_and_sign_in

  setup do
    previous = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: previous) end)
  end

  # ConnTest skips CSRF by default; the endpoint under test enforces it.
  setup %{conn: conn} do
    token = Plug.CSRFProtection.get_csrf_token()
    state = Plug.CSRFProtection.dump_state()

    conn =
      conn
      |> put_private(:plug_skip_csrf_protection, false)
      |> put_session("_csrf_token", state)
      |> put_req_header("x-csrf-token", token)

    {:ok, conn: conn}
  end

  test "a signed-in POST downloads the file with the download headers", %{conn: conn} do
    conn = post(conn, ~p"/account/export")

    assert response(conn, 200)
    assert ["application/json; charset=utf-8"] = get_resp_header(conn, "content-type")
    assert ["no-store, private"] = get_resp_header(conn, "cache-control")
    assert ["nosniff"] = get_resp_header(conn, "x-content-type-options")

    assert [disposition] = get_resp_header(conn, "content-disposition")
    assert disposition =~ ~r/\Aattachment; filename="fretmonk-data-\d{4}-\d{2}-\d{2}\.json"\z/

    assert %{"format_version" => 1, "exercises" => []} = Jason.decode!(conn.resp_body)
  end

  test "extra params and path segments are ignored", %{conn: conn, user: user} do
    conn = post(conn, ~p"/account/export?user_id=#{Ecto.UUID.generate()}", %{"user_id" => "x"})

    assert %{"account" => %{"email" => email}} = Jason.decode!(response(conn, 200))
    assert email == user.email
  end

  test "a GET on the path does not return a file", %{conn: conn} do
    conn = get(conn, ~p"/account/export")

    refute get_resp_header(conn, "content-disposition") != []
    refute conn.resp_body =~ "format_version"
  end

  describe "ownership" do
    test "signed-out POST is 401 JSON with no-store and no data" do
      conn =
        Phoenix.ConnTest.build_conn()
        |> Phoenix.ConnTest.init_test_session(%{})
        |> put_private(:plug_skip_csrf_protection, false)
        |> put_session("_csrf_token", Plug.CSRFProtection.dump_state())
        |> put_req_header("x-csrf-token", Plug.CSRFProtection.get_csrf_token())
        |> post(~p"/account/export")

      assert %{"status" => "unauthorized"} = json_response(conn, 401)
      assert ["no-store"] = get_resp_header(conn, "cache-control")
      assert get_resp_header(conn, "content-disposition") == []
    end

    test "a POST without a CSRF token is 403 with no data", %{conn: conn} do
      conn =
        conn
        |> delete_req_header("x-csrf-token")
        |> put_req_header("accept", "application/json")

      {403, _headers, body} = assert_error_sent 403, fn -> post(conn, ~p"/account/export") end
      refute body =~ "format_version"
    end

    test "a user_id in params, body or query is ignored", %{conn: conn, user: user} do
      other = Fretmonk.AccountsFixtures.user_fixture()

      conn = post(conn, ~p"/account/export?user_id=#{other.id}", %{"user_id" => other.id})

      assert %{"account" => %{"email" => email}} = Jason.decode!(response(conn, 200))
      assert email == user.email
      refute conn.resp_body =~ other.email
    end
  end

  describe "a request cannot claim another tier or limit (057, FR-012)" do
    import Ecto.Query, only: [from: 2]

    defp export_without_clock(conn, opts \\ []) do
      conn =
        conn
        |> then(
          &Enum.reduce(opts[:headers] || [], &1, fn {k, v}, c -> put_req_header(c, k, v) end)
        )
        |> then(
          &Enum.reduce(opts[:cookies] || [], &1, fn {k, v}, c -> put_req_cookie(c, k, v) end)
        )
        |> post(opts[:path] || ~p"/account/export", opts[:body] || %{})

      conn |> response(200) |> Jason.decode!() |> Map.delete("generated_at")
    end

    test "a forged tier in query, body, header or cookie changes nothing and stores nothing",
         %{conn: conn, user: user} do
      Fretmonk.Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^user.id),
        set: [tier: :free]
      )

      plain = export_without_clock(conn)

      forged =
        export_without_clock(conn,
          path: ~p"/account/export?tier=pro&limit=999",
          body: %{"tier" => "pro", "limit" => 999, "account" => %{"tier" => "pro"}},
          headers: [{"x-tier", "pro"}, {"x-limit", "999"}],
          cookies: [{"tier", "pro"}, {"limit", "999"}]
        )

      assert forged == plain
      refute get_in(forged, ["account", "tier"]) == "pro"
      assert Fretmonk.Repo.reload!(user).tier == :free
    end
  end

  describe "failure" do
    import ExUnit.CaptureLog

    alias Fretmonk.Exercises.FaultInjection

    test "an injected failure is a 500 JSON with no-store, and the next request succeeds",
         %{conn: conn, user: user} do
      FaultInjection.fail_next!(:data_export, user.id)

      log =
        capture_log(fn ->
          failed = post(conn, ~p"/account/export")

          assert %{"status" => "unavailable"} = json_response(failed, 500)
          assert ["no-store"] = get_resp_header(failed, "cache-control")
          assert get_resp_header(failed, "content-disposition") == []
        end)

      assert log =~ "data_export failed user_id=#{user.id}"
      refute log =~ "format_version"
      refute log =~ user.email

      assert %{"format_version" => 1} =
               Jason.decode!(response(post(conn, ~p"/account/export"), 200))
    end

    test "a success logs only the size and timing, never the body", %{conn: conn, user: user} do
      log = capture_log([level: :info], fn -> post(conn, ~p"/account/export") end)

      assert log =~ ~r/data_export generated user_id=#{user.id} bytes=\d+ ms=\d+/
      refute log =~ "format_version"
    end
  end
end

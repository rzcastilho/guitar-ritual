defmodule FretmonkWeb.AuthControllerTest do
  # Not async: the log tests lower the global logger level
  use FretmonkWeb.ConnCase, async: false

  import ExUnit.CaptureLog

  @moduletag :capture_log

  alias Fretmonk.Accounts.{User, UserSession}
  alias Fretmonk.Repo

  @persona %{
    "sub" => "sim-0001",
    "name" => "Ana Simulada",
    "email" => "ana@example.test",
    "picture" => "https://example.test/ana.png"
  }

  # Starts an attempt in the popup and answers the simulator's consent screen.
  # Returns the connection (with its cookies) positioned on the callback redirect.
  defp consent(conn, overrides \\ %{}, start_params \\ %{}) do
    conn = get(conn, ~p"/auth/google", start_params)
    authorize = conn |> redirected_to() |> URI.parse()
    request = URI.decode_query(authorize.query)

    params =
      @persona
      |> Map.merge(Map.take(request, ~w(client_id redirect_uri state nonce code_challenge)))
      |> Map.put("action", "continue")
      |> Map.merge(overrides)

    conn |> recycle() |> post(~p"/__simulated_google/authorize", params)
  end

  defp callback(conn), do: conn |> recycle() |> get(redirected_to(conn))

  defp outcome(conn) do
    doc = conn |> html_response(200) |> LazyHTML.from_document()
    [root] = doc |> LazyHTML.query("#sign-in-outcome") |> Enum.to_list()
    root
  end

  defp attribute(root, name), do: root |> LazyHTML.attribute(name) |> List.first()

  defp counts, do: {Repo.aggregate(User, :count), Repo.aggregate(UserSession, :count)}

  describe "outcome page shell" do
    test "has a brand-only top bar and a centered main", %{conn: conn} do
      doc =
        conn
        |> get(~p"/auth/google/callback", %{"error" => "access_denied"})
        |> html_response(200)
        |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#top-bar #brand-lockup") |> Enum.count() == 1

      assert doc
             |> LazyHTML.query("main#main.page-main-centered #sign-in-outcome")
             |> Enum.count() == 1
    end

    test "the no-script continue link returns to the sign-in screen with the outcome", %{
      conn: conn
    } do
      doc =
        conn
        |> get(~p"/auth/google/callback", %{"error" => "access_denied"})
        |> html_response(200)
        |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#sign-in-outcome-continue") |> LazyHTML.attribute("href") ==
               ["/sign-in?outcome=failed"]
    end
  end

  describe "GET /auth/google" do
    test "stores a single-use attempt and sends the popup to the provider", %{conn: conn} do
      conn = get(conn, ~p"/auth/google", %{"return_to" => "/practice"})

      location = conn |> redirected_to() |> URI.parse()
      query = URI.decode_query(location.query)
      attempt = get_session(conn, "sign_in_attempt")

      assert location.path == "/__simulated_google/authorize"
      assert query["state"] == attempt["state"]
      assert query["nonce"] == attempt["nonce"]
      assert byte_size(attempt["state"]) == 43
      assert byte_size(attempt["nonce"]) == 43
      assert byte_size(attempt["verifier"]) == 86
      assert attempt["return_to"] == "/practice"
      assert is_integer(attempt["started_at"])

      assert query["code_challenge"] ==
               Base.url_encode64(:crypto.hash(:sha256, attempt["verifier"]), padding: false)

      assert get_resp_header(conn, "cache-control") == ["no-store"]
    end

    test "drops a return_to that is not an internal path", %{conn: conn} do
      conn = get(conn, ~p"/auth/google", %{"return_to" => "//evil.example"})
      assert get_session(conn, "sign_in_attempt")["return_to"] == nil
    end

    test "a new attempt replaces the previous one", %{conn: conn} do
      first = get(conn, ~p"/auth/google")
      second = first |> recycle() |> get(~p"/auth/google")

      refute get_session(first, "sign_in_attempt")["state"] ==
               get_session(second, "sign_in_attempt")["state"]
    end
  end

  describe "GET /auth/google/callback on success" do
    test "creates the account and a session and reports success", %{conn: conn} do
      conn = conn |> consent() |> callback()

      root = outcome(conn)
      assert attribute(root, "data-outcome") == "success"
      assert attribute(root, "data-destination") == "/plan"

      assert [user] = Repo.all(User)
      assert user.provider_uid == "sim-0001"
      assert user.name == "Ana Simulada"
      assert user.email == "ana@example.test"
      assert user.photo_url == "https://example.test/ana.png"
      assert Repo.aggregate(UserSession, :count) == 1

      token = get_session(conn, "user_token")
      assert is_binary(token)
      assert get_session(conn, "live_socket_id") == Fretmonk.Accounts.live_socket_id(token)
      assert get_session(conn, "sign_in_attempt") == nil

      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert get_resp_header(conn, "cross-origin-opener-policy") == ["same-origin-allow-popups"]
    end

    test "the browser can then open the Plan", %{conn: conn} do
      conn = conn |> consent() |> callback() |> recycle() |> get(~p"/plan")
      assert html_response(conn, 200)
    end

    test "reports the sanitised return_to as the destination", %{conn: conn} do
      conn = conn |> consent(%{}, %{"return_to" => "/practice"}) |> callback()
      assert conn |> outcome() |> attribute("data-destination") == "/practice"
    end

    test "returns to a shared plan page, filters included, for a new account", %{conn: conn} do
      plan_path = "/gallery/plans/week?level=beginner"

      conn = conn |> consent(%{}, %{"return_to" => plan_path}) |> callback()

      assert conn |> outcome() |> attribute("data-destination") == plan_path
      assert Repo.aggregate(User, :count) == 1
    end

    test "returns to a shared plan page for an existing account", %{conn: conn} do
      Fretmonk.AccountsFixtures.user_fixture(%{
        sub: "sim-0001",
        email: "ana@example.test"
      })

      plan_path = "/gallery/publications/0f0e0d0c-0b0a-4000-8000-000000000000"

      conn = conn |> consent(%{}, %{"return_to" => plan_path}) |> callback()

      assert conn |> outcome() |> attribute("data-destination") == plan_path
      assert Repo.aggregate(User, :count) == 1
    end

    test "an external return_to ends at the Plan", %{conn: conn} do
      conn = conn |> consent(%{}, %{"return_to" => "https://evil.example/plan"}) |> callback()
      assert conn |> outcome() |> attribute("data-destination") == "/plan"
    end

    test "never shows the user's data in the popup", %{conn: conn} do
      html = conn |> consent() |> callback() |> html_response(200)
      refute html =~ "ana@example.test"
      refute html =~ "Ana Simulada"
    end
  end

  describe "GET /auth/google/callback rejects the attempt" do
    defp assert_failed(conn) do
      assert conn |> outcome() |> attribute("data-outcome") == "failed"
      assert get_session(conn, "user_token") == nil
      assert counts() == {0, 0}
    end

    test "a state that does not match", %{conn: conn} do
      conn = conn |> consent(%{"tamper_state" => "1"}) |> callback()
      assert_failed(conn)
    end

    test "a callback without a state", %{conn: conn} do
      conn = conn |> consent() |> recycle() |> get(~p"/auth/google/callback", %{"code" => "x"})
      assert_failed(conn)
    end

    test "a callback replayed after it was consumed", %{conn: conn} do
      conn = consent(conn)
      first = callback(conn)
      assert first |> outcome() |> attribute("data-outcome") == "success"
      assert counts() == {1, 1}

      # The attempt is gone, so the same answer replayed on a fresh browser state fails.
      replay = conn |> recycle() |> init_test_session(%{}) |> get(redirected_to(conn))
      assert replay |> outcome() |> attribute("data-outcome") == "failed"
      assert counts() == {1, 1}
    end

    test "a second use of the same attempt in the same browser", %{conn: conn} do
      conn = consent(conn)
      first = callback(conn)
      second = first |> recycle() |> get(redirected_to(conn))
      assert second |> outcome() |> attribute("data-outcome") == "failed"
      assert counts() == {1, 1}
    end

    test "no attempt in the session", %{conn: conn} do
      conn = get(conn, ~p"/auth/google/callback", %{"code" => "x", "state" => "y"})
      assert_failed(conn)
    end

    test "an attempt older than ten minutes", %{conn: conn} do
      attempt = %{
        "state" => "s",
        "verifier" => "v",
        "nonce" => "n",
        "return_to" => nil,
        "started_at" => System.os_time(:second) - 601
      }

      conn =
        conn
        |> init_test_session(%{"sign_in_attempt" => attempt})
        |> get(~p"/auth/google/callback", %{"code" => "x", "state" => "s"})

      assert_failed(conn)
    end

    test "a code the provider does not know", %{conn: conn} do
      conn = get(conn, ~p"/auth/google")
      state = get_session(conn, "sign_in_attempt")["state"]

      conn =
        conn
        |> recycle()
        |> get(~p"/auth/google/callback", %{"code" => "unknown", "state" => state})

      assert_failed(conn)
    end
  end

  # Collects the sign-in log events of the test process, with their metadata.
  @doc false
  def log(%{meta: %{pid: pid}} = event, %{config: %{pid: pid}}), do: send(pid, {:logged, event})
  def log(_event, _config), do: :ok

  defp watch_logs do
    id = :"auth_logs_#{System.unique_integer([:positive])}"
    :ok = :logger.add_handler(id, __MODULE__, %{config: %{pid: self()}, filters: [], level: :all})
    on_exit(fn -> :logger.remove_handler(id) end)
    previous = Logger.level()
    Logger.configure(level: :info)
    on_exit(fn -> Logger.configure(level: previous) end)
  end

  defp logged_events(acc \\ []) do
    receive do
      {:logged, event} -> logged_events([event | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp sign_in_outcomes do
    for %{meta: %{event: "sign_in"} = meta} <- logged_events(), do: {meta.outcome, meta[:user_id]}
  end

  describe "the callback is kept out of search results" do
    test "a success carries X-Robots-Tag noindex", %{conn: conn} do
      conn = conn |> consent() |> callback()

      assert conn |> outcome() |> attribute("data-outcome") == "success"
      assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
    end

    test "a canceled attempt carries it", %{conn: conn} do
      conn = conn |> consent(%{"action" => "decline"}) |> callback()

      assert conn |> outcome() |> attribute("data-outcome") == "canceled"
      assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
    end

    test "a provider error carries it", %{conn: conn} do
      conn = conn |> consent(%{"action" => "fail"}) |> callback()

      assert conn |> outcome() |> attribute("data-outcome") == "failed"
      assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
    end

    test "a rejected attempt carries it", %{conn: conn} do
      conn = conn |> consent(%{"tamper_state" => "1"}) |> callback()

      assert conn |> outcome() |> attribute("data-outcome") == "failed"
      assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
    end

    test "a callback with no attempt in the session carries it", %{conn: conn} do
      conn = get(conn, ~p"/auth/google/callback", %{"state" => "x", "code" => "y"})

      assert conn |> outcome() |> attribute("data-outcome") == "failed"
      assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
    end
  end

  describe "GET /auth/google/callback outcomes" do
    setup do
      watch_logs()
      :ok
    end

    test "declining is canceled, uncounted and writes nothing", %{conn: conn} do
      conn = conn |> consent(%{"action" => "decline"}) |> callback()

      assert conn |> outcome() |> attribute("data-outcome") == "canceled"
      assert get_session(conn, "user_token") == nil
      assert counts() == {0, 0}
      assert sign_in_outcomes() == [{"canceled", nil}]
    end

    test "a provider error is failed and counted as provider_error", %{conn: conn} do
      conn = conn |> consent(%{"action" => "fail"}) |> callback()

      assert conn |> outcome() |> attribute("data-outcome") == "failed"
      assert counts() == {0, 0}
      assert sign_in_outcomes() == [{"provider_error", nil}]
    end

    test "a tampered state is failed and counted as rejected", %{conn: conn} do
      conn = conn |> consent(%{"tamper_state" => "1"}) |> callback()

      assert conn |> outcome() |> attribute("data-outcome") == "failed"
      assert sign_in_outcomes() == [{"rejected", nil}]
    end

    test "an identity without an email is failed as account_error, with no writes", %{conn: conn} do
      conn = conn |> consent(%{"omit_email" => "true"}) |> callback()

      assert conn |> outcome() |> attribute("data-outcome") == "failed"
      assert get_session(conn, "user_token") == nil
      assert counts() == {0, 0}
      assert sign_in_outcomes() == [{"account_error", nil}]
    end

    test "a success is logged with the user id only", %{conn: conn} do
      conn |> consent() |> callback()

      assert [{"success", user_id}] = sign_in_outcomes()
      assert [%User{id: ^user_id}] = Repo.all(User)
    end

    test "every outcome counted as a failure reaches the monitor, a cancel does not", %{
      conn: conn
    } do
      before = :sys.get_state(Fretmonk.Accounts.SignInMonitor).failures |> :queue.len()

      conn |> consent(%{"action" => "decline"}) |> callback()

      assert :sys.get_state(Fretmonk.Accounts.SignInMonitor).failures |> :queue.len() ==
               before

      conn |> consent(%{"action" => "fail"}) |> callback()

      assert :sys.get_state(Fretmonk.Accounts.SignInMonitor).failures |> :queue.len() ==
               before + 1
    end
  end

  describe "log content (FR-021)" do
    setup do
      watch_logs()
      :ok
    end

    test "no persona data or protocol secret is logged for any outcome", %{conn: conn} do
      log =
        capture_log([level: :info], fn ->
          conn |> consent() |> callback()
          conn |> consent(%{"action" => "decline"}) |> callback()
          conn |> consent(%{"action" => "fail"}) |> callback()
          conn |> consent(%{"tamper_state" => "1"}) |> callback()
          conn |> consent(%{"omit_email" => "true"}) |> callback()
        end)

      events = logged_events()
      assert length(for %{meta: %{event: "sign_in"}} <- events, do: true) == 5

      everything = log <> inspect(events, limit: :infinity, printable_limit: :infinity)

      for secret <- [
            "ana@example.test",
            "Ana Simulada",
            "sim-0001",
            "https://example.test/ana.png"
          ] do
        refute everything =~ secret
      end

      allowed = [:event, :outcome, :user_id]

      for %{meta: %{event: "sign_in"} = meta} <- events do
        extra =
          meta
          |> Map.keys()
          |> Kernel.--(allowed)
          |> Enum.reject(&(&1 in ~w(pid time gl mfa file line domain application request_id)a))

        assert extra == []
      end
    end
  end
end

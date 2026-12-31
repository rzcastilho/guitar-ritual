defmodule FretmonkWeb.AuthControllerTest.ShiftedClock do
  @moduledoc false
  # A clock that runs `shift` seconds ahead; the controller tests age an attempt with it.
  def shift(seconds), do: Application.put_env(:fretmonk, :clock_shift, seconds)

  def utc_now,
    do: DateTime.add(DateTime.utc_now(), Application.get_env(:fretmonk, :clock_shift, 0))
end

defmodule FretmonkWeb.AuthControllerTest do
  # Not async: the log tests lower the global logger level
  use FretmonkWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Fretmonk.AccountsFixtures, only: [method_of: 2]

  @moduletag :capture_log

  setup do
    Application.put_env(:fretmonk, :clock, FretmonkWeb.AuthControllerTest.ShiftedClock)

    on_exit(fn ->
      Application.delete_env(:fretmonk, :clock)
      Application.delete_env(:fretmonk, :clock_shift)
    end)
  end

  alias Fretmonk.Accounts.{SignInMethod, SignInMethodNotice, SignInMethodProof, User, UserSession}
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
      assert method_of(user, :google).identifier == "sim-0001"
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

  describe "adding Google (intent=add, spec 067)" do
    import Fretmonk.AccountsFixtures, only: [user_with_methods: 2, user_by_method: 2]

    @methods_path "/account/sign-in-methods"

    setup %{conn: conn} do
      user = user_with_methods(:email, email: "e@example.com", name: "Chosen")
      conn = log_in_user(conn, user)
      %{conn: conn, user: user, token: get_session(conn, :user_token)}
    end

    defp start_add(conn), do: get(conn, ~p"/auth/google", %{"intent" => "add"})

    defp flash_of(conn), do: get_session(conn, "phoenix_flash")

    test "signed in: writes a proof bound to the session and an attempt carrying it", %{
      conn: conn,
      user: user
    } do
      conn = start_add(conn)
      attempt = get_session(conn, "sign_in_attempt")

      assert attempt["intent"] == "add"
      assert attempt["return_to"] == @methods_path
      assert is_binary(attempt["proof"])

      assert [proof] = Repo.all(SignInMethodProof)
      assert proof.kind == :add_google
      assert proof.user_id == user.id
      assert proof.token_hash == :crypto.hash(:sha256, attempt["proof"])
      assert proof.session_id
    end

    test "a return_to given with the intent is ignored", %{conn: conn} do
      conn = get(conn, ~p"/auth/google", %{"intent" => "add", "return_to" => "/practice"})
      assert get_session(conn, "sign_in_attempt")["return_to"] == @methods_path
    end

    test "signed out: the intent is ignored and no proof is written" do
      conn = Phoenix.ConnTest.build_conn() |> start_add()
      attempt = get_session(conn, "sign_in_attempt")

      refute Map.has_key?(attempt, "intent")
      refute Map.has_key?(attempt, "proof")
      assert Repo.all(SignInMethodProof) == []
    end

    test "an unknown intent is ignored", %{conn: conn} do
      conn = get(conn, ~p"/auth/google", %{"intent" => "other"})
      refute Map.has_key?(get_session(conn, "sign_in_attempt"), "proof")
      assert Repo.all(SignInMethodProof) == []
    end

    test "success adds Google to the signed-in account and signs nobody in", %{
      conn: conn,
      user: user,
      token: token
    } do
      conn = conn |> consent(%{}, %{"intent" => "add"}) |> callback()

      root = outcome(conn)
      assert attribute(root, "data-outcome") == "success"
      assert attribute(root, "data-destination") == @methods_path

      assert flash_of(conn) == %{"sign_in_methods" => "google_added"}
      assert get_session(conn, :user_token) == token
      assert get_session(conn, "sign_in_attempt") == nil

      assert user_by_method(:google, "sim-0001").id == user.id
      assert Repo.aggregate(User, :count) == 1
      assert Repo.aggregate(UserSession, :count) == 1
      assert Repo.all(SignInMethodProof) == []

      reloaded = Repo.reload!(user)
      assert reloaded.name == "Chosen"
      assert reloaded.photo_url == "https://example.test/ana.png"
      assert reloaded.email == "e@example.com"

      assert [%SignInMethodNotice{recipient: "e@example.com", method_kind: :google}] =
               Repo.all(SignInMethodNotice)
    end

    test "the screen shows the result after the popup closes", %{conn: conn} do
      import Phoenix.LiveViewTest

      conn = conn |> consent(%{}, %{"intent" => "add"}) |> callback() |> recycle()
      {:ok, view, _html} = live(conn, @methods_path)

      assert has_element?(view, "#sign-in-methods-status", "Google added")
      assert has_element?(view, "#sign-in-method-google[data-connected='true']")
    end

    test "leaving Google's sign-in unfinished adds nothing and says so", %{
      conn: conn,
      token: token
    } do
      conn = conn |> consent(%{"action" => "decline"}, %{"intent" => "add"}) |> callback()

      root = outcome(conn)
      assert attribute(root, "data-outcome") == "success"
      assert attribute(root, "data-destination") == @methods_path
      assert flash_of(conn) == %{"sign_in_methods" => "google_cancelled"}
      assert get_session(conn, :user_token) == token
      assert Repo.all(SignInMethodProof) == []
      assert Repo.aggregate(SignInMethod, :count) == 1
    end

    test "a Google identity of another account is refused; the browser stays signed in", %{
      conn: conn,
      token: token
    } do
      holder = user_with_methods(:google, sub: "sim-0001", google_email: "h@example.test")

      conn = conn |> consent(%{}, %{"intent" => "add"}) |> callback()

      assert flash_of(conn) == %{"sign_in_methods" => "google_taken"}
      assert attribute(outcome(conn), "data-destination") == @methods_path
      assert get_session(conn, :user_token) == token
      assert user_by_method(:google, "sim-0001").id == holder.id
      assert Repo.aggregate(User, :count) == 2
      assert Repo.all(SignInMethodNotice) == []
    end

    test "a refused Google identity signs the holder in nowhere and shows nothing about it", %{
      conn: conn,
      user: user,
      token: token
    } do
      holder =
        user_with_methods(:google,
          sub: "sim-0001",
          google_email: "holder.secret@example.test",
          name: "Holder Secret"
        )

      holder_before = Repo.reload!(holder)
      user_before = Repo.reload!(user)
      sessions = Repo.aggregate(UserSession, :count)

      conn = conn |> consent(%{}, %{"intent" => "add"}) |> callback()

      refute conn.resp_body =~ "Holder Secret"
      refute conn.resp_body =~ "holder.secret@example.test"
      assert flash_of(conn) == %{"sign_in_methods" => "google_taken"}
      # Still the asking account's browser: no session for the holder, none replaced.
      assert get_session(conn, :user_token) == token
      assert Repo.aggregate(UserSession, :count) == sessions
      assert Repo.reload!(holder) == holder_before
      assert Repo.reload!(user) == user_before
      assert is_nil(Repo.get_by(SignInMethod, user_id: user.id, kind: :google))
      assert Repo.all(SignInMethodProof) == []
    end

    test "an account that got Google meanwhile answers google_already", %{
      conn: conn,
      user: user
    } do
      conn = consent(conn, %{}, %{"intent" => "add"})

      Repo.insert!(%SignInMethod{
        user_id: user.id,
        kind: :google,
        identifier: "other-sub",
        email: "x@example.com",
        inserted_at: Fretmonk.Clock.utc_now(),
        updated_at: Fretmonk.Clock.utc_now()
      })

      conn = callback(conn)
      assert flash_of(conn) == %{"sign_in_methods" => "google_already"}
    end

    test "a missing proof falls back to the usual Google sign-in (FR-009)", %{
      conn: conn,
      user: user
    } do
      conn = consent(conn, %{}, %{"intent" => "add"})
      Repo.delete_all(SignInMethodProof)
      conn = callback(conn)

      assert attribute(outcome(conn), "data-outcome") == "success"
      assert flash_of(conn) == nil
      refute user_by_method(:google, "sim-0001").id == user.id
      assert Repo.aggregate(User, :count) == 2
    end

    test "an expired proof falls back to the usual Google sign-in (FR-009)", %{
      conn: conn,
      user: user
    } do
      conn = consent(conn, %{}, %{"intent" => "add"})

      Repo.update_all(SignInMethodProof,
        set: [expires_at: DateTime.add(Fretmonk.Clock.utc_now(), -1)]
      )

      conn = callback(conn)

      assert flash_of(conn) == nil
      refute user_by_method(:google, "sim-0001").id == user.id
    end

    test "a provider error discards the proof and adds nothing", %{conn: conn} do
      conn = conn |> consent(%{"action" => "fail"}, %{"intent" => "add"}) |> callback()

      assert attribute(outcome(conn), "data-outcome") == "failed"
      assert Repo.all(SignInMethodProof) == []
      assert Repo.aggregate(SignInMethod, :count) == 1
    end

    test "an attempt without a proof still ages out at ten minutes", %{conn: conn} do
      conn = consent(conn)
      FretmonkWeb.AuthControllerTest.ShiftedClock.shift(601)
      conn = callback(conn)

      assert attribute(outcome(conn), "data-outcome") == "failed"
    end

    test "an add return at minute 12 adds Google", %{conn: conn, user: user} do
      conn = consent(conn, %{}, %{"intent" => "add"})
      FretmonkWeb.AuthControllerTest.ShiftedClock.shift(12 * 60)
      conn = callback(conn)

      assert flash_of(conn) == %{"sign_in_methods" => "google_added"}
      assert user_by_method(:google, "sim-0001").id == user.id
    end

    test "at minute 16 nothing is added and the usual sign-in rules reject the attempt", %{
      conn: conn
    } do
      conn = consent(conn, %{}, %{"intent" => "add"})
      FretmonkWeb.AuthControllerTest.ShiftedClock.shift(16 * 60)
      conn = callback(conn)

      assert attribute(outcome(conn), "data-outcome") == "failed"
      assert user_by_method(:google, "sim-0001") == nil
      assert Repo.aggregate(User, :count) == 1
    end
  end

  describe "connecting an address (intent=connect, spec 067)" do
    import Fretmonk.AccountsFixtures, only: [user_with_methods: 2, user_by_method: 2]

    alias Fretmonk.Accounts.SignInMethods

    setup %{conn: conn} do
      holder = user_with_methods(:google, sub: "sim-0001", google_email: "ana@example.test")
      {:ok, proof} = SignInMethods.create_proof(:connect_email, holder.id, "ana@example.test")
      conn = Plug.Test.init_test_session(conn, %{"connect_proof" => proof})
      %{conn: conn, holder: holder, proof: proof}
    end

    defp start_connect(conn, params \\ %{}),
      do: get(conn, ~p"/auth/google", Map.put(params, "intent", "connect"))

    test "with the proof in the session the attempt carries it and keeps the destination", %{
      conn: conn,
      proof: proof
    } do
      conn = start_connect(conn, %{"return_to" => "/practice"})
      attempt = get_session(conn, "sign_in_attempt")

      assert attempt["intent"] == "connect"
      assert attempt["proof"] == proof
      assert attempt["return_to"] == "/practice"
    end

    test "without a proof in the session the intent is ignored" do
      conn = Phoenix.ConnTest.build_conn() |> start_connect()
      attempt = get_session(conn, "sign_in_attempt")

      refute Map.has_key?(attempt, "intent")
      refute Map.has_key?(attempt, "proof")
    end

    test "the holder's own Google sign-in connects the address and lands on the destination", %{
      conn: conn,
      holder: holder
    } do
      conn =
        conn |> consent(%{}, %{"intent" => "connect", "return_to" => "/practice"}) |> callback()

      root = outcome(conn)
      assert attribute(root, "data-outcome") == "success"
      assert attribute(root, "data-destination") == "/practice"

      assert %{"info" => info} = get_session(conn, "phoenix_flash")
      assert is_binary(info)
      assert get_session(conn, :user_token)
      assert get_session(conn, "connect_proof") == nil

      assert user_by_method(:email, "ana@example.test").id == holder.id
      assert Repo.aggregate(User, :count) == 1
      assert Repo.all(SignInMethodProof) == []
      assert Repo.all(SignInMethodNotice) == []
    end

    test "without a saved destination the Plan is the destination", %{conn: conn} do
      conn = conn |> consent(%{}, %{"intent" => "connect"}) |> callback()
      assert attribute(outcome(conn), "data-destination") == "/plan"
    end

    test "another Google account signs in, connects nothing and says why", %{
      conn: conn,
      holder: holder
    } do
      overrides = %{"sub" => "sim-9999", "email" => "other@example.test"}
      conn = conn |> consent(overrides, %{"intent" => "connect"}) |> callback()

      assert attribute(outcome(conn), "data-outcome") == "success"
      assert %{"error" => reason} = get_session(conn, "phoenix_flash")
      assert is_binary(reason)

      assert get_session(conn, :user_token)
      assert user_by_method(:email, "ana@example.test") == nil
      assert Repo.get_by(SignInMethod, user_id: holder.id, kind: :email) == nil
      assert Repo.all(SignInMethodProof) == []
      assert get_session(conn, "connect_proof") == nil
    end

    test "an account with another email is refused with its own reason", %{conn: conn} do
      Repo.delete_all(SignInMethod)
      Repo.delete_all(User)

      holder =
        user_with_methods(:both,
          sub: "sim-0001",
          google_email: "ana@example.test",
          email: "x@example.com"
        )

      {:ok, proof} = SignInMethods.create_proof(:connect_email, holder.id, "ana@example.test")
      conn = Plug.Test.init_test_session(conn, %{"connect_proof" => proof})

      conn = conn |> consent(%{}, %{"intent" => "connect"}) |> callback()

      assert %{"error" => _} = get_session(conn, "phoenix_flash")
      assert user_by_method(:email, "ana@example.test") == nil
      assert user_by_method(:email, "x@example.com").id == holder.id
    end

    test "an aged proof is refused", %{conn: conn} do
      conn = consent(conn, %{}, %{"intent" => "connect"})
      Repo.update_all(SignInMethodProof, set: [expires_at: ~U[2020-01-01 00:00:00Z]])
      conn = callback(conn)

      assert %{"error" => _} = get_session(conn, "phoenix_flash")
      assert user_by_method(:email, "ana@example.test") == nil
    end

    test "leaving Google's sign-in unfinished keeps the proof for another try", %{conn: conn} do
      conn = conn |> consent(%{"action" => "decline"}, %{"intent" => "connect"}) |> callback()

      assert attribute(outcome(conn), "data-outcome") == "canceled"
      assert [%SignInMethodProof{kind: :connect_email}] = Repo.all(SignInMethodProof)
      assert get_session(conn, :user_token) == nil
    end

    test "a Google sign-in with no link never adds an email method (FR-028)" do
      conn = Phoenix.ConnTest.build_conn() |> consent() |> callback()

      assert attribute(outcome(conn), "data-outcome") == "success"
      assert user_by_method(:email, "ana@example.test") == nil
      assert Repo.aggregate(SignInMethod, :count) == 1
    end
  end
end

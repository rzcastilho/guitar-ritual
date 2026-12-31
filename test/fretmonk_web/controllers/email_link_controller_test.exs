defmodule FretmonkWeb.EmailLinkControllerTest do
  use FretmonkWeb.ConnCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures

  alias Fretmonk.Accounts.{EmailSignIn, EmailSignInLink}
  alias Fretmonk.Accounts.Workers.DeliverSignInLink
  alias Fretmonk.Repo

  # Asks for a link through the page, runs the delivery job and returns the connection of the
  # browser that asked (its session holds the device nonce) and the raw token from the message.
  defp ask_for_link(conn, address, params \\ %{}) do
    conn = post(conn, ~p"/sign-in/email", Map.put(params, "email", address))
    assert redirected_to(conn, 303) == "/sign-in/email/sent"

    link = Repo.get_by!(EmailSignInLink, email: address)
    assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
    assert_received {:email, email}
    [_, token] = Regex.run(~r{/auth/email/open\?token=([A-Za-z0-9_%-]+)}, email.text_body)

    {recycle(conn), URI.decode_www_form(token)}
  end

  test "the browser that asked is signed in at the saved destination", %{conn: conn} do
    user = email_user_fixture("ana@example.com")
    {conn, token} = ask_for_link(conn, "ana@example.com", %{"return_to" => "/plan/week"})

    conn = get(conn, ~p"/auth/email/open?#{[token: token]}")

    assert redirected_to(conn) == "/plan/week"
    assert get_session(conn, :user_token)

    assert Fretmonk.Accounts.fetch_scope_by_token(get_session(conn, :user_token)).user.id ==
             user.id

    assert Repo.aggregate(EmailSignInLink, :count) == 0
  end

  test "without a saved destination the Plan is the destination", %{conn: conn} do
    email_user_fixture("ana@example.com")
    {conn, token} = ask_for_link(conn, "ana@example.com")

    assert redirected_to(get(conn, ~p"/auth/email/open?#{[token: token]}")) == "/plan"
  end

  test "an unsafe saved destination falls back to the Plan", %{conn: conn} do
    email_user_fixture("ana@example.com")
    {conn, token} = ask_for_link(conn, "ana@example.com")
    Repo.update_all(EmailSignInLink, set: [return_to: "https://evil.example/"])

    assert redirected_to(get(conn, ~p"/auth/email/open?#{[token: token]}")) == "/plan"
  end

  test "the link works once", %{conn: conn} do
    email_user_fixture("ana@example.com")
    {conn, token} = ask_for_link(conn, "ana@example.com")

    first = get(conn, ~p"/auth/email/open?#{[token: token]}")
    assert redirected_to(first) == "/plan"

    again = get(recycle(build_conn()), ~p"/auth/email/open?#{[token: token]}")
    refute get_session(again, :user_token)
  end

  test "a signed-in browser is sent on without using the link", %{conn: conn} do
    email_user_fixture("ana@example.com")
    {_asker, token} = ask_for_link(conn, "ana@example.com", %{"return_to" => "/plan/week"})

    %{conn: signed_in} = register_and_sign_in(%{conn: build_conn()})
    conn = get(signed_in, ~p"/auth/email/open?#{[token: token]}")

    assert redirected_to(conn) == "/plan/week"
    assert Repo.aggregate(EmailSignInLink, :count) == 1
    assert {:ok, _} = EmailSignIn.peek(token)
  end

  test "the response is private, never cached and not indexed", %{conn: conn} do
    email_user_fixture("ana@example.com")
    {conn, token} = ask_for_link(conn, "ana@example.com")

    conn = get(conn, ~p"/auth/email/open?#{[token: token]}")

    assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
    assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
    assert get_resp_header(conn, "cache-control") == ["no-store, private"]
  end

  describe "an address with no account" do
    test "the first use creates it and leads to the name step", %{conn: conn} do
      {conn, token} =
        ask_for_link(conn, "new@example.com", %{"return_to" => "/plan/week"})

      conn = get(conn, ~p"/auth/email/open?#{[token: token]}")

      assert redirected_to(conn) == "/account/name?return_to=%2Fplan%2Fweek"
      assert get_session(conn, :user_token)

      user = user_by_method!(:email, "new@example.com")
      assert user.provider == :email

      assert is_nil(user.name)

      assert Fretmonk.Accounts.fetch_scope_by_token(get_session(conn, :user_token)).user.id ==
               user.id
    end

    test "without a saved destination the name step carries none", %{conn: conn} do
      {conn, token} = ask_for_link(conn, "new@example.com")
      assert redirected_to(get(conn, ~p"/auth/email/open?#{[token: token]}")) == "/account/name"
    end

    test "an existing account whose name is still pending returns to the name step", %{conn: conn} do
      email_user_fixture("ana@example.com", name: nil)
      {conn, token} = ask_for_link(conn, "ana@example.com")

      assert redirected_to(get(conn, ~p"/auth/email/open?#{[token: token]}")) == "/account/name"
    end

    test "a database error shows the generic failure page and creates nothing", %{conn: conn} do
      {conn, token} = ask_for_link(conn, "new@example.com")

      Repo.query!(
        "ALTER TABLE users ADD CONSTRAINT users_fail_test CHECK (email <> 'new@example.com') NOT VALID"
      )

      conn = get(conn, ~p"/auth/email/open?#{[token: token]}")

      assert html_response(conn, 200)
      refute get_session(conn, :user_token)
      doc = conn |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#email-link-failed-back") |> LazyHTML.attribute("href") == [
               "/sign-in"
             ]

      assert Repo.aggregate(Fretmonk.Accounts.User, :count) == 0
    end
  end

  describe "an address held by a Google account" do
    test "shows the Continue with Google page, signs nobody in and creates nothing", %{conn: conn} do
      user_fixture(%{email: "ana@example.com"})
      before = Repo.aggregate(Fretmonk.Accounts.User, :count)
      {conn, token} = ask_for_link(conn, "ana@example.com", %{"return_to" => "/plan/week"})

      conn =
        conn
        |> put_req_header("accept-language", "en-US")
        |> get(~p"/auth/email/open?#{[token: token]}")

      doc = conn |> html_response(200) |> LazyHTML.from_document()

      assert Enum.count(LazyHTML.query(doc, "#email-link-google-account")) == 1
      assert Enum.count(LazyHTML.query(doc, "#google-sign-in")) == 1

      assert LazyHTML.attribute(LazyHTML.query(doc, "#google-sign-in"), "data-return-to") ==
               ["/plan/week"]

      assert LazyHTML.text(LazyHTML.query(doc, "#google-sign-in-label")) =~ "Continue with Google"
      assert get_resp_header(conn, "cross-origin-opener-policy") == ["same-origin-allow-popups"]
      assert get_resp_header(conn, "cache-control") == ["no-store, private"]
      refute get_session(conn, :user_token)
      assert Repo.aggregate(EmailSignInLink, :count) == 0
      assert Repo.aggregate(Fretmonk.Accounts.User, :count) == before
    end

    test "an unsafe saved destination is not offered", %{conn: conn} do
      user_fixture(%{email: "ana@example.com"})
      {conn, token} = ask_for_link(conn, "ana@example.com")
      Repo.update_all(EmailSignInLink, set: [return_to: "https://evil.example/"])

      doc =
        conn
        |> get(~p"/auth/email/open?#{[token: token]}")
        |> html_response(200)
        |> LazyHTML.from_document()

      refute LazyHTML.attribute(LazyHTML.query(doc, "#google-sign-in"), "data-return-to") ==
               ["https://evil.example/"]
    end

    test "when an email account holds the address too the page is not shown", %{conn: conn} do
      user_fixture(%{email: "ana@example.com"})
      email_user_fixture("ana@example.com")
      {conn, token} = ask_for_link(conn, "ana@example.com")

      conn = get(conn, ~p"/auth/email/open?#{[token: token]}")

      assert redirected_to(conn) == "/plan"
      assert get_session(conn, :user_token)
    end

    test "the link works once", %{conn: conn} do
      user_fixture(%{email: "ana@example.com"})
      {conn, token} = ask_for_link(conn, "ana@example.com")
      assert html_response(get(conn, ~p"/auth/email/open?#{[token: token]}"), 200)

      again = get(recycle(build_conn()), ~p"/auth/email/open?#{[token: token]}")
      doc = again |> html_response(200) |> LazyHTML.from_document()
      assert Enum.count(LazyHTML.query(doc, "#email-link-expired")) == 1
    end
  end

  describe "a link that no longer works" do
    # The page of a dead link, read through its own markup (never raw text).
    defp expired_page(conn) do
      body = html_response(conn, 200)

      assert body
             |> LazyHTML.from_document()
             |> LazyHTML.query("#email-link-expired")
             |> Enum.count() == 1

      refute get_session(conn, :user_token)
      body
    end

    defp page_body(conn), do: conn |> html_response(200) |> strip_csrf()

    # Every render carries its own CSRF token; the rest of the page must be identical.
    defp strip_csrf(body), do: Regex.replace(~r/(csrf-token"[^>]*content=")[^"]*/, body, "\\1")

    test "a used link shows the expired page and a way to ask again", %{conn: conn} do
      email_user_fixture("ana@example.com")
      {conn, token} = ask_for_link(conn, "ana@example.com")
      assert redirected_to(get(conn, ~p"/auth/email/open?#{[token: token]}")) == "/plan"

      conn = get(recycle(build_conn()), ~p"/auth/email/open?#{[token: token]}")
      expired_page(conn)

      doc = conn |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#email-link-send-another") |> LazyHTML.attribute("href") ==
               ["/sign-in?link=expired"]
    end

    test "a link past its expiry shows the expired page and keeps nobody signed in", %{conn: conn} do
      email_user_fixture("ana@example.com")
      {conn, token} = ask_for_link(conn, "ana@example.com")

      Repo.update_all(EmailSignInLink,
        set: [expires_at: DateTime.add(Fretmonk.Clock.utc_now(), -1, :second)]
      )

      conn = get(conn, ~p"/auth/email/open?#{[token: token]}")

      expired_page(conn)
    end

    test "a replaced link shows the expired page and the newer one still works", %{conn: conn} do
      email_user_fixture("ana@example.com")
      {first_conn, first} = ask_for_link(conn, "ana@example.com")
      age_sign_in_requests(61)
      {second_conn, second} = ask_for_link(first_conn, "ana@example.com")

      expired_page(get(second_conn, ~p"/auth/email/open?#{[token: first]}"))

      assert redirected_to(get(second_conn, ~p"/auth/email/open?#{[token: second]}")) == "/plan"
    end

    test "every dead link gets a byte-identical page without an address", %{conn: conn} do
      email_user_fixture("ana@example.com")
      {asker, used} = ask_for_link(conn, "ana@example.com")
      get(asker, ~p"/auth/email/open?#{[token: used]}")

      aged = EmailSignIn.new_token()
      invented = EmailSignIn.new_token()

      bodies =
        for path <- [
              ~p"/auth/email/open?#{[token: used]}",
              ~p"/auth/email/open?#{[token: aged]}",
              ~p"/auth/email/open?#{[token: invented]}",
              ~p"/auth/email/open?#{[token: "not a token %"]}",
              ~p"/auth/email/open?token=",
              ~p"/auth/email/open"
            ] do
          conn = get(recycle(build_conn()), path)
          expired_page(conn)
          page_body(conn)
        end

      assert bodies |> Enum.uniq() |> length() == 1
      refute hd(bodies) =~ "ana@example.com"
    end
  end

  describe "a link opened on another device" do
    defp confirm_doc(conn), do: conn |> html_response(200) |> LazyHTML.from_document()

    defp has?(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count() == 1

    # The page of the confirmation step: its markup, no signed-in session and no link used.
    defp assert_confirm_page(conn, token) do
      doc = confirm_doc(conn)

      assert has?(doc, "#email-link-confirm")
      assert has?(doc, "#email-link-confirm-form")
      assert has?(doc, "#email-link-confirm-form input[type=hidden][name=token]")
      assert has?(doc, "#email-link-confirm-submit")
      assert doc |> LazyHTML.query("#email-link-leave") |> LazyHTML.attribute("href") == ["/"]

      assert doc
             |> LazyHTML.query("#email-link-confirm-form input[name=token]")
             |> LazyHTML.attribute("value") == [token]

      refute get_session(conn, :user_token)
      html = html_response(conn, 200)
      refute html =~ "ana@example.com"
      refute html =~ "Ana"
    end

    test "a browser with no session nonce is asked to confirm and nothing is used", %{conn: conn} do
      email_user_fixture("ana@example.com")
      {_asker, token} = ask_for_link(conn, "ana@example.com")
      other = build_conn()

      conn = get(other, ~p"/auth/email/open?#{[token: token]}")
      assert_confirm_page(conn, token)

      conn = get(recycle(conn), ~p"/auth/email/open?#{[token: token]}")
      assert_confirm_page(conn, token)

      assert Repo.aggregate(EmailSignInLink, :count) == 1
      assert {:ok, _} = EmailSignIn.peek(token)
    end

    test "a browser holding another nonce is asked to confirm", %{conn: conn} do
      email_user_fixture("ana@example.com")
      {_first, token} = ask_for_link(conn, "ana@example.com")
      email_user_fixture("bia@example.com")
      {second, _other_token} = ask_for_link(build_conn(), "bia@example.com")

      assert_confirm_page(get(second, ~p"/auth/email/open?#{[token: token]}"), token)
      assert {:ok, _} = EmailSignIn.peek(token)
    end

    test "a nonce older than 15 minutes is asked to confirm", %{conn: conn} do
      email_user_fixture("ana@example.com")
      {_asker, token} = ask_for_link(conn, "ana@example.com")

      # The link names this nonce, so only the age of the browser's copy tells the two apart.
      nonce = FretmonkWeb.EmailSignInSession.new_nonce()

      Repo.update_all(EmailSignInLink,
        set: [device_hash: FretmonkWeb.EmailSignInSession.device_hash(nonce)]
      )

      now = DateTime.to_unix(Fretmonk.Clock.utc_now())

      device = fn at -> %{"nonce" => Base.encode64(nonce), "at" => at} end

      fresh =
        Plug.Test.init_test_session(build_conn(), %{"email_link_device" => device.(now - 60)})

      stale =
        Plug.Test.init_test_session(build_conn(), %{"email_link_device" => device.(now - 16 * 60)})

      assert_confirm_page(get(stale, ~p"/auth/email/open?#{[token: token]}"), token)
      assert redirected_to(get(fresh, ~p"/auth/email/open?#{[token: token]}")) == "/plan"
    end

    test "pressing the button signs in that browser only", %{conn: conn} do
      user = email_user_fixture("ana@example.com")
      {asker, token} = ask_for_link(conn, "ana@example.com", %{"return_to" => "/plan/week"})

      conn = post(build_conn(), ~p"/auth/email/open", %{"token" => token})

      assert redirected_to(conn) == "/plan/week"

      assert Fretmonk.Accounts.fetch_scope_by_token(get_session(conn, :user_token)).user.id ==
               user.id

      assert Repo.aggregate(EmailSignInLink, :count) == 0
      assert redirected_to(get(asker, ~p"/plan/week")) =~ "/sign-in"
    end

    test "pressing the button for a new address creates the account", %{conn: conn} do
      {_asker, token} = ask_for_link(conn, "new@example.com")

      conn = post(build_conn(), ~p"/auth/email/open", %{"token" => token})

      assert redirected_to(conn) == "/account/name"
      assert get_session(conn, :user_token)

      assert user_by_method!(:email, "new@example.com")
    end

    test "pressing the button for a Google-held address shows the Google page", %{conn: conn} do
      user_fixture(%{email: "gina@example.com"})
      {_asker, token} = ask_for_link(conn, "gina@example.com")

      conn = post(build_conn(), ~p"/auth/email/open", %{"token" => token})

      assert has?(confirm_doc(conn), "#email-link-google-account")
      refute get_session(conn, :user_token)
    end

    test "a dead token shows the expired page", %{conn: conn} do
      email_user_fixture("ana@example.com")
      {_asker, token} = ask_for_link(conn, "ana@example.com")
      assert redirected_to(post(build_conn(), ~p"/auth/email/open", %{"token" => token}))

      conn = post(build_conn(), ~p"/auth/email/open", %{"token" => token})
      assert has?(confirm_doc(conn), "#email-link-expired")
      refute get_session(conn, :user_token)

      conn = post(build_conn(), ~p"/auth/email/open", %{})
      assert has?(confirm_doc(conn), "#email-link-expired")
    end

    test "a signed-in browser is sent on without consuming the link", %{conn: conn} do
      email_user_fixture("ana@example.com")
      {_asker, token} = ask_for_link(conn, "ana@example.com", %{"return_to" => "/plan/week"})

      %{conn: signed_in} = register_and_sign_in(%{conn: build_conn()})
      conn = post(signed_in, ~p"/auth/email/open", %{"token" => token})

      assert redirected_to(conn) == "/plan/week"
      assert {:ok, _} = EmailSignIn.peek(token)
    end
  end

  describe "a link that adds an address" do
    # Asks for an add link as `user`, runs the delivery job and returns the raw token.
    defp add_link_for(user, address) do
      assert {:ok, :queued} =
               EmailSignIn.request_link(address,
                 purpose: :add_method,
                 user_id: user.id,
                 locale: "en-US",
                 place: "127.0.0.1"
               )

      link = Repo.get_by!(EmailSignInLink, email: address)
      assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
      assert_received {:email, email}
      [_, token] = Regex.run(~r{/auth/email/open\?token=([A-Za-z0-9_%-]+)}, email.text_body)
      URI.decode_www_form(token)
    end

    test "opened signed in as the asking account adds the address and goes to the screen", %{
      conn: conn
    } do
      user = user_with_methods(:google)
      token = add_link_for(user, "new@example.com")

      conn = conn |> log_in_user(user) |> get(~p"/auth/email/open?#{[token: token]}")

      assert redirected_to(conn) == "/account/sign-in-methods"
      assert Phoenix.Flash.get(conn.assigns.flash, :sign_in_methods) == "email_added"
      assert user_by_method!(:email, "new@example.com").id == user.id
      assert Repo.aggregate(EmailSignInLink, :count) == 0
    end

    test "the browser stays signed in and no second session is made", %{conn: conn} do
      user = user_with_methods(:google)
      token = add_link_for(user, "new@example.com")

      conn = conn |> log_in_user(user) |> get(~p"/auth/email/open?#{[token: token]}")

      assert Repo.aggregate(Fretmonk.Accounts.UserSession, :count) == 1
      assert get_session(conn, :user_token)
    end

    test "opened signed out shows the wrong-account page and keeps the link", %{conn: conn} do
      user = user_with_methods(:google, google_email: "owner@example.com", name: "Owner Name")
      token = add_link_for(user, "new@example.com")

      conn = get(conn, ~p"/auth/email/open?#{[token: token]}")

      body = html_response(conn, 200)
      assert body =~ ~s(id="email-link-wrong-account")
      assert body =~ ~s(id="email-link-wrong-account-sign-in")
      refute body =~ "new@example.com"
      refute body =~ "owner@example.com"
      refute body =~ "Owner Name"
      assert Repo.aggregate(EmailSignInLink, :count) == 1
      assert is_nil(user_by_method(:email, "new@example.com"))
      assert get_resp_header(conn, "cache-control") == ["no-store, private"]
      assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
    end

    test "opened as another account shows the wrong-account page and keeps the link", %{
      conn: conn
    } do
      asker = user_with_methods(:google)
      other = user_with_methods(:google)
      token = add_link_for(asker, "new@example.com")

      conn = conn |> log_in_user(other) |> get(~p"/auth/email/open?#{[token: token]}")

      assert html_response(conn, 200) =~ ~s(id="email-link-wrong-account")
      assert Repo.aggregate(EmailSignInLink, :count) == 1
      assert is_nil(user_by_method(:email, "new@example.com"))
      assert {:ok, %{user_id: user_id}} = EmailSignIn.peek(token)
      assert user_id == asker.id
    end

    test "a POST never uses it", %{conn: conn} do
      user = user_with_methods(:google)
      token = add_link_for(user, "new@example.com")

      conn = conn |> log_in_user(user) |> post(~p"/auth/email/open", %{"token" => token})

      assert html_response(conn, 200) =~ ~s(id="email-link-wrong-account")
      assert Repo.aggregate(EmailSignInLink, :count) == 1
      assert is_nil(user_by_method(:email, "new@example.com"))
    end

    test "works once: a second opening shows the expired page", %{conn: conn} do
      user = user_with_methods(:google)
      token = add_link_for(user, "new@example.com")
      conn = log_in_user(conn, user)

      assert redirected_to(get(conn, ~p"/auth/email/open?#{[token: token]}")) ==
               "/account/sign-in-methods"

      again = get(recycle(conn), ~p"/auth/email/open?#{[token: token]}")
      assert html_response(again, 200) =~ ~s(id="email-link-expired")
    end

    test "after the account is deleted shows the expired page", %{conn: conn} do
      user = user_with_methods(:google)
      token = add_link_for(user, "new@example.com")
      Repo.delete!(user)

      conn = get(conn, ~p"/auth/email/open?#{[token: token]}")

      assert html_response(conn, 200) =~ ~s(id="email-link-expired")
    end

    test "when an address was connected meanwhile reports it and uses the link up", %{conn: conn} do
      user = user_with_methods(:google)
      token = add_link_for(user, "new@example.com")
      {:ok, _} = Fretmonk.Accounts.SignInMethods.add_email(user.id, "first@example.com")

      conn = conn |> log_in_user(user) |> get(~p"/auth/email/open?#{[token: token]}")

      assert redirected_to(conn) == "/account/sign-in-methods"
      assert Phoenix.Flash.get(conn.assigns.flash, :sign_in_methods) == "email_already"
      assert Repo.aggregate(EmailSignInLink, :count) == 0
    end

    test "when another account took the address meanwhile reports it", %{conn: conn} do
      user = user_with_methods(:google)
      token = add_link_for(user, "new@example.com")
      email_user_fixture("new@example.com")

      conn = conn |> log_in_user(user) |> get(~p"/auth/email/open?#{[token: token]}")

      assert Phoenix.Flash.get(conn.assigns.flash, :sign_in_methods) == "email_taken"
      assert is_nil(method_of(user, :email))
    end

    test "when a Google account holds the address meanwhile reports it", %{conn: conn} do
      user = user_with_methods(:google)
      token = add_link_for(user, "new@example.com")
      _holder = user_with_methods(:google, google_email: "new@example.com")

      conn = conn |> log_in_user(user) |> get(~p"/auth/email/open?#{[token: token]}")

      assert Phoenix.Flash.get(conn.assigns.flash, :sign_in_methods) == "email_taken_google"
    end

    for {reason, holder_opts} <- [
          {"email_taken", [kind: :email]},
          {"email_taken_google", [kind: :google]}
        ] do
      test "the #{reason} refusal uses the link up, names nothing and changes neither account", %{
        conn: conn
      } do
        user = user_with_methods(:google, name: "Asker Name")
        token = add_link_for(user, "held@example.com")

        holder =
          case unquote(holder_opts)[:kind] do
            :email ->
              email_user_fixture("held@example.com", name: "Holder Secret")

            :google ->
              user_with_methods(:google, google_email: "held@example.com", name: "Holder Secret")
          end

        holder_before = Repo.reload!(holder)
        user_before = Repo.reload!(user)

        conn = conn |> log_in_user(user) |> get(~p"/auth/email/open?#{[token: token]}")

        assert redirected_to(conn) == "/account/sign-in-methods"
        assert Phoenix.Flash.get(conn.assigns.flash, :sign_in_methods) == unquote(reason)
        assert conn.assigns.flash == %{"sign_in_methods" => unquote(reason)}
        refute conn.resp_body =~ "Holder Secret"
        refute conn.resp_body =~ "held@example.com"

        # The browser is still the asking account's, the link is gone and nothing else moved.
        assert Repo.aggregate(EmailSignInLink, :count) == 0
        assert Repo.aggregate(Fretmonk.Accounts.UserSession, :count) == 1
        assert Repo.reload!(user) == user_before
        assert Repo.reload!(holder) == holder_before
        assert is_nil(method_of(user, :email))
        assert Repo.all(Fretmonk.Accounts.SignInMethodNotice) == []

        # Opening it again finds nothing: the refusal consumed it.
        again = get(build_conn(), ~p"/auth/email/open?#{[token: token]}")
        assert html_response(again, 200) =~ ~s(id="email-link-expired")
      end
    end
  end

  describe "an address held by a Google account: connecting it (spec 067)" do
    alias Fretmonk.Accounts.{SignInMethodProof, User}

    test "shows both buttons, uses up the link, signs nobody in and writes the proof", %{
      conn: conn
    } do
      holder = user_fixture(%{email: "ana@example.com"})
      before = Repo.aggregate(User, :count)
      {conn, token} = ask_for_link(conn, "ana@example.com")

      conn = get(conn, ~p"/auth/email/open?#{[token: token]}")
      doc = conn |> html_response(200) |> LazyHTML.from_document()

      assert Enum.count(LazyHTML.query(doc, "#google-sign-in")) == 1
      assert Enum.count(LazyHTML.query(doc, "#email-link-connect")) == 1
      assert Enum.count(LazyHTML.query(doc, "#email-link-connect-text")) == 1

      assert Repo.aggregate(EmailSignInLink, :count) == 0
      assert Repo.aggregate(User, :count) == before
      refute get_session(conn, :user_token)

      assert [%SignInMethodProof{kind: :connect_email} = proof] = Repo.all(SignInMethodProof)
      assert proof.user_id == holder.id
      assert proof.email == "ana@example.com"
      assert is_nil(proof.session_id)

      token = get_session(conn, "connect_proof")
      assert is_binary(token)
      assert proof.token_hash == :crypto.hash(:sha256, token)
    end

    test "the page for an address with no account writes no proof", %{conn: conn} do
      {conn, token} = ask_for_link(conn, "new@example.com")
      conn = get(conn, ~p"/auth/email/open?#{[token: token]}")

      assert redirected_to(conn)
      assert Repo.aggregate(Fretmonk.Accounts.SignInMethodProof, :count) == 0
      refute get_session(conn, "connect_proof")
    end
  end
end

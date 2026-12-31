defmodule FretmonkWeb.EmailSignInControllerTest do
  use FretmonkWeb.ConnCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  alias Fretmonk.Accounts.EmailSignInLink
  alias Fretmonk.Repo
  alias Fretmonk.Accounts.Workers.DeliverSignInLink

  describe "POST /sign-in/email" do
    test "an accepted request sends the browser to the sent screen", %{conn: conn} do
      conn = post(conn, ~p"/sign-in/email", %{"email" => "Ana@Example.com"})

      assert redirected_to(conn, 303) == "/sign-in/email/sent"
      assert get_session(conn, "email_link_device")["nonce"]
      assert get_session(conn, "email_request")["email"] == "ana@example.com"
      assert get_resp_header(conn, "cache-control") == ["no-store, private"]

      link = Repo.get_by!(Fretmonk.Accounts.EmailSignInLink, email: "ana@example.com")
      assert_enqueued(worker: DeliverSignInLink, args: %{"link_id" => link.id})
    end

    test "saves the sanitized destination on the link", %{conn: conn} do
      post(conn, ~p"/sign-in/email", %{"email" => "ana@example.com", "return_to" => "/plan/week"})
      assert Repo.get_by!(EmailSignInLink, email: "ana@example.com").return_to == "/plan/week"

      post(build_conn(), ~p"/sign-in/email", %{
        "email" => "bia@example.com",
        "return_to" => "//evil.example"
      })

      assert Repo.get_by!(EmailSignInLink, email: "bia@example.com").return_to == nil
    end

    test "send again asks for a new link for the address in the session", %{conn: conn} do
      conn =
        post(conn, ~p"/sign-in/email", %{"email" => "ana@example.com", "return_to" => "/plan"})

      first = Repo.get_by!(EmailSignInLink, email: "ana@example.com")
      age_sign_in_requests(61)

      conn = post(recycle(conn), ~p"/sign-in/email", %{"resend" => "true"})

      assert redirected_to(conn, 303) == "/sign-in/email/sent"
      second = Repo.get_by!(EmailSignInLink, email: "ana@example.com")
      refute second.id == first.id
      assert second.return_to == "/plan"
    end

    test "send again without a request in the session goes back to the field", %{conn: conn} do
      conn = post(conn, ~p"/sign-in/email", %{"resend" => "true"})
      assert redirected_to(conn, 303) == "/sign-in?email=focus"
    end

    test "a signed-in browser is redirected away", %{conn: conn} do
      %{conn: conn} = register_and_sign_in(%{conn: conn})
      conn = post(conn, ~p"/sign-in/email", %{"email" => "ana@example.com"})
      assert redirected_to(conn) == "/plan"
      assert Repo.aggregate(EmailSignInLink, :count) == 0
    end
  end

  describe "the same answer for every address (US6)" do
    defp sent_body(conn, address) do
      conn = post(conn, ~p"/sign-in/email", %{"email" => address})
      target = redirected_to(conn, 303)
      body = conn |> recycle() |> get(target) |> html_response(200)

      # Forms carry a per-page CSRF token; everything else must match byte for byte.
      {target,
       String.replace(body, ~r/value="[A-Za-z0-9_\-]{20,}"|content="[A-Za-z0-9_\-]{20,}"/, "")}
    end

    test "an account address, a Google-held address and an unknown one get the same screen" do
      email_user_fixture("ana@example.com")
      user_fixture(%{email: "gina@example.com"})

      answers =
        for address <- ~w(ana@example.com gina@example.com nobody@example.com) do
          sent_body(build_conn(), address)
        end

      assert [{"/sign-in/email/sent", body} | rest] = answers
      assert Enum.all?(rest, &(&1 == {"/sign-in/email/sent", body}))

      for address <- ~w(ana@example.com gina@example.com nobody@example.com) do
        link = Repo.get_by!(EmailSignInLink, email: address)
        assert_enqueued(worker: DeliverSignInLink, args: %{"link_id" => link.id})
      end
    end

    test "a malformed, empty, missing or oversized value is refused with nothing written" do
      oversized = String.duplicate("a", 255)

      for params <- [
            %{"email" => "not-an-address"},
            %{"email" => ""},
            %{},
            %{"email" => oversized},
            %{"email" => %{"a" => "b"}}
          ] do
        conn = post(build_conn(), ~p"/sign-in/email", params)
        document = conn |> html_response(422) |> LazyHTML.from_fragment()

        assert Enum.count(LazyHTML.query(document, "#sign-in-alert #notice-email-invalid")) == 1
        assert Enum.count(LazyHTML.query(document, "#email-sign-in-form")) == 1
        assert Enum.count(LazyHTML.query(document, "#email-sign-in-address[aria-invalid]")) == 1
        refute get_session(conn, "email_request")
        assert get_resp_header(conn, "cache-control") == ["no-store, private"]
      end

      assert Repo.aggregate(EmailSignInLink, :count) == 0
      refute_enqueued(worker: DeliverSignInLink)
      assert Repo.aggregate(Fretmonk.Accounts.EmailSignInRequest, :count) == 0
    end

    test "the typed value and the destination are kept on the refused screen" do
      conn =
        post(build_conn(), ~p"/sign-in/email", %{
          "email" => "ana@example",
          "return_to" => "/plan/week"
        })

      document = conn |> html_response(422) |> LazyHTML.from_fragment()

      assert LazyHTML.attribute(LazyHTML.query(document, "#email-sign-in-address"), "value") ==
               ["ana@example"]

      assert LazyHTML.attribute(
               LazyHTML.query(document, "#email-sign-in-form input[name=return_to]"),
               "value"
             ) == ["/plan/week"]
    end
  end

  describe "GET /sign-in/email/sent" do
    test "shows the neutral screen with no address on the page", %{conn: conn} do
      conn = post(conn, ~p"/sign-in/email", %{"email" => "ana@example.com"})
      conn = get(recycle(conn), ~p"/sign-in/email/sent")

      html = html_response(conn, 200)
      document = LazyHTML.from_fragment(html)
      assert LazyHTML.query(document, "#email-sent") |> Enum.count() == 1
      assert LazyHTML.query(document, "#email-send-again") |> Enum.count() == 1
      assert LazyHTML.query(document, "#email-use-another") |> Enum.count() == 1
      refute html =~ "ana@example.com"
      assert get_resp_header(conn, "cache-control") == ["no-store, private"]
    end

    test "without a request in the session goes to the sign-in screen", %{conn: conn} do
      conn = get(conn, ~p"/sign-in/email/sent")
      assert redirected_to(conn, 303) == "/sign-in"
    end

    test "a signed-in browser is redirected away", %{conn: conn} do
      %{conn: conn} = register_and_sign_in(%{conn: conn})
      assert redirected_to(get(conn, ~p"/sign-in/email/sent")) == "/plan"
    end
  end

  describe "GET /sign-in" do
    test "offers the email form and focuses it on request", %{conn: conn} do
      document =
        conn |> get(~p"/sign-in?email=focus") |> html_response(200) |> LazyHTML.from_fragment()

      for id <-
            ~w(email-sign-in-form email-sign-in-address email-sign-in-explain email-sign-in-submit notice-email-offline google-sign-in) do
        assert Enum.count(LazyHTML.query(document, "##{id}")) == 1, "missing ##{id}"
      end

      assert Enum.count(LazyHTML.query(document, "#email-sign-in-address[autofocus]")) == 1
    end
  end

  describe "POST /sign-in/email refused by a limit" do
    defp en_conn, do: put_req_header(build_conn(), "accept-language", "en-US")

    alias Fretmonk.Accounts.EmailSignInRequest

    defp text(document, selector) do
      document |> LazyHTML.query(selector) |> LazyHTML.text() |> String.trim()
    end

    # Five accepted requests for one address, each 61 s apart.
    defp exhaust(address) do
      for _ <- 1..5 do
        post(en_conn(), ~p"/sign-in/email", %{"email" => address})
        age_sign_in_requests(61)
      end
    end

    test "answers 429 on the sign-in screen with the notice, the value kept and nothing written",
         %{conn: conn} do
      conn = put_req_header(conn, "accept-language", "en-US")
      exhaust("ana@example.com")
      rows = Repo.aggregate(EmailSignInRequest, :count)
      jobs = length(all_enqueued(worker: DeliverSignInLink))

      conn =
        post(conn, ~p"/sign-in/email", %{"email" => "ana@example.com", "return_to" => "/plan"})

      document = conn |> html_response(429) |> LazyHTML.from_fragment()

      assert Enum.count(LazyHTML.query(document, "#sign-in-alert #notice-email-throttled")) == 1
      assert text(document, "#notice-email-throttled") =~ "Too many links were asked for."
      assert text(document, "#notice-email-throttled") =~ ~r/\d+ minutes?\./

      assert LazyHTML.attribute(LazyHTML.query(document, "#email-sign-in-address"), "value") ==
               ["ana@example.com"]

      assert LazyHTML.attribute(
               LazyHTML.query(document, "#email-sign-in-form input[name=return_to]"),
               "value"
             ) == ["/plan"]

      refute get_session(conn, "email_request")
      assert get_resp_header(conn, "cache-control") == ["no-store, private"]
      assert Repo.aggregate(EmailSignInRequest, :count) == rows
      assert length(all_enqueued(worker: DeliverSignInLink)) == jobs
    end

    test "the wait is in seconds under a minute" do
      post(en_conn(), ~p"/sign-in/email", %{"email" => "ana@example.com"})
      age_sign_in_requests(40)

      document =
        en_conn()
        |> post(~p"/sign-in/email", %{"email" => "ana@example.com"})
        |> html_response(429)
        |> LazyHTML.from_fragment()

      assert text(document, "#notice-email-throttled") =~ ~r/ask again in \d+ seconds\./

      assert Repo.aggregate(EmailSignInRequest, :count) == 2
    end

    test "the plural form of seconds" do
      post(en_conn(), ~p"/sign-in/email", %{"email" => "ana@example.com"})
      age_sign_in_requests(40)

      document =
        en_conn()
        |> post(~p"/sign-in/email", %{"email" => "ana@example.com"})
        |> html_response(429)
        |> LazyHTML.from_fragment()

      assert text(document, "#notice-email-throttled") =~ ~r/ask again in [1-9]\d seconds\./
    end

    test "the body is the same for an address with an account and one without" do
      email_user_fixture("ana@example.com")

      # Both addresses at the same step, so both wait the same.
      for _ <- 1..5 do
        for address <- ~w(ana@example.com nobody@example.com) do
          post(en_conn(), ~p"/sign-in/email", %{"email" => address})
        end

        age_sign_in_requests(61)
      end

      bodies =
        for address <- ~w(ana@example.com nobody@example.com) do
          en_conn()
          |> post(~p"/sign-in/email", %{"email" => address})
          |> html_response(429)
          |> String.replace(address, "ADDRESS")
          |> String.replace(
            ~r/(csrf-token" content=|name="_csrf_token" type="hidden" hidden value=)"[^"]*"/,
            ""
          )
        end

      assert [same, same] = bodies
    end

    test "a place limit gives the same refusal for a different address" do
      for n <- 1..20 do
        assert en_conn()
               |> post(~p"/sign-in/email", %{"email" => "p#{n}@example.com"})
               |> redirected_to(303)
      end

      conn = post(en_conn(), ~p"/sign-in/email", %{"email" => "late@example.com"})
      document = conn |> html_response(429) |> LazyHTML.from_fragment()

      assert Enum.count(LazyHTML.query(document, "#notice-email-throttled")) == 1
      assert Repo.get_by(EmailSignInLink, email: "late@example.com") == nil
    end

    test "a refused resend re-renders the sent screen with the notice", %{conn: conn} do
      conn = put_req_header(conn, "accept-language", "en-US")

      conn =
        post(conn, ~p"/sign-in/email", %{"email" => "ana@example.com", "return_to" => "/plan"})

      rows = Repo.aggregate(EmailSignInRequest, :count)

      age_sign_in_requests(10)
      conn = post(recycle(conn), ~p"/sign-in/email", %{"resend" => "true"})
      document = conn |> html_response(429) |> LazyHTML.from_fragment()

      assert Enum.count(LazyHTML.query(document, "#email-sent")) == 1
      assert Enum.count(LazyHTML.query(document, "#sign-in-alert #notice-email-throttled")) == 1
      assert Enum.count(LazyHTML.query(document, "#email-use-another")) == 1
      assert text(document, "#notice-email-throttled") =~ ~r/in 5\d seconds\./
      assert Repo.aggregate(EmailSignInRequest, :count) == rows
      refute html_response(conn, 429) =~ "ana@example.com"
    end
  end

  describe "GET /sign-in/email/sent send again countdown" do
    test "the button is disabled with data-wait-seconds while the 60-second rule applies",
         %{conn: conn} do
      conn = put_req_header(conn, "accept-language", "en-US")
      conn = post(conn, ~p"/sign-in/email", %{"email" => "ana@example.com"})

      document =
        recycle(conn)
        |> get(~p"/sign-in/email/sent")
        |> html_response(200)
        |> LazyHTML.from_fragment()

      assert Enum.count(LazyHTML.query(document, "#email-send-again-submit[disabled]")) == 1

      [seconds] =
        LazyHTML.attribute(LazyHTML.query(document, "#email-send-again"), "data-wait-seconds")

      assert String.to_integer(seconds) in 55..60

      assert LazyHTML.query(document, "#email-send-again-submit") |> LazyHTML.text() =~
               "Send again in #{seconds} s"

      assert Enum.count(LazyHTML.query(document, "#email-send-again-status[role=status]")) == 1
    end

    test "the button is enabled once the wait passed", %{conn: conn} do
      conn = put_req_header(conn, "accept-language", "en-US")
      conn = post(conn, ~p"/sign-in/email", %{"email" => "ana@example.com"})

      conn =
        recycle(conn)
        |> Plug.Test.init_test_session(%{})
        |> put_session("email_request", %{"email" => "ana@example.com", "sent_at" => 0})
        |> put_session("email_link_device", get_session(conn, "email_link_device"))

      document =
        conn |> get(~p"/sign-in/email/sent") |> html_response(200) |> LazyHTML.from_fragment()

      assert Enum.count(LazyHTML.query(document, "#email-send-again-submit[disabled]")) == 0

      assert LazyHTML.attribute(
               LazyHTML.query(document, "#email-send-again"),
               "data-wait-seconds"
             ) == []
    end
  end
end

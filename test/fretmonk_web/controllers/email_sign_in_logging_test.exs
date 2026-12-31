defmodule FretmonkWeb.EmailSignInLoggingTest do
  # FR-031, R-13: the address, the token, the name and the client address of an email sign-in are
  # never written to the log, to the queue or to the limit records.
  use FretmonkWeb.ConnCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias Fretmonk.Accounts.{EmailSignInLink, EmailSignInRequest}
  alias Fretmonk.Accounts.Workers.DeliverSignInLink
  alias Fretmonk.Repo

  @moduletag :capture_log

  @address "log.sentinel@example.com"
  @name "Sentinel Display Name"
  @client {203, 0, 113, 77}

  setup do
    # Debug shows the request parameters the way a developer sees them. The SQL lines of the test's
    # own lookups (an address as a bind value) are not the application's output, so they stay out.
    previous = Logger.level()
    Logger.configure(level: :debug)
    Logger.put_application_level(:ecto_sql, :error)

    on_exit(fn ->
      Logger.delete_application_level(:ecto_sql)
      Logger.configure(level: previous)
    end)
  end

  defp from_client(conn), do: %{conn | remote_ip: @client}

  # Asks for a link, runs the delivery job and returns the token of the message.
  defp ask_for_link(conn, address) do
    conn = post(from_client(conn), ~p"/sign-in/email", %{"email" => address})
    assert redirected_to(conn, 303) == "/sign-in/email/sent"

    link = Repo.get_by!(EmailSignInLink, email: address)
    assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
    assert_received {:email, email}
    [_, token] = Regex.run(~r{/auth/email/open\?token=([A-Za-z0-9_%-]+)}, email.text_body)
    URI.decode_www_form(token)
  end

  test "request, refusal, open, confirm, name step, expired and delivery log none of them" do
    {token, log} =
      with_log([level: :debug], fn ->
        # An address that is not one: the refusal page.
        refusal =
          post(from_client(build_conn()), ~p"/sign-in/email", %{"email" => "refused-sentinel"})

        assert html_response(refusal, 422) =~ "notice-email-invalid"

        token = ask_for_link(build_conn(), @address)

        # Another browser than the one that asked: the confirmation page, then the button.
        other = from_client(build_conn())

        assert html_response(get(other, ~p"/auth/email/open?#{[token: token]}"), 200) =~
                 "email-link-confirm"

        confirmed = post(other, ~p"/auth/email/open", %{"token" => token})
        assert redirected_to(confirmed) == "/account/name"

        {:ok, view, _html} = live(recycle(confirmed), ~p"/account/name")
        view |> form("#display-name-form", user: %{name: @name}) |> render_submit()

        # The same link again: the expired page.
        expired = get(from_client(build_conn()), ~p"/auth/email/open?#{[token: token]}")
        assert html_response(expired, 200) =~ "email-link-expired"

        token
      end)

    assert log =~ "[FILTERED]"
    assert log =~ "POST /sign-in/email"

    for secret <- [
          @address,
          "refused-sentinel",
          token,
          URI.encode_www_form(token),
          @name,
          "203.0.113.77"
        ] do
      refute log =~ secret, "the log holds #{inspect(secret)}"
    end
  end

  test "\"token\" and \"email\" print [FILTERED] as parameters" do
    log =
      capture_log([level: :debug], fn ->
        post(from_client(build_conn()), ~p"/sign-in/email", %{"email" => @address})
        post(from_client(build_conn()), ~p"/auth/email/open", %{"token" => "raw-sentinel-token"})
      end)

    assert log =~ ~s("email" => "[FILTERED]")
    assert log =~ ~s("token" => "[FILTERED]")
    refute log =~ @address
    refute log =~ "raw-sentinel-token"
  end

  test "no queued job and no limit record holds the address or the token" do
    token = ask_for_link(build_conn(), @address)

    jobs = Oban.Job |> Repo.all() |> inspect(limit: :infinity)
    refute jobs =~ @address
    refute jobs =~ token
    assert jobs =~ "link_id"

    requests = EmailSignInRequest |> Repo.all() |> inspect(limit: :infinity)
    refute requests =~ @address
    refute requests =~ token
    refute requests =~ "203.0.113.77"
    assert Repo.aggregate(EmailSignInRequest, :count) > 0
  end

  test "delivery logs neither the address nor the token" do
    conn = post(from_client(build_conn()), ~p"/sign-in/email", %{"email" => @address})
    assert redirected_to(conn, 303) == "/sign-in/email/sent"
    link = Repo.get_by!(EmailSignInLink, email: @address)

    log =
      capture_log([level: :debug], fn ->
        assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
      end)

    assert_received {:email, email}
    [_, token] = Regex.run(~r{/auth/email/open\?token=([A-Za-z0-9_%-]+)}, email.text_body)

    refute log =~ @address
    refute log =~ token
    refute log =~ URI.decode_www_form(token)
  end
end

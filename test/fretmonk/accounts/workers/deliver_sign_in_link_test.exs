defmodule Fretmonk.Accounts.Workers.DeliverSignInLinkTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import ExUnit.CaptureLog

  alias Fretmonk.Accounts.{EmailSignIn, EmailSignInLink}
  alias Fretmonk.Accounts.Workers.DeliverSignInLink
  alias Fretmonk.Reminders.{Mailer, NotConfigured, RejectingMailer}

  setup do
    mailer = Application.get_env(:fretmonk, Mailer)
    on_exit(fn -> Application.put_env(:fretmonk, Mailer, mailer) end)

    {:ok, :queued} =
      EmailSignIn.request_link("ana@example.com",
        return_to: nil,
        locale: "en-US",
        place: "127.0.0.1",
        device_hash: :crypto.hash(:sha256, "device")
      )

    %{link: Repo.get_by!(EmailSignInLink, email: "ana@example.com"), mailer: mailer}
  end

  defp token_of(email) do
    [_, token] = Regex.run(~r{/auth/email/open\?token=([A-Za-z0-9_%-]+)}, email.text_body)
    URI.decode_www_form(token)
  end

  test "sends one message and stores only the hash of its token", %{link: link} do
    assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})

    assert_received {:email, email}
    assert email.to == [{"", "ana@example.com"}]
    token = token_of(email)

    row = Repo.get!(EmailSignInLink, link.id)
    assert row.token_hash == EmailSignIn.hash_token(token)
    refute row.token_hash == token
  end

  test "a retry writes a fresh hash and only the newest token matches", %{link: link} do
    assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
    assert_received {:email, first}
    assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
    assert_received {:email, second}

    old = token_of(first)
    new = token_of(second)
    refute old == new
    assert :error = EmailSignIn.peek(old)
    assert {:ok, _} = EmailSignIn.peek(new)
  end

  test "a temporary mailer error is retried and leaves no usable message", %{link: link} do
    Application.put_env(:fretmonk, Mailer, adapter: NotConfigured)

    assert {:error, :email_not_configured} =
             perform_job(DeliverSignInLink, %{"link_id" => link.id})

    refute_received {:email, _}
  end

  test "a link row that is gone ends :ok and sends nothing", %{link: link} do
    Repo.delete!(link)

    assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
    refute_received {:email, _}
  end

  test "an expired link is cancelled and nothing is sent", %{link: link} do
    past = DateTime.add(Fretmonk.Clock.utc_now(), -1, :second)
    Repo.update_all(EmailSignInLink, set: [expires_at: past])

    assert {:cancel, :expired} = perform_job(DeliverSignInLink, %{"link_id" => link.id})
    refute_received {:email, _}
  end

  test "a permanent refusal is cancelled", %{link: link} do
    Application.put_env(:fretmonk, Mailer, adapter: RejectingMailer)

    assert {:cancel, :rejected} = perform_job(DeliverSignInLink, %{"link_id" => link.id})
  end

  test "log lines hold only the event and the outcome", %{link: link} do
    level = Logger.level()
    Logger.configure(level: :info)
    on_exit(fn -> Logger.configure(level: level) end)

    log =
      capture_log([level: :info], fn ->
        assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
      end)

    assert log =~ "sign_in_link"
    refute log =~ "ana@example.com"
    refute log =~ "127.0.0.1"
    assert_received {:email, email}
    refute log =~ token_of(email)
  end

  test "the backoff is min(5 * 2^(n-1), 60) seconds" do
    backoffs =
      for n <- [1, 2, 3, 4, 5, 6, 10], do: DeliverSignInLink.backoff(%Oban.Job{attempt: n})

    assert backoffs == [5, 10, 20, 40, 60, 60, 60]
  end

  describe "an add-address link" do
    setup do
      user = Fretmonk.AccountsFixtures.user_with_methods(:google)

      {:ok, :queued} =
        EmailSignIn.request_link("new@example.com",
          purpose: :add_method,
          user_id: user.id,
          locale: "pt-BR",
          place: "127.0.0.1"
        )

      %{add_link: Repo.get_by!(EmailSignInLink, email: "new@example.com"), user: user}
    end

    test "sends the add message in the saved language with a token that adds only", %{
      add_link: link,
      user: user
    } do
      assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})

      assert_received {:email, email}
      assert email.to == [{"", "new@example.com"}]
      assert email.subject == "Adicionar este endereço ao Fretmonk"
      token = token_of(email)

      assert Repo.get!(EmailSignInLink, link.id).token_hash == EmailSignIn.hash_token(token)
      assert {:ok, %{purpose: :add_method, user_id: user_id}} = EmailSignIn.peek(token)
      assert user_id == user.id
      assert :expired = EmailSignIn.consume(token, "en-US")
    end

    test "a retry sends a fresh token and only the newest one matches", %{add_link: link} do
      assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
      assert_received {:email, first}
      assert :ok = perform_job(DeliverSignInLink, %{"link_id" => link.id})
      assert_received {:email, second}

      assert :error = EmailSignIn.peek(token_of(first))
      assert {:ok, %{purpose: :add_method}} = EmailSignIn.peek(token_of(second))
    end
  end
end

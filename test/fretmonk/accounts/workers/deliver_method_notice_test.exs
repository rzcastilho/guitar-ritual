defmodule Fretmonk.Accounts.Workers.DeliverMethodNoticeTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import ExUnit.CaptureLog
  import Fretmonk.AccountsFixtures

  alias Fretmonk.Accounts.{SignInMethodNotice, SignInMethods}
  alias Fretmonk.Accounts.Workers.DeliverMethodNotice
  alias Fretmonk.Clock
  alias Fretmonk.Reminders.{Mailer, NotConfigured, RejectingMailer}

  setup do
    mailer = Application.get_env(:fretmonk, Mailer)
    on_exit(fn -> Application.put_env(:fretmonk, Mailer, mailer) end)

    user = user_with_methods(:google, google_email: "ana@gmail.example")

    [notice] =
      SignInMethods.record_notices(
        user,
        :added,
        %{kind: :email, email: "new@example.com"},
        ["ana@gmail.example"],
        Clock.utc_now()
      )

    %{notice: notice, user: user}
  end

  defp perform(notice), do: perform_job(DeliverMethodNotice, %{"notice_id" => notice.id})

  test "sends the notice to its recipient and deletes the row", %{notice: notice} do
    assert :ok = perform(notice)

    assert_received {:email, email}
    assert email.to == [{"", "ana@gmail.example"}]
    refute Repo.get(SignInMethodNotice, notice.id)
  end

  test "a retry after success finds no row and sends nothing twice", %{notice: notice} do
    assert :ok = perform(notice)
    assert_received {:email, _}

    assert :ok = perform(notice)
    refute_received {:email, _}
  end

  test "a temporary error is retried and keeps the row", %{notice: notice} do
    Application.put_env(:fretmonk, Mailer, adapter: NotConfigured)

    assert {:error, :email_not_configured} = perform(notice)
    assert Repo.get(SignInMethodNotice, notice.id)
    refute_received {:email, _}
  end

  test "a permanent refusal deletes the row and is cancelled", %{notice: notice} do
    Application.put_env(:fretmonk, Mailer, adapter: RejectingMailer)

    assert {:cancel, :rejected} = perform(notice)
    refute Repo.get(SignInMethodNotice, notice.id)
  end

  test "a notice older than 15 minutes is dropped, not sent late", %{notice: notice} do
    old = DateTime.add(Clock.utc_now(), -(15 * 60 + 1))
    Repo.update_all(SignInMethodNotice, set: [occurred_at: old])

    assert {:cancel, :expired} = perform(notice)
    refute Repo.get(SignInMethodNotice, notice.id)
    refute_received {:email, _}
  end

  test "a notice just inside its lifetime is sent", %{notice: notice} do
    young = DateTime.add(Clock.utc_now(), -(15 * 60 - 10))
    Repo.update_all(SignInMethodNotice, set: [occurred_at: young])

    assert :ok = perform(notice)
    assert_received {:email, _}
  end

  test "a row that is gone ends :ok and sends nothing", %{notice: notice} do
    Repo.delete!(notice)

    assert :ok = perform(notice)
    refute_received {:email, _}
  end

  test "deleting the account deletes its notices", %{notice: notice, user: user} do
    assert {:ok, _} = Fretmonk.Accounts.delete_account(user)

    refute Repo.get(SignInMethodNotice, notice.id)
    assert :ok = perform(notice)
    refute_received {:email, _}
  end

  test "job args hold only the notice id", %{notice: notice} do
    assert [%{args: args}] = all_enqueued(worker: DeliverMethodNotice)
    assert args == %{"notice_id" => notice.id}
  end

  test "log lines hold the event, the outcome and the account id only", %{
    notice: notice,
    user: user
  } do
    level = Logger.level()
    Logger.configure(level: :info)
    on_exit(fn -> Logger.configure(level: level) end)

    log = capture_log([level: :info], fn -> assert :ok = perform(notice) end)

    assert log =~ "sign_in_method_notice"
    assert log =~ user.id
    refute log =~ "ana@gmail.example"
    refute log =~ "new@example.com"
  end

  test "the backoff is min(5 * 2^(n-1), 60) seconds" do
    backoffs =
      for n <- [1, 2, 3, 4, 5, 6, 10], do: DeliverMethodNotice.backoff(%Oban.Job{attempt: n})

    assert backoffs == [5, 10, 20, 40, 60, 60, 60]
  end
end

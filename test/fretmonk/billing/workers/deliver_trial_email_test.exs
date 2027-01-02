defmodule Fretmonk.Billing.Workers.DeliverTrialEmailTest do
  # Swaps the mail adapter (global env) and the sales switch (a singleton row)
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.TrialFixtures
  import Swoosh.TestAssertions

  alias Fretmonk.Billing.{Sales, Trial}
  alias Fretmonk.Billing.Workers.DeliverTrialEmail

  @ends_at ~U[2027-02-15 12:00:00Z]

  defmodule Failing do
    use Swoosh.Adapter

    @impl true
    def deliver(_email, _config), do: {:error, :down}
  end

  setup do
    Sales.put(true, "test")
    :ok
  end

  defp announced!(locale) do
    user = user_fixture(%{locale: locale})

    trial =
      trial_fixture(user,
        origin: :at_opening,
        starts_at: DateTime.add(@ends_at, -14 * 86_400),
        ends_at: @ends_at,
        announced_at: DateTime.add(@ends_at, -14 * 86_400),
        announcement_email_state: :pending
      )

    {user, trial}
  end

  defp args(user, first_attempt_at \\ DateTime.utc_now()) do
    %{
      "user_id" => user.id,
      "kind" => "announcement",
      "first_attempt_at" => DateTime.to_iso8601(first_attempt_at)
    }
  end

  defp fail_mail! do
    mailer = Application.fetch_env!(:fretmonk, Fretmonk.Reminders.Mailer)
    Application.put_env(:fretmonk, Fretmonk.Reminders.Mailer, adapter: __MODULE__.Failing)
    on_exit(fn -> Application.put_env(:fretmonk, Fretmonk.Reminders.Mailer, mailer) end)
  end

  test "one email to the account's address in its language, with the FR-024 sentences" do
    {user, _trial} = announced!("en-US")

    assert :ok = perform_job(DeliverTrialEmail, args(user))

    assert_email_sent(fn email ->
      assert email.to == [{"", user.email}]
      assert email.subject =~ "Pro"

      for body <- [email.text_body, email.html_body] do
        assert body =~ "February 15, 2027"
        assert body =~ "14 days"
        assert body =~ "/account/pro"
      end

      # Prices come from the configuration, never restated.
      {:ok, usd} = Fretmonk.Entitlements.price(:usd, :monthly)
      assert email.text_body =~ FretmonkWeb.Format.money(usd, :usd)
      assert email.text_body =~ ~r/nothing is charged|not charged/i
      assert email.text_body =~ ~r/nothing is deleted|deleted/i
      true
    end)

    assert %Trial{announcement_email_state: :sent} = Repo.get!(Trial, user.id)
  end

  test "Portuguese account gets Portuguese; an unknown language gets English" do
    {pt, _} = announced!("pt-BR")
    assert :ok = perform_job(DeliverTrialEmail, args(pt))

    assert_email_sent(fn email ->
      email.to == [{"", pt.email}] and email.text_body =~ "15 de fev"
    end)

    {other, _} = announced!("en-US")
    other |> Ecto.Changeset.change(locale: "xx-XX") |> Repo.update!()
    assert :ok = perform_job(DeliverTrialEmail, args(other))

    assert_email_sent(fn email ->
      email.to == [{"", other.email}] and email.text_body =~ "February 15"
    end)
  end

  test "carries no card data and nothing of another person" do
    {user, _} = announced!("en-US")
    other = user_fixture()
    assert :ok = perform_job(DeliverTrialEmail, args(user))

    assert_email_sent(fn email ->
      refute email.text_body =~ other.email
      refute email.text_body =~ ~r/card number|\d{4} \d{4}|••••/
      true
    end)
  end

  test "is not repeated" do
    {user, _} = announced!("en-US")
    assert :ok = perform_job(DeliverTrialEmail, args(user))
    assert_email_sent()
    assert :ok = perform_job(DeliverTrialEmail, args(user))
    assert_no_email_sent()
  end

  test "an account deleted meanwhile has nobody to send to" do
    {user, _} = announced!("en-US")
    Repo.delete!(user)

    assert :ok = perform_job(DeliverTrialEmail, args(user))
    assert_no_email_sent()
  end

  test "is not sent once sales are closed again or the trial is no longer running" do
    {user, trial} = announced!("en-US")
    Sales.put(false, "test")
    assert {:cancel, :not_applicable} = perform_job(DeliverTrialEmail, args(user))

    Sales.put(true, "test")
    trial |> Ecto.Changeset.change(state: :ended) |> Repo.update!()
    assert {:cancel, :not_applicable} = perform_job(DeliverTrialEmail, args(user))
    assert_no_email_sent()
  end

  test "one job per account and kind, for ever" do
    {user, _} = announced!("en-US")
    assert {:ok, %{conflict?: false}} = Oban.insert(DeliverTrialEmail.new(args(user)))
    assert {:ok, %{conflict?: true}} = Oban.insert(DeliverTrialEmail.new(args(user)))
  end

  describe "a failing hand-over" do
    test "is retried inside the window, then recorded as failed and given up" do
      {user, _} = announced!("en-US")
      fail_mail!()

      assert {:error, _} = perform_job(DeliverTrialEmail, args(user))
      assert %Trial{announcement_email_state: :pending} = Repo.get!(Trial, user.id)

      hours = Fretmonk.Entitlements.email_retry_window_hours()
      inside = DateTime.add(DateTime.utc_now(), -(hours - 1) * 3600)
      past = DateTime.add(DateTime.utc_now(), -(hours + 1) * 3600)

      assert {:error, _} = perform_job(DeliverTrialEmail, args(user, inside))
      assert {:cancel, :window_passed} = perform_job(DeliverTrialEmail, args(user, past))

      assert %Trial{announcement_email_state: :failed, state: :running} =
               Repo.get!(Trial, user.id)

      assert Repo.reload!(user).tier == :pro
    end

    test "never sends later once failed" do
      {user, trial} = announced!("en-US")
      trial |> Ecto.Changeset.change(announcement_email_state: :failed) |> Repo.update!()

      assert :ok = perform_job(DeliverTrialEmail, args(user))
      assert_no_email_sent()
    end
  end

  describe "the ending_soon kind" do
    defp ending!(locale, attrs \\ []) do
      user = user_fixture(%{locale: locale})

      trial =
        trial_fixture(
          user,
          Keyword.merge(
            [
              starts_at: DateTime.add(@ends_at, -14 * 86_400),
              ends_at: @ends_at,
              ending_email_at: DateTime.add(@ends_at, -72 * 3600),
              ending_email_state: :pending
            ],
            attrs
          )
        )

      {user, trial}
    end

    defp ending_args(user, first_attempt_at \\ DateTime.utc_now()),
      do: %{args(user, first_attempt_at) | "kind" => "ending_soon"}

    test "says what changes and what does not, in the account's language, and links the plans" do
      {user, _} = ending!("en-US")
      assert :ok = perform_job(DeliverTrialEmail, ending_args(user))

      assert_email_sent(fn email ->
        assert email.to == [{"", user.email}]

        for body <- [email.text_body, email.html_body] do
          assert body =~ "February 15, 2027"
          assert body =~ "/account/pro"
        end

        assert email.text_body =~ ~r/read it|only read/i
        assert email.text_body =~ ~r/daily practice/i
        assert email.text_body =~ ~r/nothing you made is deleted/i
        refute email.text_body =~ ~r/card number|\d{4} \d{4}/
        true
      end)

      assert %Trial{ending_email_state: :sent, announcement_email_state: nil} =
               Repo.get!(Trial, user.id)
    end

    test "Portuguese account gets Portuguese" do
      {user, _} = ending!("pt-BR")
      assert :ok = perform_job(DeliverTrialEmail, ending_args(user))

      assert_email_sent(fn email ->
        email.to == [{"", user.email}] and email.text_body =~ "15 de fev"
      end)
    end

    test "is not repeated" do
      {user, _} = ending!("en-US")
      assert :ok = perform_job(DeliverTrialEmail, ending_args(user))
      assert_email_sent()
      assert :ok = perform_job(DeliverTrialEmail, ending_args(user))
      assert_no_email_sent()
    end

    test "is not sent when the account subscribed, the trial is paused, or the account is gone" do
      {converted, _} =
        ending!("en-US", state: :converted, converted_at: DateTime.utc_now(:second))

      assert {:cancel, :not_applicable} = perform_job(DeliverTrialEmail, ending_args(converted))

      {paused, _} = ending!("en-US", state: :paused, remaining_seconds: 3600)
      assert {:cancel, :not_applicable} = perform_job(DeliverTrialEmail, ending_args(paused))

      {gone, _} = ending!("en-US")
      Repo.delete!(gone)
      assert :ok = perform_job(DeliverTrialEmail, ending_args(gone))

      assert_no_email_sent()
    end

    test "is independent of the reminder opt-in (a service notice)" do
      {user, _} = ending!("en-US")
      assert :ok = perform_job(DeliverTrialEmail, ending_args(user))
      assert_email_sent()
    end

    test "after 24 hours of failures exactly one failure is recorded and it is never sent later" do
      {user, _} = ending!("en-US")
      fail_mail!()

      hours = Fretmonk.Entitlements.email_retry_window_hours()
      inside = DateTime.add(DateTime.utc_now(), -(hours - 1) * 3600)
      past = DateTime.add(DateTime.utc_now(), -(hours + 1) * 3600)

      assert {:error, _} = perform_job(DeliverTrialEmail, ending_args(user, inside))
      assert %Trial{ending_email_state: :pending} = Repo.get!(Trial, user.id)
      assert {:cancel, :window_passed} = perform_job(DeliverTrialEmail, ending_args(user, past))

      assert %Trial{ending_email_state: :failed, state: :running} = Repo.get!(Trial, user.id)
      assert :ok = perform_job(DeliverTrialEmail, ending_args(user))
      assert_no_email_sent()
    end
  end
end

defmodule Fretmonk.Billing.Workers.PixWorkersTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Ecto.Query, only: [from: 2]
  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures
  import Swoosh.TestAssertions

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{ProEntitlement, Purchase, Sales, Subscription}

  alias Fretmonk.Billing.Workers.{
    DeliverPixReminder,
    DispatchPixReminders,
    EndPaidPeriods,
    ExpirePixCodes
  }

  setup do
    Sales.put(true, "test")
    :ok
  end

  defp now, do: DateTime.utc_now(:second)
  # An account made while sales are open starts a trial (072); these tests are about paid periods.
  defp pro!(user) do
    Repo.delete_all(from(t in Fretmonk.Billing.Trial, where: t.user_id == ^user.id))
    user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()
  end

  defp tier(user), do: Repo.get!(User, user.id).tier

  defp entitlement!(user, paid_until, attrs \\ %{}) do
    Repo.insert!(
      struct!(
        %ProEntitlement{user_id: user.id, paid_until: paid_until, source: :pix},
        attrs
      )
    )
  end

  defp pix_purchase(user, attrs) do
    purchase_fixture(
      user,
      Map.merge(
        %{
          method: :pix,
          currency: :brl,
          amount: 1990,
          pix_code: "00020126code",
          pix_qr_url: "https://simulated.payments.test/pix/x.png"
        },
        attrs
      )
    )
  end

  describe "ExpirePixCodes" do
    test "expires overdue codes, clears code and QR and broadcasts" do
      user = free!(user_fixture())
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))
      overdue = pix_purchase(user, %{expires_at: DateTime.add(now(), -5, :second)})
      running = pix_purchase(user, %{expires_at: DateTime.add(now(), 600, :second)})

      assert :ok = perform_job(ExpirePixCodes, %{})

      assert %Purchase{state: :expired, pix_code: nil, pix_qr_url: nil} =
               Repo.get!(Purchase, overdue.id)

      assert %Purchase{state: :awaiting_payment, pix_code: "00020126code"} =
               Repo.get!(Purchase, running.id)

      id = overdue.id
      assert_receive {:purchase_updated, ^id}
    end

    test "a payment that still arrives for an expired code is honored" do
      user = free!(user_fixture())
      purchase = pix_purchase(user, %{expires_at: DateTime.add(now(), -5, :second)})
      assert :ok = perform_job(ExpirePixCodes, %{})

      :ok = purchase |> pix_succeeded(amount: 1990) |> reduced() |> Billing.apply_event()

      assert tier(user) == :pro
      assert Repo.get!(Purchase, purchase.id).state == :paid
    end
  end

  describe "EndPaidPeriods" do
    test "moves only expired paid accounts to Free and broadcasts" do
      ended = user_fixture() |> pro!()
      running = user_fixture() |> pro!()
      never_paid = user_fixture() |> pro!()
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(ended.id))

      entitlement!(ended, DateTime.add(now(), -60, :second))
      entitlement!(running, DateTime.add(now(), 3600, :second))

      assert :ok = perform_job(EndPaidPeriods, %{})

      assert tier(ended) == :free
      assert tier(running) == :pro
      assert tier(never_paid) == :pro
      assert_receive {:tier_changed, :free}
    end

    test "does nothing while sales are closed" do
      ended = user_fixture() |> pro!()
      entitlement!(ended, DateTime.add(now(), -60, :second))
      Sales.put(false, "test")

      assert Billing.end_paid_periods() == 0
      assert tier(ended) == :pro
    end

    test "keeps an account a live subscription still covers" do
      subscriber = user_fixture() |> pro!()
      entitlement!(subscriber, DateTime.add(now(), -60, :second), %{source: :card})
      purchase = purchase_fixture(subscriber, %{state: :paid})

      Repo.insert!(%Subscription{
        user_id: subscriber.id,
        purchase_id: purchase.id,
        plan: :monthly,
        currency: :usd,
        amount: 500,
        provider_subscription_ref: "sub_cover",
        state: :active,
        current_period_end: DateTime.add(now(), 3600, :second)
      })

      assert Billing.end_paid_periods() == 0
      assert tier(subscriber) == :pro
    end

    test "counts the accounts moved" do
      for _ <- 1..2 do
        user = user_fixture() |> pro!()
        entitlement!(user, DateTime.add(now(), -1, :second))
      end

      assert Billing.end_paid_periods() == 2
    end
  end

  describe "DispatchPixReminders and DeliverPixReminder" do
    defp opted_in!(user, days_left, attrs \\ %{}) do
      user |> pro!()

      entitlement!(
        user,
        DateTime.add(now(), days_left * 86_400 - 3600, :second),
        Map.merge(%{pix_reminders_on_at: now()}, attrs)
      )
    end

    test "enqueues one reminder per end, for accounts that opted in" do
      user = user_fixture()
      entitlement = opted_in!(user, 6)
      silent = user_fixture() |> pro!()
      entitlement!(silent, DateTime.add(now(), 5 * 86_400, :second))
      far = user_fixture()
      opted_in!(far, 20)

      assert :ok = perform_job(DispatchPixReminders, %{})

      assert [job] = all_enqueued(worker: DeliverPixReminder)
      assert job.args["user_id"] == user.id
      assert job.args["paid_until"] == DateTime.to_iso8601(entitlement.paid_until)
    end

    test "skips accounts that stopped the reminders and active subscribers" do
      stopped = user_fixture()
      opted_in!(stopped, 3, %{pix_reminders_off_at: now()})
      subscriber = user_fixture()
      opted_in!(subscriber, 3)
      purchase = purchase_fixture(subscriber, %{state: :paid})

      Repo.insert!(%Subscription{
        user_id: subscriber.id,
        purchase_id: purchase.id,
        plan: :monthly,
        currency: :brl,
        amount: 1990,
        provider_subscription_ref: "sub_remind",
        state: :active,
        current_period_end: DateTime.add(now(), 30, :day)
      })

      assert :ok = perform_job(DispatchPixReminders, %{})
      assert all_enqueued(worker: DeliverPixReminder) == []
    end

    test "a reminder already sent for this end is not queued again" do
      user = user_fixture()
      entitlement = opted_in!(user, 3)

      entitlement
      |> Ecto.Changeset.change(pix_reminder_for: entitlement.paid_until)
      |> Repo.update!()

      assert Billing.pix_reminders_due() == []
    end

    test "the reminder email has the language, the end date, no-renewal text and a stop link" do
      user = user_fixture() |> Ecto.Changeset.change(locale: "pt-BR") |> Repo.update!()
      entitlement = opted_in!(user, 4)
      args = %{"user_id" => user.id, "paid_until" => DateTime.to_iso8601(entitlement.paid_until)}

      assert :ok = perform_job(DeliverPixReminder, args)

      assert_email_sent(fn email ->
        assert email.to == [{"", user.email}]
        assert email.subject =~ "termina"
        assert email.text_body =~ "não renova sozinho"
        assert email.text_body =~ "/pro/reminders/off/"
        assert email.html_body =~ "/pro/reminders/off/"
        assert email.text_body =~ Integer.to_string(entitlement.paid_until.year)
        true
      end)

      assert Repo.get!(ProEntitlement, user.id).pix_reminder_for == entitlement.paid_until
      assert Repo.get!(ProEntitlement, user.id).reminder_off_token_hash

      # the same end is never reminded twice
      assert :ok = perform_job(DeliverPixReminder, args)
      assert_no_email_sent()
    end

    test "a reminder stopped after it was queued sends nothing" do
      user = user_fixture()
      entitlement = opted_in!(user, 4, %{pix_reminders_off_at: now()})
      args = %{"user_id" => user.id, "paid_until" => DateTime.to_iso8601(entitlement.paid_until)}

      assert :ok = perform_job(DeliverPixReminder, args)
      assert_no_email_sent()
    end

    test "a Pix payment with the reminder box ticked turns reminders on, without it turns them off" do
      user = free!(user_fixture())
      opted = pix_purchase(user, %{pix_reminder_opt_in: true})

      :ok =
        opted
        |> pix_succeeded(amount: 1990, intent: "pi_on")
        |> reduced()
        |> Billing.apply_event()

      assert Repo.get!(ProEntitlement, user.id).pix_reminders_on_at

      plain = pix_purchase(user, %{pix_reminder_opt_in: false})

      :ok =
        plain
        |> pix_succeeded(amount: 1990, intent: "pi_off")
        |> reduced()
        |> Billing.apply_event()

      assert Repo.get!(ProEntitlement, user.id).pix_reminders_on_at == nil
    end
  end
end

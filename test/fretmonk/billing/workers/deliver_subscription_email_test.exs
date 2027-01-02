defmodule Fretmonk.Billing.Workers.DeliverSubscriptionEmailTest do
  use Fretmonk.DataCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures, only: [free!: 1]
  import Fretmonk.SubscriptionFixtures
  import Swoosh.TestAssertions

  alias Fretmonk.Billing
  alias Fretmonk.Billing.SubscriptionEvent
  alias Fretmonk.Billing.Workers.DeliverSubscriptionEmail

  defp locale!(user, locale), do: user |> Ecto.Changeset.change(locale: locale) |> Repo.update!()

  defp event!(locale, kind, data) do
    user = free!(locale!(user_fixture(), locale))
    subscription = card_account!(user)
    {:ok, event} = Billing.record_event(subscription, kind, "key", data)
    {user, event}
  end

  test "one email per event, to the account's address only" do
    {user, event} =
      event!("en-US", :cancelled, %{ends_at: ~U[2027-03-01 10:00:00Z], switch_discarded: true})

    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => event.id})

    assert_email_sent(fn email ->
      assert email.to == [{"", user.email}]
      assert email.subject == "Your Fretmonk Pro cancellation is confirmed"
      assert email.text_body =~ "March 1, 2027"
      assert email.html_body =~ "March 1, 2027"
      assert email.text_body =~ "plan switch you had scheduled will not happen"
      assert email.text_body =~ "/account/subscription"
      true
    end)

    assert %SubscriptionEvent{email_sent_at: %DateTime{}} = Repo.get!(SubscriptionEvent, event.id)

    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => event.id})
    assert_no_email_sent()
  end

  test "the job is unique per event" do
    {_user, event} =
      event!("en-US", :cancellation_undone, %{next_charge_at: ~U[2027-03-01 10:00:00Z]})

    assert {:ok, %Oban.Job{conflict?: true}} =
             Oban.insert(DeliverSubscriptionEmail.new(%{"event_id" => event.id}))

    assert [_only_one] = all_enqueued(worker: DeliverSubscriptionEmail)
  end

  test "the language is read at send time" do
    {user, event} = event!("en-US", :switch_undone, %{})
    locale!(user, "pt-BR")

    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => event.id})
    assert_email_sent(subject: "A troca de plano do seu Fretmonk Pro foi desfeita")
  end

  test "an unknown language falls back to English" do
    {_user, event} = event!("xx-XX", :renewal_not_fixed, %{})

    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => event.id})
    assert_email_sent(subject: "Your Fretmonk Pro subscription ended")
  end

  test "the renewal failure says when Pro ends and where to fix it, with no card number" do
    {_user, event} = event!("en-US", :renewal_failed, %{grace_ends_at: ~U[2027-03-08 10:00:00Z]})

    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => event.id})

    assert_email_sent(fn email ->
      assert email.text_body =~ "March 8, 2027"
      assert email.text_body =~ "/account/subscription"
      refute email.text_body =~ ~r/\d{12,}/
      true
    end)
  end

  test "the card change names the short form only" do
    {_user, event} = event!("pt-BR", :card_changed, %{card_brand: "visa", card_last4: "4242"})

    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => event.id})

    assert_email_sent(fn email ->
      assert email.text_body =~ "Visa •••• 4242"
      assert email.html_body =~ "Visa •••• 4242"
      true
    end)
  end

  test "a switch scheduled says plan, price and day" do
    {_user, event} =
      event!("en-US", :switch_scheduled, %{
        plan: :yearly,
        amount: 3900,
        currency: :usd,
        effective_at: ~U[2027-04-01 00:00:00Z]
      })

    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => event.id})

    assert_email_sent(fn email ->
      assert email.text_body =~ "US$39"
      assert email.text_body =~ "April 1, 2027"
      true
    end)
  end

  test "an event without an email, or whose account is gone, sends nothing" do
    user = free!(user_fixture())
    subscription = card_account!(user)
    {:ok, fixed} = Billing.record_event(subscription, :renewal_fixed, "k", %{})

    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => fixed.id})
    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => 0})

    {_gone, event} = event!("en-US", :switch_undone, %{})
    Repo.update_all(SubscriptionEvent, set: [user_id: nil])
    assert :ok = perform_job(DeliverSubscriptionEmail, %{"event_id" => event.id})

    assert_no_email_sent()
  end
end

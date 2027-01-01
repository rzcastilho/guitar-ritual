defmodule Fretmonk.Billing.Workers.DeliverPaymentConfirmationTest do
  use Fretmonk.DataCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures
  import Swoosh.TestAssertions

  alias Fretmonk.Billing
  alias Fretmonk.Billing.Payment
  alias Fretmonk.Billing.Workers.DeliverPaymentConfirmation

  defp pay(user, attrs \\ %{}) do
    purchase = purchase_fixture(user, attrs)
    n = System.unique_integer([:positive])
    event = purchase |> invoice_paid(invoice: "in_#{n}", subscription: "sub_#{n}") |> reduced()
    :ok = Billing.apply_event(event)
    {purchase, Repo.get_by!(Payment, purchase_id: purchase.id)}
  end

  defp locale!(user, locale) do
    user |> Ecto.Changeset.change(locale: locale) |> Repo.update!()
  end

  test "applying a payment queues one confirmation for it" do
    user = free!(user_fixture())
    {_purchase, payment} = pay(user)

    assert_enqueued(worker: DeliverPaymentConfirmation, args: %{"payment_id" => payment.id})
  end

  test "one email per payment, in the account's language, to the account's address only" do
    user = free!(locale!(user_fixture(), "pt-BR"))
    {_purchase, payment} = pay(user)

    assert :ok = perform_job(DeliverPaymentConfirmation, %{"payment_id" => payment.id})

    assert_email_sent(fn email ->
      assert email.to == [{"", user.email}]
      assert email.subject =~ "confirmado"
      assert email.text_body =~ "US$5"
      assert email.html_body =~ "US$5"
      refute email.text_body =~ "Pix"
      true
    end)

    assert Repo.get!(Payment, payment.id).confirmation_email_sent_at

    # a second run sends nothing more
    assert :ok = perform_job(DeliverPaymentConfirmation, %{"payment_id" => payment.id})
    assert_no_email_sent()
  end

  test "English accounts and unknown languages get English" do
    user = free!(locale!(user_fixture(), "en-US"))
    {_purchase, payment} = pay(user)
    assert :ok = perform_job(DeliverPaymentConfirmation, %{"payment_id" => payment.id})
    assert_email_sent(subject: "Your Fretmonk Pro payment is confirmed")

    other = free!(locale!(user_fixture(), "xx-XX"))
    {_purchase, other_payment} = pay(other)
    assert :ok = perform_job(DeliverPaymentConfirmation, %{"payment_id" => other_payment.id})
    assert_email_sent(subject: "Your Fretmonk Pro payment is confirmed")
  end

  test "a payment whose account is gone sends nothing" do
    user = free!(user_fixture())
    {_purchase, payment} = pay(user)
    Repo.delete!(user)

    assert :ok = perform_job(DeliverPaymentConfirmation, %{"payment_id" => payment.id})
    assert_no_email_sent()
  end

  describe "the stop link of the Pix reminder" do
    defp pix_pay(user, opt_in?) do
      purchase =
        purchase_fixture(user, %{
          method: :pix,
          currency: :brl,
          amount: 1990,
          pix_reminder_opt_in: opt_in?
        })

      :ok = purchase |> pix_succeeded(amount: 1990) |> reduced() |> Billing.apply_event()
      Repo.get_by!(Payment, purchase_id: purchase.id)
    end

    test "a Pix payment of a buyer who asked for the reminder carries the stop link" do
      user = free!(user_fixture())
      payment = pix_pay(user, true)

      assert :ok = perform_job(DeliverPaymentConfirmation, %{"payment_id" => payment.id})

      assert_email_sent(fn email ->
        assert email.text_body =~ "/pro/reminders/off/"
        assert email.html_body =~ "/pro/reminders/off/"
        true
      end)
    end

    test "a Pix payment without the reminder has no stop link" do
      user = free!(user_fixture())
      payment = pix_pay(user, false)

      assert :ok = perform_job(DeliverPaymentConfirmation, %{"payment_id" => payment.id})

      assert_email_sent(fn email ->
        refute email.text_body =~ "/pro/reminders/off/"
        true
      end)
    end
  end
end

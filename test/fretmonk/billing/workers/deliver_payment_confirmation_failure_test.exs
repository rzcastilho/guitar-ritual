defmodule Fretmonk.Billing.Workers.DeliverPaymentConfirmationFailureTest do
  # Swaps the mail adapter, which is global application env: never concurrent with other tests
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures

  alias Fretmonk.Billing
  alias Fretmonk.Billing.Payment
  alias Fretmonk.Billing.Workers.DeliverPaymentConfirmation

  defp pay(user) do
    purchase = purchase_fixture(user)
    n = System.unique_integer([:positive])
    event = purchase |> invoice_paid(invoice: "in_#{n}", subscription: "sub_#{n}") |> reduced()
    :ok = Billing.apply_event(event)
    {purchase, Repo.get_by!(Payment, purchase_id: purchase.id)}
  end

  test "a failed hand-over is retried and Pro stays granted" do
    user = free!(user_fixture())
    {_purchase, payment} = pay(user)

    mailer = Application.fetch_env!(:fretmonk, Fretmonk.Reminders.Mailer)
    Application.put_env(:fretmonk, Fretmonk.Reminders.Mailer, adapter: __MODULE__.Failing)
    on_exit(fn -> Application.put_env(:fretmonk, Fretmonk.Reminders.Mailer, mailer) end)

    assert {:error, _} = perform_job(DeliverPaymentConfirmation, %{"payment_id" => payment.id})
    assert is_nil(Repo.get!(Payment, payment.id).confirmation_email_sent_at)
    assert Repo.reload!(user).tier == :pro
  end

  defmodule Failing do
    use Swoosh.Adapter

    @impl true
    def deliver(_email, _config), do: {:error, :down}
  end
end

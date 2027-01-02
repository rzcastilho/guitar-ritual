defmodule Fretmonk.Billing.Workers.DeliverPaymentConfirmation do
  @moduledoc """
  Sends the confirmation email of one payment, after the commit that applied it (research R-10).
  One email per payment: the job is unique per `payment_id` and a payment already marked as sent
  ends it. A failed hand-over is retried and never touches Pro (US7-2). The email goes to the
  account's own address only (FR-028); an account deleted meanwhile has nobody to send to.
  """
  use Oban.Worker,
    queue: :billing_email,
    max_attempts: 20,
    unique: [
      keys: [:payment_id],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable]
    ]

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{Email, Payment, Purchase}
  alias Fretmonk.{Clock, Repo}
  alias Fretmonk.Reminders.Mailer

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(30 * Integer.pow(2, attempt - 1), 600)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"payment_id" => payment_id}}) do
    with %Payment{confirmation_email_sent_at: nil} = payment <- Repo.get(Payment, payment_id),
         %User{} = user <- payment.user_id && Repo.get(User, payment.user_id) do
      deliver(payment, user)
    else
      _already_sent_or_gone -> :ok
    end
  end

  defp deliver(payment, user) do
    email =
      Email.confirmation(user, %{
        plan: plan(payment),
        method: payment.method,
        amount: payment.amount,
        currency: payment.currency,
        covers_until: payment.covers_until,
        stop_url: stop_url(payment)
      })

    case Mailer.deliver(email) do
      {:ok, _response} ->
        payment
        |> Ecto.Changeset.change(
          confirmation_email_sent_at: DateTime.truncate(Clock.utc_now(), :second)
        )
        |> Repo.update!()

        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp plan(payment) do
    case Repo.get(Purchase, payment.purchase_id) do
      %{plan: plan} -> plan
      nil -> :monthly
    end
  end

  # A Pix buyer who asked for the reminder gets the way to stop it in the confirmation too.
  defp stop_url(%Payment{method: :pix} = payment) do
    with %Purchase{pix_reminder_opt_in: true} <- Repo.get(Purchase, payment.purchase_id) do
      Billing.pix_reminder_stop_url(payment.user_id)
    else
      _no_reminder -> nil
    end
  end

  defp stop_url(_payment), do: nil
end

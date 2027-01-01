defmodule Fretmonk.Billing.Workers.DeliverPixReminder do
  @moduledoc """
  Sends the Pix renewal reminder of one end of Pro (research R-10): unique per `user_id` and
  `paid_until`, so each end is reminded once. At send time the reminder is checked again, so an
  account that stopped the reminders, paid again or subscribed meanwhile gets nothing. A failed
  hand-over is retried and never touches Pro.
  """
  use Oban.Worker,
    queue: :billing_email,
    max_attempts: 20,
    unique: [
      keys: [:user_id, :paid_until],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable, :completed]
    ]

  alias Fretmonk.Billing
  alias Fretmonk.Billing.Email
  alias Fretmonk.Reminders.Mailer

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(30 * Integer.pow(2, attempt - 1), 600)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id, "paid_until" => paid_until}}) do
    with {:ok, paid_until, _offset} <- DateTime.from_iso8601(paid_until),
         %{user: user, stop_url: stop_url} <- Billing.pix_reminder_details(user_id, paid_until) do
      case Mailer.deliver(Email.pix_reminder(user, %{ends_at: paid_until, stop_url: stop_url})) do
        {:ok, _response} -> Billing.mark_pix_reminded(user_id, paid_until)
        {:error, reason} -> {:error, reason}
      end
    else
      _no_longer_due -> :ok
    end
  end
end

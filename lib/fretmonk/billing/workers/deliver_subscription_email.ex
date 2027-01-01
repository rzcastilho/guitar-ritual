defmodule Fretmonk.Billing.Workers.DeliverSubscriptionEmail do
  @moduledoc """
  Sends the email of one `subscription_events` row, after the commit that recorded it (spec 071,
  R-06, R-12). One event, one email: the job is unique per `event_id` for ever and an event
  already marked as sent ends it. The account's language is read now, not when the event happened,
  with English as the fallback. A failed hand-over is retried with a growing delay and never
  touches the subscription or Pro. An account deleted meanwhile has nobody to send to.
  """
  use Oban.Worker,
    queue: :billing,
    max_attempts: 20,
    unique: [keys: [:event_id], period: :infinity]

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing.{SubscriptionEmail, SubscriptionEvent}
  alias Fretmonk.{Clock, Repo}
  alias Fretmonk.Reminders.Mailer

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(30 * Integer.pow(2, attempt - 1), 600)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"event_id" => event_id}}) do
    with %SubscriptionEvent{email_sent_at: nil} = event <- Repo.get(SubscriptionEvent, event_id),
         kind when not is_nil(kind) <- SubscriptionEmail.for_event(event.kind),
         %User{} = user <- event.user_id && Repo.get(User, event.user_id) do
      deliver(event, kind, user)
    else
      _already_sent_without_email_or_gone -> :ok
    end
  end

  defp deliver(event, kind, user) do
    case Mailer.deliver(SubscriptionEmail.build(kind, user, event.data)) do
      {:ok, _response} ->
        event
        |> Ecto.Changeset.change(email_sent_at: DateTime.truncate(Clock.utc_now(), :second))
        |> Repo.update!()

        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end

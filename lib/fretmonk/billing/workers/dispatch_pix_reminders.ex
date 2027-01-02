defmodule Fretmonk.Billing.Workers.DispatchPixReminders do
  @moduledoc """
  Hourly, queues one reminder for each Pix account whose Pro ends within 7 days and who asked for
  it (opt-in, constitution IV; research R-10). Works whatever the sales state: a reminder changes
  nothing about Pro.
  """
  use Oban.Worker, queue: :billing_email, max_attempts: 3, unique: [period: 3600]

  alias Fretmonk.Billing
  alias Fretmonk.Billing.Workers.DeliverPixReminder

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    for {user_id, paid_until} <- Billing.pix_reminders_due() do
      Oban.insert!(
        DeliverPixReminder.new(%{
          "user_id" => user_id,
          "paid_until" => DateTime.to_iso8601(paid_until)
        })
      )
    end

    :ok
  end
end

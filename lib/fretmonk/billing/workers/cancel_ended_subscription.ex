defmodule Fretmonk.Billing.Workers.CancelEndedSubscription do
  @moduledoc """
  Cancels at the payment company the subscription the product has ended (a renewal not fixed in
  its grace, or a cancellation that fell in a grace), so no further attempt is ever made
  (spec 071, FR-011). Retried until the company answers `:ok`; unique per company reference.
  """
  use Oban.Worker,
    queue: :billing,
    max_attempts: 20,
    unique: [
      keys: [:subscription_ref],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable]
    ]

  alias Fretmonk.Billing.Provider

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"subscription_ref" => ref}}) when is_binary(ref) do
    case Provider.adapter().cancel_subscription(ref) do
      :ok -> :ok
      {:error, reason} -> {:error, reason}
    end
  end
end

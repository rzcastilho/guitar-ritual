defmodule Fretmonk.Billing.Workers.CancelDuplicateSubscription do
  @moduledoc """
  Cancels at once the company subscription of a second card purchase that was paid while the
  account already had a live one (contracts/webhook.md § 3, US5-3), so it never renews. No
  subscription row exists for it, so this never touches the partial unique index. Retried.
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

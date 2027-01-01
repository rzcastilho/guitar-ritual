defmodule Fretmonk.Billing.Workers.ReconcileSubscription do
  @moduledoc """
  Reads a subscription as the payment company holds it and writes the real state into the row
  (spec 071, R-09; FR-023, FR-030). It runs after an owner action that was not confirmed in time
  (the company may have applied it) and when a difference is suspected. A difference is corrected
  and recorded as one `mismatch` issue; nothing else of the company's answer is stored.

  Unique per subscription for 60 seconds, so a burst of unconfirmed presses reads the company once.
  While the company is down the job fails and Oban retries it later; nothing is written meanwhile.
  """
  use Oban.Worker,
    queue: :billing,
    max_attempts: 10,
    unique: [
      keys: [:subscription_id],
      period: 60,
      states: [:available, :scheduled, :executing, :retryable]
    ]

  alias Fretmonk.Billing
  alias Fretmonk.Billing.{Provider, Subscription}
  alias Fretmonk.Repo

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(30 * Integer.pow(2, attempt - 1), 900)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"subscription_id" => subscription_id}}) do
    case Repo.get(Subscription, subscription_id) do
      %Subscription{provider_subscription_ref: ref} when is_binary(ref) ->
        reconcile(subscription_id, ref)

      _no_subscription ->
        :ok
    end
  end

  defp reconcile(subscription_id, ref) do
    case Provider.call(:fetch_subscription, [ref]) do
      {:ok, remote} ->
        _ = Billing.correct_drift(subscription_id, remote)
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end

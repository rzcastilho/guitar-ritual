defmodule Fretmonk.Billing.Workers.CancelDeletedSubscription do
  @moduledoc """
  Cancels at the payment company, at once, the subscription of a deleted account, so no charge is
  made afterwards (spec 071, FR-019, FR-020). Inserted in the deletion's transaction; the deletion
  never waits on the company. Retried with a growing pause (capped, about a week in all) until the
  company answers `:ok`. After the first failed attempt one `cancel_pending` issue is recorded for
  the team (FR-030). Args hold the company and the subscription reference only, never an account id.
  """
  use Oban.Worker,
    queue: :billing,
    max_attempts: 50,
    unique: [
      keys: [:subscription_ref],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable]
    ]

  alias Fretmonk.Billing
  alias Fretmonk.Billing.Provider

  @max_pause_s 4 * 3600

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"subscription_ref" => ref}, attempt: attempt})
      when is_binary(ref) do
    case Provider.call(:cancel_subscription, [ref]) do
      :ok ->
        :ok

      {:error, reason} ->
        if attempt == 1, do: Billing.record_issue(%{kind: :cancel_pending, provider_ref: ref})
        {:error, reason}
    end
  end

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(60 * attempt * attempt, @max_pause_s)
end

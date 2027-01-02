defmodule Fretmonk.Billing.Workers.ApplyEvent do
  @moduledoc """
  Applies one verified, reduced payment confirmation (contracts/webhook.md § 3). The args are the
  reduced event of `Fretmonk.Billing.Event`; Oban retries a failed apply, and the apply itself is
  once-only per payment, so a retry or a repeat never adds a period.
  """
  use Oban.Worker,
    queue: :billing,
    max_attempts: 20,
    unique: [
      keys: [:event_id],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable, :completed]
    ]

  alias Fretmonk.Billing

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"event_id" => _} = event}), do: Billing.apply_event(event)
end

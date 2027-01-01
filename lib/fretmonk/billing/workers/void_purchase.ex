defmodule Fretmonk.Billing.Workers.VoidPurchase do
  @moduledoc """
  Voids one unpaid purchase at the payment company, after the commit that made it redundant
  (research R-09): a card session is expired, a Pix payment cancelled, so a second tab cannot pay.
  A failed call is retried. A paid purchase is never voided, and a payment that still lands on a
  voided purchase is honored by `Billing.apply_event/1`.
  """
  use Oban.Worker,
    queue: :billing,
    max_attempts: 20,
    unique: [
      keys: [:purchase_id],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable]
    ]

  alias Fretmonk.Billing

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"purchase_id" => purchase_id}}),
    do: Billing.void_purchase(purchase_id)
end

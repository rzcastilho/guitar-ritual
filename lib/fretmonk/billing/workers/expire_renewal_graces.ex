defmodule Fretmonk.Billing.Workers.ExpireRenewalGraces do
  @moduledoc """
  Each minute, ends the subscriptions whose renewal grace ran out without a payment, and those
  cancelled during a grace whose last Pro instant has passed (spec 071, FR-008, FR-011, R-05); see
  `Billing.expire_renewal_graces/1`. The sweep is idempotent: a grace or subscription already
  closed is left alone. Pro itself ends in `EndPaidPeriods` at the same instant.
  """
  use Oban.Worker, queue: :billing, max_attempts: 3, unique: [period: 60]

  alias Fretmonk.Billing

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    _count = Billing.expire_renewal_graces()
    :ok
  end
end

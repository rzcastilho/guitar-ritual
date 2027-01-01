defmodule Fretmonk.Billing.Workers.EndPaidPeriods do
  @moduledoc """
  Each minute, moves to Free the Pro accounts whose paid period has run out (FR-020, R-07). Only
  while sales are open and never an account with a live card subscription; see
  `Billing.end_paid_periods/1`. The 068 Free rules then apply as for any Free account.
  """
  use Oban.Worker, queue: :billing, max_attempts: 3, unique: [period: 60]

  alias Fretmonk.Billing

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    _count = Billing.end_paid_periods()
    :ok
  end
end

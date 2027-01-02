defmodule Fretmonk.Billing.Workers.ExpirePixCodes do
  @moduledoc """
  Each minute, marks the unpaid Pix purchases past their time as `expired`, clears their code and
  QR address and tells the account's open page (FR-010, R-14). A payment that still arrives for
  an expired code is honored by `Billing.apply_event/1`.
  """
  use Oban.Worker, queue: :billing, max_attempts: 3, unique: [period: 60]

  alias Fretmonk.Billing

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    _count = Billing.expire_pix_codes()
    :ok
  end
end

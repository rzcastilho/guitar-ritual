defmodule Fretmonk.Metrics.Workers.RecordFeatureUse do
  @moduledoc """
  Stores one feature-use fact scheduled by the server (`older_history`, feature 058). Idempotent
  (the table's primary key), and writes nothing when the account has been removed. Failures are
  retried with a capped backoff, keeping the original date.
  """

  use Oban.Worker,
    queue: :metrics,
    max_attempts: 500,
    unique: [
      period: 24 * 60 * 60,
      fields: [:worker, :args],
      keys: [:account_id, :feature, :date]
    ]

  alias Fretmonk.Metrics

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(Integer.pow(2, attempt), 600)

  @impl Oban.Worker
  def perform(%Oban.Job{
        args: %{"account_id" => account_id, "feature" => feature, "date" => date}
      }) do
    _ = Metrics.record_feature_use(account_id, feature, date)
    :ok
  end
end

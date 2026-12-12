defmodule Fretmonk.Reports.Workers.ForwardReport do
  @moduledoc """
  Forwards one stored report to the team channel, retrying until the channel confirms
  (contracts/contexts.md § 3). Enqueued in the same transaction as the report row.
  """
  use Oban.Worker,
    queue: :reports,
    max_attempts: 100_000,
    unique: [
      keys: [:report_id],
      states: [:available, :scheduled, :executing, :retryable],
      period: :infinity
    ]

  require Logger

  alias Fretmonk.Reports
  alias Fretmonk.Reports.{Channel, Report}

  @max_backoff_s 600

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"report_id" => report_id}}) do
    case Reports.get_for_forwarding(report_id) do
      nil -> :ok
      %Report{forwarded_at: %DateTime{}} -> :ok
      %Report{} = report -> forward(report)
    end
  end

  defp forward(%Report{} = report) do
    case Channel.deliver(Reports.payload(report)) do
      :ok ->
        Reports.mark_forwarded(report.id)
        :ok

      {:error, reason} ->
        Logger.warning("report_forward_failed",
          event: "report_forward_failed",
          report_id: report.id,
          reason: inspect(reason, limit: 5, printable_limit: 80)
        )

        {:error, reason}
    end
  end

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}) do
    base = min(Integer.pow(2, min(attempt, 10)), @max_backoff_s)
    base + :rand.uniform(max(div(base, 10), 1)) - 1
  end
end

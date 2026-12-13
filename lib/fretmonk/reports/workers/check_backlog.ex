defmodule Fretmonk.Reports.Workers.CheckBacklog do
  @moduledoc """
  Every minute: re-enqueues pending reports that lost their job, then emits one tagged
  `report_backlog` alert when forwarding stalls (research R-07).
  """
  use Oban.Worker, queue: :default, max_attempts: 1

  import Ecto.Query

  require Logger

  alias Fretmonk.{Clock, Repo}
  alias Fretmonk.Reports.{BacklogAlert, Report}
  alias Fretmonk.Reports.Workers.ForwardReport

  @repo_opts [log: false]

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    sweep()
    evaluate()
    :ok
  end

  # Unique on `report_id`, so a report with a live job is a no-op.
  defp sweep do
    ids =
      Repo.all(
        from(r in Report,
          where: is_nil(r.forwarded_at),
          order_by: [asc: r.inserted_at],
          select: r.id
        ),
        @repo_opts
      )

    Enum.each(ids, &Oban.insert(ForwardReport.new(%{report_id: &1})))
  end

  defp evaluate do
    config = Application.get_env(:fretmonk, Fretmonk.Reports, [])

    {count, oldest} =
      Repo.one(
        from(r in Report,
          where: is_nil(r.forwarded_at),
          select: {count(r.id), min(r.inserted_at)}
        ),
        @repo_opts
      )

    age = if oldest, do: max(DateTime.diff(Clock.utc_now(), oldest), 0), else: 0

    stalled? = count >= config[:alert_count] or age > config[:alert_age_s]
    healthy? = count < config[:alert_count] and age <= config[:alert_age_s]

    Repo.transaction(
      fn ->
        alert =
          Repo.one!(from(a in BacklogAlert, where: a.id == 1, lock: "FOR UPDATE"), @repo_opts)

        cond do
          stalled? and is_nil(alert.alerted_at) ->
            Logger.error("report_backlog",
              event: "report_backlog",
              alert: true,
              count: count,
              oldest_age_seconds: age
            )

            set_alerted_at(Clock.utc_now())

          healthy? and not is_nil(alert.alerted_at) ->
            set_alerted_at(nil)

          true ->
            :ok
        end
      end,
      @repo_opts
    )
  end

  defp set_alerted_at(value),
    do:
      Repo.update_all(
        from(a in BacklogAlert, where: a.id == 1),
        [set: [alerted_at: value]],
        @repo_opts
      )
end

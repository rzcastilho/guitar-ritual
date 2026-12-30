defmodule Fretmonk.Reminders.Workers.PruneDays do
  @moduledoc """
  Deletes the handled-day rows older than 30 days (data-model.md § 2, FR-016). Runs daily from
  the Oban crontab; the crontab names this module, so it must exist for the application to boot.
  """
  use Oban.Worker, queue: :default

  import Ecto.Query

  alias Fretmonk.Reminders.Day
  alias Fretmonk.Repo

  @keep_days 30

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    cutoff = Date.add(Fretmonk.Clock.utc_now() |> DateTime.to_date(), -@keep_days)
    Repo.delete_all(from(d in Day, where: d.date < ^cutoff), log: false)
    :ok
  end
end

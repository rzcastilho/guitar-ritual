defmodule GuitarRitual.Practice.Workers.PruneDayStates do
  @moduledoc """
  Daily job that deletes day states older than three days (R-17). A new day starts from
  scratch (FR-011), so older states are never read again. Completed sessions are kept.
  """
  use Oban.Worker, queue: :default, max_attempts: 3

  import Ecto.Query

  alias GuitarRitual.Practice.DayState
  alias GuitarRitual.Repo

  @retention_days 3

  @impl Oban.Worker
  def perform(_job) do
    cutoff = Date.add(Date.utc_today(), -@retention_days)
    Repo.delete_all(from(s in DayState, where: s.date < ^cutoff), log: false)
    :ok
  end
end

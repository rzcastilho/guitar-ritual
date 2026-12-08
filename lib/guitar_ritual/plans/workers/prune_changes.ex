defmodule GuitarRitual.Plans.Workers.PruneChanges do
  @moduledoc """
  Daily job that deletes ledger rows older than seven days (R-06). A client keeps a
  change only while the screen is open, so older ids can never be resent.
  """
  use Oban.Worker, queue: :default, max_attempts: 3

  import Ecto.Query

  alias GuitarRitual.Plans.Change
  alias GuitarRitual.Repo

  @retention_days 7

  @impl Oban.Worker
  def perform(_job) do
    cutoff = DateTime.add(DateTime.utc_now(), -@retention_days * 86_400)
    Repo.delete_all(from(c in Change, where: c.inserted_at < ^cutoff), log: false)
    :ok
  end
end

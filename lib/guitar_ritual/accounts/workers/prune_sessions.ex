defmodule GuitarRitual.Accounts.Workers.PruneSessions do
  @moduledoc """
  Daily job that deletes sessions idle past the inactivity limit (R-07).
  Expired rows are also removed on sight, so this only tidies abandoned browsers.
  """
  use Oban.Worker, queue: :default, max_attempts: 3

  alias GuitarRitual.Accounts

  @impl Oban.Worker
  def perform(_job) do
    Accounts.prune_expired_sessions()
    :ok
  end
end

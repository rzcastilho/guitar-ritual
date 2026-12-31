defmodule Fretmonk.Accounts.Workers.PruneSignInRecords do
  @moduledoc """
  Every 15 minutes deletes request records older than one hour and sign-in links past their
  expiry (spec 066, research R-07). A record is therefore gone at most 15 minutes after its window
  ends. Logs only the counts.
  """
  use Oban.Worker, queue: :default, max_attempts: 3

  require Logger

  alias Fretmonk.Accounts.EmailSignIn
  alias Fretmonk.Clock

  @impl Oban.Worker
  def perform(_job) do
    {links, requests} = EmailSignIn.prune(Clock.utc_now())
    Logger.info("event=sign_in_prune links=#{links} requests=#{requests}")
    :ok
  end
end

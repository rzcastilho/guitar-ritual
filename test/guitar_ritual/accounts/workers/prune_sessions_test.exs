defmodule GuitarRitual.Accounts.Workers.PruneSessionsTest do
  use GuitarRitual.DataCase, async: true
  use Oban.Testing, repo: GuitarRitual.Repo

  alias GuitarRitual.Accounts.UserSession
  alias GuitarRitual.Accounts.Workers.PruneSessions

  import GuitarRitual.AccountsFixtures

  test "deletes only sessions idle past the inactivity limit" do
    user = user_fixture()
    _fresh = session_token_fixture(user)
    stale = session_token_fixture(user)

    hash = :crypto.hash(:sha256, stale)
    old = DateTime.utc_now() |> DateTime.add(-15 * 86_400) |> DateTime.truncate(:second)

    Repo.update_all(from(s in UserSession, where: s.token_hash == ^hash),
      set: [last_active_at: old]
    )

    assert :ok = perform_job(PruneSessions, %{})

    assert [%UserSession{token_hash: remaining}] = Repo.all(UserSession)
    refute remaining == hash
  end
end

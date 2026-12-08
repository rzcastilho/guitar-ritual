defmodule GuitarRitual.Plans.Workers.PruneChangesTest do
  use GuitarRitual.DataCase, async: true
  use Oban.Testing, repo: GuitarRitual.Repo

  alias GuitarRitual.Plans.Change
  alias GuitarRitual.Plans.Workers.PruneChanges

  import GuitarRitual.ExercisesFixtures

  defp ledger_row(user_id, age_days) do
    id = Ecto.UUID.generate()

    Repo.insert_all(Change, [
      %{
        id: id,
        user_id: user_id,
        inserted_at: DateTime.add(DateTime.utc_now(), -age_days * 86_400 - 60)
      }
    ])

    id
  end

  test "deletes rows older than seven days and keeps newer ones" do
    user = scope_fixture().user
    old = ledger_row(user.id, 8)
    recent = ledger_row(user.id, 6)

    assert :ok = perform_job(PruneChanges, %{})

    ids = Repo.all(from(c in Change, select: c.id))
    assert recent in ids
    refute old in ids
  end

  test "returns :ok with nothing to prune" do
    assert :ok = perform_job(PruneChanges, %{})
  end
end

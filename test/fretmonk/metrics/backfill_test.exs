defmodule Fretmonk.Metrics.BackfillTest do
  use Fretmonk.DataCase, async: false

  alias Fretmonk.AccountsFixtures
  alias Fretmonk.Repo

  @version 20_261_211_202_028
  @path "priv/repo/migrations/20261211202028_create_usage_events.exs"

  defp sql!(sql, params \\ []), do: Ecto.Adapters.SQL.query!(Repo, sql, params)

  defp run_migration(direction) do
    module = Fretmonk.Repo.Migrations.CreateUsageEvents
    unless Code.ensure_loaded?(module), do: Code.require_file(@path)

    Ecto.Migration.Runner.run(
      Repo,
      Repo.config(),
      @version,
      module,
      :forward,
      direction,
      direction,
      log: false
    )
  end

  defp counts do
    %{rows: rows} =
      sql!("SELECT type, date, count(*) FROM usage_events GROUP BY 1, 2 ORDER BY 1, 2")

    Map.new(rows, fn [type, date, n] -> {{type, date}, n} end)
  end

  defp dump(user), do: Ecto.UUID.dump!(user.id)

  defp insert_session(user, date) do
    sql!(
      """
      INSERT INTO practice_sessions (id, user_id, date, weekday, minutes, block_count, inserted_at)
      VALUES (gen_random_uuid(), $1, $2, 1, 10, 1, now())
      """,
      [dump(user), date]
    )
  end

  defp insert_tempo(user, logged_at, deleted_at, inserted_at \\ ~U[2026-12-01 00:00:00.000000Z]) do
    sql!(
      """
      INSERT INTO practice_tempo_entries
        (id, user_id, exercise_name, bpm, logged_at, deleted_at, inserted_at, updated_at)
      VALUES (gen_random_uuid(), $1, 'x', 80, $2, $3, $4, $4)
      """,
      [dump(user), logged_at, deleted_at, inserted_at]
    )
  end

  defp insert_plan(user, origin, inserted_at) do
    {key, title, author} =
      if origin == "gallery", do: {"k", "t", "team"}, else: {nil, nil, nil}

    sql!(
      """
      INSERT INTO plans (id, user_id, name, origin, source_key, source_title, source_author,
                         inserted_at, updated_at)
      VALUES (gen_random_uuid(), $1, 'p', $2, $3, $4, $5, $6, $6)
      """,
      [dump(user), origin, key, title, author, inserted_at]
    )
  end

  setup do
    sql!("DELETE FROM usage_events")
    user = AccountsFixtures.user_fixture()
    other = AccountsFixtures.user_fixture()

    insert_session(user, ~D[2026-12-01])
    insert_session(user, ~D[2026-12-01])
    insert_session(other, ~D[2026-12-02])

    insert_tempo(user, ~U[2026-12-03 23:30:00.000000Z], nil)
    # soft-deleted real entry: included
    insert_tempo(user, ~U[2026-12-04 10:00:00.000000Z], ~U[2026-12-05 10:00:00.000000Z])
    # tombstone: deleted_at = inserted_at, excluded
    insert_tempo(
      other,
      ~U[2026-12-06 10:00:00.000000Z],
      ~U[2026-12-07 10:00:00.000000Z],
      ~U[2026-12-07 10:00:00.000000Z]
    )

    insert_plan(user, "gallery", ~U[2026-12-08 12:00:00.000000Z])
    insert_plan(user, "own", ~U[2026-12-08 12:00:00.000000Z])

    # The migration is applied in the test database, so re-running it rebuilds the events.
    run_migration(:down)
    run_migration(:up)

    %{user: user, other: other}
  end

  test "counts and dates per type follow the backfill rules", %{user: user} do
    created = user.inserted_at |> DateTime.to_date()
    counts = counts()

    assert counts[{"session_completed", ~D[2026-12-01]}] == 2
    assert counts[{"session_completed", ~D[2026-12-02]}] == 1
    assert counts[{"tempo_logged", ~D[2026-12-03]}] == 1
    assert counts[{"tempo_logged", ~D[2026-12-04]}] == 1
    refute Map.has_key?(counts, {"tempo_logged", ~D[2026-12-06]})
    assert counts[{"plan_copied", ~D[2026-12-08]}] == 1
    assert counts[{"account_created", created}] >= 2
  end

  test "a down/up cycle produces no duplicates" do
    before = counts()
    run_migration(:down)
    run_migration(:up)
    assert counts() == before
  end
end

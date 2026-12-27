defmodule Fretmonk.Metrics.AnonymizationTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  alias Fretmonk.{Accounts, AccountsFixtures, Metrics, Repo}
  alias Fretmonk.Accounts.User
  alias Fretmonk.Metrics.{FeatureUse, UsageEvent}
  alias Fretmonk.Metrics.Workers.RecordEvent

  @today ~D[2026-12-11]

  setup do
    user = AccountsFixtures.user_fixture()
    other = AccountsFixtures.user_fixture()
    Repo.delete_all(Oban.Job)

    for {u, type, date} <- [
          {user, :account_created, ~D[2026-10-01]},
          {user, :session_completed, ~D[2026-12-01]},
          {user, :session_completed, ~D[2026-12-09]},
          {user, :tempo_logged, ~D[2026-12-09]},
          {user, :plan_copied, ~D[2026-11-20]},
          {other, :account_created, ~D[2026-11-02]},
          {other, :session_completed, ~D[2026-12-03]}
        ] do
      Repo.insert!(%UsageEvent{
        id: Ecto.UUID.generate(),
        account_id: u.id,
        type: type,
        date: date
      })
    end

    %{user: user, other: other}
  end

  defp events_of(account_id),
    do: Repo.all(from(e in UsageEvent, where: e.account_id == ^account_id))

  defp shape(events), do: events |> Enum.map(&{&1.type, &1.date}) |> Enum.sort()

  test "delete_account/1 leaves no event with the old id and one shared random id", %{
    user: user,
    other: other
  } do
    before_shape = shape(events_of(user.id))

    assert {:ok, %User{}} = Accounts.delete_account(user)

    assert events_of(user.id) == []

    old_ids =
      Repo.all(
        from(e in UsageEvent, where: e.account_id not in ^[other.id], select: e.account_id)
      )

    assert length(old_ids) == 5
    assert [new_id] = Enum.uniq(old_ids)
    refute new_id == user.id
    refute Repo.get(User, new_id)

    assert shape(events_of(new_id)) == before_shape
  end

  describe "feature_use_events" do
    setup %{user: user, other: other} do
      for {u, feature, date} <- [
            {user, :speed_trainer, ~D[2026-12-01]},
            {user, :recorder, ~D[2026-12-01]},
            {user, :recorder, ~D[2026-12-09]},
            {other, :recorder, ~D[2026-12-03]}
          ] do
        Repo.insert!(%FeatureUse{account_id: u.id, feature: feature, date: date})
      end

      :ok
    end

    defp uses_of(account_id),
      do: Repo.all(from(f in FeatureUse, where: f.account_id == ^account_id))

    defp use_shape(uses), do: uses |> Enum.map(&{&1.feature, &1.date}) |> Enum.sort()

    test "deleting the account re-keys both tables with one shared random id", %{
      user: user,
      other: other
    } do
      before_uses = use_shape(uses_of(user.id))
      before_events = shape(events_of(user.id))

      assert {:ok, %User{}} = Accounts.delete_account(user)

      assert uses_of(user.id) == []
      assert events_of(user.id) == []

      use_ids =
        Repo.all(from(f in FeatureUse, where: f.account_id != ^other.id, select: f.account_id))

      event_ids =
        Repo.all(from(e in UsageEvent, where: e.account_id != ^other.id, select: e.account_id))

      assert length(use_ids) == 3
      assert [new_id] = Enum.uniq(use_ids ++ event_ids)
      refute new_id == user.id
      refute Repo.get(User, new_id)

      assert use_shape(uses_of(new_id)) == before_uses
      assert shape(events_of(new_id)) == before_events
    end

    test "another user's feature use is untouched", %{user: user, other: other} do
      before = uses_of(other.id)
      assert {:ok, _} = Accounts.delete_account(user)
      assert uses_of(other.id) == before
    end

    test "a raw delete on users also anonymizes", %{user: user} do
      {1, _} = Repo.delete_all(from(u in User, where: u.id == ^user.id))

      assert uses_of(user.id) == []
      assert Repo.aggregate(FeatureUse, :count) == 4
    end
  end

  test "another user's events are untouched", %{user: user, other: other} do
    before = events_of(other.id) |> Enum.sort_by(& &1.id)
    assert {:ok, _} = Accounts.delete_account(user)
    assert events_of(other.id) |> Enum.sort_by(& &1.id) == before
  end

  test "a raw delete on users also anonymizes", %{user: user} do
    {1, _} = Repo.delete_all(from(u in User, where: u.id == ^user.id))

    assert events_of(user.id) == []
    assert Repo.aggregate(UsageEvent, :count) == 7
  end

  test "signals are identical before and after removal", %{user: user} do
    before = Metrics.signals(@today)
    assert {:ok, _} = Accounts.delete_account(user)
    after_removal = Metrics.signals(@today)

    assert after_removal.growth == before.growth
    assert after_removal.consistency == before.consistency
    assert after_removal.retention == before.retention
  end

  test "a failing deletion transaction rolls the events back with it", %{user: user} do
    before = shape(events_of(user.id))

    assert_raise RuntimeError, "boom", fn ->
      Repo.transaction(fn ->
        {:ok, _} = Accounts.delete_account(user)
        raise "boom"
      end)
    end

    assert Repo.get(User, user.id)
    assert shape(events_of(user.id)) == before
  end

  test "a pending job for a deleted account writes nothing", %{user: user} do
    assert {:ok, _} = Accounts.delete_account(user)
    count = Repo.aggregate(UsageEvent, :count)

    args = %{
      "id" => Ecto.UUID.generate(),
      "account_id" => user.id,
      "type" => "session_completed",
      "date" => Date.to_iso8601(@today)
    }

    assert :ok = perform_job(RecordEvent, args)
    assert Repo.aggregate(UsageEvent, :count) == count
    assert events_of(user.id) == []
  end
end

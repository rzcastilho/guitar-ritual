defmodule Fretmonk.Metrics.FeatureUseTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.{AccountsFixtures, Metrics, Repo}
  alias Fretmonk.Metrics.FeatureUse

  @today ~D[2026-12-11]

  setup do
    %{user: AccountsFixtures.user_fixture()}
  end

  defp rows(account_id), do: Repo.all(from(f in FeatureUse, where: f.account_id == ^account_id))

  test "features/0 is the closed list of nine names, in order" do
    assert Metrics.features() == [
             :speed_trainer,
             :note_reader,
             :recorder,
             :backing_audio,
             :speed_control,
             :tab_variation_switching,
             :fretboard_editing,
             :multiple_active_plans,
             :older_history
           ]
  end

  test "each of the nine names is stored", %{user: user} do
    for feature <- Metrics.features() do
      assert :stored =
               Metrics.record_feature_use(
                 user.id,
                 Atom.to_string(feature),
                 "2026-12-11",
                 @today
               )
    end

    assert rows(user.id) |> Enum.map(& &1.feature) |> Enum.sort() ==
             Enum.sort(Metrics.features())
  end

  test "an unknown feature name is ignored", %{user: user} do
    for feature <- ["nope", "", "SPEED_TRAINER", nil, 42, :nope] do
      assert :ignored = Metrics.record_feature_use(user.id, feature, "2026-12-11", @today)
    end

    assert rows(user.id) == []
  end

  test "a bad date is ignored", %{user: user} do
    for date <- ["2026-13-01", "11/12/2026", "2026-12-11T10:00:00Z", "", nil, 20_261_211] do
      assert :ignored = Metrics.record_feature_use(user.id, "recorder", date, @today)
    end

    assert rows(user.id) == []
  end

  test "the window is today - 30 .. today + 1", %{user: user} do
    assert :stored = Metrics.record_feature_use(user.id, "recorder", "2026-11-11", @today)
    assert :stored = Metrics.record_feature_use(user.id, "note_reader", "2026-12-12", @today)
    assert :ignored = Metrics.record_feature_use(user.id, "speed_trainer", "2026-11-10", @today)
    assert :ignored = Metrics.record_feature_use(user.id, "backing_audio", "2026-12-13", @today)

    assert rows(user.id) |> Enum.map(& &1.feature) |> Enum.sort() == [:note_reader, :recorder]
  end

  test "the same account, feature and date twice is a duplicate with one row", %{user: user} do
    assert :stored = Metrics.record_feature_use(user.id, "recorder", "2026-12-11", @today)
    assert :duplicate = Metrics.record_feature_use(user.id, "recorder", "2026-12-11", @today)
    assert [%FeatureUse{feature: :recorder, date: ~D[2026-12-11]}] = rows(user.id)
  end

  test "another day or feature is a new row", %{user: user} do
    assert :stored = Metrics.record_feature_use(user.id, "recorder", "2026-12-10", @today)
    assert :stored = Metrics.record_feature_use(user.id, "recorder", "2026-12-11", @today)
    assert :stored = Metrics.record_feature_use(user.id, "note_reader", "2026-12-11", @today)
    assert length(rows(user.id)) == 3
  end

  test "a removed or unknown account is ignored", %{user: user} do
    assert :ignored =
             Metrics.record_feature_use(Ecto.UUID.generate(), "recorder", "2026-12-11", @today)

    assert :ignored = Metrics.record_feature_use("not-a-uuid", "recorder", "2026-12-11", @today)

    Repo.delete!(user)
    assert :ignored = Metrics.record_feature_use(user.id, "recorder", "2026-12-11", @today)
    assert Repo.aggregate(FeatureUse, :count) == 0
  end

  test "the stored row holds only account, feature and date", %{user: user} do
    assert :stored = Metrics.record_feature_use(user.id, "recorder", "2026-12-11", @today)

    %{columns: columns} = Repo.query!("SELECT * FROM feature_use_events LIMIT 1")
    assert Enum.sort(columns) == ["account_id", "date", "feature"]
    assert [%{account_id: id, feature: :recorder, date: ~D[2026-12-11]}] = rows(user.id)
    assert id == user.id
  end
end

defmodule Fretmonk.Metrics.FeatureUseMetricsTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]

  alias Fretmonk.Metrics
  alias Fretmonk.Metrics.{FeatureUse, UsageEvent}
  alias Fretmonk.Repo

  # A Friday; its week starts on Monday 2026-12-07.
  @today ~D[2026-12-11]
  @monday ~D[2026-12-07]

  defp account, do: Ecto.UUID.generate()

  defp use!(account_id, feature, date) do
    Repo.insert_all(FeatureUse, [%{account_id: account_id, feature: feature, date: date}])
  end

  defp session!(account_id, date) do
    Repo.insert_all(UsageEvent, [
      %{id: Ecto.UUID.generate(), account_id: account_id, type: :session_completed, date: date}
    ])
  end

  defp weeks, do: Metrics.signals(@today).feature_use.weeks

  defp cell(week, feature) do
    Enum.find(week.features, &(&1.feature == Atom.to_string(feature)))
  end

  test "12 weeks x 9 features, newest first, zero cells present" do
    weeks = weeks()

    assert length(weeks) == 12
    assert hd(weeks).week_start == @monday
    assert Enum.map(weeks, & &1.week_start) == Enum.map(0..11, &Date.add(@monday, -7 * &1))

    names = Enum.map(Metrics.features(), &Atom.to_string/1)

    for week <- weeks do
      assert Enum.map(week.features, & &1.feature) == names
    end

    assert weeks |> Enum.flat_map(& &1.features) |> length() == 108
  end

  test "no active account: count 0 and nil share" do
    for week <- weeks(), f <- week.features do
      assert week.active_accounts == 0
      assert f.accounts == 0
      assert f.share_percent == nil
    end
  end

  test "active accounts are the union of completed sessions and feature use" do
    {a, b, c} = {account(), account(), account()}

    session!(a, ~D[2026-12-08])
    session!(a, ~D[2026-12-09])
    use!(a, :speed_trainer, ~D[2026-12-08])
    use!(b, :speed_trainer, ~D[2026-12-10])
    use!(b, :recorder, ~D[2026-12-10])
    use!(c, :note_reader, ~D[2026-12-07])

    [week | _] = weeks()

    assert week.active_accounts == 3
    assert cell(week, :speed_trainer).accounts == 2
    assert cell(week, :note_reader).accounts == 1
    assert cell(week, :recorder).accounts == 1
    assert cell(week, :older_history).accounts == 0
    assert Enum.all?(week.features, &(Decimal.compare(&1.share_percent, 100) != :gt))
  end

  test "an account with only a session counts as active, never as a user of a feature" do
    session!(account(), ~D[2026-12-08])

    [week | _] = weeks()

    assert week.active_accounts == 1
    assert Enum.all?(week.features, &(&1.accounts == 0))
    assert Enum.all?(week.features, &Decimal.equal?(&1.share_percent, 0))
  end

  test "an account using a feature on several days of the week counts once" do
    a = account()
    use!(a, :backing_audio, ~D[2026-12-07])
    use!(a, :backing_audio, ~D[2026-12-08])
    use!(a, :backing_audio, ~D[2026-12-13])

    [week | _] = weeks()

    assert cell(week, :backing_audio).accounts == 1
    assert week.active_accounts == 1
    assert Decimal.equal?(cell(week, :backing_audio).share_percent, 100)
  end

  test "weeks are Monday to Sunday" do
    a = account()
    use!(a, :recorder, ~D[2026-12-06])
    use!(a, :recorder, ~D[2026-12-14])

    [current, previous | _] = weeks()

    assert cell(previous, :recorder).accounts == 1
    assert cell(current, :recorder).accounts == 0
  end

  test "share is rounded half up to one decimal" do
    # 4 of 20 = 20.0
    accounts = for _ <- 1..20, do: account()

    for a <- accounts, do: session!(a, ~D[2026-12-08])
    for a <- Enum.take(accounts, 4), do: use!(a, :speed_trainer, ~D[2026-12-08])
    use!(hd(accounts), :note_reader, ~D[2026-12-08])

    [week | _] = weeks()
    assert week.active_accounts == 20
    assert Decimal.equal?(cell(week, :speed_trainer).share_percent, Decimal.new("20.0"))
    assert Decimal.equal?(cell(week, :note_reader).share_percent, Decimal.new("5.0"))
  end

  test "1 of 3 gives 33.3" do
    {a, b, c} = {account(), account(), account()}
    for x <- [a, b, c], do: session!(x, ~D[2026-12-09])
    use!(a, :recorder, ~D[2026-12-09])

    [week | _] = weeks()
    assert Decimal.equal?(cell(week, :recorder).share_percent, Decimal.new("33.3"))
  end

  test "1 of 8 gives 12.5 and 1 of 16 gives 6.3 (half up)" do
    accounts = for _ <- 1..8, do: account()
    for x <- accounts, do: session!(x, ~D[2026-12-09])
    use!(hd(accounts), :recorder, ~D[2026-12-09])

    [week | _] = weeks()
    assert Decimal.equal?(cell(week, :recorder).share_percent, Decimal.new("12.5"))

    # 1 of 16 = 6.25 -> 6.3 half up
    more = for _ <- 1..8, do: account()
    for x <- more, do: session!(x, ~D[2026-12-09])
    use!(hd(accounts), :note_reader, ~D[2026-12-09])

    [week | _] = weeks()
    assert week.active_accounts == 16
    assert Decimal.equal?(cell(week, :note_reader).share_percent, Decimal.new("6.3"))
  end

  test "weeks before the feature shipped are zero" do
    use!(account(), :speed_trainer, ~D[2026-12-08])

    older = weeks() |> tl()

    assert Enum.all?(older, &(&1.active_accounts == 0))
    assert older |> Enum.flat_map(& &1.features) |> Enum.all?(&(&1.accounts == 0))
  end

  test "the four existing signals do not count feature_use_events" do
    before =
      Map.take(Metrics.signals(@today), [:consistency, :tempo_progress, :retention, :growth])

    use!(account(), :speed_trainer, ~D[2026-12-08])
    use!(account(), :older_history, ~D[2026-12-09])

    assert Map.take(Metrics.signals(@today), [:consistency, :tempo_progress, :retention, :growth]) ==
             before
  end

  test "reading writes nothing" do
    use!(account(), :speed_trainer, ~D[2026-12-08])
    count = fn -> {Repo.aggregate(FeatureUse, :count), Repo.aggregate(UsageEvent, :count)} end
    before = count.()

    Metrics.signals(@today)

    assert count.() == before
  end

  test "past figures are unchanged after an account is removed" do
    user = user_fixture()
    other = account()

    session!(user.id, ~D[2026-12-08])
    use!(user.id, :speed_trainer, ~D[2026-12-08])
    use!(other, :recorder, ~D[2026-12-08])

    before = weeks()
    Repo.delete!(user)

    assert weeks() == before
  end
end

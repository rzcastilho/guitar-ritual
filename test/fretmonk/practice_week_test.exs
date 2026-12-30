defmodule Fretmonk.PracticeWeekTest do
  use Fretmonk.DataCase, async: false

  alias Fretmonk.Practice

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
  import Fretmonk.PracticeFixtures

  defp weekday(date), do: Date.day_of_week(date)

  setup do
    scope = scope_fixture()

    %{plan: plan, blocks: blocks} =
      practice_plan_fixture(scope, %{weekday(today()) => [10, 15], 7 => [5]})

    %{scope: scope, plan: plan, blocks: blocks}
  end

  describe "open_week/3" do
    test "returns the seven days of the Monday-to-Sunday week, in date order", %{scope: scope} do
      assert {:ok, week} = Practice.open_week(scope, today(), "America/Sao_Paulo")

      monday = Date.beginning_of_week(today(), :monday)
      assert week.owner_id == scope.user.id
      assert week.week_start == monday
      assert week.week_end == Date.add(monday, 6)
      assert week.locale == scope.user.locale
      assert week.time_zone == "America/Sao_Paulo"
      assert %DateTime{} = week.confirmed_at

      assert Enum.map(week.days, & &1.date) == for(n <- 0..6, do: Date.add(monday, n))
      assert Enum.map(week.days, & &1.weekday) == Enum.to_list(1..7)
    end

    test "a day with blocks is ok, a rest day with nothing practiced is empty", %{scope: scope} do
      {:ok, week} = Practice.open_week(scope, today(), "UTC")

      with_blocks = [weekday(today()), 7]

      for day <- week.days do
        if day.weekday in with_blocks do
          assert day.status == "ok"
          assert %{blocks: [_ | _], today_weekday: weekday} = day.opening
          assert weekday == day.weekday
          refute Map.has_key?(day.opening, :streak)
        else
          assert day.status == "empty"
          assert day.opening == nil
        end
      end
    end

    test "opening for today equals the load opening for today", %{scope: scope} do
      {:ok, expected} = Practice.open(scope, today(), weekday(today()))
      {:ok, week} = Practice.open_week(scope, today(), "UTC")

      assert Enum.find(week.days, &(&1.date == today())).opening == expected
    end

    test "carries the server day state of the day", %{scope: scope, plan: plan, blocks: blocks} do
      [b1 | _] = blocks[weekday(today())]

      save_state!(scope, plan.id, %{b1.id => {1_000, false}},
        focus: b1.id,
        weekday: weekday(today())
      )

      {:ok, week} = Practice.open_week(scope, today(), "UTC")

      assert %{state: %{focus_block_id: focus}} =
               Enum.find(week.days, &(&1.date == today())).opening

      assert focus == b1.id
    end

    test "no active plan: every day is no_plan with no opening" do
      {:ok, week} = Practice.open_week(scope_fixture(), today(), "UTC")

      assert length(week.days) == 7
      assert Enum.all?(week.days, &(&1.status == "no_plan" and &1.opening == nil))
    end

    test "another user's plan never appears", %{scope: scope} do
      other = scope_fixture()
      {:ok, week} = Practice.open_week(other, today(), "UTC")

      assert week.owner_id == other.user.id
      assert Enum.all?(week.days, &(&1.opening == nil))
      assert {:ok, mine} = Practice.open_week(scope, today(), "UTC")
      assert Enum.any?(mine.days, &(&1.opening != nil))
    end

    test "carries the streak snapshot of the week", %{scope: scope} do
      {:ok, week} = Practice.open_week(scope, today(), "UTC")
      assert %{week: week_start} = week.streak
      assert week_start == Date.to_iso8601(week.week_start)
    end

    test "an unknown time zone becomes America/Sao_Paulo", %{scope: scope} do
      for zone <- ["Mars/Olympus", "", nil] do
        assert {:ok, %{time_zone: "America/Sao_Paulo"}} = Practice.open_week(scope, today(), zone)
      end
    end

    test "a date outside the window is rejected", %{scope: scope} do
      assert Practice.open_week(scope, Date.add(today(), 30), "UTC") == {:invalid, :date}
      assert Practice.open_week(scope, Date.add(today(), -30), "UTC") == {:invalid, :date}
      assert Practice.open_week(scope, "2026-12-30", "UTC") == {:invalid, :date}
    end

    test "writes nothing", %{scope: scope} do
      before = Repo.aggregate(Fretmonk.Practice.DayState, :count)
      {:ok, _week} = Practice.open_week(scope, today(), "UTC")
      assert Repo.aggregate(Fretmonk.Practice.DayState, :count) == before
    end
  end
end

defmodule Fretmonk.ProgressTest do
  use Fretmonk.DataCase, async: false

  alias Fretmonk.Progress

  import Fretmonk.ExercisesFixtures,
    only: [exercise_fixture: 1, exercise_fixture: 2, scope_fixture: 0]

  import Fretmonk.PlansFixtures, only: [block_fixture: 4, plan_fixture: 1, plan_fixture: 2]
  import Fretmonk.FreeTierHelpers, only: [set_tier: 2]
  import Fretmonk.PracticeFixtures

  @fallback "America/Sao_Paulo"

  setup do
    %{scope: scope_fixture()}
  end

  describe "resolve_week/3" do
    test "unknown, empty or nil zone falls back to America/Sao_Paulo", %{scope: scope} do
      today = Date.to_iso8601(Date.utc_today())

      for zone <- ["Mars/Olympus", "", nil, "'; DROP TABLE users; --", 42] do
        assert %{zone: @fallback} = Progress.resolve_week(scope, zone, today)
      end
    end

    test "a known zone is kept", %{scope: scope} do
      assert %{zone: "Asia/Tokyo"} = Progress.resolve_week(scope, "Asia/Tokyo", nil)
    end

    test "malformed or out-of-window today falls back to the server clock in the zone", %{
      scope: scope
    } do
      far = Date.utc_today() |> Date.add(4_000) |> Date.to_iso8601()

      for today <- [nil, "", "not-a-date", "2026-13-45", far, 20_261_211] do
        %{today: resolved, zone: "UTC"} = Progress.resolve_week(scope, "UTC", today)
        assert resolved == Date.utc_today()
      end
    end

    test "a valid in-window today is used as given", %{scope: scope} do
      today = Date.utc_today()
      assert %{today: ^today} = Progress.resolve_week(scope, "UTC", Date.to_iso8601(today))
    end

    test "Monday, Sunday and weekday bounds", %{scope: scope} do
      for offset <- -1..1 do
        day = Date.add(Date.utc_today(), offset)
        week = Progress.resolve_week(scope, "UTC", Date.to_iso8601(day))

        assert week.today == day
        assert week.today_weekday == Date.day_of_week(day)
        assert week.monday == Date.beginning_of_week(day, :monday)
        assert Date.day_of_week(week.monday) == 1
        assert week.sunday == Date.add(week.monday, 6)
        assert Date.day_of_week(week.sunday) == 7
      end
    end

    test "results do not depend on the database session time zone", %{scope: scope} do
      results =
        for session_zone <- ["UTC", "Pacific/Kiritimati"] do
          Repo.query!("SET TIME ZONE '#{session_zone}'")

          {Progress.resolve_week(scope, "Asia/Tokyo", nil),
           Progress.resolve_week(scope, "x", nil)}
        end

      assert [same, same] = results
    end
  end

  describe "week_summary/2" do
    defp week_for(scope, zone),
      do: Progress.resolve_week(scope, zone, Date.to_iso8601(Date.utc_today()))

    defp monday, do: Date.beginning_of_week(Date.utc_today(), :monday)

    defp days_of(scope, zone \\ "UTC"),
      do: Progress.week_summary(scope, week_for(scope, zone)).days

    test "sums minutes and sessions of the week and builds seven days", %{scope: scope} do
      completed_session_fixture(scope, monday(), 45)
      completed_session_fixture(scope, Date.add(monday(), 1), 30)
      completed_session_fixture(scope, Date.add(monday(), 1), 20)

      summary = Progress.week_summary(scope, week_for(scope, "UTC"))

      assert %{mode: :real, minutes: 95, sessions: 3, tempos: 0} = summary
      assert summary.today_weekday == Date.day_of_week(Date.utc_today())
      assert Enum.map(summary.days, & &1.weekday) == [1, 2, 3, 4, 5, 6, 7]
      assert Enum.map(summary.days, & &1.minutes) == [45, 50, 0, 0, 0, 0, 0]
      assert [%{today?: true}] = Enum.filter(summary.days, & &1.today?)
    end

    test "days follow the bar height and value rules", %{scope: scope} do
      completed_session_fixture(scope, monday(), 3600)
      completed_session_fixture(scope, Date.add(monday(), 1), 360)
      completed_session_fixture(scope, Date.add(monday(), 2), 1800)
      completed_session_fixture(scope, Date.add(monday(), 3), 5)

      [mon, tue, wed, thu | rest] = days_of(scope)

      assert %{bar_height: 140, show_value?: true} = mon
      assert %{bar_height: 14} = tue
      assert %{bar_height: 70} = wed
      assert %{bar_height: 4} = thu
      # Only the week's maximum and today carry a value label.
      assert tue.show_value? == tue.today?
      assert wed.show_value? == wed.today?
      assert thu.show_value? == thu.today?
      assert Enum.all?(rest, &(&1.bar_height == 0 and not &1.show_value?))
    end

    test "a day with no minutes has no bar even when today", %{scope: scope} do
      other = rem(Date.day_of_week(Date.utc_today()), 7) + 1
      completed_session_fixture(scope, Date.add(monday(), other - 1), 30)

      today = scope |> days_of() |> Enum.find(& &1.today?)
      assert %{minutes: 0, bar_height: 0, show_value?: false} = today
    end

    test "a week without activity of a user with history has zero heights", %{scope: scope} do
      completed_session_fixture(scope, Date.add(monday(), -14), 20)

      summary = Progress.week_summary(scope, week_for(scope, "UTC"))
      assert %{mode: :real, minutes: 0, sessions: 0, tempos: 0} = summary
      assert Enum.all?(summary.days, &(&1.bar_height == 0))
    end

    test "Sunday belongs to the week and the neighbouring days do not", %{scope: scope} do
      sunday = Date.add(monday(), 6)
      completed_session_fixture(scope, sunday, 10)
      completed_session_fixture(scope, Date.add(sunday, 1), 99)
      completed_session_fixture(scope, Date.add(monday(), -1), 77)

      summary = Progress.week_summary(scope, week_for(scope, "UTC"))

      assert %{minutes: 10, sessions: 1} = summary
      assert List.last(summary.days).minutes == 10
    end

    test "tempo entries are bucketed by the device zone", %{scope: scope} do
      exercise = exercise_fixture(scope)
      # Monday 00:30 in Tokyo is Sunday 15:30 UTC of the previous week.
      logged_at = DateTime.new!(Date.add(monday(), -1), ~T[15:30:00.000000], "Etc/UTC")
      tempo_entry_row_fixture(scope, exercise: exercise, logged_at: logged_at)

      assert %{tempos: 1} = Progress.week_summary(scope, week_for(scope, "Asia/Tokyo"))
      assert %{tempos: 0} = Progress.week_summary(scope, week_for(scope, "America/Sao_Paulo"))
    end

    test "deleted entries are ignored, entries of deleted exercises count", %{scope: scope} do
      exercise = exercise_fixture(scope)
      at = DateTime.new!(Date.utc_today(), ~T[12:00:00.000000], "Etc/UTC")
      tempo_entry_row_fixture(scope, exercise: exercise, logged_at: at)
      tempo_entry_row_fixture(scope, exercise: exercise, logged_at: at, deleted_at: at)
      tempo_entry_row_fixture(scope, exercise_name: "Gone", logged_at: at)

      assert %{tempos: 2} = Progress.week_summary(scope, week_for(scope, "UTC"))
    end

    test "only the owner's data is counted", %{scope: scope} do
      other = scope_fixture()
      at = DateTime.new!(Date.utc_today(), ~T[12:00:00.000000], "Etc/UTC")
      completed_session_fixture(other, Date.utc_today(), 60)
      tempo_entry_row_fixture(other, exercise_name: "x", logged_at: at)

      # Another user's data never ends the sample week (FR-015).
      assert %{mode: :sample} = Progress.week_summary(scope, week_for(scope, "UTC"))
      refute Progress.has_data?(scope)
      assert Progress.has_data?(other)
    end
  end

  describe "has_data?/1 and sample mode" do
    test "a user with nothing gets the sample week with the real today", %{scope: scope} do
      week = Progress.resolve_week(scope, "UTC", Date.to_iso8601(Date.utc_today()))
      summary = Progress.week_summary(scope, week)

      refute Progress.has_data?(scope)

      assert %{mode: :sample, minutes: 135, sessions: 3, tempos: 7} = summary
      assert Enum.map(summary.days, & &1.minutes) == [45, 50, 40, 0, 0, 0, 0]
      assert summary.today_weekday == week.today_weekday
      assert [%{today?: true}] = Enum.filter(summary.days, & &1.today?)
      assert Enum.map(summary.days, & &1.bar_height) == [126, 140, 112, 0, 0, 0, 0]
    end

    test "sample_rows/0 returns the three sample exercises", %{scope: _scope} do
      rows = Progress.sample_rows()

      assert Enum.map(rows, &{&1.first, &1.last, &1.target}) == [
               {88, 96, 120},
               {70, 74, 90},
               {60, 72, 80}
             ]

      assert Enum.sum(Enum.map(rows, & &1.entries)) == 7
      assert Enum.all?(rows, &(not &1.deleted? and is_integer(&1.fill)))
      assert Enum.map(rows, & &1.key) == ["sample-1", "sample-2", "sample-3"]
    end

    test "exercise_rows/1 never returns sample data", %{scope: scope} do
      assert Progress.exercise_rows(scope) == []
    end

    test "a single session of any week disables the sample", %{scope: scope} do
      completed_session_fixture(scope, Date.add(monday(), -30), 10)

      assert Progress.has_data?(scope)
      assert %{mode: :real} = Progress.week_summary(scope, week_for(scope, "UTC"))
    end

    test "a single non-deleted entry of any week disables the sample", %{scope: scope} do
      at = DateTime.new!(Date.add(monday(), -30), ~T[12:00:00.000000], "Etc/UTC")
      tempo_entry_row_fixture(scope, exercise_name: "Old", logged_at: at)

      assert Progress.has_data?(scope)
      assert %{mode: :real, tempos: 0} = Progress.week_summary(scope, week_for(scope, "UTC"))
    end

    test "deleting every entry returns the sample", %{scope: scope} do
      at = DateTime.new!(Date.utc_today(), ~T[12:00:00.000000], "Etc/UTC")
      tempo_entry_row_fixture(scope, exercise_name: "Gone", logged_at: at, deleted_at: at)

      refute Progress.has_data?(scope)
      assert %{mode: :sample} = Progress.week_summary(scope, week_for(scope, "UTC"))
    end
  end

  describe "exercise_rows/1 across weeks" do
    test "rows are identical regardless of week and ignore the week's tempo total", %{
      scope: scope
    } do
      exercise = exercise_fixture(scope, %{name: "Old only", default_target_bpm: 120})
      old = DateTime.add(DateTime.utc_now(), -60 * 24 * 21, :minute)
      tempo_entry_row_fixture(scope, exercise: exercise, bpm: 80, logged_at: old)

      tempo_entry_row_fixture(scope,
        exercise: exercise,
        bpm: 100,
        logged_at: DateTime.add(old, 10, :minute)
      )

      rows = Progress.exercise_rows(scope)

      assert [%{name: "Old only", first: 80, last: 100, entries: 2, remaining: 20}] = rows

      for zone_date <- [Date.utc_today(), Date.add(Date.utc_today(), -7), DateTime.to_date(old)] do
        base = Progress.resolve_week(scope, "UTC", Date.to_iso8601(Date.utc_today()))
        week = Progress.week_for(base, Date.beginning_of_week(zone_date, :monday))
        summary = Progress.week_summary(scope, week)

        if Date.compare(week.monday, DateTime.to_date(old)) == :gt,
          do: assert(summary.tempos == 0)

        assert Progress.exercise_rows(scope) == rows
      end
    end
  end

  describe "exercise_rows/1" do
    defp entry(scope, exercise, bpm, minutes_ago, opts \\ []) do
      logged_at = DateTime.add(DateTime.utc_now(), -minutes_ago, :minute)

      tempo_entry_row_fixture(
        scope,
        Keyword.merge([exercise: exercise, bpm: bpm, logged_at: logged_at], opts)
      )
    end

    test "has no rows without entries", %{scope: scope} do
      assert Progress.exercise_rows(scope) == []
    end

    test "computes first, last, entries, target and bar from 80 to 104 of 120", %{scope: scope} do
      exercise = exercise_fixture(scope, %{name: "Picking", default_target_bpm: 120})
      entry(scope, exercise, 80, 30)
      entry(scope, exercise, 90, 20)
      entry(scope, exercise, 104, 10)

      assert [row] = Progress.exercise_rows(scope)
      assert row.key == "ex-#{exercise.id}"

      assert %{
               name: "Picking",
               deleted?: false,
               first: 80,
               last: 104,
               entries: 3,
               target: 120,
               remaining: 16,
               reached?: false,
               fill: 60
             } = row
    end

    test "a single entry has first equal to last", %{scope: scope} do
      exercise = exercise_fixture(scope, %{default_target_bpm: 100})
      entry(scope, exercise, 70, 5)

      assert [%{first: 70, last: 70, entries: 1, fill: 0}] = Progress.exercise_rows(scope)
    end

    test "a reached target has no remaining and a full bar", %{scope: scope} do
      exercise = exercise_fixture(scope, %{default_target_bpm: 100})
      entry(scope, exercise, 80, 20)
      entry(scope, exercise, 110, 10)

      assert [%{reached?: true, remaining: nil, fill: 100}] = Progress.exercise_rows(scope)
    end

    test "a last tempo below the first keeps a neutral empty bar", %{scope: scope} do
      exercise = exercise_fixture(scope, %{default_target_bpm: 120})
      entry(scope, exercise, 100, 20)
      entry(scope, exercise, 90, 10)

      assert [%{first: 100, last: 90, remaining: 30, fill: 0}] = Progress.exercise_rows(scope)
    end

    test "ties on logged_at break by inserted_at", %{scope: scope} do
      exercise = exercise_fixture(scope, %{default_target_bpm: 200})
      logged_at = DateTime.add(DateTime.utc_now(), -5, :minute)
      early = DateTime.add(DateTime.utc_now(), -2, :minute)
      late = DateTime.add(DateTime.utc_now(), -1, :minute)

      tempo_entry_row_fixture(scope,
        exercise: exercise,
        bpm: 120,
        logged_at: logged_at,
        inserted_at: late
      )

      tempo_entry_row_fixture(scope,
        exercise: exercise,
        bpm: 100,
        logged_at: logged_at,
        inserted_at: early
      )

      assert [%{first: 100, last: 120}] = Progress.exercise_rows(scope)
    end

    test "ignores deleted entries and drops rows with none left", %{scope: scope} do
      kept = exercise_fixture(scope, %{default_target_bpm: 120})
      gone = exercise_fixture(scope)
      entry(scope, kept, 80, 30)
      entry(scope, kept, 119, 10, deleted_at: DateTime.utc_now())
      entry(scope, gone, 60, 10, deleted_at: DateTime.utc_now())

      assert [%{last: 80, entries: 1}] = Progress.exercise_rows(scope)
    end

    test "a deleted exercise groups by frozen name without target or bar", %{scope: scope} do
      entry(scope, nil, 60, 30, exercise_name: "Old drill")
      entry(scope, nil, 75, 20, exercise_name: "Old drill")

      assert [row] = Progress.exercise_rows(scope)

      assert %{
               name: "Old drill",
               deleted?: true,
               key: "deleted-0",
               first: 60,
               last: 75,
               entries: 2,
               target: nil,
               remaining: nil,
               reached?: nil,
               fill: nil
             } = row
    end

    test "two deleted exercises with the same name share one row", %{scope: scope} do
      entry(scope, nil, 60, 30, exercise_name: "Shared")
      entry(scope, nil, 70, 20, exercise_name: "Shared")
      entry(scope, nil, 50, 10, exercise_name: "Other")

      assert [%{name: "Shared", entries: 2, key: "deleted-0"}, %{name: "Other", key: "deleted-1"}] =
               Progress.exercise_rows(scope)
    end

    test "a rename regroups old entries under the current name", %{scope: scope} do
      exercise = exercise_fixture(scope, %{name: "New name"})
      entry(scope, exercise, 80, 30, exercise_name: "Old name")
      entry(scope, exercise, 90, 20, exercise_name: "New name")

      assert [%{name: "New name", entries: 2}] = Progress.exercise_rows(scope)
    end

    test "the target is the last active-plan block in week order, else the default", %{
      scope: scope
    } do
      exercise = exercise_fixture(scope, %{default_target_bpm: 120})
      plan = plan_fixture(scope)

      block_fixture(scope, plan, exercise, %{day: 2, target_bpm: 140})
      block_fixture(scope, plan, exercise, %{day: 5, target_bpm: 150})
      block_fixture(scope, plan, exercise, %{day: 5, target_bpm: 160})
      block_fixture(scope, plan, exercise, %{day: 3, target_bpm: 170})
      entry(scope, exercise, 80, 10)

      assert [%{target: 160}] = Progress.exercise_rows(scope)
    end

    test "the target comes from the last block in week order across the active plans", %{
      scope: scope
    } do
      exercise = exercise_fixture(scope, %{default_target_bpm: 120})
      a = plan_fixture(scope, name: "Plan A", active: true)
      b = plan_fixture(scope, name: "Plan B", active: true)

      block_fixture(scope, a, exercise, %{day: 2, target_bpm: 140})
      block_fixture(scope, b, exercise, %{day: 4, target_bpm: 175})
      entry(scope, exercise, 80, 10)

      assert [%{target: 175}] = Progress.exercise_rows(scope)
    end

    test "a tie on day and position follows plan order", %{scope: scope} do
      exercise = exercise_fixture(scope, %{default_target_bpm: 120})
      b = plan_fixture(scope, name: "Plan B", active: true)
      a = plan_fixture(scope, name: "Plan A", active: true)

      block_fixture(scope, b, exercise, %{day: 3, target_bpm: 190})
      block_fixture(scope, a, exercise, %{day: 3, target_bpm: 150})
      entry(scope, exercise, 80, 10)

      assert [%{target: 150}] = Progress.exercise_rows(scope)
    end

    test "a tie on day and position follows the saved plan order", %{scope: scope} do
      exercise = exercise_fixture(scope, %{default_target_bpm: 120})
      a = plan_fixture(scope, name: "Plan A", active: true)
      b = plan_fixture(scope, name: "Plan B", active: true)

      block_fixture(scope, a, exercise, %{day: 3, target_bpm: 150})
      block_fixture(scope, b, exercise, %{day: 3, target_bpm: 190})
      entry(scope, exercise, 80, 10)

      assert [%{target: 150}] = Progress.exercise_rows(scope)

      assert {:ok, _} = Fretmonk.Plans.move_plan(scope, Ecto.UUID.generate(), b.id, "up")
      assert [%{target: 190}] = Progress.exercise_rows(scope)
    end

    test "a combined session counts as one session", %{scope: scope} do
      [a, b] = active_practice_plans_fixture(scope, 2, 1, 2)
      blocks = a.blocks ++ b.blocks

      assert {:ok, :applied} =
               Fretmonk.Practice.record_fact(scope, session_fact(nil, blocks))

      assert %{sessions: 1} = Progress.week_summary(scope, week_for(scope, "UTC"))
    end

    test "inactive plans are ignored", %{scope: scope} do
      exercise = exercise_fixture(scope, %{default_target_bpm: 120})
      plan_fixture(scope)
      other = plan_fixture(scope, active: false)
      block_fixture(scope, other, exercise, %{day: 1, target_bpm: 200})
      entry(scope, exercise, 80, 10)

      assert [%{target: 120}] = Progress.exercise_rows(scope)
    end

    test "without an active plan the default target applies", %{scope: scope} do
      exercise = exercise_fixture(scope, %{default_target_bpm: 130})
      entry(scope, exercise, 80, 10)

      assert [%{target: 130}] = Progress.exercise_rows(scope)
    end

    test "orders by first entry, then normalized name", %{scope: scope} do
      b = exercise_fixture(scope, %{name: "Beta"})
      a = exercise_fixture(scope, %{name: "Álpha"})
      c = exercise_fixture(scope, %{name: "Gamma"})
      at = DateTime.add(DateTime.utc_now(), -60, :minute)
      entry(scope, c, 60, 120)
      tempo_entry_row_fixture(scope, exercise: b, logged_at: at)
      tempo_entry_row_fixture(scope, exercise: a, logged_at: at)

      assert ["Gamma", "Álpha", "Beta"] = Enum.map(Progress.exercise_rows(scope), & &1.name)
    end

    test "only the owner's entries count", %{scope: scope} do
      other = scope_fixture()
      exercise = exercise_fixture(other)
      entry(other, exercise, 80, 10)

      assert Progress.exercise_rows(scope) == []
      assert [_] = Progress.exercise_rows(other)
    end
  end

  describe "browsing weeks" do
    defp base_week(scope, zone \\ "UTC") do
      Progress.resolve_week(scope, zone, Date.to_iso8601(Date.utc_today()))
    end

    test "three seeded weeks return their own totals and seven per-day values", %{scope: scope} do
      base = base_week(scope)
      [w0, w1, w2] = for n <- 0..2, do: Date.add(base.monday, -7 * n)

      completed_session_fixture(scope, w0, 10)
      completed_session_fixture(scope, Date.add(w1, 2), 20)
      completed_session_fixture(scope, Date.add(w1, 3), 5)
      completed_session_fixture(scope, Date.add(w2, 6), 40)

      tempo_entry_row_fixture(scope,
        logged_at: DateTime.new!(Date.add(w1, 1), ~T[12:00:00.000000])
      )

      s0 = Progress.week_summary(scope, Progress.week_for(base, w0))
      s1 = Progress.week_summary(scope, Progress.week_for(base, w1))
      s2 = Progress.week_summary(scope, Progress.week_for(base, w2))

      assert {s0.minutes, s0.sessions, s0.tempos} == {10, 1, 0}
      assert {s1.minutes, s1.sessions, s1.tempos} == {25, 2, 1}
      assert {s2.minutes, s2.sessions, s2.tempos} == {40, 1, 0}

      for summary <- [s0, s1, s2], do: assert(length(summary.days) == 7)
      assert Enum.map(s1.days, & &1.minutes) == [0, 0, 20, 5, 0, 0, 0]
      assert Enum.at(s2.days, 6).minutes == 40
    end

    test "past weeks mark no day as today", %{scope: scope} do
      base = base_week(scope)
      past = Progress.week_for(base, Date.add(base.monday, -7))
      completed_session_fixture(scope, past.monday, 10)

      summary = Progress.week_summary(scope, past)

      refute summary.current?
      assert summary.today_weekday == nil
      assert Enum.all?(summary.days, &(&1.today? == false))
      assert Progress.week_summary(scope, base).current?
    end

    test "a Sunday 23:30 local tempo entry counts only in its own week" do
      for zone <- ["Asia/Tokyo", "America/Sao_Paulo"] do
        scope = scope_fixture()
        base = base_week(scope, zone)
        sunday = Date.add(base.monday, -1)
        previous = Progress.week_for(base, Date.add(base.monday, -7))

        %{rows: [[logged_at]]} =
          Fretmonk.Repo.query!(
            "SELECT ($1::date + time '23:30')::timestamp AT TIME ZONE $2::text",
            [sunday, zone]
          )

        tempo_entry_row_fixture(scope, logged_at: logged_at)

        assert Progress.week_summary(scope, previous).tempos == 1
        assert Progress.week_summary(scope, base).tempos == 0
      end
    end

    test "another user's data never appears", %{scope: scope} do
      other = scope_fixture()
      base = base_week(scope)
      last = Date.add(base.monday, -7)
      completed_session_fixture(other, last, 60)
      tempo_entry_row_fixture(other, logged_at: DateTime.new!(last, ~T[12:00:00.000000]))
      completed_session_fixture(scope, last, 5)

      summary = Progress.week_summary(scope, Progress.week_for(base, last))

      assert {summary.minutes, summary.sessions, summary.tempos} == {5, 1, 0}
    end

    test "empty? is true without sessions or tempos, false with a tempo-only week", %{
      scope: scope
    } do
      base = base_week(scope)
      empty = Progress.week_for(base, Date.add(base.monday, -7))
      tempo_only = Progress.week_for(base, Date.add(base.monday, -14))
      completed_session_fixture(scope, base.monday, 10)

      tempo_entry_row_fixture(scope,
        logged_at: DateTime.new!(Date.add(tempo_only.monday, 2), ~T[12:00:00.000000])
      )

      assert Progress.week_summary(scope, empty).empty?
      refute Progress.week_summary(scope, tempo_only).empty?
      refute Progress.week_summary(scope, base).empty?
    end

    test "a week emptied by deleting its entries is empty again", %{scope: scope} do
      base = base_week(scope)
      past = Progress.week_for(base, Date.add(base.monday, -7))
      at = DateTime.new!(Date.add(past.monday, 1), ~T[12:00:00.000000], "Etc/UTC")
      completed_session_fixture(scope, base.monday, 10)
      tempo_entry_row_fixture(scope, logged_at: at, deleted_at: at)

      summary = Progress.week_summary(scope, past)

      assert summary.empty?
      assert summary.tempos == 0
    end
  end

  describe "history window on Free (feature 068)" do
    setup %{scope: scope} do
      %{base: Progress.resolve_week(scope, "UTC", Date.to_iso8601(Date.utc_today()))}
    end

    test "history_floor/2 is the base Monday minus 21 days on Free and nil on Pro", %{
      scope: scope,
      base: base
    } do
      assert Progress.history_floor(set_tier(scope, :free), base) == Date.add(base.monday, -21)
      assert Progress.history_floor(set_tier(scope, :pro), base) == nil
    end

    test "normalize_week/4 flags weeks below the floor as :beyond_limit", %{
      scope: scope,
      base: base
    } do
      floor = Progress.history_floor(set_tier(scope, :free), base)
      earliest = Date.add(base.monday, -70)
      older = Date.add(floor, -7)

      assert {^floor, true, :visible} =
               Progress.normalize_week(Date.to_iso8601(floor), base, earliest, floor)

      assert {^older, true, :beyond_limit} =
               Progress.normalize_week(Date.to_iso8601(older), base, earliest, floor)

      assert {^earliest, false, :beyond_limit} =
               Progress.normalize_week("2000-01-03", base, earliest, floor)

      assert {^older, true, :visible} =
               Progress.normalize_week(Date.to_iso8601(older), base, earliest, nil)

      assert {_, true, :visible} = Progress.normalize_week(nil, base, earliest, floor)
    end

    test "with under 4 weeks of history the earliest clamp stays above the floor", %{
      scope: scope,
      base: base
    } do
      floor = Progress.history_floor(set_tier(scope, :free), base)
      earliest = Date.add(base.monday, -14)

      assert {^earliest, false, :visible} =
               Progress.normalize_week("2000-01-03", base, earliest, floor)
    end

    test "streak, tempo rows and this week's totals are unchanged by the tier with 10 weeks of history",
         %{scope: scope, base: base} do
      exercise = exercise_fixture(scope, %{name: "Ten weeks", default_target_bpm: 120})

      for n <- 0..9 do
        monday = Date.add(base.monday, -7 * n)
        completed_session_fixture(scope, monday, 10 + n)

        tempo_entry_row_fixture(scope,
          exercise: exercise,
          bpm: 60 + n,
          logged_at: DateTime.new!(monday, ~T[12:00:00.000000])
        )
      end

      pro = set_tier(scope, :pro)

      pro_view =
        {Progress.streak(pro, base), Progress.exercise_rows(pro),
         Progress.week_summary(pro, base)}

      free = set_tier(scope, :free)

      assert {Progress.streak(free, base), Progress.exercise_rows(free),
              Progress.week_summary(free, base)} == pro_view

      assert [%{entries: 10, first: 69, last: 60}] = Progress.exercise_rows(free)
      assert Progress.week_summary(free, base).minutes == 10
    end
  end
end

defmodule Fretmonk.Reminders.ScheduleTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Reminders.Schedule

  describe "due_at/3" do
    test "is the local time converted to UTC" do
      assert Schedule.due_at(~D[2026-12-28], ~T[19:00:00], "America/Sao_Paulo") ==
               ~U[2026-12-28 22:00:00Z]

      assert Schedule.due_at(~D[2026-12-28], ~T[19:00:00], "Asia/Tokyo") ==
               ~U[2026-12-28 10:00:00Z]

      assert Schedule.due_at(~D[2026-07-01], ~T[06:15:00], "Europe/Lisbon") ==
               ~U[2026-07-01 05:15:00Z]
    end

    test "a time that does not exist is the first moment after the gap (FR-012)" do
      # New York 2026-03-08: 02:00 jumps to 03:00 (-04:00)
      assert Schedule.due_at(~D[2026-03-08], ~T[02:30:00], "America/New_York") ==
               ~U[2026-03-08 07:00:00Z]

      # Lisbon 2026-03-29: 01:00 jumps to 02:00 (+01:00)
      assert Schedule.due_at(~D[2026-03-29], ~T[01:30:00], "Europe/Lisbon") ==
               ~U[2026-03-29 01:00:00Z]

      # São Paulo 2018-11-04: midnight jumped to 01:00 (-02:00), the last year of its DST
      assert Schedule.due_at(~D[2018-11-04], ~T[00:30:00], "America/Sao_Paulo") ==
               ~U[2018-11-04 03:00:00Z]
    end

    test "a time that happens twice is its first occurrence (FR-012)" do
      # New York 2026-11-01: 02:00 EDT falls back to 01:00 EST
      assert Schedule.due_at(~D[2026-11-01], ~T[01:30:00], "America/New_York") ==
               ~U[2026-11-01 05:30:00Z]

      # São Paulo 2019-02-16: midnight fell back to 23:00 (-03:00), so 23:30 happens twice
      assert Schedule.due_at(~D[2019-02-16], ~T[23:30:00], "America/Sao_Paulo") ==
               ~U[2019-02-17 01:30:00Z]
    end

    test "is a UTC instant without sub-second parts" do
      due = Schedule.due_at(~D[2026-12-28], ~T[19:00:00], "America/Sao_Paulo")

      assert due.time_zone == "Etc/UTC"
      assert due.microsecond == {0, 0}
    end
  end

  describe "local_date/2" do
    test "is the date in the saved zone, not in UTC (FR-010, FR-016)" do
      instant = ~U[2026-12-28 02:00:00Z]

      assert Schedule.local_date(instant, "America/Sao_Paulo") == ~D[2026-12-27]
      assert Schedule.local_date(instant, "Europe/Lisbon") == ~D[2026-12-28]
      assert Schedule.local_date(instant, "Asia/Tokyo") == ~D[2026-12-28]
    end

    test "changes at local midnight" do
      assert Schedule.local_date(~U[2026-12-28 02:59:59Z], "America/Sao_Paulo") == ~D[2026-12-27]
      assert Schedule.local_date(~U[2026-12-28 03:00:00Z], "America/Sao_Paulo") == ~D[2026-12-28]
    end

    test "weekday of the local date follows the zone" do
      instant = ~U[2026-12-28 02:00:00Z]

      assert instant |> Schedule.local_date("America/Sao_Paulo") |> Date.day_of_week() == 7
      assert instant |> Schedule.local_date("Asia/Tokyo") |> Date.day_of_week() == 1
    end
  end
end

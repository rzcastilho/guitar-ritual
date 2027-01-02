defmodule Fretmonk.Billing.PeriodTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Billing.Period

  defp at(iso), do: elem(DateTime.from_iso8601(iso), 1)

  describe "add/2 monthly" do
    test "keeps the day and the instant of day" do
      assert Period.add(at("2027-03-10T14:25:36Z"), :monthly) == at("2027-04-10T14:25:36Z")
    end

    test "clamps 31 Jan to the last day of a common February" do
      assert Period.add(at("2027-01-31T09:00:00Z"), :monthly) == at("2027-02-28T09:00:00Z")
    end

    test "clamps 31 Jan to 29 Feb in a leap year" do
      assert Period.add(at("2028-01-31T09:00:00Z"), :monthly) == at("2028-02-29T09:00:00Z")
    end

    test "clamps 31 Mar to 30 Apr" do
      assert Period.add(at("2027-03-31T23:59:59Z"), :monthly) == at("2027-04-30T23:59:59Z")
    end

    test "rolls December into January of the next year" do
      assert Period.add(at("2027-12-15T00:00:00Z"), :monthly) == at("2028-01-15T00:00:00Z")
    end
  end

  describe "add/2 yearly" do
    test "keeps the day and the instant of day" do
      assert Period.add(at("2027-03-10T14:25:36Z"), :yearly) == at("2028-03-10T14:25:36Z")
    end

    test "clamps 29 Feb plus one year to 28 Feb" do
      assert Period.add(at("2028-02-29T12:00:00Z"), :yearly) == at("2029-02-28T12:00:00Z")
    end
  end

  test "the result is always later than the start" do
    start = at("2027-01-31T00:00:00Z")
    assert DateTime.compare(Period.add(start, :monthly), start) == :gt
    assert DateTime.compare(Period.add(start, :yearly), start) == :gt
  end
end

defmodule FretmonkWeb.DurationTest do
  use ExUnit.Case, async: true

  alias FretmonkWeb.Duration

  describe "format_block/1" do
    test "is always a number of minutes" do
      assert Duration.format_block(5) == "5 min"
      assert Duration.format_block(15) == "15 min"
      assert Duration.format_block(90) == "90 min"
    end
  end

  describe "format_total/1" do
    test "minutes under an hour" do
      assert Duration.format_total(0) == "0 min"
      assert Duration.format_total(45) == "45 min"
      assert Duration.format_total(59) == "59 min"
    end

    test "hours with two-digit minutes" do
      assert Duration.format_total(60) == "1h 00"
      assert Duration.format_total(65) == "1h 05"
      assert Duration.format_total(170) == "2h 50"
      assert Duration.format_total(195) == "3h 15"
    end

    test "the longest plan week (25200 min) is 420h 00" do
      assert Duration.format_total(25_200) == "420h 00"
    end

    test "is the same text in Portuguese" do
      Gettext.with_locale(FretmonkWeb.Gettext, "pt_BR", fn ->
        assert Duration.format_total(195) == "3h 15"
        assert Duration.format_block(15) == "15 min"
      end)
    end
  end
end
